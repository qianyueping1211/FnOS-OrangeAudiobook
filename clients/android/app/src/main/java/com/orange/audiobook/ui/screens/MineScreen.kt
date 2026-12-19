package com.orange.audiobook.ui.screens

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.PlayCircleFilled
import androidx.compose.material.icons.rounded.SystemUpdate
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orange.audiobook.BuildConfig
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.ActivityBook
import com.orange.audiobook.data.AppUpdater
import com.orange.audiobook.data.AuthStore
import com.orange.audiobook.data.Book
import com.orange.audiobook.data.BookmarkItem
import com.orange.audiobook.data.HistorySummary
import com.orange.audiobook.data.PageResponse
import com.orange.audiobook.data.Prefs
import com.orange.audiobook.data.RecentItem
import com.orange.audiobook.data.SettingsStore
import com.orange.audiobook.data.UpdateReleaseInfo
import com.orange.audiobook.data.formatTime
import com.orange.audiobook.player.PlayerManager
import java.io.File
import com.orange.audiobook.ui.components.BookRowContent
import com.orange.audiobook.ui.components.CoverView
import com.orange.audiobook.ui.components.ErrorBanner
import com.orange.audiobook.ui.theme.DS
import com.orange.audiobook.ui.theme.DSChip
import com.orange.audiobook.ui.theme.HairlineDivider
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeColors
import com.orange.audiobook.ui.theme.PageBackdrop
import com.orange.audiobook.ui.theme.glassSurface
import kotlinx.coroutines.launch
import java.net.URI
import kotlin.math.abs

@Composable
fun MineScreen(
    onOpenHistory: () -> Unit,
    onOpenBookmarks: () -> Unit,
    onOpenFavorites: () -> Unit,
    onOpenPersonalization: () -> Unit
) {
    val auth by AuthStore.state.collectAsState()
    val p = LocalOrangePalette.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var summary by remember { mutableStateOf<HistorySummary?>(null) }
    var favCount by remember { mutableStateOf<Int?>(null) }
    var confirmLogout by remember { mutableStateOf(false) }

    // 应用内更新状态
    var showUpdateDialog by remember { mutableStateOf(false) }
    var checkingUpdate by remember { mutableStateOf(false) }
    var updateInfo by remember { mutableStateOf<UpdateReleaseInfo?>(null) }
    var updateError by remember { mutableStateOf<String?>(null) }
    var downloadingUpdate by remember { mutableStateOf(false) }
    var downloadedBytes by remember { mutableLongStateOf(0L) }
    var totalBytes by remember { mutableLongStateOf(0L) }
    var downloadedFile by remember { mutableStateOf<File?>(null) }
    var installHint by remember { mutableStateOf<String?>(null) }

    fun startCheckUpdate() {
        showUpdateDialog = true
        checkingUpdate = true
        updateError = null
        updateInfo = null
        downloadedFile = null
        installHint = null
        scope.launch {
            try {
                updateInfo = AppUpdater.checkLatest()
            } catch (e: Exception) {
                updateError = e.localizedMessage ?: "检查更新失败"
            } finally {
                checkingUpdate = false
            }
        }
    }

    fun startDownloadUpdate(info: UpdateReleaseInfo) {
        downloadingUpdate = true
        updateError = null
        downloadedBytes = 0L
        totalBytes = info.apkSize
        installHint = null
        scope.launch {
            try {
                val file = AppUpdater.downloadApk(context, info) { dl, tot ->
                    downloadedBytes = dl
                    if (tot > 0) totalBytes = tot
                }
                downloadedFile = file
                val started = AppUpdater.installApk(context, file)
                installHint = if (started) {
                    "已下载完成，正在调起系统安装器…"
                } else {
                    "请在系统设置中允许「橙子听书」安装未知应用，返回后点击「安装」继续。"
                }
            } catch (e: Exception) {
                updateError = e.localizedMessage ?: "下载更新失败"
            } finally {
                downloadingUpdate = false
            }
        }
    }

    val displayServer = remember(auth.server, auth.activeRouteLabel) {
        val clean = runCatching {
            val u = URI(auth.server)
            val port = if (u.port > 0) ":${u.port}" else ""
            "${u.scheme}://${u.host}$port"
        }.getOrDefault(auth.server)
        if (auth.activeRouteLabel.isNotEmpty()) "[${auth.activeRouteLabel}] $clean" else clean
    }

    LaunchedEffect(Unit) {
        summary = APIClient.fetch<HistorySummary>("/api/history/summary")
        APIClient.fetch<List<Book>>("/api/favorites")?.let { favCount = it.size }
    }

    PageBackdrop {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = DS.Space.page, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Text("设置", color = p.textPrimary, fontSize = 28.sp, fontWeight = FontWeight.Bold)

            // Account card
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .glassSurface(DS.Radius.card)
                    .padding(16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(56.dp)
                        .clip(CircleShape)
                        .background(OrangeColors.Accent.copy(alpha = 0.20f))
                        .border(1.dp, OrangeColors.Accent.copy(alpha = 0.45f), CircleShape),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = auth.username.take(1).uppercase().ifEmpty { "橙" },
                        color = OrangeColors.Accent,
                        fontSize = 22.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(auth.username.ifEmpty { "听书用户" }, color = p.textPrimary, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                    Text(displayServer, color = p.textSecondary, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }

            // 我的内容
            SettingsSection("我的内容") {
                MineMenuRow(Icons.Rounded.History, Color(0xFFAF52DE), "我的历史", summary?.text ?: "最近收听的书和章节", onOpenHistory)
                HairlineDivider(56.dp)
                MineMenuRow(Icons.Rounded.Bookmark, OrangeColors.Accent, "我的书签", "按书籍查看保存的位置和备注", onOpenBookmarks)
                HairlineDivider(56.dp)
                MineMenuRow(Icons.Rounded.Favorite, Color(0xFFFF3B30), "我的收藏", favCount?.let { "收藏夹里有 $it 部作品" } ?: "收藏的作品", onOpenFavorites)
            }

            // 偏好设置
            SettingsSection("偏好设置") {
                MineMenuRow(Icons.Rounded.Tune, Color(0xFF0A84FF), "个性化设置", "主题、书架、播放偏好", onOpenPersonalization)
            }

            // 关于
            SettingsSection("关于") {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 13.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("服务器", color = p.textPrimary, fontSize = 15.sp)
                    Spacer(Modifier.weight(1f))
                    Text(displayServer, color = p.textSecondary, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                HairlineDivider(16.dp)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 13.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("App 版本", color = p.textPrimary, fontSize = 15.sp)
                    Spacer(Modifier.weight(1f))
                    val verLabel = if (BuildConfig.BUILD_NUMBER > 0) {
                        "v${BuildConfig.VERSION_NAME} (build ${BuildConfig.BUILD_NUMBER})"
                    } else {
                        "v${BuildConfig.VERSION_NAME}"
                    }
                    Text(verLabel, color = p.textSecondary, fontSize = 12.sp)
                }
                HairlineDivider(16.dp)
                MineMenuRow(
                    icon = Icons.Rounded.SystemUpdate,
                    color = OrangeColors.Accent,
                    title = "检查更新",
                    sub = "自动经 NAS 代理 (${AppUpdater.PROXY_HOST}:${AppUpdater.PROXY_PORT}) 获取最新版本",
                    onClick = { startCheckUpdate() }
                )
            }

            // 退出登录
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .glassSurface(DS.Radius.card)
                    .clickable { confirmLogout = true }
                    .padding(vertical = 14.dp),
                contentAlignment = Alignment.Center
            ) {
                Text("退出登录", color = p.danger, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            }

            Spacer(Modifier.size(12.dp))
        }
    }

    if (confirmLogout) {
        AlertDialog(
            onDismissRequest = { confirmLogout = false },
            title = { Text("退出登录") },
            text = { Text("确定要退出登录吗？") },
            confirmButton = {
                TextButton(onClick = { confirmLogout = false; AuthStore.logout() }) {
                    Text("退出登录", color = p.danger)
                }
            },
            dismissButton = { TextButton(onClick = { confirmLogout = false }) { Text("取消") } }
        )
    }

    if (showUpdateDialog) {
        AlertDialog(
            onDismissRequest = { if (!downloadingUpdate) showUpdateDialog = false },
            title = {
                val title = when {
                    checkingUpdate -> "检查更新"
                    downloadingUpdate -> "正在下载更新"
                    downloadedFile != null -> "下载完成"
                    updateError != null -> "更新失败"
                    updateInfo?.isNewer == true -> "发现新版本 v${updateInfo!!.version}"
                    else -> "已是最新版本"
                }
                Text(title)
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    when {
                        checkingUpdate -> {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp)
                            ) {
                                CircularProgressIndicator(color = OrangeColors.Accent, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
                                Text("正在通过 ${AppUpdater.PROXY_HOST}:${AppUpdater.PROXY_PORT} 检测 GitHub 版本…", fontSize = 13.sp)
                            }
                        }
                        downloadingUpdate -> {
                            val pct = if (totalBytes > 0) (downloadedBytes.toFloat() / totalBytes.toFloat()).coerceIn(0f, 1f) else 0f
                            val dlMb = downloadedBytes / (1024f * 1024f)
                            val totMb = totalBytes / (1024f * 1024f)
                            Text(
                                text = if (totalBytes > 0) String.format("已下载 %.1f MB / %.1f MB (%d%%)", dlMb, totMb, (pct * 100).toInt())
                                else String.format("已下载 %.1f MB…", dlMb),
                                fontSize = 13.sp
                            )
                            if (totalBytes > 0) {
                                LinearProgressIndicator(
                                    progress = { pct },
                                    color = OrangeColors.Accent,
                                    modifier = Modifier.fillMaxWidth()
                                )
                            } else {
                                LinearProgressIndicator(color = OrangeColors.Accent, modifier = Modifier.fillMaxWidth())
                            }
                        }
                        downloadedFile != null -> {
                            Text(installHint ?: "安装包已就绪，点击下方按钮立即安装。", fontSize = 13.sp)
                        }
                        updateError != null -> {
                            Text(updateError!!, color = p.danger, fontSize = 13.sp)
                        }
                        updateInfo != null -> {
                            val info = updateInfo!!
                            val route = if (info.usedProxy) "NAS 代理 ${AppUpdater.PROXY_HOST}:${AppUpdater.PROXY_PORT}" else "直连"
                            if (info.isNewer) {
                                val sizeMb = info.apkSize / (1024f * 1024f)
                                Text(
                                    text = "版本：${info.tagName}（${String.format("%.1f MB", sizeMb)} · $route）",
                                    color = OrangeColors.Accent,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.SemiBold
                                )
                                if (info.notes.isNotBlank()) {
                                    Text(
                                        text = info.notes,
                                        fontSize = 13.sp,
                                        modifier = Modifier.verticalScroll(rememberScrollState())
                                    )
                                }
                            } else {
                                Text(
                                    text = "当前已是最新版本 v${BuildConfig.VERSION_NAME}（线上最新：${info.tagName} · 通道：$route）。",
                                    fontSize = 13.sp
                                )
                            }
                        }
                    }
                }
            },
            confirmButton = {
                when {
                    downloadingUpdate -> {}
                    downloadedFile != null -> {
                        TextButton(onClick = {
                            downloadedFile?.let { file ->
                                val started = AppUpdater.installApk(context, file)
                                if (started) showUpdateDialog = false
                            }
                        }) { Text("立即安装", color = OrangeColors.Accent, fontWeight = FontWeight.SemiBold) }
                    }
                    updateError != null -> {
                        TextButton(onClick = { startCheckUpdate() }) { Text("重试", color = OrangeColors.Accent) }
                    }
                    updateInfo?.isNewer == true -> {
                        TextButton(onClick = { startDownloadUpdate(updateInfo!!) }) {
                            Text("立即更新", color = OrangeColors.Accent, fontWeight = FontWeight.SemiBold)
                        }
                    }
                    !checkingUpdate -> {
                        TextButton(onClick = { showUpdateDialog = false }) { Text("好", color = OrangeColors.Accent) }
                    }
                }
            },
            dismissButton = {
                if (!downloadingUpdate && (updateInfo?.isNewer == true || updateError != null || downloadedFile != null || checkingUpdate)) {
                    TextButton(onClick = { showUpdateDialog = false }) { Text("关闭") }
                }
            }
        )
    }
}

@Composable
private fun SettingsSection(
    title: String,
    footer: String? = null,
    content: @Composable () -> Unit
) {
    val p = LocalOrangePalette.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            text = title,
            color = p.textSecondary,
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(horizontal = 6.dp)
        )
        Column(modifier = Modifier.fillMaxWidth().glassSurface(DS.Radius.card)) {
            content()
        }
        if (footer != null) {
            Text(
                text = footer,
                color = p.textSecondary,
                fontSize = 11.sp,
                modifier = Modifier.padding(horizontal = 6.dp)
            )
        }
    }
}

@Composable
private fun MineMenuRow(
    icon: ImageVector,
    color: Color,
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
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Box(
            modifier = Modifier
                .size(34.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(color.copy(alpha = 0.16f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
        }
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            Text(sub, color = p.textSecondary, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = p.textSecondary, modifier = Modifier.size(18.dp))
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FavoritesScreen(onBack: () -> Unit, onOpenBook: (String) -> Unit) {
    val settings by SettingsStore.state.collectAsState()
    val p = LocalOrangePalette.current
    var allBooks by remember { mutableStateOf<List<Book>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }

    val books = remember(allBooks, settings.onlineBooks, settings.sourceLibraryIds) {
        allBooks.filter { !settings.hidden(it) }
    }

    LaunchedEffect(Unit) {
        APIClient.fetch<List<Book>>("/api/favorites")?.let { allBooks = it }
        loaded = true
    }

    PageBackdrop {
        Scaffold(
            containerColor = Color.Transparent,
            topBar = {
                TopAppBar(
                    title = { Text("我的收藏") },
                    navigationIcon = {
                        IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回") }
                    },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent, titleContentColor = p.textPrimary, navigationIconContentColor = p.textPrimary)
                )
            }
        ) { padding ->
            LazyColumn(
                contentPadding = PaddingValues(top = padding.calculateTopPadding() + 4.dp, bottom = 24.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                if (loaded && books.isEmpty()) {
                    item { ErrorBanner("还没有收藏的书", modifier = Modifier.padding(top = 40.dp)) }
                }
                itemsIndexed(books, key = { _, b -> b.id }) { idx, b ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onOpenBook(b.id) }
                            .padding(horizontal = DS.Space.page, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        BookRowContent(book = b, modifier = Modifier.weight(1f))
                        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = p.textSecondary.copy(alpha = 0.6f), modifier = Modifier.size(18.dp))
                    }
                    if (idx < books.lastIndex) HairlineDivider(84.dp)
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
fun HistoryScreen(onBack: () -> Unit, onOpenBook: (String) -> Unit) {
    val settings by SettingsStore.state.collectAsState()
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var items by remember { mutableStateOf<List<RecentItem>>(emptyList()) }
    var summary by remember { mutableStateOf<HistorySummary?>(null) }
    var loaded by remember { mutableStateOf(false) }
    var confirmClear by remember { mutableStateOf(false) }
    var deleteTarget by remember { mutableStateOf<RecentItem?>(null) }

    suspend fun load() {
        summary = APIClient.fetch<HistorySummary>("/api/history/summary")
        APIClient.fetch<List<RecentItem>>("/api/progress/recent")?.let { r ->
            val seen = hashSetOf<String>()
            items = r.filter { !settings.hidden(it) && seen.add(it.bookId) }
        }
        loaded = true
    }

    LaunchedEffect(Unit) { load() }

    PageBackdrop {
        Scaffold(
            containerColor = Color.Transparent,
            topBar = {
                TopAppBar(
                    title = { Text("收听历史") },
                    navigationIcon = {
                        IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回") }
                    },
                    actions = {
                        if (items.isNotEmpty()) {
                            TextButton(onClick = { confirmClear = true }) { Text("清空", color = OrangeColors.Accent) }
                        }
                    },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent, titleContentColor = p.textPrimary, navigationIconContentColor = p.textPrimary)
                )
            }
        ) { padding ->
            LazyColumn(
                contentPadding = PaddingValues(top = padding.calculateTopPadding() + 4.dp, bottom = 24.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                summary?.let { s ->
                    item {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = DS.Space.page, vertical = 8.dp)
                                .glassSurface(DS.Radius.card)
                                .padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(Icons.Rounded.GraphicEq, contentDescription = null, tint = OrangeColors.Accent, modifier = Modifier.size(18.dp))
                            Text(s.text, color = p.textSecondary, fontSize = 12.sp)
                        }
                    }
                }
                if (loaded && items.isEmpty()) {
                    item { ErrorBanner("还没有收听记录", modifier = Modifier.padding(top = 40.dp)) }
                }
                itemsIndexed(items, key = { _, it -> it.stableId }) { idx, it ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .combinedClickable(
                                onClick = { onOpenBook(it.bookId) },
                                onLongClick = { deleteTarget = it }
                            )
                            .padding(horizontal = DS.Space.page, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        CoverView(
                            url = APIClient.coverURL(it.coverUrl, it.libraryId, it.bookId, width = 200),
                            modifier = Modifier.size(56.dp),
                            corner = DS.Radius.coverSm
                        )
                        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(it.bookTitle ?: "未命名", color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 2)
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                if (!it.chapterTitle.isNullOrBlank()) Text(it.chapterTitle, color = p.textSecondary, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                                it.position?.takeIf { pos -> pos > 0 }?.let { pos ->
                                    Text("· ${formatTime(pos)}", color = OrangeColors.Accent, fontSize = 12.sp)
                                }
                            }
                        }
                        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = p.textSecondary.copy(alpha = 0.6f), modifier = Modifier.size(18.dp))
                    }
                    if (idx < items.lastIndex) HairlineDivider(84.dp)
                }
            }
        }
    }

    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text("清空全部收听历史？") },
            confirmButton = {
                TextButton(onClick = {
                    confirmClear = false
                    items = emptyList()
                    scope.launch {
                        runCatching { APIClient.raw("POST", "/api/progress/recent/delete", body = mapOf("all" to true)) }
                        summary = APIClient.fetch<HistorySummary>("/api/history/summary")
                    }
                }) { Text("清空", color = p.danger) }
            },
            dismissButton = { TextButton(onClick = { confirmClear = false }) { Text("取消") } }
        )
    }

    deleteTarget?.let { item ->
        AlertDialog(
            onDismissRequest = { deleteTarget = null },
            title = { Text("删除收听记录") },
            text = { Text("确定删除「${item.bookTitle ?: "这本书"}」的收听记录吗？") },
            confirmButton = {
                TextButton(onClick = {
                    deleteTarget = null
                    items = items.filterNot { it.bookId == item.bookId }
                    scope.launch {
                        runCatching { APIClient.raw("POST", "/api/progress/recent/delete", body = mapOf("book_ids" to listOf(item.bookId))) }
                        summary = APIClient.fetch<HistorySummary>("/api/history/summary")
                    }
                }) { Text("删除", color = p.danger) }
            },
            dismissButton = { TextButton(onClick = { deleteTarget = null }) { Text("取消") } }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BookmarkBooksScreen(
    onBack: () -> Unit,
    onOpenBookBookmarks: (String, String) -> Unit
) {
    val p = LocalOrangePalette.current
    var items by remember { mutableStateOf<List<ActivityBook>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        APIClient.fetch<PageResponse<ActivityBook>>("/api/bookmarks/books", mapOf("page_size" to "100"))?.let { items = it.items }
        loaded = true
    }

    PageBackdrop {
        Scaffold(
            containerColor = Color.Transparent,
            topBar = {
                TopAppBar(
                    title = { Text("我的书签") },
                    navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回") } },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent, titleContentColor = p.textPrimary, navigationIconContentColor = p.textPrimary)
                )
            }
        ) { padding ->
            LazyColumn(
                contentPadding = PaddingValues(top = padding.calculateTopPadding() + 4.dp, bottom = 24.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                if (loaded && items.isEmpty()) {
                    item { ErrorBanner("还没有书签。在播放页点「书签」即可记录当前位置", modifier = Modifier.padding(top = 40.dp)) }
                }
                itemsIndexed(items, key = { _, it -> it.bookId }) { idx, it ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onOpenBookBookmarks(it.bookId, it.bookTitle ?: "未命名") }
                            .padding(horizontal = DS.Space.page, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        CoverView(
                            url = APIClient.coverURL(it.coverUrl, it.libraryId, it.bookId, width = 200),
                            modifier = Modifier.size(56.dp),
                            corner = DS.Radius.coverSm
                        )
                        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(it.bookTitle ?: "未命名", color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 2)
                            if (!it.latestChapterTitle.isNullOrBlank()) {
                                Text(it.latestChapterTitle, color = p.textSecondary, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = p.textSecondary.copy(alpha = 0.6f), modifier = Modifier.size(18.dp))
                    }
                    if (idx < items.lastIndex) HairlineDivider(84.dp)
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
fun BookmarkListScreen(
    bookId: String,
    title: String,
    onBack: () -> Unit
) {
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<BookmarkItem>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }
    var deleteTarget by remember { mutableStateOf<BookmarkItem?>(null) }

    LaunchedEffect(bookId) {
        APIClient.fetch<PageResponse<BookmarkItem>>("/api/bookmarks/books/$bookId", mapOf("page_size" to "100"))?.let { items = it.items }
        loaded = true
    }

    PageBackdrop {
        Scaffold(
            containerColor = Color.Transparent,
            topBar = {
                TopAppBar(
                    title = { Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回") } },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent, titleContentColor = p.textPrimary, navigationIconContentColor = p.textPrimary)
                )
            }
        ) { padding ->
            LazyColumn(
                contentPadding = PaddingValues(top = padding.calculateTopPadding() + 4.dp, bottom = 24.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                if (loaded && items.isEmpty()) {
                    item { ErrorBanner("这本书还没有书签", modifier = Modifier.padding(top = 40.dp)) }
                }
                itemsIndexed(items, key = { _, b -> b.id }) { idx, b ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .combinedClickable(
                                onClick = {
                                    scope.launch { PlayerManager.playByBookId(bookId, b.chapterId, b.position) }
                                },
                                onLongClick = { deleteTarget = b }
                            )
                            .padding(horizontal = DS.Space.page, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(34.dp)
                                .clip(RoundedCornerShape(DS.Radius.coverSm))
                                .background(OrangeColors.Accent.copy(alpha = 0.16f)),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.Rounded.Bookmark, contentDescription = null, tint = OrangeColors.Accent, modifier = Modifier.size(18.dp))
                        }
                        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Text(b.chapterTitle ?: "章节", color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text(formatTime(b.position), color = OrangeColors.Accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                if (!b.note.isNullOrBlank()) Text("· ${b.note}", color = p.textSecondary, fontSize = 12.sp, maxLines = 2)
                            }
                        }
                        Icon(Icons.Rounded.PlayCircleFilled, contentDescription = null, tint = OrangeColors.Accent, modifier = Modifier.size(24.dp))
                    }
                    if (idx < items.lastIndex) HairlineDivider(62.dp)
                }
            }
        }
    }

    deleteTarget?.let { b ->
        AlertDialog(
            onDismissRequest = { deleteTarget = null },
            title = { Text("删除书签") },
            text = { Text("确定删除这条书签吗？") },
            confirmButton = {
                TextButton(onClick = {
                    deleteTarget = null
                    items = items.filterNot { it.id == b.id }
                    scope.launch { runCatching { APIClient.raw("DELETE", "/api/bookmarks/${b.id}") } }
                }) { Text("删除", color = p.danger) }
            },
            dismissButton = { TextButton(onClick = { deleteTarget = null }) { Text("取消") } }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PersonalizationScreen(onBack: () -> Unit) {
    val settings by SettingsStore.state.collectAsState()
    val back by Prefs.skipBackFlow.collectAsState()
    val forward by Prefs.skipForwardFlow.collectAsState()
    val visual by Prefs.playerVisualFlow.collectAsState()
    val p = LocalOrangePalette.current

    val speeds = listOf(0.75, 1.0, 1.25, 1.5, 1.75, 2.0)

    PageBackdrop {
        Scaffold(
            containerColor = Color.Transparent,
            topBar = {
                TopAppBar(
                    title = { Text("个性化设置") },
                    navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回") } },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent, titleContentColor = p.textPrimary, navigationIconContentColor = p.textPrimary)
                )
            }
        ) { padding ->
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(
                        start = DS.Space.page,
                        end = DS.Space.page,
                        top = padding.calculateTopPadding() + 8.dp,
                        bottom = 28.dp
                    ),
                verticalArrangement = Arrangement.spacedBy(18.dp)
            ) {
                SettingsSection("外观") {
                    ChipSettingRow(
                        "主题",
                        listOf("system" to "跟随系统", "light" to "浅色", "dark" to "深色"),
                        settings.theme
                    ) { SettingsStore.setTheme(it) }
                }

                SettingsSection("书架", footer = "书架设置和网页端同步，修改后两边都会生效。") {
                    ToggleSettingRow("封面显示阅读进度", settings.progressEnabled) { SettingsStore.setProgress(it) }
                    HairlineDivider(16.dp)
                    ChipSettingRow("封面形状", listOf("square" to "方形", "rect" to "竖版"), settings.coverShape) { SettingsStore.setCoverShape(it) }
                    HairlineDivider(16.dp)
                    ChipSettingRow("图标大小", listOf("small" to "小", "medium" to "中", "large" to "大"), settings.iconSize) { SettingsStore.setIconSize(it) }
                    HairlineDivider(16.dp)
                    ChipSettingRow("默认视图", listOf("grid" to "网格", "list" to "列表"), settings.viewMode) { SettingsStore.setViewMode(it) }
                }

                SettingsSection("首页模块") {
                    val h = settings.homeLayout
                    ToggleSettingRow("继续收听大卡片", h.showHero) { SettingsStore.setHomeLayout(h.copy(showHero = it)) }
                    HairlineDivider(16.dp)
                    ToggleSettingRow("快捷入口", h.showStats) { SettingsStore.setHomeLayout(h.copy(showStats = it)) }
                    HairlineDivider(16.dp)
                    ToggleSettingRow("为你推荐", h.showRecommended) { SettingsStore.setHomeLayout(h.copy(showRecommended = it)) }
                    HairlineDivider(16.dp)
                    ToggleSettingRow("最近上新", h.showRecentlyAdded) { SettingsStore.setHomeLayout(h.copy(showRecentlyAdded = it)) }
                    HairlineDivider(16.dp)
                    ToggleSettingRow("最近收听", h.showRecent) { SettingsStore.setHomeLayout(h.copy(showRecent = it)) }
                    HairlineDivider(16.dp)
                    ToggleSettingRow("书单与系列", h.showCollections) { SettingsStore.setHomeLayout(h.copy(showCollections = it)) }
                }

                SettingsSection("播放偏好", footer = "默认倍速和预加载同步到账号；播放页样式与快进快退仅保存于本机。") {
                    Column(
                        modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("默认倍速", color = p.textPrimary, fontSize = 15.sp)
                            Spacer(Modifier.weight(1f))
                            Text(String.format("%.2gx", settings.playbackSpeed), color = OrangeColors.Accent, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                        }
                        Row(
                            modifier = Modifier.horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            speeds.forEach { r ->
                                DSChip(String.format("%.2gx", r), active = abs(settings.playbackSpeed - r) < 0.01) {
                                    SettingsStore.setSpeed(r)
                                }
                            }
                        }
                    }
                    HairlineDivider(16.dp)
                    ToggleSettingRow("预加载下一集", settings.autoPreload) { SettingsStore.setAutoPreload(it) }
                    HairlineDivider(16.dp)
                    ChipSettingRow("播放页样式", listOf("classic" to "大封面", "vinyl" to "黑胶"), visual) { Prefs.playerVisual = it }
                    HairlineDivider(16.dp)
                    ChipSettingRow("快退", listOf("10" to "10s", "15" to "15s", "30" to "30s"), back.toString()) { Prefs.skipBack = it.toInt() }
                    HairlineDivider(16.dp)
                    ChipSettingRow("快进", listOf("15" to "15s", "30" to "30s", "45" to "45s", "60" to "60s"), forward.toString()) { Prefs.skipForward = it.toInt() }
                }

                SettingsSection("在线书籍") {
                    ToggleSettingRow("启用在线书籍", settings.onlineBooks) { SettingsStore.setOnlineBooks(it) }
                }
            }
        }
    }

    settings.saveError?.let { err ->
        AlertDialog(
            onDismissRequest = { SettingsStore.clearError() },
            title = { Text("保存失败") },
            text = { Text(err) },
            confirmButton = { TextButton(onClick = { SettingsStore.clearError() }) { Text("好") } }
        )
    }
}

@Composable
private fun ToggleSettingRow(title: String, checked: Boolean, onCheckedChange: (Boolean) -> Unit) {
    val p = LocalOrangePalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, color = p.textPrimary, fontSize = 15.sp, modifier = Modifier.weight(1f))
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            colors = SwitchDefaults.colors(checkedTrackColor = OrangeColors.Accent)
        )
    }
}

@Composable
private fun ChipSettingRow(
    title: String,
    options: List<Pair<String, String>>,
    selected: String,
    onSelect: (String) -> Unit
) {
    val p = LocalOrangePalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Text(title, color = p.textPrimary, fontSize = 15.sp)
        Spacer(Modifier.weight(1f))
        Row(
            modifier = Modifier.horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            options.forEach { (value, label) ->
                DSChip(label, active = selected == value) { onSelect(value) }
            }
        }
    }
}
