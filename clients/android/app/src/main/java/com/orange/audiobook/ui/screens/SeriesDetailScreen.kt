package com.orange.audiobook.ui.screens

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.Series
import com.orange.audiobook.data.SettingsStore
import com.orange.audiobook.ui.components.CoverView
import com.orange.audiobook.ui.components.ErrorBanner
import com.orange.audiobook.ui.theme.AmbientGlowBackdrop
import com.orange.audiobook.ui.theme.DS
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeColors
import com.orange.audiobook.ui.theme.glassSurface

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SeriesDetailScreen(
    seriesId: String,
    onBack: () -> Unit,
    onOpenBook: (String) -> Unit
) {
    val settings by SettingsStore.state.collectAsState()
    val p = LocalOrangePalette.current
    var series by remember { mutableStateOf<Series?>(null) }
    var loading by remember { mutableStateOf(true) }
    var expanded by remember { mutableStateOf(false) }

    val heroUrl = series?.let { s ->
        APIClient.coverFor(s, width = 600) ?: s.books?.firstOrNull()?.let { APIClient.coverFor(it, width = 600) }
    }

    LaunchedEffect(seriesId) {
        APIClient.loadCached<Series>("/api/v1/series/$seriesId") { series = it }
        loading = false
    }

    AmbientGlowBackdrop(coverUrl = heroUrl) {
        Scaffold(
            containerColor = Color.Transparent,
            topBar = {
                TopAppBar(
                    title = { Text(series?.displayTitle ?: "系列", maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    navigationIcon = {
                        IconButton(onClick = onBack) {
                            Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                        }
                    },
                    colors = TopAppBarDefaults.topAppBarColors(
                        containerColor = Color.Transparent,
                        titleContentColor = p.textPrimary,
                        navigationIconContentColor = p.textPrimary
                    )
                )
            }
        ) { padding ->
            val s = series
            when {
                s != null -> {
                    LazyVerticalGrid(
                        columns = GridCells.Adaptive(minSize = settings.gridMinWidthDp.dp),
                        contentPadding = PaddingValues(
                            start = DS.Space.page,
                            end = DS.Space.page,
                            top = padding.calculateTopPadding() + 8.dp,
                            bottom = 28.dp
                        ),
                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                        verticalArrangement = Arrangement.spacedBy(18.dp),
                        modifier = Modifier.fillMaxSize()
                    ) {
                        item(span = { GridItemSpan(maxLineSpan) }) {
                            Column(
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(12.dp),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                CoverView(
                                    url = heroUrl,
                                    modifier = Modifier.width(172.dp),
                                    corner = DS.Radius.coverLg,
                                    ratio = settings.coverRatio
                                )
                                Text(
                                    text = s.displayTitle,
                                    color = p.textPrimary,
                                    fontSize = 22.sp,
                                    fontWeight = FontWeight.Bold,
                                    textAlign = TextAlign.Center
                                )
                                val credit = listOfNotNull(s.author, s.narrator).filter { it.isNotBlank() }.distinct().joinToString(" · ")
                                if (credit.isNotEmpty()) {
                                    Text(credit, color = p.textSecondary, fontSize = 14.sp)
                                }
                                if (!s.description.isNullOrBlank()) {
                                    Column(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .glassSurface(DS.Radius.card)
                                            .padding(14.dp),
                                        verticalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Text(
                                            text = s.description,
                                            color = p.textSecondary,
                                            fontSize = 14.sp,
                                            maxLines = if (expanded) Int.MAX_VALUE else 3,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        Text(
                                            text = if (expanded) "收起简介" else "展开全部 ›",
                                            color = OrangeColors.Accent,
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            modifier = Modifier.clickable { expanded = !expanded }
                                        )
                                    }
                                }
                            }
                        }
                        items(s.books.orEmpty(), key = { it.id }) { b ->
                            Column(
                                modifier = Modifier.clickable { onOpenBook(b.id) },
                                verticalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                CoverView(
                                    url = APIClient.coverFor(b, width = 300),
                                    badge = if (settings.progressEnabled) b.progressBadge else null,
                                    ratio = settings.coverRatio
                                )
                                Text(
                                    text = b.displayTitle,
                                    color = p.textPrimary,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                        }
                    }
                }
                loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = OrangeColors.Accent)
                }
                else -> Box(Modifier.fillMaxSize().padding(top = padding.calculateTopPadding() + 40.dp)) {
                    ErrorBanner("加载失败，请返回重试")
                }
            }
        }
    }
}
