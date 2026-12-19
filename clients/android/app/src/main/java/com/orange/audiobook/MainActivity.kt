package com.orange.audiobook

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.LibraryBooks
import androidx.compose.material.icons.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.orange.audiobook.data.AuthStore
import com.orange.audiobook.data.SettingsStore
import com.orange.audiobook.player.PlayerManager
import com.orange.audiobook.ui.components.MiniPlayerBar
import com.orange.audiobook.ui.screens.BookDetailScreen
import com.orange.audiobook.ui.screens.BookmarkBooksScreen
import com.orange.audiobook.ui.screens.BookmarkListScreen
import com.orange.audiobook.ui.screens.FavoritesScreen
import com.orange.audiobook.ui.screens.GatewayLoginDialog
import com.orange.audiobook.ui.screens.HistoryScreen
import com.orange.audiobook.ui.screens.HomeScreen
import com.orange.audiobook.ui.screens.LibraryScreen
import com.orange.audiobook.ui.screens.LoginScreen
import com.orange.audiobook.ui.screens.MineScreen
import com.orange.audiobook.ui.screens.PersonalizationScreen
import com.orange.audiobook.ui.screens.PlayerScreen
import com.orange.audiobook.ui.screens.PlaylistDetailScreen
import com.orange.audiobook.ui.screens.PlaylistsScreen
import com.orange.audiobook.ui.screens.SeriesDetailScreen
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeAudiobookTheme
import com.orange.audiobook.ui.theme.OrangeColors
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    private val notifPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                notifPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
        setContent {
            val settings by SettingsStore.state.collectAsState()
            OrangeAudiobookTheme(themeMode = settings.theme) {
                RootApp()
            }
        }
    }
}

private data class BottomTab(val route: String, val label: String, val icon: ImageVector)

private val TABS = listOf(
    BottomTab("home", "首页", Icons.Rounded.Home),
    BottomTab("library", "书架", Icons.Rounded.LibraryBooks),
    BottomTab("playlists", "书单", Icons.Rounded.QueueMusic),
    BottomTab("mine", "设置", Icons.Rounded.Settings)
)

@Composable
fun RootApp() {
    val auth by AuthStore.state.collectAsState()

    Box(modifier = Modifier.fillMaxSize()) {
        if (auth.isLoggedIn) {
            MainTabApp()
        } else {
            LoginScreen()
        }

        auth.gatewayRequest?.let { req ->
            GatewayLoginDialog(base = req.base) { ok ->
                AuthStore.finishGateway(ok)
            }
        }
    }
}

@Composable
fun MainTabApp() {
    val navController = rememberNavController()
    val player by PlayerManager.state.collectAsState()
    val p = LocalOrangePalette.current
    val navBackStackEntry by navController.currentBackStackEntryAsState()
    val currentRoute = navBackStackEntry?.destination?.route

    val lifecycleOwner = LocalLifecycleOwner.current
    LaunchedEffect(Unit) { SettingsStore.load() }
    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) {
                CoroutineScope(Dispatchers.Main).launch {
                    AuthStore.selectBestRoute()
                    SettingsStore.load()
                }
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    fun switchTab(index: Int) {
        val route = TABS.getOrNull(index)?.route ?: return
        navController.navigate(route) {
            popUpTo(navController.graph.findStartDestination().id) { saveState = true }
            launchSingleTop = true
            restoreState = true
        }
    }

    val showBottomBar = currentRoute in TABS.map { it.route }

    Box(modifier = Modifier.fillMaxSize()) {
        Scaffold(
            containerColor = p.canvas,
            bottomBar = {
                Column(modifier = Modifier.background(Color.Transparent)) {
                    MiniPlayerBar()
                    if (showBottomBar) {
                        NavigationBar(
                            containerColor = p.surfaceElevated.copy(alpha = 0.96f),
                            tonalElevation = 0.dp
                        ) {
                            TABS.forEachIndexed { idx, tab ->
                                val selected = currentRoute == tab.route
                                NavigationBarItem(
                                    selected = selected,
                                    onClick = { switchTab(idx) },
                                    icon = { Icon(tab.icon, contentDescription = tab.label) },
                                    label = { Text(tab.label) },
                                    colors = NavigationBarItemDefaults.colors(
                                        selectedIconColor = OrangeColors.Accent,
                                        selectedTextColor = OrangeColors.Accent,
                                        unselectedIconColor = p.textSecondary,
                                        unselectedTextColor = p.textSecondary,
                                        indicatorColor = OrangeColors.Accent.copy(alpha = 0.14f)
                                    )
                                )
                            }
                        }
                    }
                }
            }
        ) { innerPadding ->
            NavHost(
                navController = navController,
                startDestination = "home",
                modifier = Modifier
                    .fillMaxSize()
                    .padding(bottom = innerPadding.calculateBottomPadding())
            ) {
                composable("home") {
                    HomeScreen(
                        onOpenBook = { navController.navigate("book/$it") },
                        onOpenPlaylist = { navController.navigate("playlist/$it") },
                        onOpenSeries = { navController.navigate("series/$it") },
                        onOpenFavorites = { navController.navigate("favorites") },
                        onOpenHistory = { navController.navigate("history") },
                        onSwitchTab = { switchTab(it) }
                    )
                }
                composable("library") {
                    LibraryScreen(
                        onOpenBook = { navController.navigate("book/$it") },
                        onOpenSeries = { navController.navigate("series/$it") }
                    )
                }
                composable("playlists") {
                    PlaylistsScreen(onOpenPlaylist = { navController.navigate("playlist/$it") })
                }
                composable("mine") {
                    MineScreen(
                        onOpenHistory = { navController.navigate("history") },
                        onOpenBookmarks = { navController.navigate("bookmarks") },
                        onOpenFavorites = { navController.navigate("favorites") },
                        onOpenPersonalization = { navController.navigate("personalization") }
                    )
                }
                composable(
                    route = "book/{id}",
                    arguments = listOf(navArgument("id") { type = NavType.StringType })
                ) { entry ->
                    val id = entry.arguments?.getString("id").orEmpty()
                    BookDetailScreen(bookId = id, onBack = { navController.popBackStack() })
                }
                composable(
                    route = "playlist/{id}",
                    arguments = listOf(navArgument("id") { type = NavType.StringType })
                ) { entry ->
                    val id = entry.arguments?.getString("id").orEmpty()
                    PlaylistDetailScreen(
                        playlistId = id,
                        onBack = { navController.popBackStack() },
                        onOpenBook = { navController.navigate("book/$it") },
                        onOpenSeries = { navController.navigate("series/$it") }
                    )
                }
                composable(
                    route = "series/{id}",
                    arguments = listOf(navArgument("id") { type = NavType.StringType })
                ) { entry ->
                    val id = entry.arguments?.getString("id").orEmpty()
                    SeriesDetailScreen(
                        seriesId = id,
                        onBack = { navController.popBackStack() },
                        onOpenBook = { navController.navigate("book/$it") }
                    )
                }
                composable("favorites") {
                    FavoritesScreen(
                        onBack = { navController.popBackStack() },
                        onOpenBook = { navController.navigate("book/$it") }
                    )
                }
                composable("history") {
                    HistoryScreen(
                        onBack = { navController.popBackStack() },
                        onOpenBook = { navController.navigate("book/$it") }
                    )
                }
                composable("bookmarks") {
                    BookmarkBooksScreen(
                        onBack = { navController.popBackStack() },
                        onOpenBookBookmarks = { bookId, title ->
                            navController.navigate("bookmarks/$bookId/${Uri.encode(title)}")
                        }
                    )
                }
                composable(
                    route = "bookmarks/{id}/{title}",
                    arguments = listOf(
                        navArgument("id") { type = NavType.StringType },
                        navArgument("title") { type = NavType.StringType }
                    )
                ) { entry ->
                    val id = entry.arguments?.getString("id").orEmpty()
                    val title = Uri.decode(entry.arguments?.getString("title").orEmpty())
                    BookmarkListScreen(bookId = id, title = title, onBack = { navController.popBackStack() })
                }
                composable("personalization") {
                    PersonalizationScreen(onBack = { navController.popBackStack() })
                }
            }
        }

        // Full-screen immersive player modal
        AnimatedVisibility(
            visible = player.showFullPlayer && player.book != null,
            enter = slideInVertically(initialOffsetY = { it }),
            exit = slideOutVertically(targetOffsetY = { it })
        ) {
            BackHandler { PlayerManager.setShowFullPlayer(false) }
            PlayerScreen(onDismiss = { PlayerManager.setShowFullPlayer(false) })
        }
    }
}
