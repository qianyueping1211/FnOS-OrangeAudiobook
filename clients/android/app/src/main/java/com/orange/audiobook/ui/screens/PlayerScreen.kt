package com.orange.audiobook.ui.screens

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.FormatListBulleted
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.BookmarkBorder
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.Forward10
import androidx.compose.material.icons.rounded.Forward30
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.PlayCircleFilled
import androidx.compose.material.icons.rounded.Replay10
import androidx.compose.material.icons.rounded.Replay30
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material.icons.rounded.VolumeUp
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.BookmarkItem
import com.orange.audiobook.data.PageResponse
import com.orange.audiobook.data.Prefs
import com.orange.audiobook.data.formatTime
import com.orange.audiobook.player.PlayerManager
import com.orange.audiobook.ui.components.CoverView
import com.orange.audiobook.ui.components.ErrorBanner
import com.orange.audiobook.ui.theme.AmbientGlowBackdrop
import com.orange.audiobook.ui.theme.DS
import com.orange.audiobook.ui.theme.DSChip
import com.orange.audiobook.ui.theme.DSPrimaryButton
import com.orange.audiobook.ui.theme.DSTextField
import com.orange.audiobook.ui.theme.HairlineDivider
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeColors
import com.orange.audiobook.ui.theme.OrangeSegmentedControl
import com.orange.audiobook.ui.theme.glassSurface
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

private val RATES = listOf(0.5f, 0.75f, 1.0f, 1.25f, 1.5f, 1.75f, 2.0f, 2.5f, 3.0f)

private fun rateLabel(r: Float): String {
    return if (abs(r - r.roundToInt()) < 0.01f) "${r.roundToInt()}x"
    else String.format("%.2gx", r)
}

@Composable
fun PlayerScreen(onDismiss: () -> Unit) {
    val player by PlayerManager.state.collectAsState()
    val visual by Prefs.playerVisualFlow.collectAsState()
    val skipBack by Prefs.skipBackFlow.collectAsState()
    val skipForward by Prefs.skipForwardFlow.collectAsState()

    val book = player.book ?: return

    var scrubValue by remember { mutableStateOf<Double?>(null) }
    var showRateMenu by remember { mutableStateOf(false) }
    var showSleep by remember { mutableStateOf(false) }
    var showBookmarks by remember { mutableStateOf(false) }
    var showChapters by remember { mutableStateOf(false) }

    val sleepLabel = when {
        player.sleepEpisodes > 0 -> "${player.sleepEpisodes} 集后"
        player.sleepAtChapterEnd -> "本章结束"
        player.sleepEndMillis != null -> {
            val mins = max(1, ((player.sleepEndMillis!! - System.currentTimeMillis()) / 60_000L).toInt() + 1)
            "$mins 分钟"
        }
        else -> "定时"
    }

    val statusBadge = buildList {
        add(rateLabel(player.rate))
        if (player.sleepActive) add(sleepLabel)
        else if (player.currentChapterBookmarks.isNotEmpty()) add("${player.currentChapterBookmarks.size} 个书签")
    }.joinToString(" · ")

    val coverUrl = APIClient.coverFor(book, width = 800)

    AmbientGlowBackdrop(
        coverUrl = APIClient.coverFor(book, width = 400),
        alwaysImmersiveDark = true
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(bottom = 12.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            // Top bar
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp, vertical = 10.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = book.displayTitle,
                    color = Color.White.copy(alpha = 0.72f),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 106.dp)
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Color.White.copy(alpha = 0.10f))
                            .padding(3.dp),
                        horizontalArrangement = Arrangement.spacedBy(2.dp)
                    ) {
                        ModeChip("大封面", selected = visual != "vinyl") { Prefs.playerVisual = "classic" }
                        ModeChip("黑胶", selected = visual == "vinyl") { Prefs.playerVisual = "vinyl" }
                    }
                    Spacer(Modifier.weight(1f))
                    IconButton(onClick = onDismiss, modifier = Modifier.size(34.dp)) {
                        Icon(Icons.Rounded.KeyboardArrowDown, contentDescription = "收起", tint = Color.White)
                    }
                }
            }

            Spacer(Modifier.weight(1f))

            // Center visual: Classic Cover or NetEase-style Vinyl
            if (visual == "vinyl") {
                VinylCover(coverUrl = coverUrl, playing = player.isPlaying, discSize = 250.dp)
            } else {
                val scale by animateFloatAsState(
                    targetValue = if (player.isPlaying) 1.0f else 0.90f,
                    animationSpec = spring(dampingRatio = 0.78f, stiffness = Spring.StiffnessLow),
                    label = "coverScale"
                )
                CoverView(
                    url = coverUrl,
                    corner = DS.Radius.coverXl,
                    modifier = Modifier
                        .size(296.dp)
                        .scale(scale)
                )
            }

            Spacer(Modifier.weight(1f))

            // Chapter title + Favorite / Bookmark buttons
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 24.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        text = player.chapterTitle,
                        color = Color.White,
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = book.creditText.ifEmpty { book.displayTitle },
                        color = Color.White.copy(alpha = 0.62f),
                        fontSize = 14.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                GlassCircleButton(
                    icon = if (book.isFavorite == true) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                    tint = if (book.isFavorite == true) OrangeColors.Accent else Color.White
                ) { PlayerManager.toggleCurrentBookFavorite() }

                GlassCircleButton(
                    icon = if (player.currentChapterBookmarks.isEmpty()) Icons.Rounded.BookmarkBorder else Icons.Rounded.Bookmark,
                    tint = if (player.currentChapterBookmarks.isEmpty()) Color.White else OrangeColors.Accent
                ) { showBookmarks = true }
            }

            player.errorText?.let { err ->
                Text(
                    text = err,
                    color = OrangeColors.DarkDanger,
                    fontSize = 12.sp,
                    modifier = Modifier.padding(horizontal = 24.dp, vertical = 4.dp)
                )
            }

            Spacer(Modifier.height(14.dp))

            // Scrubber
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 24.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                AudiobookScrubber(
                    currentTime = player.currentTime,
                    bufferedTime = player.bufferedTime,
                    duration = player.duration,
                    bookmarkPositions = player.currentChapterBookmarks.map { it.position },
                    scrubValue = scrubValue,
                    onScrubChange = { scrubValue = it },
                    onCommit = { target ->
                        scrubValue = null
                        PlayerManager.seekTo(target)
                    }
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(formatTime(scrubValue ?: player.currentTime), color = Color.White.copy(alpha = 0.65f), fontSize = 12.sp)
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = statusBadge,
                        color = Color.White.copy(alpha = 0.78f),
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Color.White.copy(alpha = 0.10f))
                            .padding(horizontal = 9.dp, vertical = 3.dp)
                    )
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = "-" + formatTime(max(0.0, player.duration - (scrubValue ?: player.currentTime))),
                        color = Color.White.copy(alpha = 0.65f),
                        fontSize = 12.sp
                    )
                }
            }

            Spacer(Modifier.height(18.dp))

            // Primary controls
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 24.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceEvenly
            ) {
                IconButton(onClick = { PlayerManager.previous() }) {
                    Icon(Icons.Rounded.SkipPrevious, contentDescription = "上一章", tint = Color.White, modifier = Modifier.size(28.dp))
                }
                IconButton(onClick = { PlayerManager.skip(-skipBack.toDouble()) }) {
                    Icon(
                        imageVector = if (skipBack >= 30) Icons.Rounded.Replay30 else Icons.Rounded.Replay10,
                        contentDescription = "快退 ${skipBack} 秒",
                        tint = Color.White,
                        modifier = Modifier.size(32.dp)
                    )
                }
                Box(
                    modifier = Modifier
                        .size(72.dp)
                        .clip(CircleShape)
                        .background(Color.White)
                        .clickable { PlayerManager.togglePlay() },
                    contentAlignment = Alignment.Center
                ) {
                    if (player.isBuffering) {
                        CircularProgressIndicator(color = OrangeColors.DarkCanvas, strokeWidth = 2.5.dp, modifier = Modifier.size(28.dp))
                    } else {
                        Icon(
                            imageVector = if (player.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                            contentDescription = if (player.isPlaying) "暂停" else "播放",
                            tint = OrangeColors.DarkCanvas,
                            modifier = Modifier.size(36.dp)
                        )
                    }
                }
                IconButton(onClick = { PlayerManager.skip(skipForward.toDouble()) }) {
                    Icon(
                        imageVector = if (skipForward >= 30) Icons.Rounded.Forward30 else Icons.Rounded.Forward10,
                        contentDescription = "快进 ${skipForward} 秒",
                        tint = Color.White,
                        modifier = Modifier.size(32.dp)
                    )
                }
                IconButton(onClick = { PlayerManager.next() }) {
                    Icon(Icons.Rounded.SkipNext, contentDescription = "下一章", tint = Color.White, modifier = Modifier.size(28.dp))
                }
            }

            Spacer(Modifier.height(20.dp))

            // Bottom glass dock
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 24.dp)
                    .clip(RoundedCornerShape(22.dp))
                    .background(Color.White.copy(alpha = 0.08f))
                    .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(22.dp))
                    .padding(vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    DockItem(Icons.Rounded.Speed, rateLabel(player.rate), active = abs(player.rate - 1.0f) > 0.01f) {
                        showRateMenu = true
                    }
                    DropdownMenu(expanded = showRateMenu, onDismissRequest = { showRateMenu = false }) {
                        RATES.forEach { r ->
                            DropdownMenuItem(
                                text = { Text(rateLabel(r)) },
                                trailingIcon = {
                                    if (abs(player.rate - r) < 0.01f) Icon(Icons.Rounded.Check, contentDescription = null, tint = OrangeColors.Accent)
                                },
                                onClick = { PlayerManager.setRate(r); showRateMenu = false }
                            )
                        }
                    }
                }
                Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    DockItem(Icons.Rounded.Bedtime, sleepLabel, active = player.sleepActive) { showSleep = true }
                }
                Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    val count = player.bookmarks.size
                    DockItem(Icons.Rounded.BookmarkBorder, if (count > 0) "书签 $count" else "书签", active = false) { showBookmarks = true }
                }
                Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    DockItem(Icons.AutoMirrored.Rounded.FormatListBulleted, "章节", active = false) { showChapters = true }
                }
            }
        }
    }

    if (showSleep) SleepTimerSheet(onDismiss = { showSleep = false })
    if (showBookmarks) BookmarkManagerSheet(bookId = book.id, onDismiss = { showBookmarks = false })
    if (showChapters) PlayerChapterSheet(onDismiss = { showChapters = false })
}

@Composable
private fun ModeChip(title: String, selected: Boolean, onClick: () -> Unit) {
    Text(
        text = title,
        color = if (selected) Color.White else Color.White.copy(alpha = 0.58f),
        fontSize = 11.sp,
        fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
        modifier = Modifier
            .clip(CircleShape)
            .background(if (selected) Color.White.copy(alpha = 0.18f) else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 4.dp)
    )
}

@Composable
private fun GlassCircleButton(icon: ImageVector, tint: Color, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .size(38.dp)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.11f))
            .border(0.75.dp, Color.White.copy(alpha = 0.15f), CircleShape)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(19.dp))
    }
}

@Composable
private fun DockItem(icon: ImageVector, title: String, active: Boolean, onClick: () -> Unit) {
    val color = if (active) OrangeColors.Accent else Color.White.copy(alpha = 0.78f)
    Column(
        modifier = Modifier
            .clickable(onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 2.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Icon(icon, contentDescription = title, tint = color, modifier = Modifier.size(20.dp))
        Text(title, color = color, fontSize = 11.sp, fontWeight = if (active) FontWeight.Bold else FontWeight.Normal, maxLines = 1)
    }
}

/**
 * 网易云风格黑胶唱片（与 iOS VinylCover 精确比例一致：暂停时唱臂抬离 -34°，播放时 0° 落针并平滑旋转）
 */
@Composable
fun VinylCover(
    coverUrl: String?,
    playing: Boolean,
    discSize: Dp = 250.dp
) {
    val ringSize = discSize + 24.dp
    val pivotClearance = 56.dp

    var angle by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(playing) {
        if (!playing) return@LaunchedEffect
        var lastNanos = 0L
        while (true) {
            withFrameNanos { frameTime ->
                if (lastNanos != 0L) {
                    val dt = (frameTime - lastNanos) / 1_000_000_000f
                    angle = (angle + dt * 26f) % 360f
                }
                lastNanos = frameTime
            }
        }
    }

    val armRotation by animateFloatAsState(
        targetValue = if (playing) 0f else -34f,
        animationSpec = spring(dampingRatio = 0.80f, stiffness = Spring.StiffnessLow),
        label = "tonearm"
    )

    Box(
        modifier = Modifier
            .width(ringSize)
            .height(ringSize + pivotClearance),
        contentAlignment = Alignment.TopCenter
    ) {
        // Disc + outer halo ring
        Box(
            modifier = Modifier
                .padding(top = pivotClearance)
                .size(ringSize)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.08f))
                .border(1.dp, Color.White.copy(alpha = 0.11f), CircleShape),
            contentAlignment = Alignment.Center
        ) {
            Box(
                modifier = Modifier
                    .size(discSize)
                    .rotate(angle),
                contentAlignment = Alignment.Center
            ) {
                Canvas(modifier = Modifier.fillMaxSize()) {
                    val r = size.minDimension / 2f
                    val c = Offset(size.width / 2f, size.height / 2f)
                    drawCircle(
                        brush = Brush.radialGradient(
                            colors = listOf(Color(0xFF1F1F1F), Color(0xFF060606), Color(0xFF161616), Color(0xFF040404)),
                            center = c,
                            radius = r
                        ),
                        radius = r,
                        center = c
                    )
                    for (i in 0 until 12) {
                        val grooveR = r - 6.dp.toPx() - i * 3.6.dp.toPx()
                        if (grooveR > r * 0.67f) {
                            drawCircle(
                                color = Color.White.copy(alpha = if (i % 2 == 0) 0.06f else 0.025f),
                                radius = grooveR,
                                center = c,
                                style = Stroke(width = 0.75.dp.toPx())
                            )
                        }
                    }
                    drawCircle(
                        brush = Brush.sweepGradient(
                            colors = listOf(
                                Color.Transparent,
                                Color.White.copy(alpha = 0.16f),
                                Color.Transparent,
                                Color.Transparent,
                                Color.White.copy(alpha = 0.12f),
                                Color.Transparent
                            ),
                            center = c
                        ),
                        radius = r,
                        center = c
                    )
                }
                Box(
                    modifier = Modifier
                        .size(discSize * 0.67f)
                        .clip(CircleShape)
                        .background(Color(0xFF1A1A1A))
                        .border(3.dp, Color.Black.copy(alpha = 0.7f), CircleShape)
                ) {
                    if (!coverUrl.isNullOrBlank()) {
                        AsyncImage(
                            model = coverUrl,
                            contentDescription = null,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.fillMaxSize()
                        )
                    }
                }
            }
        }

        // Tonearm
        Canvas(
            modifier = Modifier
                .width(150.dp)
                .height(154.dp)
                .graphicsLayer {
                    transformOrigin = TransformOrigin(0.5f, 11f / 154f)
                    rotationZ = armRotation
                }
        ) {
            val midX = size.width / 2f
            val pivot = Offset(midX, 11.dp.toPx())
            val knee = Offset(midX + 15.dp.toPx(), size.height * 0.56f)
            val tip = Offset(midX + 54.dp.toPx(), size.height * 0.87f)

            val path = Path().apply {
                moveTo(pivot.x, pivot.y)
                quadraticTo(midX + 5.dp.toPx(), size.height * 0.34f, knee.x, knee.y)
                lineTo(tip.x, tip.y)
            }
            drawPath(
                path = path,
                color = Color.White.copy(alpha = 0.96f),
                style = Stroke(width = 5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
            )
            // Stylus head
            drawCircle(color = Color.White, radius = 7.dp.toPx(), center = tip)
            // Top pivot hub
            drawCircle(color = Color.White, radius = 11.dp.toPx(), center = pivot)
            drawCircle(color = Color(0xFFC7C7C7), radius = 4.dp.toPx(), center = pivot)
        }
    }
}

@Composable
fun AudiobookScrubber(
    currentTime: Double,
    bufferedTime: Double,
    duration: Double,
    bookmarkPositions: List<Double>,
    scrubValue: Double?,
    onScrubChange: (Double) -> Unit,
    onCommit: (Double) -> Unit
) {
    val safeDuration = max(duration, 1.0)
    val displayValue = scrubValue ?: currentTime
    val progressRatio = min(1f, max(0f, (displayValue / safeDuration).toFloat()))
    val bufferRatio = min(1f, max(0f, (bufferedTime / safeDuration).toFloat()))

    var widthPx by remember { mutableFloatStateOf(1f) }
    var dragging by remember { mutableStateOf(false) }
    var lastTarget by remember { mutableDoubleStateOf(currentTime) }

    val barHeight = if (dragging) 10.dp else 7.dp

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(26.dp)
            .onSizeChanged { widthPx = max(1f, it.width.toFloat()) }
            .pointerInput(safeDuration) {
                detectTapGestures { offset ->
                    val ratio = min(1f, max(0f, offset.x / widthPx))
                    onCommit(ratio * safeDuration)
                }
            }
            .pointerInput(safeDuration) {
                detectHorizontalDragGestures(
                    onDragStart = { offset ->
                        dragging = true
                        val ratio = min(1f, max(0f, offset.x / widthPx))
                        lastTarget = ratio * safeDuration
                        onScrubChange(lastTarget)
                    },
                    onHorizontalDrag = { change, _ ->
                        val ratio = min(1f, max(0f, change.position.x / widthPx))
                        lastTarget = ratio * safeDuration
                        onScrubChange(lastTarget)
                    },
                    onDragEnd = {
                        dragging = false
                        onCommit(lastTarget)
                    },
                    onDragCancel = {
                        dragging = false
                    }
                )
            },
        contentAlignment = Alignment.CenterStart
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(barHeight)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.18f))
        )
        Box(
            modifier = Modifier
                .fillMaxWidth(bufferRatio)
                .height(barHeight)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.28f))
        )
        Box(
            modifier = Modifier
                .fillMaxWidth(progressRatio)
                .height(barHeight)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.92f))
        )
        bookmarkPositions.forEach { pos ->
            val r = min(1f, max(0f, (pos / safeDuration).toFloat()))
            Box(
                modifier = Modifier
                    .offset(x = ((widthPx * r) / 3f).dp.coerceAtLeast(0.dp))
                    .width(3.dp)
                    .height(barHeight + 4.dp)
                    .clip(CircleShape)
                    .background(OrangeColors.Accent)
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SleepTimerSheet(onDismiss: () -> Unit) {
    val player by PlayerManager.state.collectAsState()
    val p = LocalOrangePalette.current
    var byEpisodes by remember { mutableStateOf(false) }
    var customMinutes by remember { mutableStateOf("20") }
    var customEpisodes by remember { mutableStateOf("4") }

    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = p.sheetBg) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = DS.Space.page, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("定时关闭", color = p.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.weight(1f))
                if (player.sleepActive) {
                    TextButton(onClick = { PlayerManager.cancelSleep(); onDismiss() }) {
                        Text("取消定时", color = p.danger)
                    }
                }
                TextButton(onClick = onDismiss) { Text("完成", color = OrangeColors.Accent) }
            }

            OrangeSegmentedControl(
                titles = listOf("按时间", "按集数"),
                selectedIndex = if (byEpisodes) 1 else 0,
                onSelect = { byEpisodes = it == 1 }
            )

            val presets = if (byEpisodes) listOf(1 to "播完当前这一集", 2 to "播完 2 集", 3 to "播完 3 集", 4 to "播完 4 集")
            else listOf(15 to "15 分钟后", 30 to "30 分钟后", 45 to "45 分钟后", 60 to "60 分钟后")

            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                presets.chunked(2).forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        row.forEach { (value, label) ->
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(50.dp)
                                    .glassSurface(DS.Radius.button)
                                    .clickable {
                                        if (byEpisodes) PlayerManager.setSleepEpisodes(value)
                                        else PlayerManager.setSleepMinutes(value)
                                        onDismiss()
                                    },
                                contentAlignment = Alignment.Center
                            ) {
                                Text(label, color = p.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Medium)
                            }
                        }
                    }
                }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                DSTextField(
                    value = if (byEpisodes) customEpisodes else customMinutes,
                    onValueChange = { if (byEpisodes) customEpisodes = it else customMinutes = it },
                    placeholder = if (byEpisodes) "自定义集数" else "自定义分钟",
                    keyboardType = KeyboardType.Number,
                    modifier = Modifier.weight(1f)
                )
                DSPrimaryButton(
                    title = "开始",
                    modifier = Modifier.width(96.dp),
                    onClick = {
                        if (byEpisodes) {
                            customEpisodes.toIntOrNull()?.takeIf { it > 0 }?.let {
                                PlayerManager.setSleepEpisodes(it)
                                onDismiss()
                            }
                        } else {
                            customMinutes.toIntOrNull()?.takeIf { it > 0 }?.let {
                                PlayerManager.setSleepMinutes(it)
                                onDismiss()
                            }
                        }
                    }
                )
            }
            Spacer(Modifier.height(10.dp))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
private fun BookmarkManagerSheet(bookId: String, onDismiss: () -> Unit) {
    val player by PlayerManager.state.collectAsState()
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var items by remember { mutableStateOf(player.bookmarks) }
    var loaded by remember { mutableStateOf(false) }
    var newNote by remember { mutableStateOf("") }
    var message by remember { mutableStateOf<String?>(null) }
    var editingItem by remember { mutableStateOf<BookmarkItem?>(null) }
    var editNote by remember { mutableStateOf("") }

    suspend fun load() {
        APIClient.fetch<PageResponse<BookmarkItem>>("/api/bookmarks/books/$bookId", mapOf("page_size" to "100"))?.let {
            items = it.items
            if (PlayerManager.state.value.book?.id == bookId) PlayerManager.setBookmarks(it.items)
        }
        loaded = true
    }
    LaunchedEffect(bookId) { load() }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = p.sheetBg
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .height(540.dp)
                .navigationBarsPadding()
                .padding(horizontal = DS.Space.page),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("书签", color = p.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.weight(1f))
                TextButton(onClick = onDismiss) { Text("完成", color = OrangeColors.Accent) }
            }

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .glassSurface(DS.Radius.card)
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text("在当前位置添加", color = p.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                Text("${player.chapterTitle} · ${formatTime(player.currentTime)}", color = OrangeColors.Accent, fontSize = 12.sp)
                DSTextField(newNote, { newNote = it }, "备注（可选）", icon = Icons.Rounded.Edit)
                DSPrimaryButton("添加书签", icon = Icons.Rounded.Bookmark, onClick = {
                    val chId = player.currentChapterId ?: return@DSPrimaryButton
                    val body = mapOf(
                        "book_id" to bookId,
                        "chapter_id" to chId,
                        "position" to player.currentTime,
                        "note" to newNote.trim()
                    )
                    scope.launch {
                        try {
                            APIClient.raw("POST", "/api/bookmarks", body = body)
                            newNote = ""
                            message = "已添加书签"
                            load()
                        } catch (e: Exception) {
                            message = e.localizedMessage
                        }
                    }
                })
            }

            message?.let { Text(it, color = OrangeColors.Accent, fontSize = 12.sp) }

            Text("这本书的书签（${items.size}）", color = p.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold)

            if (loaded && items.isEmpty()) {
                ErrorBanner("还没有书签")
            } else {
                LazyColumn(modifier = Modifier.weight(1f)) {
                    itemsIndexed(items, key = { _, b -> b.id }) { idx, b ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .combinedClickable(
                                    onClick = {
                                        val ci = player.chapters.indexOfFirst { it.id == b.chapterId }
                                        if (ci >= 0) {
                                            if (ci == player.index) PlayerManager.seekTo(b.position)
                                            else PlayerManager.load(ci, b.position)
                                            onDismiss()
                                        } else {
                                            message = "找不到这个书签所在的章节"
                                        }
                                    },
                                    onLongClick = { editingItem = b; editNote = b.note.orEmpty() }
                                )
                                .padding(vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(30.dp)
                                    .clip(RoundedCornerShape(DS.Radius.coverSm))
                                    .background(OrangeColors.Accent.copy(alpha = 0.15f)),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Rounded.Bookmark, contentDescription = null, tint = OrangeColors.Accent, modifier = Modifier.size(17.dp))
                            }
                            Column(modifier = Modifier.weight(1f)) {
                                Text(b.chapterTitle ?: "章节", color = p.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Medium, maxLines = 1)
                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text(formatTime(b.position), color = OrangeColors.Accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                    if (!b.note.isNullOrBlank()) Text("· ${b.note}", color = p.textSecondary, fontSize = 12.sp, maxLines = 2)
                                }
                            }
                            IconButton(onClick = { editingItem = b; editNote = b.note.orEmpty() }, modifier = Modifier.size(32.dp)) {
                                Icon(Icons.Rounded.Edit, contentDescription = "编辑", tint = p.textSecondary, modifier = Modifier.size(16.dp))
                            }
                            IconButton(onClick = {
                                items = items.filterNot { it.id == b.id }
                                PlayerManager.setBookmarks(items)
                                scope.launch { runCatching { APIClient.raw("DELETE", "/api/bookmarks/${b.id}") } }
                            }, modifier = Modifier.size(32.dp)) {
                                Icon(Icons.Rounded.Delete, contentDescription = "删除", tint = p.danger, modifier = Modifier.size(16.dp))
                            }
                        }
                        if (idx < items.lastIndex) HairlineDivider(42.dp)
                    }
                }
            }
        }
    }

    editingItem?.let { b ->
        AlertDialog(
            onDismissRequest = { editingItem = null },
            title = { Text("编辑备注") },
            text = { DSTextField(editNote, { editNote = it }, "书签备注（可选）") },
            confirmButton = {
                TextButton(onClick = {
                    val note = editNote.trim()
                    editingItem = null
                    scope.launch {
                        runCatching { APIClient.raw("PUT", "/api/bookmarks/${b.id}", body = mapOf("note" to note)) }
                        load()
                    }
                }) { Text("保存", color = OrangeColors.Accent) }
            },
            dismissButton = { TextButton(onClick = { editingItem = null }) { Text("取消") } }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PlayerChapterSheet(onDismiss: () -> Unit) {
    val player by PlayerManager.state.collectAsState()
    val p = LocalOrangePalette.current

    var activeTab by remember { mutableIntStateOf(0) }
    var group by remember { mutableIntStateOf(0) }
    var ascending by remember { mutableStateOf(true) }
    val groupSize = 50

    val extraIdx = remember(player.chapters) { player.chapters.indices.filter { player.chapters[it].isExtra == 1 } }
    val mainIdx = remember(player.chapters) { player.chapters.indices.filter { player.chapters[it].isExtra != 1 } }
    val tabIdx = if (activeTab == 1 && extraIdx.isNotEmpty()) extraIdx else mainIdx
    val groups = remember(tabIdx) { tabIdx.chunked(groupSize) }
    val shown = remember(groups, group, ascending) {
        val g = groups.getOrNull(group).orEmpty()
        if (ascending) g else g.reversed()
    }

    LaunchedEffect(Unit) {
        if (player.index in extraIdx) activeTab = 1
        val curGroups = (if (player.index in extraIdx) extraIdx else mainIdx).chunked(groupSize)
        val gi = curGroups.indexOfFirst { player.index in it }
        if (gi >= 0) group = gi
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = p.sheetBg
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .height(540.dp)
                .navigationBarsPadding(),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = DS.Space.page),
                verticalAlignment = Alignment.CenterVertically
            ) {
                IconButton(onClick = { ascending = !ascending }) {
                    Icon(if (ascending) Icons.Rounded.ArrowDownward else Icons.Rounded.ArrowUpward, contentDescription = "排序", tint = p.textSecondary)
                }
                Text("章节列表", color = p.textPrimary, fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
                TextButton(onClick = onDismiss) { Text("完成", color = OrangeColors.Accent) }
            }

            if (extraIdx.isNotEmpty()) {
                OrangeSegmentedControl(
                    titles = listOf("正文", "番外"),
                    selectedIndex = activeTab,
                    onSelect = { activeTab = it; group = 0 },
                    modifier = Modifier.padding(horizontal = DS.Space.page)
                )
            }

            if (groups.size > 1) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState())
                        .padding(horizontal = DS.Space.page),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    groups.forEachIndexed { gi, g ->
                        DSChip("${gi * groupSize + 1}-${gi * groupSize + g.size}", active = group == gi) { group = gi }
                    }
                }
            }

            LazyColumn(modifier = Modifier.weight(1f)) {
                items(shown, key = { it }) { i ->
                    val ch = player.chapters[i]
                    val current = i == player.index
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                PlayerManager.load(i, 0.0)
                                onDismiss()
                            }
                            .padding(horizontal = DS.Space.page, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Text(
                                text = ch.displayTitle(i + 1),
                                color = if (current) OrangeColors.Accent else p.textPrimary,
                                fontSize = 15.sp,
                                fontWeight = if (current) FontWeight.Bold else FontWeight.Normal,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )
                            ch.duration?.takeIf { it > 0 }?.let { d ->
                                Text(formatTime(d), color = p.textSecondary, fontSize = 12.sp)
                            }
                        }
                        if (current) {
                            Icon(
                                imageVector = if (player.isPlaying) Icons.Rounded.GraphicEq else Icons.Rounded.VolumeUp,
                                contentDescription = null,
                                tint = OrangeColors.Accent,
                                modifier = Modifier.size(18.dp)
                            )
                        }
                    }
                    HairlineDivider(DS.Space.page)
                }
            }
        }
    }
}
