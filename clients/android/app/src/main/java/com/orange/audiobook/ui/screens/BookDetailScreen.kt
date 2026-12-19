package com.orange.audiobook.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.PlaylistAdd
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.ListAlt
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.MyLocation
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.PlayCircleOutline
import androidx.compose.material.icons.rounded.QueueMusic
import androidx.compose.material.icons.rounded.VolumeUp
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.Book
import com.orange.audiobook.data.BookmarkItem
import com.orange.audiobook.data.Chapter
import com.orange.audiobook.data.PageResponse
import com.orange.audiobook.data.RecentItem
import com.orange.audiobook.data.formatTime
import com.orange.audiobook.data.sortedChapters
import com.orange.audiobook.player.PlayerManager
import com.orange.audiobook.ui.components.CoverView
import com.orange.audiobook.ui.components.ErrorBanner
import com.orange.audiobook.ui.theme.AmbientGlowBackdrop
import com.orange.audiobook.ui.theme.DS
import com.orange.audiobook.ui.theme.DSChip
import com.orange.audiobook.ui.theme.DSPrimaryButton
import com.orange.audiobook.ui.theme.DSSecondaryButton
import com.orange.audiobook.ui.theme.DSTag
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeColors
import com.orange.audiobook.ui.theme.OrangeSegmentedControl
import com.orange.audiobook.ui.theme.glassSurface
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.min

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BookDetailScreen(
    bookId: String,
    onBack: () -> Unit
) {
    val player by PlayerManager.state.collectAsState()
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()

    var book by remember { mutableStateOf<Book?>(null) }
    var chapters by remember { mutableStateOf<List<Chapter>>(emptyList()) }
    var progress by remember { mutableStateOf<RecentItem?>(null) }
    var bookmarks by remember { mutableStateOf<List<BookmarkItem>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }
    var expanded by remember { mutableStateOf(false) }

    var showMenu by remember { mutableStateOf(false) }
    var showAddList by remember { mutableStateOf(false) }
    var showEditBook by remember { mutableStateOf(false) }
    var showChapterManager by remember { mutableStateOf(false) }
    var showScrape by remember { mutableStateOf(false) }

    var tab by remember { mutableIntStateOf(0) } // 0 正文 / 1 番外
    var group by remember { mutableIntStateOf(0) }
    var ascending by remember { mutableStateOf(true) }
    val groupSize = 50

    val isCurrent = player.book?.id == bookId
    val extraIdx = remember(chapters) { chapters.indices.filter { chapters[it].isExtra == 1 } }
    val mainIdx = remember(chapters) { chapters.indices.filter { chapters[it].isExtra != 1 } }
    val tabIdx = if (tab == 1 && extraIdx.isNotEmpty()) extraIdx else mainIdx
    val groups = remember(tabIdx) { tabIdx.chunked(groupSize) }
    val visibleIndices = remember(groups, group, ascending) {
        val g = groups.getOrNull(group).orEmpty()
        if (ascending) g else g.reversed()
    }

    val resumeIndex = remember(progress, chapters) {
        val cid = progress?.chapterId
        if (cid != null) chapters.indexOfFirst { it.id == cid }.takeIf { it >= 0 }
        else chapters.indexOfFirst { (it.progressPosition ?: 0.0) > 0 }.takeIf { it >= 0 }
    }
    val targetChapterIndex = if (isCurrent && player.index in chapters.indices) player.index else resumeIndex

    val mainButtonTitle = when {
        isCurrent -> {
            val t = player.chapterTitle
            if (player.isPlaying) "正在播放 · $t" else "继续播放 · $t"
        }
        resumeIndex != null -> "继续播放 · ${chapters[resumeIndex].displayTitle(resumeIndex + 1)}"
        else -> "立即播放"
    }

    suspend fun load() = coroutineScope {
        val b = async { APIClient.fetch<Book>("/api/books/$bookId") }
        val c = async { APIClient.fetch<List<Chapter>>("/api/books/$bookId/chapters") }
        val pr = async { APIClient.fetch<RecentItem>("/api/progress/$bookId") }
        val bm = async { APIClient.fetch<PageResponse<BookmarkItem>>("/api/bookmarks/books/$bookId", mapOf("page_size" to "100")) }
        val bb = b.await()
        val cc = c.await()
        book = bb
        if (cc != null) chapters = sortedChapters(cc)
        progress = pr.await()
        bookmarks = bm.await()?.items.orEmpty()
        failed = bb == null
        loading = false
    }

    LaunchedEffect(bookId) { load() }

    // 自动切换到当前进度所在分组
    LaunchedEffect(chapters, progress) {
        val target = targetChapterIndex ?: return@LaunchedEffect
        val gi = groups.indexOfFirst { target in it }
        if (gi >= 0) group = gi
    }

    fun playChapter(b: Book, idx: Int, pos: Double) {
        PlayerManager.start(b, chapters, idx, pos)
        PlayerManager.setShowFullPlayer(true)
    }

    fun mainAction(b: Book) {
        if (isCurrent) {
            PlayerManager.togglePlay()
            PlayerManager.setShowFullPlayer(true)
            return
        }
        val (idx, pos) = when {
            progress?.chapterId != null && chapters.any { it.id == progress?.chapterId } -> {
                val i = chapters.indexOfFirst { it.id == progress?.chapterId }
                i to (progress?.position ?: 0.0)
            }
            resumeIndex != null -> resumeIndex to (chapters[resumeIndex].progressPosition ?: 0.0)
            else -> 0 to 0.0
        }
        playChapter(b, idx, pos)
    }

    AmbientGlowBackdrop(coverUrl = book?.let { APIClient.coverFor(it, width = 400) }) {
        Scaffold(
            containerColor = Color.Transparent,
            topBar = {
                TopAppBar(
                    title = {},
                    navigationIcon = {
                        IconButton(onClick = onBack) {
                            Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                        }
                    },
                    actions = {
                        val b = book
                        if (b != null) {
                            IconButton(onClick = { showAddList = true }) {
                                Icon(Icons.AutoMirrored.Rounded.PlaylistAdd, contentDescription = "加入书单")
                            }
                            IconButton(onClick = {
                                val now = !(b.isFavorite ?: false)
                                book = b.copy(isFavorite = now)
                                scope.launch {
                                    runCatching { APIClient.raw(if (now) "POST" else "DELETE", "/api/favorites/${b.id}") }
                                }
                            }) {
                                Icon(
                                    imageVector = if (b.isFavorite == true) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                                    contentDescription = "收藏",
                                    tint = if (b.isFavorite == true) OrangeColors.Accent else p.textPrimary
                                )
                            }
                            Box {
                                IconButton(onClick = { showMenu = true }) {
                                    Icon(Icons.Rounded.MoreVert, contentDescription = "更多")
                                }
                                DropdownMenu(expanded = showMenu, onDismissRequest = { showMenu = false }) {
                                    DropdownMenuItem(
                                        text = { Text("编辑元数据") },
                                        leadingIcon = { Icon(Icons.Rounded.Edit, contentDescription = null) },
                                        onClick = { showMenu = false; showEditBook = true }
                                    )
                                    DropdownMenuItem(
                                        text = { Text("章节编辑") },
                                        leadingIcon = { Icon(Icons.Rounded.ListAlt, contentDescription = null) },
                                        onClick = { showMenu = false; showChapterManager = true }
                                    )
                                    DropdownMenuItem(
                                        text = { Text("在线刮削") },
                                        leadingIcon = { Icon(Icons.Rounded.AutoAwesome, contentDescription = null) },
                                        onClick = { showMenu = false; showScrape = true }
                                    )
                                }
                            }
                        }
                    },
                    colors = TopAppBarDefaults.topAppBarColors(
                        containerColor = Color.Transparent,
                        navigationIconContentColor = p.textPrimary,
                        actionIconContentColor = p.textPrimary
                    )
                )
            }
        ) { padding ->
            val b = book
            when {
                b != null -> {
                    LazyColumn(
                        state = listState,
                        contentPadding = PaddingValues(
                            start = DS.Space.page,
                            end = DS.Space.page,
                            top = padding.calculateTopPadding() + 4.dp,
                            bottom = 28.dp
                        ),
                        verticalArrangement = Arrangement.spacedBy(14.dp),
                        modifier = Modifier.fillMaxSize()
                    ) {
                        // Header
                        item(key = "header") {
                            Column(
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(14.dp),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                CoverView(
                                    url = APIClient.coverFor(b, width = 600),
                                    modifier = Modifier.size(184.dp),
                                    corner = DS.Radius.coverLg
                                )
                                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text(
                                        text = b.displayTitle,
                                        color = p.textPrimary,
                                        fontSize = 22.sp,
                                        fontWeight = FontWeight.Bold,
                                        textAlign = TextAlign.Center
                                    )
                                    Row(
                                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        MetaBadge(Icons.Rounded.Person, b.author?.takeIf { it.isNotBlank() } ?: "未知作者")
                                        MetaBadge(Icons.Rounded.Mic, b.narrator?.takeIf { it.isNotBlank() } ?: "未知演播")
                                        MetaBadge(Icons.Rounded.QueueMusic, "${chapters.size} 章")
                                    }
                                }

                                val tagList = b.tags.orEmpty().split(",", "，").map { it.trim() }.filter { it.isNotEmpty() }
                                if (tagList.isNotEmpty()) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .horizontalScroll(rememberScrollState()),
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        tagList.forEach { DSTag(it) }
                                    }
                                }

                                Row(
                                    horizontalArrangement = Arrangement.spacedBy(DS.Space.md),
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    DSPrimaryButton(
                                        title = mainButtonTitle,
                                        icon = if (isCurrent && player.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                                        enabled = chapters.isNotEmpty(),
                                        modifier = Modifier.weight(1.6f),
                                        onClick = { mainAction(b) }
                                    )
                                    DSSecondaryButton(
                                        title = "书单",
                                        icon = Icons.AutoMirrored.Rounded.PlaylistAdd,
                                        modifier = Modifier.weight(1f),
                                        onClick = { showAddList = true }
                                    )
                                }

                                if (!b.description.isNullOrBlank()) {
                                    Column(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .glassSurface(DS.Radius.card)
                                            .padding(14.dp),
                                        verticalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Text(
                                            text = b.description,
                                            color = p.textSecondary,
                                            fontSize = 14.sp,
                                            maxLines = if (expanded) Int.MAX_VALUE else 3,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        Text(
                                            text = if (expanded) "收起简介" else "展开全部 ›",
                                            color = OrangeColors.Accent,
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            modifier = Modifier.clickable { expanded = !expanded }
                                        )
                                    }
                                }
                            }
                        }

                        // Bookmarks
                        if (bookmarks.isNotEmpty()) {
                            item(key = "bookmarks") {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .glassSurface(DS.Radius.card)
                                        .padding(14.dp),
                                    verticalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    Text("书签（${bookmarks.size}）", color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                                    bookmarks.forEach { bm ->
                                        Row(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .clickable {
                                                    val idx = chapters.indexOfFirst { it.id == bm.chapterId }
                                                    if (idx >= 0) playChapter(b, idx, bm.position)
                                                }
                                                .padding(vertical = 4.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                                        ) {
                                            Icon(Icons.Rounded.Bookmark, contentDescription = null, tint = OrangeColors.Accent, modifier = Modifier.size(18.dp))
                                            Column(modifier = Modifier.weight(1f)) {
                                                Text(bm.chapterTitle ?: "章节", color = p.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Medium, maxLines = 1)
                                                Text(
                                                    text = formatTime(bm.position) + if (!bm.note.isNullOrBlank()) " · ${bm.note}" else "",
                                                    color = p.textSecondary,
                                                    fontSize = 12.sp,
                                                    maxLines = 2
                                                )
                                            }
                                            Icon(Icons.Rounded.PlayCircleOutline, contentDescription = null, tint = p.textSecondary)
                                        }
                                    }
                                }
                            }
                        }

                        // Chapters Header + Groups
                        item(key = "chapters_header") {
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .glassSurface(DS.Radius.card)
                                    .padding(14.dp),
                                verticalArrangement = Arrangement.spacedBy(12.dp)
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    if (extraIdx.isEmpty()) {
                                        Text("章节列表（${chapters.size}）", color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                                    } else {
                                        OrangeSegmentedControl(
                                            titles = listOf("正文 (${mainIdx.size})", "番外 (${extraIdx.size})"),
                                            selectedIndex = tab,
                                            onSelect = { tab = it; group = 0 },
                                            modifier = Modifier.width(190.dp)
                                        )
                                    }
                                    Spacer(Modifier.weight(1f))
                                    if (targetChapterIndex != null) {
                                        Row(
                                            modifier = Modifier
                                                .clip(CircleShape)
                                                .background(OrangeColors.Accent.copy(alpha = 0.16f))
                                                .clickable {
                                                    tab = if (targetChapterIndex in extraIdx) 1 else 0
                                                    val nextTabIdx = if (tab == 1 && extraIdx.isNotEmpty()) extraIdx else mainIdx
                                                    val nextGroups = nextTabIdx.chunked(groupSize)
                                                    val gi = nextGroups.indexOfFirst { targetChapterIndex in it }
                                                    if (gi >= 0) group = gi
                                                    scope.launch {
                                                        delay(80)
                                                        val posInList = visibleIndices.indexOf(targetChapterIndex)
                                                        if (posInList >= 0) listState.animateScrollToItem(posInList + 2)
                                                    }
                                                }
                                                .padding(horizontal = 10.dp, vertical = 5.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                                        ) {
                                            Icon(Icons.Rounded.MyLocation, contentDescription = null, tint = OrangeColors.Accent, modifier = Modifier.size(13.dp))
                                            Text("定位当前", color = OrangeColors.Accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                        }
                                    }
                                    Box(
                                        modifier = Modifier
                                            .size(30.dp)
                                            .clip(CircleShape)
                                            .background(p.surface)
                                            .clickable { ascending = !ascending },
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(
                                            imageVector = if (ascending) Icons.Rounded.ArrowDownward else Icons.Rounded.ArrowUpward,
                                            contentDescription = "排序",
                                            tint = p.textSecondary,
                                            modifier = Modifier.size(16.dp)
                                        )
                                    }
                                }

                                if (groups.size > 1) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .horizontalScroll(rememberScrollState()),
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        groups.forEachIndexed { gi, g ->
                                            DSChip(
                                                title = "${gi * groupSize + 1}-${gi * groupSize + g.size}",
                                                active = group == gi
                                            ) { group = gi }
                                        }
                                    }
                                }
                            }
                        }

                        items(visibleIndices, key = { "ch_$it" }) { i ->
                            val ch = chapters[i]
                            val playingNow = isCurrent && player.index == i
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(if (playingNow) OrangeColors.Accent.copy(alpha = 0.16f) else p.surface)
                                    .clickable { playChapter(b, i, 0.0) }
                                    .padding(horizontal = 14.dp, vertical = 11.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                    Text(
                                        text = ch.displayTitle(i + 1),
                                        color = if (playingNow) OrangeColors.Accent else p.textPrimary,
                                        fontSize = 14.sp,
                                        fontWeight = if (playingNow) FontWeight.Bold else FontWeight.Normal,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        ch.duration?.takeIf { it > 0 }?.let { d ->
                                            Text(formatTime(d), color = p.textSecondary, fontSize = 12.sp)
                                        }
                                        val prog = ch.progressPosition
                                        val dur = ch.duration
                                        if (prog != null && prog > 5 && dur != null && dur > 0) {
                                            val pct = min(100, (prog / dur * 100).toInt())
                                            Text(
                                                text = if (pct >= 95) "已听完" else "已听 $pct%",
                                                color = if (pct >= 95) p.success else OrangeColors.Accent,
                                                fontSize = 12.sp
                                            )
                                        }
                                    }
                                }
                                if (playingNow) {
                                    Icon(
                                        imageVector = if (player.isPlaying) Icons.Rounded.GraphicEq else Icons.Rounded.VolumeUp,
                                        contentDescription = null,
                                        tint = OrangeColors.Accent,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                            }
                        }
                    }
                }
                loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = OrangeColors.Accent)
                }
                failed -> Box(Modifier.fillMaxSize().padding(top = padding.calculateTopPadding() + 40.dp)) {
                    ErrorBanner("加载失败，请返回重试")
                }
            }
        }
    }

    if (showAddList) {
        AddToPlaylistSheet(bookId = bookId, onDismiss = { showAddList = false })
    }
    if (showEditBook && book != null) {
        EditBookSheet(book = book!!, onDismiss = { showEditBook = false }) {
            showEditBook = false
            scope.launch { load() }
        }
    }
    if (showChapterManager) {
        ChapterManagerSheet(bookId = bookId, initialChapters = chapters, onDismiss = { showChapterManager = false }) {
            showChapterManager = false
            scope.launch { load() }
        }
    }
    if (showScrape && book != null) {
        ScrapeBookSheet(book = book!!, onDismiss = { showScrape = false }) {
            showScrape = false
            scope.launch { load() }
        }
    }
}

@Composable
private fun MetaBadge(icon: androidx.compose.ui.graphics.vector.ImageVector, text: String) {
    val p = LocalOrangePalette.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        Icon(icon, contentDescription = null, tint = p.textSecondary, modifier = Modifier.size(13.dp))
        Text(text, color = p.textSecondary, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}
