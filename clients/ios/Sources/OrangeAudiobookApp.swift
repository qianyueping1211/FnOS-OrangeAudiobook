import SwiftUI

@main
struct OrangeAudiobookApp: App {
    @StateObject private var auth = AuthStore()
    @StateObject private var router = TabRouter()
    @StateObject private var settings = SettingsStore.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(auth)
                .environmentObject(router)
                .environmentObject(settings)
                .preferredColorScheme(settings.colorScheme)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var auth: AuthStore

    var body: some View {
        Group {
            if auth.isLoggedIn {
                MainTabView()
            } else {
                LoginView()
            }
        }
        .sheet(item: $auth.gatewayRequest, onDismiss: { auth.finishGateway(false) }) { req in
            GatewayLoginView(base: req.base) { ok in auth.finishGateway(ok) }
        }
    }
}

struct MainTabView: View {
    @ObservedObject private var player = PlayerManager.shared
    @EnvironmentObject private var router: TabRouter
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $router.selection) {
            NavigationStack { HomeView() }
                .tabItem { Label("首页", systemImage: "house.fill") }
                .tag(0)
            NavigationStack { LibraryView() }
                .tabItem { Label("书架", systemImage: "books.vertical.fill") }
                .tag(1)
            NavigationStack { PlaylistsView() }
                .tabItem { Label("书单", systemImage: "music.note.list") }
                .tag(2)
            NavigationStack { MineView() }
                .tabItem { Label("设置", systemImage: "gearshape.fill") }
                .tag(3)
        }
        .sheet(isPresented: $player.showFullPlayer) {
            PlayerView()
        }
        .task { await SettingsStore.shared.load() }
        // 回到前台时重新读取账号设置，网页端改过的开关（如在线书籍）这边马上同步
        .onChange(of: scenePhase) { phase in
            if phase == .active { Task { await SettingsStore.shared.load() } }
        }
    }
}
