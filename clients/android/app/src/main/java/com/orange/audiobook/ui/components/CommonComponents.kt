package com.orange.audiobook.ui.components

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Book
import androidx.compose.material.icons.rounded.Cloud
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.QueueMusic
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.Book
import com.orange.audiobook.player.PlayerManager
import com.orange.audiobook.ui.theme.DS
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeColors
import kotlin.math.max
import kotlin.math.min

@Composable
fun CoverView(
    url: String?,
    modifier: Modifier = Modifier,
    corner: Dp = DS.Radius.coverMd,
    badge: String? = null,
    online: Boolean = false,
    ratio: Float = 1f
) {
    val p = LocalOrangePalette.current
    val shape = RoundedCornerShape(corner)
    Box(
        modifier = modifier
            .aspectRatio(ratio)
            .clip(shape)
            .background(if (p.isDark) Color(0xFF1D2029) else Color(0xFFE3E4EA), shape)
            .border(0.75.dp, Color.White.copy(alpha = 0.12f), shape)
    ) {
        if (!url.isNullOrBlank()) {
            AsyncImage(
                model = url,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
        } else {
            Icon(
                imageVector = Icons.Rounded.Book,
                contentDescription = null,
                tint = p.textSecondary.copy(alpha = 0.45f),
                modifier = Modifier
                    .size(28.dp)
                    .align(Alignment.Center)
            )
        }

        if (badge != null) {
            Box(
                modifier = Modifier
                    .align(Alignment.BottomStart)
                    .padding(7.dp)
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.60f), CircleShape)
                    .border(0.5.dp, Color.White.copy(alpha = 0.16f), CircleShape)
                    .padding(horizontal = 7.dp, vertical = 2.dp)
            ) {
                Text(
                    text = badge,
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1
                )
            }
        }

        if (online) {
            Row(
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(7.dp)
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.54f), CircleShape)
                    .border(0.5.dp, Color.White.copy(alpha = 0.16f), CircleShape)
                    .padding(horizontal = 7.dp, vertical = 2.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                Icon(
                    imageVector = Icons.Rounded.Cloud,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(11.dp)
                )
                Text(
                    text = "在线",
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.SemiBold
                )
            }
        }
    }
}

/**
 * 书单四宫格拼图封面（4 本及以上显示 2x2 拼图，否则单张封面）
 */
@Composable
fun PlaylistCollageCover(
    urls: List<String?>,
    modifier: Modifier = Modifier,
    corner: Dp = DS.Radius.coverMd
) {
    val p = LocalOrangePalette.current
    val shape = RoundedCornerShape(corner)
    val valid = urls.filterNotNull().filter { it.isNotBlank() }

    Box(
        modifier = modifier
            .aspectRatio(1f)
            .clip(shape)
            .background(if (p.isDark) Color(0xFF1D2029) else Color(0xFFE3E4EA), shape)
            .border(0.75.dp, Color.White.copy(alpha = 0.12f), shape)
    ) {
        when {
            valid.size >= 4 -> {
                Column(modifier = Modifier.fillMaxSize()) {
                    Row(modifier = Modifier.weight(1f).fillMaxWidth()) {
                        AsyncImage(
                            model = valid[0], contentDescription = null,
                            contentScale = ContentScale.Crop, modifier = Modifier.weight(1f).fillMaxHeight()
                        )
                        AsyncImage(
                            model = valid[1], contentDescription = null,
                            contentScale = ContentScale.Crop, modifier = Modifier.weight(1f).fillMaxHeight()
                        )
                    }
                    Row(modifier = Modifier.weight(1f).fillMaxWidth()) {
                        AsyncImage(
                            model = valid[2], contentDescription = null,
                            contentScale = ContentScale.Crop, modifier = Modifier.weight(1f).fillMaxHeight()
                        )
                        AsyncImage(
                            model = valid[3], contentDescription = null,
                            contentScale = ContentScale.Crop, modifier = Modifier.weight(1f).fillMaxHeight()
                        )
                    }
                }
            }
            valid.isNotEmpty() -> {
                AsyncImage(
                    model = valid.first(),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize()
                )
            }
            else -> {
                Icon(
                    imageVector = Icons.Rounded.QueueMusic,
                    contentDescription = null,
                    tint = p.accent.copy(alpha = 0.7f),
                    modifier = Modifier
                        .size(36.dp)
                        .align(Alignment.Center)
                )
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun MarqueeTitle(
    text: String,
    color: Color = LocalOrangePalette.current.textPrimary,
    fontSize: Int = 15,
    fontWeight: FontWeight = FontWeight.SemiBold,
    modifier: Modifier = Modifier
) {
    Text(
        text = text,
        color = color,
        fontSize = fontSize.sp,
        fontWeight = fontWeight,
        maxLines = 1,
        modifier = modifier.basicMarquee()
    )
}

@Composable
fun BookCard(
    title: String,
    subtitle: String?,
    coverUrl: String?,
    width: Dp = 132.dp,
    badge: String? = null,
    online: Boolean = false,
    ratio: Float = 1f,
    onClick: () -> Unit
) {
    val p = LocalOrangePalette.current
    Column(
        modifier = Modifier
            .width(width)
            .clickable(onClick = onClick),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        CoverView(
            url = coverUrl,
            modifier = Modifier
                .width(width)
                .height(width / max(ratio, 0.5f)),
            badge = badge,
            online = online,
            ratio = ratio
        )
        MarqueeTitle(text = title, color = p.textPrimary, fontSize = 14)
        if (!subtitle.isNullOrBlank()) {
            Text(
                text = subtitle,
                color = p.textSecondary,
                fontSize = 12.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
fun BookRowContent(book: Book, modifier: Modifier = Modifier) {
    val p = LocalOrangePalette.current
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(DS.Space.md)
    ) {
        CoverView(
            url = APIClient.coverFor(book, width = 200),
            modifier = Modifier.size(56.dp),
            corner = DS.Radius.coverSm
        )
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(3.dp)
        ) {
            Text(
                text = book.displayTitle,
                color = p.textPrimary,
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
            val sub = book.creditText
            if (sub.isNotEmpty()) {
                Text(
                    text = sub,
                    color = p.textSecondary,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

@Composable
fun ErrorBanner(text: String, modifier: Modifier = Modifier) {
    val p = LocalOrangePalette.current
    Box(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = DS.Space.page, vertical = 14.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text,
            color = p.textSecondary,
            fontSize = 14.sp,
            textAlign = TextAlign.Center
        )
    }
}

/**
 * 悬浮毛玻璃迷你播放条：点击展开播放页，左右滑动切章
 */
@Composable
fun MiniPlayerBar(modifier: Modifier = Modifier) {
    val player by PlayerManager.state.collectAsState()
    val book = player.book ?: return
    val p = LocalOrangePalette.current
    var dragDelta by remember { mutableFloatStateOf(0f) }

    val progress = if (player.duration > 0) {
        min(1f, max(0f, (player.currentTime / player.duration).toFloat()))
    } else 0f

    val shape = RoundedCornerShape(DS.Radius.floating)

    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 6.dp)
            .clip(shape)
            .background(p.surfaceElevated.copy(alpha = 0.96f), shape)
            .border(0.75.dp, p.stroke, shape)
            .clickable { PlayerManager.setShowFullPlayer(true) }
            .pointerInput(Unit) {
                detectHorizontalDragGestures(
                    onDragStart = { dragDelta = 0f },
                    onHorizontalDrag = { _, amount -> dragDelta += amount },
                    onDragEnd = {
                        if (dragDelta < -70f) PlayerManager.next()
                        else if (dragDelta > 70f) PlayerManager.previous()
                        dragDelta = 0f
                    }
                )
            }
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(11.dp)
        ) {
            CoverView(
                url = APIClient.coverFor(book, width = 150),
                modifier = Modifier.size(44.dp),
                corner = DS.Radius.coverSm
            )
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                MarqueeTitle(text = player.chapterTitle, color = p.textPrimary, fontSize = 14)
                Text(
                    text = book.displayTitle,
                    color = p.textSecondary,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            IconButton(
                onClick = { PlayerManager.togglePlay() },
                modifier = Modifier.size(36.dp)
            ) {
                if (player.isBuffering) {
                    CircularProgressIndicator(
                        color = OrangeColors.Accent,
                        strokeWidth = 2.dp,
                        modifier = Modifier.size(20.dp)
                    )
                } else {
                    Icon(
                        imageVector = if (player.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                        contentDescription = if (player.isPlaying) "暂停" else "播放",
                        tint = OrangeColors.Accent,
                        modifier = Modifier.size(26.dp)
                    )
                }
            }
            IconButton(
                onClick = { PlayerManager.next() },
                modifier = Modifier.size(34.dp)
            ) {
                Icon(
                    imageVector = Icons.Rounded.SkipNext,
                    contentDescription = "下一章",
                    tint = p.textPrimary,
                    modifier = Modifier.size(22.dp)
                )
            }
        }
        // 底部细进度条
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(2.5.dp)
                .background(if (p.isDark) Color.White.copy(alpha = 0.1f) else Color.Black.copy(alpha = 0.08f))
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth(progress)
                    .fillMaxHeight()
                    .background(OrangeColors.Accent)
            )
        }
    }
}
