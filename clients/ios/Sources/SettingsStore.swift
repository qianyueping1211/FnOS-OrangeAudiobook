import SwiftUI

/// 账号里的个性化设置，和网页端共用同一份（/api/settings）：
/// 在网页或 iOS 任意一边修改，另一边下次打开就会跟着变。
struct HomeLayout: Codable, Equatable {
    var showHero = true
    var showStats = true
    var showRecommended = true
    var showRecent = true
    var showRecentlyAdded = true
    var showCollections = true

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: Keys.self)
        showHero = (try? c.decode(Bool.self, forKey: .showHero)) ?? true
        showStats = (try? c.decode(Bool.self, forKey: .showStats)) ?? true
        showRecommended = (try? c.decode(Bool.self, forKey: .showRecommended)) ?? true
        showRecent = (try? c.decode(Bool.self, forKey: .showRecent)) ?? true
        showRecentlyAdded = (try? c.decode(Bool.self, forKey: .showRecentlyAdded)) ?? true
        showCollections = (try? c.decode(Bool.self, forKey: .showCollections)) ?? true
    }
    enum Keys: String, CodingKey { case showHero, showStats, showRecommended, showRecent, showRecentlyAdded, showCollections }

    /// 网页端保存的是 snake_case 键
    var payload: [String: Any] {
        ["show_hero": showHero, "show_stats": showStats, "show_recommended": showRecommended,
         "show_recent": showRecent, "show_recently_added": showRecentlyAdded, "show_collections": showCollections]
    }
}

struct ServerSettings: Decodable {
    struct Extra: Decodable {
        var bookshelfLibraryId: String?
        var bookshelfSortBy: String?
        var bookshelfIconSize: String?
        var bookshelfCoverShape: String?
        var bookshelfViewMode: String?
        var bookshelfProgressEnabled: Bool?
        var onlineBooksEnabled: Bool?
        var homeLayout: HomeLayout?
    }

    var playbackSpeed: Double?
    var theme: String?
    var autoPreload: Bool?
    var bookshelfProgressEnabled: Bool?
    var onlineBooksEnabled: Bool?
    var homeLayout: HomeLayout?
    var settingsJson: Extra?
}

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    @Published var theme = "system"
    @Published var playbackSpeed = 1.0
    @Published var autoPreload = false
    @Published var progressEnabled = true
    @Published var onlineBooks = true
    @Published var libraryId: String?
    @Published var sortBy = "createdAt"
    @Published var iconSize = "medium"
    @Published var coverShape = "square"
    @Published var viewMode = "grid"
    @Published var homeLayout = HomeLayout()
    @Published var saveError: String?

    var colorScheme: ColorScheme? {
        switch theme {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }

    /// 封面宽高比：方形 1，竖版 3:4
    var coverRatio: CGFloat { coverShape == "rect" ? 0.75 : 1 }

    var gridMinWidth: CGFloat {
        switch iconSize {
        case "small": return 90
        case "large": return 160
        default: return 115
        }
    }

    func load() async {
        await APIClient.shared.loadCached(ServerSettings.self, "/api/settings") { [weak self] s in
            self?.apply(s)
        }
    }

    private func apply(_ s: ServerSettings) {
        if let v = s.playbackSpeed, v > 0 { playbackSpeed = v }
        if let t = s.theme { theme = (t == "dark" || t == "light") ? t : "system" }
        if let a = s.autoPreload { autoPreload = a }
        let e = s.settingsJson
        progressEnabled = (s.bookshelfProgressEnabled ?? e?.bookshelfProgressEnabled) != false
        onlineBooks = (s.onlineBooksEnabled ?? e?.onlineBooksEnabled) != false
        if let l = e?.bookshelfLibraryId { libraryId = l.isEmpty ? nil : l }
        if let v = e?.bookshelfSortBy, ["createdAt", "title", "author", "year"].contains(v) { sortBy = v }
        if let v = e?.bookshelfIconSize, ["small", "medium", "large"].contains(v) { iconSize = v }
        if let v = e?.bookshelfCoverShape, ["square", "rect"].contains(v) { coverShape = v }
        if let h = e?.homeLayout ?? s.homeLayout { homeLayout = h }
        if let v = e?.bookshelfViewMode { viewMode = v == "list" ? "list" : "grid" }
    }

    private func save(_ patch: [String: Any]) {
        Task {
            do {
                try await APIClient.shared.raw("POST", "/api/settings", body: patch)
            } catch {
                saveError = error.localizedDescription
            }
        }
    }

    func setTheme(_ v: String) { theme = v; save(["theme": v]) }
    func setSpeed(_ v: Double) {
        playbackSpeed = v
        save(["playback_speed": v])
        PlayerManager.shared.setRate(Float(v))
    }
    func setAutoPreload(_ v: Bool) { autoPreload = v; save(["auto_preload": v]) }
    func setProgress(_ v: Bool) { progressEnabled = v; save(["bookshelf_progress_enabled": v]) }
    func setOnlineBooks(_ v: Bool) { onlineBooks = v; save(["online_books_enabled": v]) }
    func setLibrary(_ v: String?) { libraryId = v; save(["bookshelf_library_id": v ?? ""]) }
    func setSort(_ v: String) { sortBy = v; save(["bookshelf_sort_by": v]) }
    func setIconSize(_ v: String) { iconSize = v; save(["bookshelf_icon_size": v]) }
    func setCoverShape(_ v: String) { coverShape = v; save(["bookshelf_cover_shape": v]) }
    func setHomeLayout(_ v: HomeLayout) { homeLayout = v; save(["home_layout": v.payload]) }
    func setViewMode(_ v: String) { viewMode = v; save(["bookshelf_view_mode": v]) }
}
