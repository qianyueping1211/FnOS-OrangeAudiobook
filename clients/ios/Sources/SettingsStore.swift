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

    private static let cacheKey = "settings_cache_v1"

    /// 读取账号设置。用原始 JSON 解析，个别字段类型不一致也不会让整份设置丢失；
    /// 先套用上次缓存，再用服务器数据覆盖。
    func load() async {
        if let d = UserDefaults.standard.data(forKey: Self.cacheKey),
           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            apply(obj)
        }
        guard let (data, _) = try? await APIClient.shared.raw("GET", "/api/settings"),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        UserDefaults.standard.set(data, forKey: Self.cacheKey)
        apply(obj)
        await loadSourceLibraries()
    }

    /// 在线书源对应的托管书库 id：开关关闭时用它隐藏在线书
    @Published var sourceLibraryIds: Set<String> = []

    func loadSourceLibraries() async {
        if let libs = await APIClient.shared.fetch([LibraryInfo].self, "/api/libraries") {
            sourceLibraryIds = Set(libs.filter { $0.libraryType == "source" }.map { $0.id })
        }
    }

    /// 和网页端一致：书架永远不显示在线书；开关关闭时其它地方也隐藏。
    func isOnline(libraryType: String?, libraryId: String?) -> Bool {
        if libraryType == "source" { return true }
        if let l = libraryId { return sourceLibraryIds.contains(l) }
        return false
    }

    func hidden(_ b: Book) -> Bool { !onlineBooks && isOnline(libraryType: b.libraryType, libraryId: b.libraryId) }
    func hidden(_ r: RecentItem) -> Bool { !onlineBooks && isOnline(libraryType: nil, libraryId: r.libraryId) }

    private func apply(_ o: [String: Any]) {
        let e = o["settings_json"] as? [String: Any] ?? [:]
        func pick(_ k: String) -> Any? {
            if let v = o[k], !(v is NSNull) { return v }
            if let v = e[k], !(v is NSNull) { return v }
            return nil
        }
        if let v = (pick("playback_speed") as? NSNumber)?.doubleValue, v > 0 { playbackSpeed = v }
        if let t = pick("theme") as? String { theme = (t == "dark" || t == "light") ? t : "system" }
        if let a = pick("auto_preload") as? Bool { autoPreload = a }
        progressEnabled = (pick("bookshelf_progress_enabled") as? Bool) != false
        onlineBooks = (pick("online_books_enabled") as? Bool) != false
        if let l = pick("bookshelf_library_id") as? String { libraryId = l.isEmpty ? nil : l }
        if let v = pick("bookshelf_sort_by") as? String, ["createdAt", "title", "author", "year"].contains(v) { sortBy = v }
        if let v = pick("bookshelf_icon_size") as? String, ["small", "medium", "large"].contains(v) { iconSize = v }
        if let v = pick("bookshelf_cover_shape") as? String, ["square", "rect"].contains(v) { coverShape = v }
        if let v = pick("bookshelf_view_mode") as? String { viewMode = v == "list" ? "list" : "grid" }
        if let h = pick("home_layout") as? [String: Any] {
            var l = HomeLayout()
            l.showHero = h["show_hero"] as? Bool ?? true
            l.showStats = h["show_stats"] as? Bool ?? true
            l.showRecommended = h["show_recommended"] as? Bool ?? true
            l.showRecent = h["show_recent"] as? Bool ?? true
            l.showRecentlyAdded = h["show_recently_added"] as? Bool ?? true
            l.showCollections = h["show_collections"] as? Bool ?? true
            homeLayout = l
        }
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
    func setOnlineBooks(_ v: Bool) { onlineBooks = v; save(["online_books_enabled": v]); Task { await loadSourceLibraries() } }
    func setLibrary(_ v: String?) { libraryId = v; save(["bookshelf_library_id": v ?? ""]) }
    func setSort(_ v: String) { sortBy = v; save(["bookshelf_sort_by": v]) }
    func setIconSize(_ v: String) { iconSize = v; save(["bookshelf_icon_size": v]) }
    func setCoverShape(_ v: String) { coverShape = v; save(["bookshelf_cover_shape": v]) }
    func setHomeLayout(_ v: HomeLayout) { homeLayout = v; save(["home_layout": v.payload]) }
    func setViewMode(_ v: String) { viewMode = v; save(["bookshelf_view_mode": v]) }
}
