package com.orange.audiobook.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.Book
import com.orange.audiobook.data.LibraryInfo
import com.orange.audiobook.data.OnlineBookItem
import com.orange.audiobook.data.OnlineSearcher
import com.orange.audiobook.data.SettingsStore
import com.orange.audiobook.ui.components.CoverView
import com.orange.audiobook.ui.components.ErrorBanner
import com.orange.audiobook.ui.theme.DS
import com.orange.audiobook.ui.theme.DSChip
import com.orange.audiobook.ui.theme.DSTag
import com.orange.audiobook.ui.theme.HairlineDivider
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeColors
import com.orange.audiobook.ui.theme.OrangeSegmentedControl
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun SearchResultsSection(
    query: String,
    onOpenBook: (String) -> Unit
) {
    val settings by SettingsStore.state.collectAsState()
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var local by remember { mutableStateOf<List<Book>>(emptyList()) }
    var localBusy by remember { mutableStateOf(false) }
    var libraries by remember { mutableStateOf<List<LibraryInfo>>(emptyList()) }
    var tags by remember { mutableStateOf<List<String>>(emptyList()) }
    var mode by remember { mutableIntStateOf(0) } // 0 全部 / 1 书架 / 2 在线
    var libraryId by remember { mutableStateOf("") }
    var tag by remember { mutableStateOf("") }
    var showLibMenu by remember { mutableStateOf(false) }
    var showTagMenu by remember { mutableStateOf(false) }

    var online by remember { mutableStateOf<List<OnlineBookItem>>(emptyList()) }
    var onlineBusy by remember { mutableStateOf(false) }
    var onlineError by remember { mutableStateOf("") }
    var openingId by remember { mutableStateOf("") }

    val showLocal = !settings.onlineBooks || mode != 2
    val showOnline = settings.onlineBooks && mode != 1

    LaunchedEffect(Unit) {
        val libs = APIClient.fetch<List<LibraryInfo>>("/api/libraries")
        if (libs != null) libraries = libs.filter { it.libraryType != "source" }
        val t = APIClient.fetch<List<String>>("/api/tags")
        if (t != null) tags = t
    }

    LaunchedEffect(query, libraryId, tag, settings.onlineBooks, mode) {
        val q = query.trim()
        if (q.isEmpty()) return@LaunchedEffect
        delay(300)
        val localJob = async {
            if (!showLocal) return@async
            localBusy = true
            val qs = mutableMapOf("search" to q)
            if (libraryId.isNotEmpty()) qs["library_id"] = libraryId
            if (tag.isNotEmpty()) qs["tag"] = tag
            val all = APIClient.fetch<List<Book>>("/api/books", qs)
            if (all != null) {
                val kw = q.lowercase()
                local = all.filter { it.libraryType != "source" && (it.title ?: "").lowercase().contains(kw) }
            }
            localBusy = false
        }
        val onlineJob = async {
            if (!showOnline) return@async
            onlineBusy = true
            onlineError = ""
            val (items, err) = OnlineSearcher.search(q)
            online = items
            onlineError = err
            onlineBusy = false
        }
        localJob.await()
        onlineJob.await()
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        if (settings.onlineBooks) {
            OrangeSegmentedControl(
                titles = listOf(
                    "全部",
                    "书架" + if (local.isNotEmpty()) " (${local.size})" else "",
                    "在线" + if (online.isNotEmpty()) " (${online.size})" else ""
                ),
                selectedIndex = mode,
                onSelect = { mode = it },
                modifier = Modifier.padding(horizontal = DS.Space.page)
            )
        }

        if (showLocal) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState())
                    .padding(horizontal = DS.Space.page),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Box {
                    DSChip(
                        title = libraries.firstOrNull { it.id == libraryId }?.name ?: "全部书库",
                        active = libraryId.isNotEmpty(),
                        showChevron = true
                    ) { showLibMenu = true }
                    DropdownMenu(expanded = showLibMenu, onDismissRequest = { showLibMenu = false }) {
                        DropdownMenuItem(text = { Text("全部书库") }, onClick = { libraryId = ""; showLibMenu = false })
                        libraries.forEach { lib ->
                            DropdownMenuItem(text = { Text(lib.name) }, onClick = { libraryId = lib.id; showLibMenu = false })
                        }
                    }
                }
                Box {
                    DSChip(
                        title = tag.ifEmpty { "全部标签" },
                        active = tag.isNotEmpty(),
                        showChevron = true
                    ) { showTagMenu = true }
                    DropdownMenu(expanded = showTagMenu, onDismissRequest = { showTagMenu = false }) {
                        DropdownMenuItem(text = { Text("全部标签") }, onClick = { tag = ""; showTagMenu = false })
                        tags.forEach { t ->
                            DropdownMenuItem(text = { Text(t) }, onClick = { tag = t; showTagMenu = false })
                        }
                    }
                }
            }

            SearchSectionHeader("本地书架", local.size, localBusy)
            when {
                localBusy && local.isEmpty() -> Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = OrangeColors.Accent, modifier = Modifier.size(24.dp))
                }
                local.isEmpty() -> ErrorBanner("本地书架没有匹配结果")
                else -> Column {
                    local.forEachIndexed { idx, b ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { onOpenBook(b.id) }
                                .padding(horizontal = DS.Space.page, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            CoverView(
                                url = APIClient.coverFor(b, width = 200),
                                modifier = Modifier.size(56.dp),
                                corner = DS.Radius.coverSm
                            )
                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text(
                                    text = b.displayTitle,
                                    color = p.textPrimary,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                                if (b.creditText.isNotEmpty()) {
                                    Text(
                                        text = b.creditText,
                                        color = p.textSecondary,
                                        fontSize = 12.sp,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                            }
                            b.progressBadge?.let { badge ->
                                DSTag(
                                    title = badge,
                                    color = if (badge == "已读") p.success else OrangeColors.Accent
                                )
                            }
                            Icon(
                                imageVector = Icons.Rounded.ChevronRight,
                                contentDescription = null,
                                tint = p.textSecondary.copy(alpha = 0.6f),
                                modifier = Modifier.size(18.dp)
                            )
                        }
                        if (idx < local.lastIndex) HairlineDivider(leading = 84.dp)
                    }
                }
            }
        }

        if (showOnline) {
            SearchSectionHeader("在线书源", online.size, onlineBusy)
            when {
                onlineBusy -> Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = OrangeColors.Accent, modifier = Modifier.size(24.dp))
                }
                online.isEmpty() -> ErrorBanner(onlineError.ifEmpty { "没有找到在线书源结果" })
                else -> Column {
                    online.forEachIndexed { idx, item ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable(enabled = openingId.isEmpty()) {
                                    scope.launch {
                                        openingId = item.id
                                        val importedId = OnlineSearcher.importBook(item)
                                        openingId = ""
                                        if (importedId != null) onOpenBook(importedId)
                                        else onlineError = "打开这本书失败"
                                    }
                                }
                                .padding(horizontal = DS.Space.page, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            CoverView(
                                url = item.coverUrl,
                                modifier = Modifier.size(56.dp),
                                corner = DS.Radius.coverSm
                            )
                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text(
                                    text = item.title ?: "未命名",
                                    color = p.textPrimary,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    DSTag(title = "在线")
                                    if (item.creditText.isNotEmpty()) {
                                        Text(
                                            text = item.creditText,
                                            color = p.textSecondary,
                                            fontSize = 12.sp,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                }
                            }
                            if (openingId == item.id) {
                                CircularProgressIndicator(color = OrangeColors.Accent, modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                            } else {
                                Icon(
                                    imageVector = Icons.Rounded.ChevronRight,
                                    contentDescription = null,
                                    tint = p.textSecondary.copy(alpha = 0.6f),
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                        }
                        if (idx < online.lastIndex) HairlineDivider(leading = 84.dp)
                    }
                }
            }
        }
    }
}

@Composable
private fun SearchSectionHeader(title: String, count: Int, busy: Boolean) {
    val p = LocalOrangePalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = DS.Space.page),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(text = title, color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        if (count > 0) {
            Text(
                text = count.toString(),
                color = p.textSecondary,
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(p.surface)
                    .padding(horizontal = 7.dp, vertical = 2.dp)
            )
        }
        if (busy) {
            CircularProgressIndicator(color = OrangeColors.Accent, strokeWidth = 2.dp, modifier = Modifier.size(14.dp))
        }
        Spacer(Modifier.weight(1f))
    }
}
