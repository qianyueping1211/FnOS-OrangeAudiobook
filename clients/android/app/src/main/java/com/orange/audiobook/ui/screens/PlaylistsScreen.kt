package com.orange.audiobook.ui.screens

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AddCircle
import androidx.compose.material.icons.rounded.AddCircleOutline
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Subject
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.rememberModalBottomSheetState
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
import com.orange.audiobook.data.OnlineBookItem
import com.orange.audiobook.data.OnlineSearcher
import com.orange.audiobook.data.PageResponse
import com.orange.audiobook.data.Playlist
import com.orange.audiobook.data.PlaylistItem
import com.orange.audiobook.data.SettingsStore
import com.orange.audiobook.ui.components.BookRowContent
import com.orange.audiobook.ui.components.CoverView
import com.orange.audiobook.ui.components.ErrorBanner
import com.orange.audiobook.ui.components.PlaylistCollageCover
import com.orange.audiobook.ui.theme.AmbientGlowBackdrop
import com.orange.audiobook.ui.theme.DS
import com.orange.audiobook.ui.theme.DSPrimaryButton
import com.orange.audiobook.ui.theme.DSSearchField
import com.orange.audiobook.ui.theme.DSSecondaryButton
import com.orange.audiobook.ui.theme.DSTextField
import com.orange.audiobook.ui.theme.HairlineDivider
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeColors
import com.orange.audiobook.ui.theme.OrangeSegmentedControl
import com.orange.audiobook.ui.theme.PageBackdrop
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PlaylistsScreen(onOpenPlaylist: (String) -> Unit) {
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var lists by remember { mutableStateOf<List<Playlist>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }
    var refreshing by remember { mutableStateOf(false) }
    var showNew by remember { mutableStateOf(false) }
    var newTitle by remember { mutableStateOf("") }
    var newDesc by remember { mutableStateOf("") }
    var errorText by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        APIClient.fetch<List<Playlist>>("/api/playlists")?.let { lists = it }
        loaded = true
    }

    LaunchedEffect(Unit) { load() }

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
                Text("书单", color = p.textPrimary, fontSize = 28.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.weight(1f))
                IconButton(onClick = { newTitle = ""; newDesc = ""; showNew = true }) {
                    Icon(Icons.Rounded.AddCircle, contentDescription = "新建书单", tint = OrangeColors.Accent)
                }
            }

            PullToRefreshBox(
                isRefreshing = refreshing,
                onRefresh = {
                    scope.launch {
                        refreshing = true
                        load()
                        refreshing = false
                    }
                },
                modifier = Modifier.fillMaxSize()
            ) {
                LazyVerticalGrid(
                    columns = GridCells.Adaptive(minSize = 156.dp),
                    contentPadding = PaddingValues(DS.Space.page),
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                    verticalArrangement = Arrangement.spacedBy(22.dp),
                    modifier = Modifier.fillMaxSize()
                ) {
                    if (loaded && lists.isEmpty()) {
                        item(span = { GridItemSpan(maxLineSpan) }) {
                            ErrorBanner("还没有书单，点右上角 + 新建一个", modifier = Modifier.padding(top = 40.dp))
                        }
                    }
                    items(lists, key = { it.id }) { pl ->
                        val coverUrls = pl.books.orEmpty().take(4).map { APIClient.coverFor(it, width = 300) }
                        Column(
                            modifier = Modifier.clickable { onOpenPlaylist(pl.id) },
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            PlaylistCollageCover(urls = coverUrls, corner = DS.Radius.coverMd)
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(pl.title, color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(
                                    text = if (!pl.description.isNullOrBlank()) pl.description else "${pl.count} 部有声书",
                                    color = p.textSecondary,
                                    fontSize = 12.sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    if (showNew) {
        ModalBottomSheet(
            onDismissRequest = { showNew = false },
            containerColor = p.sheetBg
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 18.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Text("新建书单", color = p.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                DSTextField(value = newTitle, onValueChange = { newTitle = it }, placeholder = "书单名称", icon = Icons.Rounded.QueueMusic)
                DSTextField(value = newDesc, onValueChange = { newDesc = it }, placeholder = "简介（可选）", icon = Icons.Rounded.Subject)
                DSPrimaryButton(
                    title = "创建书单",
                    enabled = newTitle.trim().isNotEmpty(),
                    onClick = {
                        val t = newTitle.trim()
                        val d = newDesc.trim()
                        showNew = false
                        scope.launch {
                            try {
                                val body = mutableMapOf<String, Any>("title" to t, "book_ids" to emptyList<String>())
                                if (d.isNotEmpty()) body["description"] = d
                                APIClient.raw("POST", "/api/playlists", body = body)
                                load()
                            } catch (e: Exception) {
                                errorText = e.localizedMessage ?: "创建失败"
                            }
                        }
                    }
                )
                Spacer(Modifier.height(8.dp))
            }
        }
    }

    errorText?.let { err ->
        AlertDialog(
            onDismissRequest = { errorText = null },
            title = { Text("出错了") },
            text = { Text(err) },
            confirmButton = { TextButton(onClick = { errorText = null }) { Text("好") } }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
fun PlaylistDetailScreen(
    playlistId: String,
    onBack: () -> Unit,
    onOpenBook: (String) -> Unit,
    onOpenSeries: (String) -> Unit
) {
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var playlist by remember { mutableStateOf<Playlist?>(null) }
    var search by remember { mutableStateOf("") }
    var showMenu by remember { mutableStateOf(false) }
    var showManage by remember { mutableStateOf(false) }
    var showEdit by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }
    var removeTarget by remember { mutableStateOf<PlaylistItem?>(null) }
    var editTitle by remember { mutableStateOf("") }
    var editDesc by remember { mutableStateOf("") }
    var errorText by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        APIClient.fetch<Playlist>("/api/playlists/$playlistId")?.let { playlist = it }
    }

    LaunchedEffect(playlistId) { load() }

    val collageUrls = remember(playlist) {
        val pl = playlist ?: return@remember emptyList()
        val fromEntries = pl.entries.take(4).map { it ->
            if (it.isSeries) it.series?.let { s -> APIClient.coverFor(s, 320) }
            else it.book?.let { b -> APIClient.coverFor(b, 320) }
        }
        if (fromEntries.isNotEmpty()) fromEntries else pl.books.orEmpty().take(4).map { APIClient.coverFor(it, 320) }
    }
    val shown = remember(playlist, search) {
        val all = playlist?.entries.orEmpty()
        val q = search.trim().lowercase()
        if (q.isEmpty()) all else all.filter { it.title.lowercase().contains(q) }
    }

    AmbientGlowBackdrop(coverUrl = collageUrls.firstOrNull { !it.isNullOrBlank() }) {
        Scaffold(
            containerColor = Color.Transparent,
            topBar = {
                TopAppBar(
                    title = { Text(playlist?.title ?: "书单", maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    navigationIcon = {
                        IconButton(onClick = onBack) {
                            Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                        }
                    },
                    actions = {
                        Box {
                            IconButton(onClick = { showMenu = true }) {
                                Icon(Icons.Rounded.MoreVert, contentDescription = "更多")
                            }
                            DropdownMenu(expanded = showMenu, onDismissRequest = { showMenu = false }) {
                                DropdownMenuItem(
                                    text = { Text("管理内容 / 添加书籍") },
                                    leadingIcon = { Icon(Icons.Rounded.Add, contentDescription = null) },
                                    onClick = { showMenu = false; showManage = true }
                                )
                                DropdownMenuItem(
                                    text = { Text("编辑信息") },
                                    leadingIcon = { Icon(Icons.Rounded.Edit, contentDescription = null) },
                                    onClick = {
                                        showMenu = false
                                        editTitle = playlist?.title.orEmpty()
                                        editDesc = playlist?.description.orEmpty()
                                        showEdit = true
                                    }
                                )
                                DropdownMenuItem(
                                    text = { Text("删除书单", color = p.danger) },
                                    leadingIcon = { Icon(Icons.Rounded.Delete, contentDescription = null, tint = p.danger) },
                                    onClick = { showMenu = false; confirmDelete = true }
                                )
                            }
                        }
                    },
                    colors = TopAppBarDefaults.topAppBarColors(
                        containerColor = Color.Transparent,
                        titleContentColor = p.textPrimary,
                        navigationIconContentColor = p.textPrimary,
                        actionIconContentColor = p.textPrimary
                    )
                )
            }
        ) { padding ->
            val pl = playlist
            if (pl == null) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = OrangeColors.Accent)
                }
            } else {
                LazyColumn(
                    contentPadding = PaddingValues(top = padding.calculateTopPadding() + 8.dp, bottom = 28.dp),
                    modifier = Modifier.fillMaxSize()
                ) {
                    item {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(14.dp),
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = DS.Space.page)
                        ) {
                            PlaylistCollageCover(
                                urls = collageUrls,
                                modifier = Modifier.size(180.dp),
                                corner = DS.Radius.coverLg
                            )
                            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text(pl.title, color = p.textPrimary, fontSize = 22.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
                                Text(
                                    text = "共 ${pl.entries.size} 项" + if (!pl.description.isNullOrBlank()) " · ${pl.description}" else "",
                                    color = p.textSecondary,
                                    fontSize = 12.sp,
                                    textAlign = TextAlign.Center,
                                    maxLines = 2
                                )
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(DS.Space.md), modifier = Modifier.fillMaxWidth()) {
                                DSPrimaryButton("管理内容", onClick = { showManage = true }, icon = Icons.Rounded.Add, modifier = Modifier.weight(1f))
                                DSSecondaryButton("编辑", onClick = {
                                    editTitle = pl.title
                                    editDesc = pl.description.orEmpty()
                                    showEdit = true
                                }, icon = Icons.Rounded.Edit, modifier = Modifier.weight(1f))
                            }
                            if (pl.entries.isNotEmpty()) {
                                DSSearchField(value = search, onValueChange = { search = it }, placeholder = "在书单中搜索")
                            }
                        }
                        Spacer(Modifier.height(14.dp))
                    }

                    if (pl.entries.isEmpty()) {
                        item { ErrorBanner("书单还是空的，点上方「管理内容」添加书籍") }
                    } else {
                        itemsIndexed(shown, key = { _, it -> it.key }) { idx, it ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .combinedClickable(
                                        onClick = {
                                            if (it.isSeries) onOpenSeries(it.itemId) else onOpenBook(it.itemId)
                                        },
                                        onLongClick = { removeTarget = it }
                                    )
                                    .padding(horizontal = DS.Space.page, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp)
                            ) {
                                if (it.isSeries) {
                                    CoverView(
                                        url = it.series?.let { s -> APIClient.coverFor(s, 200) },
                                        modifier = Modifier.size(56.dp),
                                        corner = DS.Radius.coverSm
                                    )
                                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                        Text(it.title, color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.Medium, maxLines = 2)
                                        Text("系列", color = OrangeColors.Accent, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                                    }
                                } else if (it.book != null) {
                                    BookRowContent(book = it.book, modifier = Modifier.weight(1f))
                                }
                                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = p.textSecondary.copy(alpha = 0.6f), modifier = Modifier.size(18.dp))
                            }
                            if (idx < shown.lastIndex) HairlineDivider(84.dp)
                        }
                    }
                }
            }
        }
    }

    if (showManage) {
        PlaylistManageSheet(
            playlistId = playlistId,
            initial = playlist?.entries.orEmpty(),
            onDismiss = { showManage = false },
            onSaved = { updated ->
                playlist = updated
                showManage = false
            }
        )
    }

    if (showEdit) {
        ModalBottomSheet(onDismissRequest = { showEdit = false }, containerColor = p.sheetBg) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 18.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Text("编辑书单", color = p.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                DSTextField(value = editTitle, onValueChange = { editTitle = it }, placeholder = "书单名称", icon = Icons.Rounded.QueueMusic)
                DSTextField(value = editDesc, onValueChange = { editDesc = it }, placeholder = "简介（可选）", icon = Icons.Rounded.Subject)
                DSPrimaryButton(
                    title = "保存修改",
                    enabled = editTitle.trim().isNotEmpty(),
                    onClick = {
                        val t = editTitle.trim()
                        showEdit = false
                        scope.launch {
                            try {
                                APIClient.raw("PUT", "/api/playlists/$playlistId", body = mapOf("title" to t, "description" to editDesc))
                                load()
                            } catch (e: Exception) {
                                errorText = e.localizedMessage
                            }
                        }
                    }
                )
                Spacer(Modifier.height(8.dp))
            }
        }
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("删除书单") },
            text = { Text("确定要删除这个书单吗？书籍本身不会被删除。") },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    scope.launch {
                        try {
                            APIClient.raw("DELETE", "/api/playlists/$playlistId")
                            onBack()
                        } catch (e: Exception) {
                            errorText = e.localizedMessage
                        }
                    }
                }) { Text("删除书单", color = p.danger) }
            },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("取消") } }
        )
    }

    removeTarget?.let { item ->
        AlertDialog(
            onDismissRequest = { removeTarget = null },
            title = { Text("从书单移除") },
            text = { Text("确定将「${item.title}」从此书单移除吗？") },
            confirmButton = {
                TextButton(onClick = {
                    val keep = playlist?.entries.orEmpty().filter { it.key != item.key }.map { it.toPayload() }
                    removeTarget = null
                    scope.launch {
                        try {
                            APIClient.raw("PUT", "/api/playlists/$playlistId", body = mapOf("items" to keep))
                            load()
                        } catch (e: Exception) {
                            errorText = e.localizedMessage
                        }
                    }
                }) { Text("移除", color = p.danger) }
            },
            dismissButton = { TextButton(onClick = { removeTarget = null }) { Text("取消") } }
        )
    }

    errorText?.let { err ->
        AlertDialog(
            onDismissRequest = { errorText = null },
            title = { Text("出错了") },
            text = { Text(err) },
            confirmButton = { TextButton(onClick = { errorText = null }) { Text("好") } }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AddToPlaylistSheet(
    bookId: String,
    onDismiss: () -> Unit
) {
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()
    var lists by remember { mutableStateOf<List<Playlist>>(emptyList()) }
    var newTitle by remember { mutableStateOf("") }
    var message by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }

    suspend fun load() {
        APIClient.fetch<List<Playlist>>("/api/playlists")?.let { lists = it }
    }
    LaunchedEffect(Unit) { load() }

    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = p.sheetBg) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = DS.Space.page, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("加入书单", color = p.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.weight(1f))
                TextButton(onClick = onDismiss) { Text("完成", color = OrangeColors.Accent) }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                DSTextField(
                    value = newTitle,
                    onValueChange = { newTitle = it },
                    placeholder = "新建书单名称",
                    modifier = Modifier.weight(1f)
                )
                DSPrimaryButton(
                    title = "创建",
                    loading = busy,
                    enabled = newTitle.trim().isNotEmpty(),
                    modifier = Modifier.width(88.dp),
                    onClick = {
                        val t = newTitle.trim()
                        if (t.isEmpty()) return@DSPrimaryButton
                        busy = true
                        scope.launch {
                            try {
                                APIClient.raw("POST", "/api/playlists", body = mapOf("title" to t, "book_ids" to listOf(bookId)))
                                message = "已创建「$t」并加入"
                                newTitle = ""
                                load()
                            } catch (e: Exception) {
                                message = e.localizedMessage
                            } finally {
                                busy = false
                            }
                        }
                    }
                )
            }

            message?.let { Text(it, color = OrangeColors.Accent, fontSize = 12.sp) }

            Text("加入已有书单", color = p.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            if (lists.isEmpty()) {
                ErrorBanner("还没有书单")
            } else {
                LazyColumn(modifier = Modifier.height(260.dp)) {
                    itemsIndexed(lists, key = { _, it -> it.id }) { idx, pl ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable(enabled = !busy) {
                                    busy = true
                                    scope.launch {
                                        try {
                                            val full = APIClient.fetch<Playlist>("/api/playlists/${pl.id}")
                                            if (full == null) {
                                                message = "读取书单失败"
                                            } else if (full.entries.any { it.itemType == "book" && it.itemId == bookId }) {
                                                message = "「${pl.title}」里已经有这本书了"
                                            } else {
                                                val items = full.entries.map { it.toPayload() } + mapOf("item_type" to "book", "item_id" to bookId)
                                                APIClient.raw("PUT", "/api/playlists/${pl.id}", body = mapOf("items" to items))
                                                message = "已加入「${pl.title}」"
                                                load()
                                            }
                                        } catch (e: Exception) {
                                            message = e.localizedMessage
                                        } finally {
                                            busy = false
                                        }
                                    }
                                }
                                .padding(vertical = 11.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(32.dp)
                                    .clip(RoundedCornerShape(DS.Radius.coverSm))
                                    .background(OrangeColors.Accent.copy(alpha = 0.15f)),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Rounded.QueueMusic, contentDescription = null, tint = OrangeColors.Accent, modifier = Modifier.size(18.dp))
                            }
                            Column(modifier = Modifier.weight(1f)) {
                                Text(pl.title, color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.Medium, maxLines = 1)
                                Text("${pl.count} 本", color = p.textSecondary, fontSize = 12.sp)
                            }
                            Icon(Icons.Rounded.AddCircleOutline, contentDescription = null, tint = OrangeColors.Accent)
                        }
                        if (idx < lists.lastIndex) HairlineDivider(44.dp)
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PlaylistManageSheet(
    playlistId: String,
    initial: List<PlaylistItem>,
    onDismiss: () -> Unit,
    onSaved: (Playlist) -> Unit
) {
    val settings by SettingsStore.state.collectAsState()
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var selected by remember { mutableStateOf(initial) }
    var tab by remember { mutableIntStateOf(1) } // 0 已选 / 1 搜索添加
    var query by remember { mutableStateOf("") }
    var suggested by remember { mutableStateOf<List<Book>>(emptyList()) }
    var local by remember { mutableStateOf<List<Book>>(emptyList()) }
    var online by remember { mutableStateOf<List<OnlineBookItem>>(emptyList()) }
    var busy by remember { mutableStateOf(false) }
    var onlineError by remember { mutableStateOf("") }
    var importing by remember { mutableStateOf("") }
    var saving by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf<String?>(null) }

    fun hasBook(id: String) = selected.any { it.itemType == "book" && it.itemId == id }
    fun toggleBook(b: Book) {
        selected = if (hasBook(b.id)) {
            selected.filterNot { it.itemType == "book" && it.itemId == b.id }
        } else {
            selected + PlaylistItem(itemType = "book", itemId = b.id, book = b)
        }
    }

    LaunchedEffect(Unit) {
        APIClient.fetch<PageResponse<Book>>("/api/books/page", mapOf("page_size" to "24", "sort" to "created"))?.let {
            suggested = it.items.filter { b -> b.libraryType != "source" }
        }
    }

    LaunchedEffect(query) {
        val q = query.trim()
        if (q.isEmpty()) {
            local = emptyList()
            online = emptyList()
            return@LaunchedEffect
        }
        delay(300)
        busy = true
        APIClient.fetch<PageResponse<Book>>("/api/books/page", mapOf("search" to q, "page_size" to "30"))?.let {
            local = it.items.filter { b -> b.libraryType != "source" && (b.title ?: "").lowercase().contains(q.lowercase()) }
        }
        if (settings.onlineBooks) {
            val (items, err) = OnlineSearcher.search(q)
            online = items
            onlineError = err
        }
        busy = false
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = p.sheetBg
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .height(580.dp)
                .navigationBarsPadding(),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = DS.Space.page),
                verticalAlignment = Alignment.CenterVertically
            ) {
                TextButton(onClick = onDismiss) { Text("取消", color = p.textSecondary) }
                Text("管理内容", color = p.textPrimary, fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
                TextButton(
                    enabled = !saving,
                    onClick = {
                        saving = true
                        scope.launch {
                            try {
                                val (text, _) = APIClient.raw("PUT", "/api/playlists/$playlistId", body = mapOf("items" to selected.map { it.toPayload() }))
                                val updated = runCatching { APIClient.json.decodeFromString<Playlist>(text) }.getOrNull()
                                if (updated != null) onSaved(updated) else onDismiss()
                            } catch (e: Exception) {
                                errorText = e.localizedMessage
                            } finally {
                                saving = false
                            }
                        }
                    }
                ) { Text(if (saving) "保存中…" else "保存", color = OrangeColors.Accent, fontWeight = FontWeight.SemiBold) }
            }

            OrangeSegmentedControl(
                titles = listOf("已选 (${selected.size})", "搜索添加"),
                selectedIndex = tab,
                onSelect = { tab = it },
                modifier = Modifier.padding(horizontal = DS.Space.page)
            )

            errorText?.let { Text(it, color = p.danger, fontSize = 12.sp, modifier = Modifier.padding(horizontal = DS.Space.page)) }

            if (tab == 0) {
                if (selected.isEmpty()) {
                    ErrorBanner("还没有内容，去「搜索添加」里挑选")
                } else {
                    LazyColumn(modifier = Modifier.weight(1f)) {
                        itemsIndexed(selected, key = { _, it -> it.key }) { idx, it ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = DS.Space.page, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                CoverView(
                                    url = if (it.isSeries) it.series?.let { s -> APIClient.coverFor(s, 150) } else it.book?.let { b -> APIClient.coverFor(b, 150) },
                                    modifier = Modifier.size(46.dp),
                                    corner = DS.Radius.coverSm
                                )
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(it.title, color = p.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text(if (it.isSeries) "系列" else it.book?.author.orEmpty(), color = if (it.isSeries) OrangeColors.Accent else p.textSecondary, fontSize = 12.sp, maxLines = 1)
                                }
                                if (idx > 0) {
                                    IconButton(onClick = {
                                        val m = selected.toMutableList()
                                        val cur = m.removeAt(idx)
                                        m.add(idx - 1, cur)
                                        selected = m
                                    }, modifier = Modifier.size(32.dp)) {
                                        Icon(Icons.Rounded.ArrowUpward, contentDescription = "上移", tint = p.textSecondary, modifier = Modifier.size(18.dp))
                                    }
                                }
                                if (idx < selected.lastIndex) {
                                    IconButton(onClick = {
                                        val m = selected.toMutableList()
                                        val cur = m.removeAt(idx)
                                        m.add(idx + 1, cur)
                                        selected = m
                                    }, modifier = Modifier.size(32.dp)) {
                                        Icon(Icons.Rounded.ArrowDownward, contentDescription = "下移", tint = p.textSecondary, modifier = Modifier.size(18.dp))
                                    }
                                }
                                IconButton(onClick = { selected = selected.filterNot { s -> s.key == it.key } }, modifier = Modifier.size(32.dp)) {
                                    Icon(Icons.Rounded.Delete, contentDescription = "移除", tint = p.danger, modifier = Modifier.size(18.dp))
                                }
                            }
                            if (idx < selected.lastIndex) HairlineDivider(72.dp)
                        }
                    }
                }
            } else {
                DSSearchField(
                    value = query,
                    onValueChange = { query = it },
                    placeholder = "搜索书名、作者或演播者",
                    modifier = Modifier.padding(horizontal = DS.Space.page)
                )
                LazyColumn(modifier = Modifier.weight(1f)) {
                    val trimmed = query.trim()
                    if (trimmed.isEmpty()) {
                        item {
                            Text("从书架快速添加", color = p.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(horizontal = DS.Space.page, vertical = 6.dp))
                        }
                        itemsIndexed(suggested, key = { _, b -> b.id }) { idx, b ->
                            SelectableBookRow(b, hasBook(b.id)) { toggleBook(b) }
                            if (idx < suggested.lastIndex) HairlineDivider(78.dp)
                        }
                    } else {
                        item {
                            Text("本地书架", color = p.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(horizontal = DS.Space.page, vertical = 6.dp))
                        }
                        if (local.isEmpty() && !busy) {
                            item { ErrorBanner("书架里没有匹配的书") }
                        } else {
                            itemsIndexed(local, key = { _, b -> "local_${b.id}" }) { idx, b ->
                                SelectableBookRow(b, hasBook(b.id)) { toggleBook(b) }
                                if (idx < local.lastIndex) HairlineDivider(78.dp)
                            }
                        }
                        if (settings.onlineBooks) {
                            item {
                                Text("在线书源", color = p.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(horizontal = DS.Space.page, vertical = 8.dp))
                            }
                            if (online.isEmpty() && !busy) {
                                item { ErrorBanner(onlineError.ifEmpty { "没有在线结果" }) }
                            } else {
                                itemsIndexed(online, key = { _, it -> "online_${it.id}" }) { idx, it ->
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clickable(enabled = importing.isEmpty()) {
                                                importing = it.id
                                                scope.launch {
                                                    val id = OnlineSearcher.importBook(it)
                                                    if (id != null) {
                                                        val b = APIClient.fetch<Book>("/api/books/$id")
                                                        if (b != null && !hasBook(id)) {
                                                            selected = selected + PlaylistItem("book", id, book = b)
                                                        }
                                                    } else {
                                                        onlineError = "打开这本书失败"
                                                    }
                                                    importing = ""
                                                }
                                            }
                                            .padding(horizontal = DS.Space.page, vertical = 10.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                                    ) {
                                        CoverView(url = it.coverUrl, modifier = Modifier.size(50.dp), corner = DS.Radius.coverSm)
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(it.title ?: "未命名", color = p.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Medium, maxLines = 2)
                                            if (it.creditText.isNotEmpty()) Text(it.creditText, color = p.textSecondary, fontSize = 12.sp, maxLines = 1)
                                        }
                                        if (importing == it.id) {
                                            CircularProgressIndicator(color = OrangeColors.Accent, modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                                        } else {
                                            Icon(Icons.Rounded.AddCircleOutline, contentDescription = null, tint = p.textSecondary)
                                        }
                                    }
                                    if (idx < online.lastIndex) HairlineDivider(78.dp)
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
private fun SelectableBookRow(book: Book, checked: Boolean, onClick: () -> Unit) {
    val p = LocalOrangePalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = DS.Space.page, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        CoverView(url = APIClient.coverFor(book, 150), modifier = Modifier.size(50.dp), corner = DS.Radius.coverSm)
        Column(modifier = Modifier.weight(1f)) {
            Text(book.displayTitle, color = p.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Medium, maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (!book.author.isNullOrBlank()) Text(book.author, color = p.textSecondary, fontSize = 12.sp, maxLines = 1)
        }
        Icon(
            imageVector = if (checked) Icons.Rounded.CheckCircle else Icons.Rounded.AddCircleOutline,
            contentDescription = null,
            tint = if (checked) OrangeColors.Accent else p.textSecondary
        )
    }
}
