package com.orange.audiobook.data

import android.content.Context
import android.content.SharedPreferences
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import org.json.JSONObject

data class HomeLayout(
    val showHero: Boolean = true,
    val showStats: Boolean = true,
    val showRecommended: Boolean = true,
    val showRecent: Boolean = true,
    val showRecentlyAdded: Boolean = true,
    val showCollections: Boolean = true
) {
    fun toPayload(): Map<String, Any> = mapOf(
        "show_hero" to showHero,
        "show_stats" to showStats,
        "show_recommended" to showRecommended,
        "show_recent" to showRecent,
        "show_recently_added" to showRecentlyAdded,
        "show_collections" to showCollections
    )
}

data class SettingsState(
    val theme: String = "system",
    val playbackSpeed: Double = 1.0,
    val autoPreload: Boolean = false,
    val progressEnabled: Boolean = true,
    val onlineBooks: Boolean = true,
    val libraryId: String? = null,
    val sortBy: String = "createdAt",
    val iconSize: String = "medium",
    val coverShape: String = "square",
    val viewMode: String = "grid",
    val homeLayout: HomeLayout = HomeLayout(),
    val sourceLibraryIds: Set<String> = emptySet(),
    val sourceLibrariesLoaded: Boolean = false,
    val saveError: String? = null
) {
    val coverRatio: Float get() = if (coverShape == "rect") 0.75f else 1f
    val gridMinWidthDp: Int
        get() = when (iconSize) {
            "small" -> 90
            "large" -> 160
            else -> 115
        }

    fun isOnline(libraryType: String?, libraryId: String?): Boolean {
        if (libraryType == "source") return true
        if (libraryId != null) return sourceLibraryIds.contains(libraryId)
        return false
    }

    fun hidden(b: Book): Boolean = !onlineBooks && isOnline(b.libraryType, b.libraryId)
    fun hidden(r: RecentItem): Boolean = !onlineBooks && isOnline(null, r.libraryId)
}

object SettingsStore {
    private const val CACHE_KEY = "settings_cache_v1"
    private lateinit var prefs: SharedPreferences
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private val _state = MutableStateFlow(SettingsState())
    val state: StateFlow<SettingsState> = _state.asStateFlow()

    var onSpeedChanged: ((Float) -> Unit)? = null

    fun init(context: Context) {
        prefs = context.getSharedPreferences("orange_settings_store", Context.MODE_PRIVATE)
        prefs.getString(CACHE_KEY, null)?.let { raw ->
            runCatching { applyJson(JSONObject(raw)) }
        }
    }

    suspend fun load() {
        val raw = runCatching { APIClient.raw("GET", "/api/settings").first }.getOrNull() ?: return
        val obj = runCatching { JSONObject(raw) }.getOrNull() ?: return
        prefs.edit().putString(CACHE_KEY, raw).apply()
        applyJson(obj)
        loadSourceLibraries()
    }

    suspend fun loadSourceLibraries() {
        val libs = APIClient.fetch<List<LibraryInfo>>("/api/libraries") ?: return
        val ids = libs.filter { it.libraryType == "source" }.map { it.id }.toSet()
        _state.update { it.copy(sourceLibraryIds = ids, sourceLibrariesLoaded = true) }
    }

    private fun applyJson(o: JSONObject) {
        val e = o.optJSONObject("settings_json") ?: JSONObject()
        fun pick(k: String): Any? {
            if (o.has(k) && !o.isNull(k)) return o.get(k)
            if (e.has(k) && !e.isNull(k)) return e.get(k)
            return null
        }

        _state.update { cur ->
            val speed = (pick("playback_speed") as? Number)?.toDouble()?.takeIf { it > 0 } ?: cur.playbackSpeed
            val themeRaw = pick("theme") as? String
            val theme = if (themeRaw == "dark" || themeRaw == "light") themeRaw else if (themeRaw != null) "system" else cur.theme
            val autoPreload = (pick("auto_preload") as? Boolean) ?: cur.autoPreload
            val progressEnabled = (pick("bookshelf_progress_enabled") as? Boolean) != false
            val onlineBooks = (pick("online_books_enabled") as? Boolean) != false
            val libRaw = pick("bookshelf_library_id") as? String
            val libraryId = if (libRaw != null) libRaw.ifEmpty { null } else cur.libraryId
            val sortRaw = pick("bookshelf_sort_by") as? String
            val sortBy = if (sortRaw in listOf("createdAt", "title", "author", "year")) sortRaw!! else cur.sortBy
            val sizeRaw = pick("bookshelf_icon_size") as? String
            val iconSize = if (sizeRaw in listOf("small", "medium", "large")) sizeRaw!! else cur.iconSize
            val shapeRaw = pick("bookshelf_cover_shape") as? String
            val coverShape = if (shapeRaw in listOf("square", "rect")) shapeRaw!! else cur.coverShape
            val modeRaw = pick("bookshelf_view_mode") as? String
            val viewMode = if (modeRaw != null) (if (modeRaw == "list") "list" else "grid") else cur.viewMode
            val h = pick("home_layout") as? JSONObject
            val layout = if (h != null) {
                HomeLayout(
                    showHero = h.optBoolean("show_hero", true),
                    showStats = h.optBoolean("show_stats", true),
                    showRecommended = h.optBoolean("show_recommended", true),
                    showRecent = h.optBoolean("show_recent", true),
                    showRecentlyAdded = h.optBoolean("show_recently_added", true),
                    showCollections = h.optBoolean("show_collections", true)
                )
            } else cur.homeLayout

            cur.copy(
                theme = theme,
                playbackSpeed = speed,
                autoPreload = autoPreload,
                progressEnabled = progressEnabled,
                onlineBooks = onlineBooks,
                libraryId = libraryId,
                sortBy = sortBy,
                iconSize = iconSize,
                coverShape = coverShape,
                viewMode = viewMode,
                homeLayout = layout
            )
        }
    }

    private fun save(patch: Map<String, Any>) {
        scope.launch {
            try {
                APIClient.raw("POST", "/api/settings", body = patch)
            } catch (e: Exception) {
                _state.update { it.copy(saveError = e.localizedMessage ?: "保存失败") }
            }
        }
    }

    fun clearError() {
        _state.update { it.copy(saveError = null) }
    }

    fun setTheme(v: String) {
        _state.update { it.copy(theme = v) }
        save(mapOf("theme" to v))
    }

    fun setSpeed(v: Double) {
        _state.update { it.copy(playbackSpeed = v) }
        save(mapOf("playback_speed" to v))
        onSpeedChanged?.invoke(v.toFloat())
    }

    fun setAutoPreload(v: Boolean) {
        _state.update { it.copy(autoPreload = v) }
        save(mapOf("auto_preload" to v))
    }

    fun setProgress(v: Boolean) {
        _state.update { it.copy(progressEnabled = v) }
        save(mapOf("bookshelf_progress_enabled" to v))
    }

    fun setOnlineBooks(v: Boolean) {
        _state.update { it.copy(onlineBooks = v) }
        save(mapOf("online_books_enabled" to v))
        scope.launch { loadSourceLibraries() }
    }

    fun setLibrary(v: String?) {
        _state.update { it.copy(libraryId = v) }
        save(mapOf("bookshelf_library_id" to (v ?: "")))
    }

    fun setSort(v: String) {
        _state.update { it.copy(sortBy = v) }
        save(mapOf("bookshelf_sort_by" to v))
    }

    fun setIconSize(v: String) {
        _state.update { it.copy(iconSize = v) }
        save(mapOf("bookshelf_icon_size" to v))
    }

    fun setCoverShape(v: String) {
        _state.update { it.copy(coverShape = v) }
        save(mapOf("bookshelf_cover_shape" to v))
    }

    fun setHomeLayout(v: HomeLayout) {
        _state.update { it.copy(homeLayout = v) }
        save(mapOf("home_layout" to v.toPayload()))
    }

    fun setViewMode(v: String) {
        _state.update { it.copy(viewMode = v) }
        save(mapOf("bookshelf_view_mode" to v))
    }
}
