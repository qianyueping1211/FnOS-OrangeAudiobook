package com.orange.audiobook.ui.theme

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material.icons.rounded.VisibilityOff
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage

/**
 * 橙子听书跨端统一设计规范（完全对齐 docs/design-system.md 与 iOS DesignSystem.swift）
 */
object DS {
    object Space {
        val xs = 4.dp
        val sm = 8.dp
        val md = 12.dp
        val grid = 14.dp
        val page = 16.dp
        val section = 24.dp
        val playerPage = 24.dp
    }

    object Radius {
        val coverSm = 8.dp
        val coverMd = 12.dp
        val coverLg = 16.dp
        val coverXl = 20.dp
        val input = 12.dp
        val button = 14.dp
        val card = 16.dp
        val floating = 18.dp
    }

    object Height {
        val input = 48.dp
        val search = 40.dp
        val chip = 32.dp
        val tag = 22.dp
        val segment = 36.dp
        val button = 48.dp
    }
}

object OrangeColors {
    val Accent = Color(0xFFFF7A1A)
    val DarkCanvas = Color(0xFF0D0E12)
    val LightCanvas = Color(0xFFF2F2F7)
    val DarkSheet = Color(0xFF14161C)
    val LightSheet = Color(0xFFF2F2F7)
    val DarkTextPrimary = Color(0xFFF7F8FA)
    val DarkTextSecondary = Color(0xFF9A9FA8)
    val LightTextPrimary = Color(0xFF1C1C1E)
    val LightTextSecondary = Color(0xFF6C6C70)
    val DarkSuccess = Color(0xFF34C759)
    val LightSuccess = Color(0xFF28A745)
    val DarkDanger = Color(0xFFFF453A)
    val LightDanger = Color(0xFFFF3B30)
}

data class OrangePalette(
    val isDark: Boolean,
    val accent: Color = OrangeColors.Accent,
    val accentSoft: Color = OrangeColors.Accent.copy(alpha = if (isDark) 0.16f else 0.14f),
    val canvas: Color = if (isDark) OrangeColors.DarkCanvas else OrangeColors.LightCanvas,
    val sheetBg: Color = if (isDark) OrangeColors.DarkSheet else OrangeColors.LightSheet,
    val surface: Color = if (isDark) Color.White.copy(alpha = 0.055f) else Color.White,
    val surfaceElevated: Color = if (isDark) Color(0xFF1A1C23) else Color.White,
    val stroke: Color = if (isDark) Color.White.copy(alpha = 0.075f) else Color.Black.copy(alpha = 0.06f),
    val divider: Color = if (isDark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.08f),
    val textPrimary: Color = if (isDark) OrangeColors.DarkTextPrimary else OrangeColors.LightTextPrimary,
    val textSecondary: Color = if (isDark) OrangeColors.DarkTextSecondary else OrangeColors.LightTextSecondary,
    val success: Color = if (isDark) OrangeColors.DarkSuccess else OrangeColors.LightSuccess,
    val danger: Color = if (isDark) OrangeColors.DarkDanger else OrangeColors.LightDanger
)

val LocalOrangePalette = compositionLocalOf { OrangePalette(isDark = true) }

@Composable
fun OrangeAudiobookTheme(
    themeMode: String = "system",
    content: @Composable () -> Unit
) {
    val isDark = when (themeMode) {
        "dark" -> true
        "light" -> false
        else -> isSystemInDarkTheme()
    }
    val palette = remember(isDark) { OrangePalette(isDark) }
    val colorScheme = if (isDark) {
        darkColorScheme(
            primary = OrangeColors.Accent,
            onPrimary = Color.White,
            background = OrangeColors.DarkCanvas,
            onBackground = OrangeColors.DarkTextPrimary,
            surface = Color(0xFF16181F),
            onSurface = OrangeColors.DarkTextPrimary,
            surfaceVariant = Color(0xFF1F222B),
            onSurfaceVariant = OrangeColors.DarkTextSecondary,
            error = OrangeColors.DarkDanger
        )
    } else {
        lightColorScheme(
            primary = OrangeColors.Accent,
            onPrimary = Color.White,
            background = OrangeColors.LightCanvas,
            onBackground = OrangeColors.LightTextPrimary,
            surface = Color.White,
            onSurface = OrangeColors.LightTextPrimary,
            surfaceVariant = Color(0xFFE9E9EE),
            onSurfaceVariant = OrangeColors.LightTextSecondary,
            error = OrangeColors.LightDanger
        )
    }
    CompositionLocalProvider(LocalOrangePalette provides palette) {
        MaterialTheme(colorScheme = colorScheme, content = content)
    }
}

@Composable
fun Modifier.glassSurface(cornerRadius: Dp = DS.Radius.card): Modifier {
    val p = LocalOrangePalette.current
    val shape = RoundedCornerShape(cornerRadius)
    return this
        .clip(shape)
        .background(p.surface, shape)
        .border(0.75.dp, p.stroke, shape)
}

@Composable
fun PageBackdrop(
    modifier: Modifier = Modifier,
    warmGlow: Boolean = false,
    content: @Composable BoxScope.() -> Unit
) {
    val p = LocalOrangePalette.current
    Box(
        modifier = modifier
            .fillMaxSize()
            .background(p.canvas)
    ) {
        if (warmGlow && p.isDark) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(340.dp)
                    .background(
                        Brush.radialGradient(
                            colors = listOf(OrangeColors.Accent.copy(alpha = 0.22f), Color.Transparent)
                        )
                    )
            )
        }
        content()
    }
}

/**
 * 封面模糊流光背景（防白色封面发灰规则）
 */
@Composable
fun AmbientGlowBackdrop(
    coverUrl: String?,
    alwaysImmersiveDark: Boolean = false,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit
) {
    val p = LocalOrangePalette.current
    val dark = alwaysImmersiveDark || p.isDark
    val base = if (dark) OrangeColors.DarkCanvas else OrangeColors.LightCanvas
    Box(
        modifier = modifier
            .fillMaxSize()
            .background(base)
    ) {
        if (!coverUrl.isNullOrBlank()) {
            AsyncImage(
                model = coverUrl,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(420.dp)
                    .blur(64.dp)
                    .alpha(if (dark) 0.32f else 0.18f)
            )
        }
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(
                    Brush.verticalGradient(
                        colorStops = arrayOf(
                            0.0f to base.copy(alpha = if (dark) 0.35f else 0.45f),
                            0.42f to base.copy(alpha = if (dark) 0.80f else 0.88f),
                            0.72f to base,
                            1.0f to base
                        )
                    )
                )
        )
        content()
    }
}

@Composable
fun HairlineDivider(leading: Dp = 0.dp) {
    val p = LocalOrangePalette.current
    HorizontalDivider(
        modifier = Modifier.padding(start = leading),
        thickness = 0.5.dp,
        color = p.divider
    )
}

@Composable
fun DSTextField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    isPassword: Boolean = false,
    keyboardType: KeyboardType = KeyboardType.Text,
    imeAction: ImeAction = ImeAction.Done,
    onImeAction: () -> Unit = {}
) {
    val p = LocalOrangePalette.current
    var showPassword by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(DS.Radius.input)

    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(DS.Height.input)
            .clip(shape)
            .background(p.surface, shape)
            .border(0.75.dp, p.stroke, shape)
            .padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (icon != null) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = p.textSecondary,
                modifier = Modifier.size(18.dp)
            )
            Spacer(Modifier.width(10.dp))
        }
        Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
            if (value.isEmpty()) {
                Text(
                    text = placeholder,
                    color = p.textSecondary.copy(alpha = 0.7f),
                    fontSize = 16.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                singleLine = true,
                textStyle = TextStyle(color = p.textPrimary, fontSize = 16.sp),
                cursorBrush = SolidColor(p.accent),
                visualTransformation = if (isPassword && !showPassword) PasswordVisualTransformation() else VisualTransformation.None,
                keyboardOptions = KeyboardOptions(
                    keyboardType = if (isPassword) KeyboardType.Password else keyboardType,
                    imeAction = imeAction
                ),
                keyboardActions = KeyboardActions(
                    onDone = { onImeAction() },
                    onGo = { onImeAction() },
                    onSearch = { onImeAction() },
                    onNext = { onImeAction() }
                ),
                modifier = Modifier.fillMaxWidth()
            )
        }
        if (isPassword) {
            IconButton(
                onClick = { showPassword = !showPassword },
                modifier = Modifier.size(32.dp)
            ) {
                Icon(
                    imageVector = if (showPassword) Icons.Rounded.VisibilityOff else Icons.Rounded.Visibility,
                    contentDescription = if (showPassword) "隐藏密码" else "显示密码",
                    tint = p.textSecondary,
                    modifier = Modifier.size(18.dp)
                )
            }
        }
    }
}

@Composable
fun DSSearchField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier
) {
    val p = LocalOrangePalette.current
    val shape = RoundedCornerShape(DS.Radius.input)
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(DS.Height.search)
            .clip(shape)
            .background(p.surface, shape)
            .border(0.75.dp, p.stroke, shape)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(
            imageVector = Icons.Rounded.Search,
            contentDescription = null,
            tint = p.textSecondary,
            modifier = Modifier.size(18.dp)
        )
        Spacer(Modifier.width(8.dp))
        Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
            if (value.isEmpty()) {
                Text(
                    text = placeholder,
                    color = p.textSecondary.copy(alpha = 0.7f),
                    fontSize = 15.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                singleLine = true,
                textStyle = TextStyle(color = p.textPrimary, fontSize = 15.sp),
                cursorBrush = SolidColor(p.accent),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                modifier = Modifier.fillMaxWidth()
            )
        }
        if (value.isNotEmpty()) {
            Icon(
                imageVector = Icons.Rounded.Cancel,
                contentDescription = "清空",
                tint = p.textSecondary,
                modifier = Modifier
                    .size(18.dp)
                    .clickable { onValueChange("") }
            )
        }
    }
}

@Composable
fun DSChip(
    title: String,
    active: Boolean,
    showChevron: Boolean = false,
    onClick: () -> Unit
) {
    val p = LocalOrangePalette.current
    val bg = if (active) p.accent else p.surface
    val fg = if (active) Color.White else p.textPrimary
    Row(
        modifier = Modifier
            .height(DS.Height.chip)
            .clip(CircleShape)
            .background(bg, CircleShape)
            .border(if (active) 0.dp else 0.75.dp, if (active) Color.Transparent else p.stroke, CircleShape)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(
            text = title,
            color = fg,
            fontSize = 13.sp,
            fontWeight = if (active) FontWeight.Bold else FontWeight.Medium,
            maxLines = 1
        )
        if (showChevron) {
            Icon(
                imageVector = Icons.Rounded.KeyboardArrowDown,
                contentDescription = null,
                tint = fg,
                modifier = Modifier.size(15.dp)
            )
        }
    }
}

@Composable
fun DSTag(
    title: String,
    color: Color = OrangeColors.Accent
) {
    Box(
        modifier = Modifier
            .height(DS.Height.tag)
            .clip(CircleShape)
            .background(color.copy(alpha = 0.16f), CircleShape)
            .padding(horizontal = 8.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = title,
            color = color,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1
        )
    }
}

@Composable
fun OrangeSegmentedControl(
    titles: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier
) {
    val p = LocalOrangePalette.current
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(DS.Height.segment)
            .clip(CircleShape)
            .background(p.surface, CircleShape)
            .border(0.75.dp, p.stroke, CircleShape)
            .padding(3.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        titles.forEachIndexed { idx, title ->
            val selected = idx == selectedIndex
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxSize()
                    .clip(CircleShape)
                    .background(if (selected) p.accent else Color.Transparent, CircleShape)
                    .clickable { onSelect(idx) },
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = title,
                    color = if (selected) Color.White else p.textSecondary,
                    fontSize = 13.sp,
                    fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

@Composable
fun DSPrimaryButton(
    title: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    loading: Boolean = false,
    enabled: Boolean = true
) {
    val p = LocalOrangePalette.current
    Button(
        onClick = onClick,
        enabled = enabled && !loading,
        shape = RoundedCornerShape(DS.Radius.button),
        colors = ButtonDefaults.buttonColors(
            containerColor = p.accent,
            contentColor = Color.White,
            disabledContainerColor = p.accent.copy(alpha = 0.4f),
            disabledContentColor = Color.White.copy(alpha = 0.7f)
        ),
        contentPadding = PaddingValues(horizontal = 16.dp),
        modifier = modifier
            .fillMaxWidth()
            .height(DS.Height.button)
    ) {
        if (loading) {
            CircularProgressIndicator(
                color = Color.White,
                strokeWidth = 2.dp,
                modifier = Modifier.size(18.dp)
            )
            Spacer(Modifier.width(8.dp))
        } else if (icon != null) {
            Icon(icon, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(6.dp))
        }
        Text(
            text = title,
            fontSize = 15.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
fun DSSecondaryButton(
    title: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    enabled: Boolean = true
) {
    val p = LocalOrangePalette.current
    OutlinedButton(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(DS.Radius.button),
        border = BorderStroke(0.75.dp, p.stroke),
        colors = ButtonDefaults.outlinedButtonColors(
            containerColor = p.surface,
            contentColor = p.textPrimary
        ),
        contentPadding = PaddingValues(horizontal = 16.dp),
        modifier = modifier
            .fillMaxWidth()
            .height(DS.Height.button)
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(6.dp))
        }
        Text(
            text = title,
            fontSize = 15.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}
