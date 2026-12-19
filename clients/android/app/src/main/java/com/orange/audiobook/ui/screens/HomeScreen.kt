package com.orange.audiobook.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.LibraryBooks
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.QueueMusic
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.Book
import com.orange.audiobook.data.LibraryInfo
import com.orange.audiobook.data.PageResponse
import com.orange.audiobook.data.Playlist
import com.orange.audiobook.data.RecentItem
import com.orange.audiobook.data.Series
import com.orange.audiobook.data.SettingsStore
import com.orange.audiobook.player.PlayerManager
import com.orange.audiobook.ui.components.BookCard
import com.orange.audiobook.ui.components.CoverView
import com.orange.audiobook.ui.components.ErrorBanner
import com.orange.audiobook.ui.components.MarqueeTitle
import com.orange.audiobook.ui.theme.DS
import com.orange.audiobook.ui.theme.DSChip
import com.orange.audiobook.ui.theme.DSSearchField
import com.orange.audiobook.ui.theme.HairlineDivider
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeColors
import com.orange.audiobook.ui.theme.PageBackdrop
import com.orange.audiobook.ui.theme.glassSurface
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlin.math.max
import kotlin.math.min

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(
    onOpenBook: (String) -> Unit,
    onOpenPlaylist: (String) -> Unit,
    onOpenSeries: (String) -> Unit,
    onOpenFavorites: () -> Unit,
    onOpenHistory: () -> Unit,
    onSwitchTab: (Int) -> Unit
) {
    val settings by SettingsStore.state.collectAsState()
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var allRecent by remember { mutableStateOf<List<RecentItem>>(emptyList()) }
    var recentReady by remember { mutableStateOf(false) }
    var allLatest by remember { mutableStateOf<List<Book>>(emptyList()) }
    var shelfCount by remember { mutableStateOf<Int?>(null) }
    var allFavorites by remember { mutableStateOf<List<Book>>(emptyList()) }
    var favCount by remember { mutableStateOf<Int?>(null) }
    var playlistCount by remember { mutableStateOf<Int?>(null) }
    var playlists by remember { mutableStateOf<List<Playlist>>(emptyList()) }
    var series by remember { mutableStateOf<List<Series>>(emptyList()) }
    var libs by remember { mutableStateOf<List<LibraryInfo>>(emptyList()) }
    var failed by remember { mutableStateOf(false) }
    var refreshing by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var starting by remember { mutableStateOf(false) }

    val latest = remember(allLatest, settings.onlineBooks, settings.sourceLibraryIds) {
        allLatest.filter { it.libraryType != "source" && !settings.hidden(it) }
    }
    val favorites = remember(allFavorites, settings.onlineBooks, settings.sourceLibraryIds) {
        allFavorites.filter { !settings.hidden(it) }
    }
    val recent = remember(allRecent, settings.onlineBooks, settings.sourceLibraryIds) {
        allRecent.filter { !settings.hidden(it) }
    }
    val visibleLibs = remember(libs) { libs.filter { it.libraryType != "source" } }
    val recommended = remember(favorites, latest) {
        val seen = hashSetOf<String>()
        (favorites + latest).filter { seen.add(it.id) }.take(8)
    }

    suspend fun loadData() = coroutineScope {
        val a = async {
            APIClient.loadCached<PageResponse<Book>>(
                "/api/books/page",
                mapOf("page_size" to "12", "sort" to "created")
            ) { page ->
                allLatest = page.items
                shelfCount = page.total ?: page.items.size
            }
        }
        val b = async {
            APIClient.loadCached<List<RecentItem>>("/api/progress/recent") { r ->
                val seen = hashSetOf<String>()
                allRecent = r.filter { seen.add(it.bookId) }.take(10)
                recentReady = true
            }
        }
        val c = async {
            APIClient.loadCached<List<Book>>("/api/favorites") { f ->
                allFavorites = f.take(20)
                favCount = f.size
            }
        }
        val d = async {
            APIClient.loadCached<List<Playlist>>("/api/playlists") { pl ->
                playlistCount = pl.size
                playlists = pl
            }
        }
        val e = async {
            APIClient.loadCached<List<Series>>("/api/v1/series") { series = it }
        }
        val f = async {
            APIClient.loadCached<List<LibraryInfo>>("/api/libraries") { libs = it }
        }
        val ra = a.await()
        val rb = b.await()
        c.await(); d.await(); e.await(); f.await()
        failed = !ra
        if (rb) recentReady = true
    }

    LaunchedEffect(Unit) { loadData() }

    PageBackdrop(warmGlow = true) {
        PullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = {
                scope.launch {
                    refreshing = true
                    loadData()
                    refreshing = false
                }
            },
            modifier = Modifier.fillMaxSize()
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .statusBarsPadding()
                    .verticalScroll(rememberScrollState())
                    .padding(bottom = 24.dp)
            ) {
                Text(
                    text = "现在收听",
                    color = p.textPrimary,
                    fontSize = 28.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.padding(horizontal = DS.Space.page, vertical = 10.dp)
                )

                DSSearchField(
                    value = query,
                    onValueChange = { query = it },
                    placeholder = "搜索书名、作者、演播者",
                    modifier = Modifier.padding(horizontal = DS.Space.page, vertical = 4.dp)
                )

                if (query.trim().isNotEmpty()) {
                    SearchResultsSection(query = query.trim(), onOpenBook = onOpenBook)
                } else {
                    Column(
                        modifier = Modifier.padding(top = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(22.dp)
                    ) {
                        if (failed && latest.isEmpty() && shelfCount == null) {
                            ErrorBanner("无法加载内容，请检查网络后下拉刷新")
                        }

                        if (visibleLibs.isNotEmpty()) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .horizontalScroll(rememberScrollState())
                                    .padding(horizontal = DS.Space.page),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                DSChip("全部书库", active = settings.libraryId == null) {
                                    SettingsStore.setLibrary(null)
                                    onSwitchTab(1)
                                }
                                visibleLibs.forEach { lib ->
                                    DSChip(lib.name, active = settings.libraryId == lib.id) {
                                        SettingsStore.setLibrary(lib.id)
                                        onSwitchTab(1)
                                    }
                                }
                            }
                        }

                        if (settings.homeLayout.showHero && recent.isNotEmpty()) {
                            HeroContinueCard(
                                item = recent.first(),
                                starting = starting,
                                onOpenBook = { onOpenBook(recent.first().bookId) },
                                onPlay = {
                                    val first = recent.first()
                                    starting = true
                                    scope.launch {
                                        PlayerManager.playByBookId(first.bookId, first.chapterId, first.position)
                                        starting = false
                                    }
                                }
                            )
                        }

                        if (settings.homeLayout.showRecommended && recommended.isNotEmpty()) {
                            HomeHorizontalSection("为你推荐", onMore = { onSwitchTab(1) }) {
                                LazyRow(
                                    contentPadding = PaddingValues(horizontal = DS.Space.page),
                                    horizontalArrangement = Arrangement.spacedBy(14.dp)
                                ) {
                                    items(recommended, key = { it.id }) { b ->
                                        BookCard(
                                            title = b.displayTitle,
                                            subtitle = b.author,
                                            coverUrl = APIClient.coverFor(b, width = 320),
                                            badge = if (settings.progressEnabled) b.progressBadge else null,
                                            online = b.libraryType == "source",
                                            ratio = settings.coverRatio,
                                            onClick = { onOpenBook(b.id) }
                                        )
                                    }
                                }
                            }
                        }

                        if (settings.homeLayout.showStats) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = DS.Space.page),
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                QuickPill(Icons.Rounded.Favorite, "收藏", favCount?.toString() ?: "", Modifier.weight(1f), onOpenFavorites)
                                QuickPill(Icons.Rounded.History, "历史", if (recentReady) recent.size.toString() else "", Modifier.weight(1f), onOpenHistory)
                                QuickPill(Icons.Rounded.QueueMusic, "书单", playlistCount?.toString() ?: "", Modifier.weight(1f)) { onSwitchTab(2) }
                            }
                        }

                        if (settings.homeLayout.showRecentlyAdded) {
                            when {
                                latest.isNotEmpty() -> {
                                    HomeHorizontalSection("最近上新", onMore = { onSwitchTab(1) }) {
                                        LazyRow(
                                            contentPadding = PaddingValues(horizontal = DS.Space.page),
                                            horizontalArrangement = Arrangement.spacedBy(14.dp)
                                        ) {
                                            items(latest, key = { it.id }) { b ->
                                                BookCard(
                                                    title = b.displayTitle,
                                                    subtitle = b.author,
                                                    coverUrl = APIClient.coverFor(b, width = 320),
                                                    badge = if (settings.progressEnabled) b.progressBadge else null,
                                                    online = b.libraryType == "source",
                                                    ratio = settings.coverRatio,
                                                    onClick = { onOpenBook(b.id) }
                                                )
                                            }
                                        }
                                    }
                                }
                                shelfCount == null && !failed -> {
                                    Box(Modifier.fillMaxWidth().padding(20.dp), contentAlignment = Alignment.Center) {
                                        CircularProgressIndicator(color = OrangeColors.Accent)
                                    }
                                }
                            }
                        }

                        if (settings.homeLayout.showRecent && recent.isNotEmpty()) {
                            HomeHorizontalSection("最近收听", onMore = onOpenHistory) {
                                LazyRow(
                                    contentPadding = PaddingValues(horizontal = DS.Space.page),
                                    horizontalArrangement = Arrangement.spacedBy(14.dp)
                                ) {
                                    items(recent.take(6), key = { it.stableId }) { item ->
                                        BookCard(
                                            title = item.bookTitle ?: "未命名",
                                            subtitle = item.chapterTitle,
                                            coverUrl = APIClient.coverURL(item.coverUrl, item.libraryId, item.bookId, width = 320),
                                            ratio = settings.coverRatio,
                                            onClick = { onOpenBook(item.bookId) }
                                        )
                                    }
                                }
                            }
                        }

                        if (settings.homeLayout.showCollections && (playlists.isNotEmpty() || series.isNotEmpty())) {
                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = DS.Space.page),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text("书单与系列", color = p.textPrimary, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                                    Spacer(Modifier.weight(1f))
                                    MoreLink { onSwitchTab(2) }
                                }
                                val pItems = playlists.take(4)
                                val sItems = series.take(2)
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = DS.Space.page)
                                        .glassSurface(DS.Radius.card)
                                ) {
                                    pItems.forEachIndexed { idx, pl ->
                                        CollectionRow(Icons.Rounded.QueueMusic, pl.title, "${pl.count} 本") {
                                            onOpenPlaylist(pl.id)
                                        }
                                        if (idx < pItems.lastIndex || sItems.isNotEmpty()) HairlineDivider(56.dp)
                                    }
                                    sItems.forEachIndexed { idx, sr ->
                                        CollectionRow(Icons.Rounded.LibraryBooks, sr.displayTitle, sr.author.orEmpty()) {
                                            onOpenSeries(sr.id)
                                        }
                                        if (idx < sItems.lastIndex) HairlineDivider(56.dp)
                                    }
                                }
                            }
                        }

                        if (shelfCount == 0) {
                            ErrorBanner("还没有书籍")
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun HeroContinueCard(
    item: RecentItem,
    starting: Boolean,
    onOpenBook: () -> Unit,
    onPlay: () -> Unit
) {
    val p = LocalOrangePalette.current
    val ratio = min(1f, max(0f, ((item.position ?: 0.0) / max(item.duration ?: 1.0, 1.0)).toFloat()))
    val remain = max(0.0, (item.duration ?: 0.0) - (item.position ?: 0.0))
    val shape = RoundedCornerShape(22.dp)

    val bgBrush = if (p.isDark) {
        Brush.linearGradient(listOf(Color(0xDC4D2414), Color(0xEB211C26)))
    } else {
        Brush.linearGradient(listOf(OrangeColors.Accent.copy(alpha = 0.14f), Color.White))
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = DS.Space.page)
            .clip(shape)
            .background(bgBrush, shape)
            .border(1.dp, p.stroke, shape)
            .padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        CoverView(
            url = APIClient.coverURL(item.coverUrl, item.libraryId, item.bookId, width = 400),
            modifier = Modifier
                .size(92.dp)
                .clickable(onClick = onOpenBook),
            corner = DS.Radius.coverMd
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .clickable(onClick = onOpenBook),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                Icon(Icons.Rounded.GraphicEq, contentDescription = null, tint = OrangeColors.Accent, modifier = Modifier.size(14.dp))
                Text(
                    text = if (remain > 60) "继续收听 · 剩 ${(remain / 60).toInt()} 分钟" else "继续收听",
                    color = OrangeColors.Accent,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold
                )
            }
            MarqueeTitle(text = item.bookTitle ?: "未命名", color = p.textPrimary, fontSize = 16, fontWeight = FontWeight.Bold)
            if (!item.chapterTitle.isNullOrBlank()) {
                Text(
                    text = item.chapterTitle,
                    color = p.textSecondary,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 2.dp)
                    .height(4.dp)
                    .clip(CircleShape)
                    .background(if (p.isDark) Color.White.copy(alpha = 0.16f) else Color.Black.copy(alpha = 0.08f))
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth(ratio)
                        .fillMaxHeight()
                        .background(OrangeColors.Accent, CircleShape)
                )
            }
        }
        Box(
            modifier = Modifier
                .size(44.dp)
                .clip(CircleShape)
                .background(OrangeColors.Accent)
                .clickable(enabled = !starting, onClick = onPlay),
            contentAlignment = Alignment.Center
        ) {
            if (starting) {
                CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
            } else {
                Icon(Icons.Rounded.PlayArrow, contentDescription = "播放", tint = Color.White, modifier = Modifier.size(26.dp))
            }
        }
    }
}

@Composable
private fun QuickPill(
    icon: ImageVector,
    title: String,
    count: String,
    modifier: Modifier,
    onClick: () -> Unit
) {
    val p = LocalOrangePalette.current
    Row(
        modifier = modifier
            .height(42.dp)
            .glassSurface(14.dp)
            .clickable(onClick = onClick)
            .padding(horizontal = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center
    ) {
        Icon(icon, contentDescription = null, tint = OrangeColors.Accent, modifier = Modifier.size(16.dp))
        Spacer(Modifier.size(5.dp))
        Text(title, color = p.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
        if (count.isNotEmpty()) {
            Spacer(Modifier.size(4.dp))
            Text(count, color = p.textSecondary, fontSize = 12.sp, maxLines = 1)
        }
    }
}

@Composable
private fun HomeHorizontalSection(
    title: String,
    onMore: () -> Unit,
    content: @Composable () -> Unit
) {
    val p = LocalOrangePalette.current
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = DS.Space.page),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(title, color = p.textPrimary, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            MoreLink(onMore)
        }
        content()
    }
}

@Composable
private fun MoreLink(onClick: () -> Unit) {
    Row(
        modifier = Modifier.clickable(onClick = onClick),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text("查看全部", color = OrangeColors.Accent, fontSize = 14.sp, fontWeight = FontWeight.Medium)
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = OrangeColors.Accent, modifier = Modifier.size(16.dp))
    }
}

@Composable
private fun CollectionRow(
    icon: ImageVector,
    title: String,
    sub: String,
    onClick: () -> Unit
) {
    val p = LocalOrangePalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(DS.Space.md)
    ) {
        Box(
            modifier = Modifier
                .size(30.dp)
                .clip(RoundedCornerShape(8.dp))
                .background(OrangeColors.Accent.copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = OrangeColors.Accent, modifier = Modifier.size(17.dp))
        }
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (sub.isNotEmpty()) {
                Text(sub, color = p.textSecondary, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = p.textSecondary.copy(alpha = 0.6f), modifier = Modifier.size(18.dp))
    }
}
