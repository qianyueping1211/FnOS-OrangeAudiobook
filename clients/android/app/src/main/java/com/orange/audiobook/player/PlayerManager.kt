package com.orange.audiobook.player

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.datasource.HttpDataSource
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import org.json.JSONObject
import com.google.common.util.concurrent.ListenableFuture
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.Book
import com.orange.audiobook.data.BookmarkItem
import com.orange.audiobook.data.Chapter
import com.orange.audiobook.data.PageResponse
import com.orange.audiobook.data.SettingsStore
import com.orange.audiobook.data.sortedChapters
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.max
import kotlin.math.min

data class PlayerState(
    val book: Book? = null,
    val chapters: List<Chapter> = emptyList(),
    val index: Int = 0,
    val isPlaying: Boolean = false,
    val isBuffering: Boolean = false,
    val currentTime: Double = 0.0,
    val bufferedTime: Double = 0.0,
    val duration: Double = 0.0,
    val rate: Float = 1.0f,
    val sleepEndMillis: Long? = null,
    val sleepAtChapterEnd: Boolean = false,
    val sleepEpisodes: Int = 0,
    val bookmarks: List<BookmarkItem> = emptyList(),
    val errorText: String? = null,
    val showFullPlayer: Boolean = false
) {
    val chapterTitle: String
        get() = chapters.getOrNull(index)?.displayTitle(index + 1).orEmpty()

    val currentChapterId: String?
        get() = chapters.getOrNull(index)?.id

    val currentChapterBookmarks: List<BookmarkItem>
        get() {
            val cid = currentChapterId ?: return emptyList()
            return bookmarks.filter { it.chapterId == cid }
        }

    val sleepActive: Boolean
        get() = sleepEndMillis != null || sleepAtChapterEnd || sleepEpisodes > 0
}

object PlayerManager {
    private lateinit var appContext: Context
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private val _state = MutableStateFlow(PlayerState())
    val state: StateFlow<PlayerState> = _state.asStateFlow()

    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var controller: MediaController? = null

    private var loadJob: Job? = null
    private var preloadJob: Job? = null
    private var preloadedChapterId: String? = null
    private var tickJob: Job? = null
    private var pendingSeekSec: Double? = null
    private var lastSyncMs: Long = 0L

    fun init(context: Context) {
        appContext = context.applicationContext
        ensureController()
        startTicker()
    }

    private fun ensureController(onReady: ((MediaController) -> Unit)? = null) {
        controller?.let {
            onReady?.invoke(it)
            return
        }
        if (controllerFuture == null) {
            val token = SessionToken(appContext, ComponentName(appContext, PlaybackService::class.java))
            controllerFuture = MediaController.Builder(appContext, token).buildAsync()
        }
        controllerFuture?.addListener({
            val c = runCatching { controllerFuture?.get() }.getOrNull() ?: return@addListener
            if (controller == null) {
                controller = c
                attachListener(c)
            }
            onReady?.invoke(c)
        }, ContextCompat.getMainExecutor(appContext))
    }

    private fun attachListener(p: MediaController) {
        p.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                val wasPlaying = _state.value.isPlaying
                _state.update { it.copy(isPlaying = isPlaying) }
                if (wasPlaying && !isPlaying) {
                    report(position = _state.value.currentTime, start = null)
                }
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                when (playbackState) {
                    Player.STATE_BUFFERING -> {
                        _state.update { it.copy(isBuffering = true) }
                    }
                    Player.STATE_READY -> {
                        val durSec = p.duration.takeIf { it > 0 }?.div(1000.0)
                        _state.update { cur ->
                            cur.copy(
                                isBuffering = false,
                                duration = durSec ?: cur.duration
                            )
                        }
                        pendingSeekSec?.let { target ->
                            pendingSeekSec = null
                            p.seekTo((target * 1000.0).toLong())
                        }
                    }
                    Player.STATE_ENDED -> {
                        _state.update { it.copy(isBuffering = false, isPlaying = false) }
                        onTrackEnded()
                    }
                    Player.STATE_IDLE -> {
                        _state.update { it.copy(isBuffering = false) }
                    }
                }
            }

            override fun onPlayerError(error: PlaybackException) {
                val detail = formatPlaybackError(error)
                _state.update {
                    it.copy(
                        isBuffering = false,
                        isPlaying = false,
                        errorText = detail
                    )
                }
            }
        })
    }

    private fun formatPlaybackError(error: PlaybackException): String {
        val cause = error.cause
        if (cause is HttpDataSource.InvalidResponseCodeException) {
            val bodyText = runCatching { cause.responseBody.decodeToString() }.getOrDefault("")
            val serverMsg = runCatching {
                val obj = JSONObject(bodyText)
                val e = obj.opt("error")
                when {
                    e is String && e.isNotBlank() -> e
                    e is JSONObject && e.optString("message").isNotBlank() -> e.optString("message")
                    obj.optString("message").isNotBlank() -> obj.optString("message")
                    else -> ""
                }
            }.getOrDefault("")
            val snippet = serverMsg.ifBlank { bodyText.trim().take(120) }
            return if (snippet.isNotBlank()) "播放失败 (HTTP ${cause.responseCode})：$snippet"
            else "播放失败 (HTTP ${cause.responseCode})"
        }
        return error.localizedMessage ?: "播放失败"
    }

    private fun startTicker() {
        tickJob?.cancel()
        tickJob = scope.launch {
            while (isActive) {
                delay(500)
                val p = controller ?: continue
                val cur = _state.value
                if (cur.book == null) continue

                if (p.playbackState == Player.STATE_READY || p.playbackState == Player.STATE_BUFFERING) {
                    val pos = p.currentPosition.coerceAtLeast(0L) / 1000.0
                    val buf = p.bufferedPosition.coerceAtLeast(0L) / 1000.0
                    val dur = p.duration.takeIf { it > 0 }?.div(1000.0) ?: cur.duration
                    _state.update {
                        it.copy(
                            currentTime = if (pendingSeekSec == null) pos else it.currentTime,
                            bufferedTime = buf,
                            duration = dur
                        )
                    }
                }

                // 定时关闭：最后 5 秒音量渐弱
                val sleepEnd = _state.value.sleepEndMillis
                if (sleepEnd != null) {
                    val remainSec = (sleepEnd - System.currentTimeMillis()) / 1000.0
                    if (remainSec <= 0) {
                        finishSleepTimer()
                    } else if (remainSec <= 5.0) {
                        p.volume = max(0.05f, (remainSec / 5.0).toFloat())
                    }
                }

                preloadNextIfNeeded()

                val now = System.currentTimeMillis()
                if (p.isPlaying && now - lastSyncMs > 15_000L) {
                    report(position = _state.value.currentTime, start = null)
                }
            }
        }
    }

    fun setShowFullPlayer(show: Boolean) {
        _state.update { it.copy(showFullPlayer = show) }
    }

    fun start(book: Book, chapters: List<Chapter>, index: Int, position: Double? = null) {
        if (index !in chapters.indices) return
        val isNewBook = _state.value.book?.id != book.id
        val newRate = if (isNewBook) SettingsStore.state.value.playbackSpeed.toFloat() else _state.value.rate
        _state.update {
            it.copy(
                book = book,
                chapters = chapters,
                rate = newRate,
                bookmarks = if (isNewBook) emptyList() else it.bookmarks
            )
        }
        load(index = index, start = position ?: chapters[index].progressPosition ?: 0.0)
        refreshBookmarks()
    }

    fun refreshBookmarks() {
        val bookId = _state.value.book?.id ?: return
        scope.launch {
            val page = APIClient.fetch<PageResponse<BookmarkItem>>(
                "/api/bookmarks/books/$bookId",
                mapOf("page_size" to "100")
            ) ?: return@launch
            if (_state.value.book?.id == bookId) {
                _state.update { it.copy(bookmarks = page.items) }
            }
        }
    }

    fun setBookmarks(items: List<BookmarkItem>) {
        _state.update { it.copy(bookmarks = items) }
    }

    fun toggleCurrentBookFavorite() {
        val b = _state.value.book ?: return
        val now = !(b.isFavorite ?: false)
        _state.update { it.copy(book = b.copy(isFavorite = now)) }
        scope.launch {
            runCatching {
                APIClient.raw(if (now) "POST" else "DELETE", "/api/favorites/${b.id}")
            }
        }
    }

    fun load(index: Int, start: Double) {
        val cur = _state.value
        val book = cur.book ?: return
        if (index !in cur.chapters.indices) return
        if (controller?.currentMediaItem != null) {
            report(position = cur.currentTime, start = null)
        }
        val ch = cur.chapters[index]
        _state.update {
            it.copy(
                index = index,
                currentTime = start,
                bufferedTime = start,
                duration = ch.duration ?: 0.0,
                errorText = null,
                isBuffering = true
            )
        }
        loadJob?.cancel()
        preloadJob?.cancel()
        preloadedChapterId = null
        loadJob = scope.launch {
            if (SettingsStore.state.value.sourceLibraryIds.isEmpty()) {
                SettingsStore.loadSourceLibraries()
            }
            if (SettingsStore.state.value.isOnline(book.libraryType, book.libraryId)) {
                prepareChapter(ch.id)
            }
            if (!isActive) return@launch
            val streamUrl = APIClient.streamURL(ch.id)
            if (streamUrl == null) {
                _state.update { it.copy(isBuffering = false, errorText = "无法生成播放地址") }
                return@launch
            }
            val coverUrl = APIClient.coverFor(book, width = 600)
            val metadata = MediaMetadata.Builder()
                .setTitle(ch.displayTitle(index + 1))
                .setAlbumTitle(book.displayTitle)
                .setArtist(book.author.orEmpty())
                .apply {
                    if (!coverUrl.isNullOrBlank()) setArtworkUri(Uri.parse(coverUrl))
                }
                .build()

            val mediaItem = MediaItem.Builder()
                .setMediaId(ch.id)
                .setUri(streamUrl)
                .setMediaMetadata(metadata)
                .build()

            pendingSeekSec = if (start > 1.0) start else null
            ensureController { p ->
                p.volume = 1.0f
                p.setPlaybackSpeed(_state.value.rate)
                p.setMediaItem(mediaItem)
                p.prepare()
                p.play()
                report(position = start, start = start)
            }
        }
    }

    fun togglePlay() {
        val p = controller ?: return
        if (p.isPlaying) pause() else resume()
    }

    fun resume() {
        ensureController { p ->
            if (p.currentMediaItem == null) return@ensureController
            p.volume = 1.0f
            p.setPlaybackSpeed(_state.value.rate)
            p.play()
        }
    }

    fun pause() {
        controller?.let { p ->
            p.pause()
            p.volume = 1.0f
        }
        report(position = _state.value.currentTime, start = null)
    }

    fun stop() {
        loadJob?.cancel()
        preloadJob?.cancel()
        controller?.let { p ->
            p.pause()
            p.volume = 1.0f
            p.clearMediaItems()
        }
        cancelSleep()
        _state.value = PlayerState()
    }

    fun next() {
        val cur = _state.value
        if (cur.index + 1 < cur.chapters.size) {
            load(cur.index + 1, 0.0)
        }
    }

    fun previous() {
        val cur = _state.value
        if (cur.currentTime > 5.0 || cur.index == 0) {
            seekTo(0.0)
        } else {
            load(cur.index - 1, 0.0)
        }
    }

    fun skip(deltaSec: Double) {
        val cur = _state.value
        val maxDur = if (cur.duration > 0) cur.duration else cur.currentTime + deltaSec
        val target = max(0.0, min(cur.currentTime + deltaSec, maxDur))
        seekTo(target)
    }

    fun seekTo(seconds: Double) {
        _state.update { it.copy(currentTime = seconds) }
        controller?.seekTo((seconds * 1000.0).toLong())
        report(position = seconds, start = null)
    }

    fun setRate(r: Float) {
        _state.update { it.copy(rate = r) }
        controller?.setPlaybackSpeed(r)
    }

    fun setSleepMinutes(minutes: Int) {
        cancelSleep()
        val end = System.currentTimeMillis() + minutes * 60_000L
        _state.update { it.copy(sleepEndMillis = end) }
    }

    fun setSleepAtChapterEnd() {
        cancelSleep()
        _state.update { it.copy(sleepAtChapterEnd = true) }
    }

    fun setSleepEpisodes(episodes: Int) {
        cancelSleep()
        _state.update { it.copy(sleepEpisodes = max(1, episodes)) }
    }

    fun cancelSleep() {
        controller?.volume = 1.0f
        _state.update {
            it.copy(
                sleepEndMillis = null,
                sleepAtChapterEnd = false,
                sleepEpisodes = 0
            )
        }
    }

    private fun finishSleepTimer() {
        _state.update { it.copy(sleepEndMillis = null) }
        pause()
    }

    private fun onTrackEnded() {
        val cur = _state.value
        report(position = cur.duration, start = null)
        if (cur.sleepAtChapterEnd) {
            _state.update { it.copy(sleepAtChapterEnd = false) }
            controller?.pause()
            return
        }
        if (cur.sleepEpisodes > 0) {
            val left = cur.sleepEpisodes - 1
            _state.update { it.copy(sleepEpisodes = left) }
            if (left == 0) {
                controller?.pause()
                return
            }
        }
        if (cur.index + 1 < cur.chapters.size) {
            load(cur.index + 1, 0.0)
        } else {
            controller?.pause()
        }
    }

    private suspend fun prepareChapter(chapterId: String) {
        repeat(90) {
            try {
                val (_, status) = APIClient.raw("GET", "/api/stream/$chapterId", mapOf("prepare" to "true"))
                if (status != 202) return
            } catch (_: Exception) {
                return
            }
            delay(1000)
        }
    }

    private fun preloadNextIfNeeded() {
        if (!SettingsStore.state.value.autoPreload) return
        val cur = _state.value
        val book = cur.book ?: return
        if (cur.index + 1 >= cur.chapters.size) return
        if (cur.duration <= 30.0 || (cur.duration - cur.currentTime) > 45.0) return
        val nextChapter = cur.chapters[cur.index + 1]
        if (preloadedChapterId == nextChapter.id) return
        preloadedChapterId = nextChapter.id
        preloadJob?.cancel()
        preloadJob = scope.launch {
            if (SettingsStore.state.value.isOnline(book.libraryType, book.libraryId)) {
                prepareChapter(nextChapter.id)
            }
        }
    }

    private fun report(position: Double, start: Double?) {
        val cur = _state.value
        val book = cur.book ?: return
        val ch = cur.chapters.getOrNull(cur.index) ?: return
        lastSyncMs = System.currentTimeMillis()
        val body = mutableMapOf<String, Any>(
            "book_id" to book.id,
            "chapter_id" to ch.id,
            "position" to position,
            "duration" to cur.duration
        )
        if (start != null) body["playback_start"] = start
        scope.launch(Dispatchers.IO) {
            runCatching { APIClient.raw("POST", "/api/progress", body = body) }
        }
    }

    suspend fun playByBookId(bookId: String, chapterId: String?, position: Double?): Boolean {
        val book = APIClient.fetch<Book>("/api/books/$bookId") ?: return false
        val cc = APIClient.fetch<List<Chapter>>("/api/books/$bookId/chapters") ?: return false
        val chapters = sortedChapters(cc)
        if (chapters.isEmpty()) return false
        val idx = if (chapterId != null) {
            chapters.indexOfFirst { it.id == chapterId }.takeIf { it >= 0 } ?: 0
        } else 0
        start(book, chapters, idx, position)
        setShowFullPlayer(true)
        return true
    }
}
