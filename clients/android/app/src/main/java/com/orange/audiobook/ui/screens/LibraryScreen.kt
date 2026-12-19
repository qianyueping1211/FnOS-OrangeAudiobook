package com.orange.audiobook.ui.screens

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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.ViewList
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.Book
import com.orange.audiobook.data.LibraryInfo
import com.orange.audiobook.data.PageResponse
import com.orange.audiobook.data.Series
import com.orange.audiobook.data.SettingsStore
import com.orange.audiobook.ui.components.BookCard
import com.orange.audiobook.ui.components.BookRowContent
import com.orange.audiobook.ui.components.CoverView
import com.orange.audiobook.ui.components.ErrorBanner
import com.orange.audiobook.ui.components.MarqueeTitle
import com.orange.audiobook.ui.theme.DS
import com.orange.audiobook.ui.theme.DSChip
import com.orange.audiobook.ui.theme.DSSearchField
import com.orange.audiobook.ui.theme.DSTag
import com.orange.audiobook.ui.theme.HairlineDivider
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeColors
import com.orange.audiobook.ui.theme.PageBackdrop
import kotlinx.coroutines.launch

private val SORT_OPTIONS = listOf(
    "createdAt" to "最近添加",
    "title" to "书名",
    "author" to "作者",
    "year" to "年份"
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LibraryScreen(
    onOpenBook: (String) -> Unit,
    onOpenSeries: (String) -> Unit
) {
    val settings by SettingsStore.state.collectAsState()
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var items by remember { mutableStateOf<List<Book>>(emptyList()) }
    var total by remember { mutableIntStateOf(0) }
    var page by remember { mutableIntStateOf(1) }
    var rawLoaded by remember { mutableIntStateOf(0) }
    var loading by remember { mutableStateOf(false) }
    var loadingMore by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var refreshing by remember { mutableStateOf(false) }

    var libs by remember { mutableStateOf<List<LibraryInfo>>(emptyList()) }
    var series by remember { mutableStateOf<List<Series>>(emptyList()) }
    var query by remember { mutableStateOf("") }
    var showMenu by remember { mutableStateOf(false) }

    val grid = settings.viewMode != "list"
    val apiSort = if (settings.sortBy == "createdAt") "created" else settings.sortBy
    val visibleLibs = remember(libs) { libs.filter { it.libraryType != "source" } }

    fun queryParams(pageNum: Int): Map<String, String> {
        val m = mutableMapOf("page" to pageNum.toString(), "page_size" to "30", "sort" to apiSort)
        settings.libraryId?.takeIf { it.isNotEmpty() }?.let { m["library_id"] = it }
        return m
    }

    suspend fun reload() {
        failed = false
        loading = items.isEmpty()
        val ok = APIClient.loadCached<PageResponse<Book>>("/api/books/page", queryParams(1)) { res ->
            items = res.items.filter { it.libraryType != "source" }
            rawLoaded = res.items.size
            total = res.total ?: res.items.size
            page = 1
        }
        loading = false
        failed = !ok && items.isEmpty()
    }

    fun loadMoreIfNeeded(idx: Int) {
        if (loadingMore || loading || rawLoaded >= total || idx < items.size - 8) return
        loadingMore = true
        scope.launch {
            val next = page + 1
            val res = APIClient.fetch<PageResponse<Book>>("/api/books/page", queryParams(next))
            if (res != null) {
                val existing = items.map { it.id }.toHashSet()
                items = items + res.items.filter { it.libraryType != "source" && existing.add(it.id) }
                rawLoaded += res.items.size
                page = next
                total = res.total ?: total
            }
            loadingMore = false
        }
    }

    LaunchedEffect(Unit) {
        APIClient.loadCached<List<LibraryInfo>>("/api/libraries") { libs = it }
    }

    LaunchedEffect(settings.libraryId) {
        val q = settings.libraryId?.let { mapOf("library_id" to it) } ?: emptyMap()
        APIClient.loadCached<List<Series>>("/api/v1/series", q) { series = it }
    }

    LaunchedEffect(settings.libraryId, settings.sortBy) {
        reload()
    }

    PageBackdrop {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = DS.Space.page, end = 8.dp, top = 8.dp, bottom = 4.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("书架", color = p.textPrimary, fontSize = 28.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.weight(1f))
                Box {
                    IconButton(onClick = { showMenu = true }) {
                        Icon(Icons.Rounded.Tune, contentDescription = "排序与视图", tint = OrangeColors.Accent)
                    }
                    DropdownMenu(expanded = showMenu, onDismissRequest = { showMenu = false }) {
                        SORT_OPTIONS.forEach { (key, label) ->
                            DropdownMenuItem(
                                text = { Text(label) },
                                trailingIcon = {
                                    if (settings.sortBy == key) Icon(Icons.Rounded.Check, contentDescription = null, tint = OrangeColors.Accent)
                                },
                                onClick = {
                                    SettingsStore.setSort(key)
                                    showMenu = false
                                }
                            )
                        }
                        HorizontalDivider()
                        DropdownMenuItem(
                            text = { Text(if (grid) "切换为列表显示" else "切换为网格显示") },
                            leadingIcon = {
                                Icon(if (grid) Icons.Rounded.ViewList else Icons.Rounded.GridView, contentDescription = null)
                            },
                            onClick = {
                                SettingsStore.setViewMode(if (grid) "list" else "grid")
                                showMenu = false
                            }
                        )
                    }
                }
            }

            DSSearchField(
                value = query,
                onValueChange = { query = it },
                placeholder = "搜索书名、作者、演播者",
                modifier = Modifier.padding(horizontal = DS.Space.page, vertical = 4.dp)
            )

            if (query.trim().isNotEmpty()) {
                Column(modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
                    SearchResultsSection(query = query.trim(), onOpenBook = onOpenBook)
                }
            } else {
                PullToRefreshBox(
                    isRefreshing = refreshing,
                    onRefresh = {
                        scope.launch {
                            refreshing = true
                            reload()
                            refreshing = false
                        }
                    },
                    modifier = Modifier.fillMaxSize()
                ) {
                    if (grid) {
                        LazyVerticalGrid(
                            columns = GridCells.Adaptive(minSize = settings.gridMinWidthDp.dp),
                            contentPadding = PaddingValues(horizontal = DS.Space.page, vertical = 10.dp),
                            horizontalArrangement = Arrangement.spacedBy(14.dp),
                            verticalArrangement = Arrangement.spacedBy(18.dp),
                            modifier = Modifier.fillMaxSize()
                        ) {
                            if (visibleLibs.isNotEmpty()) {
                                item(span = { GridItemSpan(maxLineSpan) }) {
                                    LibraryChipRow(visibleLibs, settings.libraryId) { SettingsStore.setLibrary(it) }
                                }
                            }
                            if (series.isNotEmpty()) {
                                item(span = { GridItemSpan(maxLineSpan) }) {
                                    SeriesStrip(series, settings.coverRatio, onOpenSeries)
                                }
                            }
                            if (loading && items.isEmpty()) {
                                item(span = { GridItemSpan(maxLineSpan) }) {
                                    Box(Modifier.fillMaxWidth().padding(40.dp), contentAlignment = Alignment.Center) {
                                        CircularProgressIndicator(color = OrangeColors.Accent)
                                    }
                                }
                            } else if (failed) {
                                item(span = { GridItemSpan(maxLineSpan) }) { ErrorBanner("无法加载书架，请下拉刷新") }
                            } else if (!loading && items.isEmpty()) {
                                item(span = { GridItemSpan(maxLineSpan) }) { ErrorBanner("书架还是空的") }
                            }
                            itemsIndexed(items, key = { _, b -> b.id }) { idx, b ->
                                LaunchedEffect(idx) { loadMoreIfNeeded(idx) }
                                Column(
                                    modifier = Modifier.clickable { onOpenBook(b.id) },
                                    verticalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    CoverView(
                                        url = APIClient.coverFor(b, width = 300),
                                        badge = if (settings.progressEnabled) b.progressBadge else null,
                                        online = b.libraryType == "source",
                                        ratio = settings.coverRatio
                                    )
                                    MarqueeTitle(text = b.displayTitle, color = p.textPrimary, fontSize = 14)
                                    if (!b.author.isNullOrBlank()) {
                                        Text(b.author, color = p.textSecondary, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    }
                                }
                            }
                            if (loadingMore) {
                                item(span = { GridItemSpan(maxLineSpan) }) {
                                    Box(Modifier.fillMaxWidth().padding(14.dp), contentAlignment = Alignment.Center) {
                                        CircularProgressIndicator(color = OrangeColors.Accent, modifier = Modifier.size(24.dp))
                                    }
                                }
                            }
                        }
                    } else {
                        LazyColumn(
                            contentPadding = PaddingValues(vertical = 8.dp),
                            modifier = Modifier.fillMaxSize()
                        ) {
                            if (visibleLibs.isNotEmpty()) {
                                item {
                                    Box(Modifier.padding(horizontal = DS.Space.page, vertical = 4.dp)) {
                                        LibraryChipRow(visibleLibs, settings.libraryId) { SettingsStore.setLibrary(it) }
                                    }
                                }
                            }
                            if (series.isNotEmpty()) {
                                item {
                                    Box(Modifier.padding(horizontal = DS.Space.page, vertical = 6.dp)) {
                                        SeriesStrip(series, settings.coverRatio, onOpenSeries)
                                    }
                                }
                            }
                            if (loading && items.isEmpty()) {
                                item {
                                    Box(Modifier.fillMaxWidth().padding(40.dp), contentAlignment = Alignment.Center) {
                                        CircularProgressIndicator(color = OrangeColors.Accent)
                                    }
                                }
                            } else if (failed) {
                                item { ErrorBanner("无法加载书架，请下拉刷新") }
                            } else if (!loading && items.isEmpty()) {
                                item { ErrorBanner("书架还是空的") }
                            }
                            itemsIndexed(items, key = { _, b -> b.id }) { idx, b ->
                                LaunchedEffect(idx) { loadMoreIfNeeded(idx) }
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clickable { onOpenBook(b.id) }
                                        .padding(horizontal = DS.Space.page, vertical = 10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    BookRowContent(book = b, modifier = Modifier.weight(1f))
                                    if (settings.progressEnabled) {
                                        b.progressBadge?.let { badge ->
                                            DSTag(badge, color = if (badge == "已读") p.success else OrangeColors.Accent)
                                        }
                                    }
                                    Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = p.textSecondary.copy(alpha = 0.6f), modifier = Modifier.size(18.dp))
                                }
                                if (idx < items.lastIndex) HairlineDivider(84.dp)
                            }
                            if (loadingMore) {
                                item {
                                    Box(Modifier.fillMaxWidth().padding(14.dp), contentAlignment = Alignment.Center) {
                                        CircularProgressIndicator(color = OrangeColors.Accent, modifier = Modifier.size(24.dp))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LibraryChipRow(
    libs: List<LibraryInfo>,
    selectedId: String?,
    onSelect: (String?) -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        DSChip("全部书库", active = selectedId == null) { onSelect(null) }
        libs.forEach { lib ->
            DSChip(lib.name, active = selectedId == lib.id) { onSelect(lib.id) }
        }
    }
}

@Composable
private fun SeriesStrip(
    series: List<Series>,
    coverRatio: Float,
    onOpenSeries: (String) -> Unit
) {
    val p = LocalOrangePalette.current
    Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(top = 6.dp)) {
        Text("系列", color = p.textPrimary, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        LazyRow(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            items(series, key = { it.id }) { s ->
                BookCard(
                    title = s.displayTitle,
                    subtitle = s.author,
                    coverUrl = APIClient.coverFor(s, width = 400),
                    width = 122.dp,
                    badge = "${s.books?.size ?: 0} 本",
                    ratio = coverRatio,
                    onClick = { onOpenSeries(s.id) }
                )
            }
        }
    }
}
