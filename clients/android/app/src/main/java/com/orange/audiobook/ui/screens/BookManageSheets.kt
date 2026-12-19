package com.orange.audiobook.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Book
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Tag
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.Book
import com.orange.audiobook.data.Chapter
import com.orange.audiobook.data.ScrapeDiffDTO
import com.orange.audiobook.ui.components.CoverView
import com.orange.audiobook.ui.theme.DS
import com.orange.audiobook.ui.theme.DSChip
import com.orange.audiobook.ui.theme.DSPrimaryButton
import com.orange.audiobook.ui.theme.DSSearchField
import com.orange.audiobook.ui.theme.DSSecondaryButton
import com.orange.audiobook.ui.theme.DSTag
import com.orange.audiobook.ui.theme.DSTextField
import com.orange.audiobook.ui.theme.HairlineDivider
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeColors
import com.orange.audiobook.ui.theme.OrangeSegmentedControl
import com.orange.audiobook.ui.theme.glassSurface
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun EditBookSheet(
    book: Book,
    onDismiss: () -> Unit,
    onSaved: () -> Unit
) {
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var title by remember { mutableStateOf(book.title.orEmpty()) }
    var author by remember { mutableStateOf(book.author.orEmpty()) }
    var narrator by remember { mutableStateOf(book.narrator.orEmpty()) }
    var yearText by remember { mutableStateOf(book.year?.toString().orEmpty()) }
    var genre by remember { mutableStateOf(book.genre.orEmpty()) }
    var tags by remember { mutableStateOf(book.tags.orEmpty()) }
    var skipIntroText by remember { mutableStateOf((book.skipIntro ?: 0).toString()) }
    var skipOutroText by remember { mutableStateOf((book.skipOutro ?: 0).toString()) }
    var description by remember { mutableStateOf(book.description.orEmpty()) }
    var saving by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf<String?>(null) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = p.sheetBg
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 18.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = onDismiss) { Text("取消", color = p.textSecondary) }
                Text("编辑书籍", color = p.textPrimary, fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
                Spacer(Modifier.width(56.dp))
            }

            FieldLabel("书名")
            DSTextField(title, { title = it }, "书籍标题", icon = Icons.Rounded.Book)
            FieldLabel("作者")
            DSTextField(author, { author = it }, "作者", icon = Icons.Rounded.Person)
            FieldLabel("演播者")
            DSTextField(narrator, { narrator = it }, "演播者", icon = Icons.Rounded.Mic)

            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    FieldLabel("年份")
                    DSTextField(yearText, { yearText = it }, "如 2024", keyboardType = KeyboardType.Number)
                }
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    FieldLabel("分类")
                    DSTextField(genre, { genre = it }, "如 小说")
                }
            }

            FieldLabel("标签（逗号分隔）")
            DSTextField(tags, { tags = it }, "如 悬疑, 推理", icon = Icons.Rounded.Tag)

            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    FieldLabel("跳过片头（秒）")
                    DSTextField(skipIntroText, { skipIntroText = it }, "0", keyboardType = KeyboardType.Number)
                }
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    FieldLabel("跳过片尾（秒）")
                    DSTextField(skipOutroText, { skipOutroText = it }, "0", keyboardType = KeyboardType.Number)
                }
            }

            FieldLabel("简介")
            DSTextField(description, { description = it }, "书籍简介（可选）")

            errorText?.let {
                Text(
                    it,
                    color = p.danger,
                    fontSize = 12.sp,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(DS.Radius.input))
                        .background(p.danger.copy(alpha = 0.12f))
                        .padding(10.dp)
                )
            }

            DSPrimaryButton(
                title = if (saving) "保存中…" else "保存修改",
                loading = saving,
                enabled = title.trim().isNotEmpty(),
                onClick = {
                    val t = title.trim()
                    if (t.isEmpty()) return@DSPrimaryButton
                    saving = true
                    errorText = null
                    val body = mutableMapOf<String, Any>(
                        "title" to t,
                        "author" to author.trim(),
                        "narrator" to narrator.trim(),
                        "genre" to genre.trim(),
                        "tags" to tags.trim(),
                        "description" to description.trim(),
                        "skip_intro" to (skipIntroText.trim().toIntOrNull() ?: 0),
                        "skip_outro" to (skipOutroText.trim().toIntOrNull() ?: 0),
                        "manual_corrected" to true
                    )
                    yearText.trim().toIntOrNull()?.takeIf { it > 0 }?.let { body["year"] = it }
                    scope.launch {
                        try {
                            APIClient.raw("PUT", "/api/books/${book.id}", body = body)
                            onSaved()
                        } catch (e: Exception) {
                            errorText = e.localizedMessage
                        } finally {
                            saving = false
                        }
                    }
                }
            )
            Spacer(Modifier.height(10.dp))
        }
    }
}

private data class ChapterDraft(
    val id: String,
    val title: String,
    val chapterIndex: Int,
    val isExtra: Int,
    val modified: Boolean = false
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChapterManagerSheet(
    bookId: String,
    initialChapters: List<Chapter>,
    onDismiss: () -> Unit,
    onSaved: () -> Unit
) {
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var drafts by remember {
        mutableStateOf(
            initialChapters.mapIndexed { idx, ch ->
                ChapterDraft(
                    id = ch.id,
                    title = ch.title ?: ch.displayTitle(idx + 1),
                    chapterIndex = ch.chapterIndex ?: (idx + 1),
                    isExtra = ch.isExtra ?: 0
                )
            }
        )
    }
    var search by remember { mutableStateOf("") }
    var showBatchReplace by remember { mutableStateOf(false) }
    var findText by remember { mutableStateOf("") }
    var replaceText by remember { mutableStateOf("") }
    var editingIndex by remember { mutableStateOf<Int?>(null) }
    var saving by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf<String?>(null) }

    val modifiedCount = drafts.count { it.modified }
    val visibleIndices = remember(drafts, search) {
        val q = search.trim().lowercase()
        if (q.isEmpty()) drafts.indices.toList()
        else drafts.indices.filter { drafts[it].title.lowercase().contains(q) }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = p.sheetBg
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .height(600.dp)
                .navigationBarsPadding(),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = DS.Space.page),
                verticalAlignment = Alignment.CenterVertically
            ) {
                TextButton(onClick = onDismiss) { Text("取消", color = p.textSecondary) }
                Text("章节编辑 (${drafts.size})", color = p.textPrimary, fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
                TextButton(
                    enabled = !saving && modifiedCount > 0,
                    onClick = {
                        val changed = drafts.filter { it.modified }
                        if (changed.isEmpty()) return@TextButton
                        saving = true
                        errorText = null
                        val updates = changed.map { d ->
                            mapOf("id" to d.id, "title" to d.title, "chapter_index" to d.chapterIndex, "is_extra" to d.isExtra)
                        }
                        scope.launch {
                            try {
                                APIClient.raw("PUT", "/api/books/$bookId/chapters/batch", body = mapOf("updates" to updates))
                                onSaved()
                            } catch (e: Exception) {
                                errorText = e.localizedMessage
                            } finally {
                                saving = false
                            }
                        }
                    }
                ) { Text(if (saving) "保存中…" else "保存", color = if (modifiedCount > 0) OrangeColors.Accent else p.textSecondary, fontWeight = FontWeight.SemiBold) }
            }

            Column(
                modifier = Modifier.padding(horizontal = DS.Space.page),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                DSSearchField(search, { search = it }, "筛选章节标题")
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    DSChip("一键重排编号", active = false) {
                        drafts = drafts.mapIndexed { idx, d ->
                            val expected = idx + 1
                            if (d.chapterIndex != expected) d.copy(chapterIndex = expected, modified = true) else d
                        }
                    }
                    DSChip("批量替换标题", active = showBatchReplace) { showBatchReplace = !showBatchReplace }
                    Spacer(Modifier.weight(1f))
                    if (modifiedCount > 0) DSTag("已改 $modifiedCount 项")
                }
                if (showBatchReplace) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .glassSurface(DS.Radius.card)
                            .padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            DSTextField(findText, { findText = it }, "查找文本", modifier = Modifier.weight(1f))
                            DSTextField(replaceText, { replaceText = it }, "替换为", modifier = Modifier.weight(1f))
                        }
                        DSSecondaryButton("应用批量替换", onClick = {
                            if (findText.isEmpty()) return@DSSecondaryButton
                            drafts = drafts.map { d ->
                                if (d.title.contains(findText)) d.copy(title = d.title.replace(findText, replaceText), modified = true) else d
                            }
                        })
                    }
                }
            }

            errorText?.let { Text(it, color = p.danger, fontSize = 12.sp, modifier = Modifier.padding(horizontal = DS.Space.page)) }

            LazyColumn(modifier = Modifier.weight(1f)) {
                itemsIndexed(visibleIndices, key = { _, idx -> drafts[idx].id }) { pos, idx ->
                    val item = drafts[idx]
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { editingIndex = idx }
                            .padding(horizontal = DS.Space.page, vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Text(
                            text = item.chapterIndex.toString(),
                            color = if (item.modified) OrangeColors.Accent else p.textSecondary,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.width(30.dp),
                            textAlign = TextAlign.Center
                        )
                        Text(
                            text = item.title.ifEmpty { "第 ${item.chapterIndex} 章" },
                            color = if (item.modified) OrangeColors.Accent else p.textPrimary,
                            fontSize = 14.sp,
                            fontWeight = if (item.modified) FontWeight.SemiBold else FontWeight.Normal,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f)
                        )
                        Text(
                            text = if (item.isExtra == 1) "番外" else "正文",
                            color = if (item.isExtra == 1) Color.White else p.textSecondary,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(if (item.isExtra == 1) OrangeColors.Accent else p.surface)
                                .clickable {
                                    drafts = drafts.toMutableList().also { list ->
                                        list[idx] = item.copy(isExtra = if (item.isExtra == 1) 0 else 1, modified = true)
                                    }
                                }
                                .padding(horizontal = 9.dp, vertical = 4.dp)
                        )
                        Icon(Icons.Rounded.Edit, contentDescription = null, tint = p.textSecondary, modifier = Modifier.size(16.dp))
                    }
                    if (pos < visibleIndices.lastIndex) HairlineDivider(54.dp)
                }
            }
        }
    }

    editingIndex?.let { idx ->
        val d = drafts[idx]
        var eTitle by remember(idx) { mutableStateOf(d.title) }
        var eIdxText by remember(idx) { mutableStateOf(d.chapterIndex.toString()) }
        var eExtra by remember(idx) { mutableIntStateOf(d.isExtra) }
        AlertDialog(
            onDismissRequest = { editingIndex = null },
            title = { Text("编辑章节") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    DSTextField(eTitle, { eTitle = it }, "章节标题")
                    DSTextField(eIdxText, { eIdxText = it }, "章节序号", keyboardType = KeyboardType.Number)
                    OrangeSegmentedControl(listOf("正文", "番外"), eExtra, { eExtra = it })
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    drafts = drafts.toMutableList().also { list ->
                        list[idx] = d.copy(
                            title = eTitle.trim(),
                            chapterIndex = eIdxText.trim().toIntOrNull() ?: d.chapterIndex,
                            isExtra = eExtra,
                            modified = true
                        )
                    }
                    editingIndex = null
                }) { Text("确定", color = OrangeColors.Accent) }
            },
            dismissButton = { TextButton(onClick = { editingIndex = null }) { Text("取消") } }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ScrapeBookSheet(
    book: Book,
    onDismiss: () -> Unit,
    onApplied: () -> Unit
) {
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var query by remember { mutableStateOf(book.title.orEmpty()) }
    var author by remember { mutableStateOf(book.author.orEmpty()) }
    var narrator by remember { mutableStateOf(book.narrator.orEmpty()) }
    var loading by remember { mutableStateOf(false) }
    var applying by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf<String?>(null) }
    var diff by remember { mutableStateOf<ScrapeDiffDTO?>(null) }

    var selCover by remember { mutableStateOf(true) }
    var selTitle by remember { mutableStateOf(true) }
    var selAuthor by remember { mutableStateOf(true) }
    var selNarrator by remember { mutableStateOf(true) }
    var selGenre by remember { mutableStateOf(true) }
    var selTags by remember { mutableStateOf(true) }
    var selDesc by remember { mutableStateOf(true) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = p.sheetBg
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = DS.Space.page, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = onDismiss) { Text("关闭", color = p.textSecondary) }
                Text("在线刮削", color = p.textPrimary, fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
                Spacer(Modifier.width(56.dp))
            }

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .glassSurface(DS.Radius.card)
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                FieldLabel("刮削关键词")
                DSTextField(query, { query = it }, "输入书名进行在线刮削", icon = Icons.Rounded.Search)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    DSTextField(author, { author = it }, "作者（可选）", modifier = Modifier.weight(1f))
                    DSTextField(narrator, { narrator = it }, "演播者（可选）", modifier = Modifier.weight(1f))
                }
                DSPrimaryButton(
                    title = if (loading) "正在刮削…" else if (diff == null) "开始在线刮削" else "重新刮削",
                    icon = Icons.Rounded.AutoAwesome,
                    loading = loading,
                    enabled = query.trim().isNotEmpty(),
                    onClick = {
                        loading = true
                        errorText = null
                        val body = mutableMapOf<String, Any>("query" to query.trim())
                        if (author.trim().isNotEmpty()) body["author"] = author.trim()
                        if (narrator.trim().isNotEmpty()) body["narrator"] = narrator.trim()
                        scope.launch {
                            try {
                                diff = APIClient.post<ScrapeDiffDTO>("/api/books/${book.id}/scrape-diff", body)
                            } catch (e: Exception) {
                                errorText = e.localizedMessage
                            } finally {
                                loading = false
                            }
                        }
                    }
                )
            }

            errorText?.let {
                Text(it, color = p.danger, fontSize = 12.sp, modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(DS.Radius.input)).background(p.danger.copy(alpha = 0.12f)).padding(10.dp))
            }

            diff?.let { d ->
                FieldLabel("勾选需要应用的刮削字段")
                if (!d.scraped.coverUrl.isNullOrBlank()) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .glassSurface(DS.Radius.card)
                            .padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        CoverView(url = d.scraped.coverUrl, modifier = Modifier.size(64.dp), corner = DS.Radius.coverSm)
                        Column(modifier = Modifier.weight(1f)) {
                            Text("封面图片", color = p.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                            Text("使用刮削到的新封面", color = p.textSecondary, fontSize = 12.sp)
                        }
                        Switch(checked = selCover, onCheckedChange = { selCover = it }, colors = SwitchDefaults.colors(checkedTrackColor = OrangeColors.Accent))
                    }
                }

                Column(modifier = Modifier.fillMaxWidth().glassSurface(DS.Radius.card)) {
                    ScrapeDiffRow("书名", d.current.title, d.scraped.title, selTitle) { selTitle = it }
                    ScrapeDiffRow("作者", d.current.author, d.scraped.author, selAuthor) { selAuthor = it }
                    ScrapeDiffRow("演播者", d.current.narrator, d.scraped.narrator, selNarrator) { selNarrator = it }
                    ScrapeDiffRow("分类", d.current.genre, d.scraped.genre, selGenre) { selGenre = it }
                    ScrapeDiffRow("标签", d.current.tags?.joinToString(", "), d.scraped.tags?.joinToString(", "), selTags) { selTags = it }
                    ScrapeDiffRow("简介", d.current.description, d.scraped.description, selDesc) { selDesc = it }
                }

                DSPrimaryButton(
                    title = if (applying) "正在应用…" else "应用选中的刮削结果",
                    icon = Icons.Rounded.CheckCircle,
                    loading = applying,
                    onClick = {
                        val fields = mutableMapOf<String, Map<String, Any>>()
                        if (selCover && !d.scraped.coverUrl.isNullOrBlank()) fields["cover_url"] = mapOf("value" to d.scraped.coverUrl)
                        if (selTitle && !d.scraped.title.isNullOrBlank()) fields["title"] = mapOf("value" to d.scraped.title)
                        if (selAuthor && !d.scraped.author.isNullOrBlank()) fields["author"] = mapOf("value" to d.scraped.author)
                        if (selNarrator && !d.scraped.narrator.isNullOrBlank()) fields["narrator"] = mapOf("value" to d.scraped.narrator)
                        if (selGenre && !d.scraped.genre.isNullOrBlank()) fields["genre"] = mapOf("value" to d.scraped.genre)
                        if (selTags && !d.scraped.tags.isNullOrEmpty()) fields["tags"] = mapOf("value" to d.scraped.tags)
                        if (selDesc && !d.scraped.description.isNullOrBlank()) fields["description"] = mapOf("value" to d.scraped.description)
                        if (fields.isEmpty()) return@DSPrimaryButton
                        applying = true
                        scope.launch {
                            try {
                                APIClient.raw("POST", "/api/books/${book.id}/scrape-apply", body = mapOf("fields" to fields, "apply_metadata" to true))
                                onApplied()
                            } catch (e: Exception) {
                                errorText = e.localizedMessage
                            } finally {
                                applying = false
                            }
                        }
                    }
                )
            }
            Spacer(Modifier.height(10.dp))
        }
    }
}

@Composable
private fun ScrapeDiffRow(
    label: String,
    current: String?,
    scraped: String?,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit
) {
    val sVal = scraped?.trim().orEmpty()
    if (sVal.isEmpty()) return
    val p = LocalOrangePalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(label, color = OrangeColors.Accent, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            if (!current.isNullOrBlank() && current != sVal) {
                Text("原：$current", color = p.textSecondary, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Text(sVal, color = p.textPrimary, fontSize = 14.sp, maxLines = 3, overflow = TextOverflow.Ellipsis)
        }
        Switch(checked = checked, onCheckedChange = onCheckedChange, colors = SwitchDefaults.colors(checkedTrackColor = OrangeColors.Accent))
    }
    HairlineDivider(14.dp)
}

@Composable
private fun FieldLabel(text: String) {
    val p = LocalOrangePalette.current
    Text(text, color = p.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
}
