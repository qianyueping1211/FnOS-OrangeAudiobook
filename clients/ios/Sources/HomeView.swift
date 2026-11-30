import SwiftUI

final class TabRouter: ObservableObject {
    @Published var selection = 0
}

struct HomeView: View {
    @EnvironmentObject private var router: TabRouter
    @EnvironmentObject private var settings: SettingsStore

    // 每一块数据独立加载、独立显示；打开时先用上次缓存的内容，不再等全部请求完成
    @State private var allRecent: [RecentItem] = []
    @State private var recentReady = false
    @State private var allLatest: [Book] = []
    @State private var shelfCount: Int?
    @State private var allFavorites: [Book] = []
    @State private var favCount: Int?
    @State private var playlistCount: Int?
    @State private var playlists: [Playlist] = []
    @State private var series: [Series] = []
    @State private var failed = false
    @State private var query = ""
    @State private var starting = false

    private var latest: [Book] { allLatest.filter { $0.libraryType != "source" && !settings.hidden($0) } }
    private var favorites: [Book] { allFavorites.filter { !settings.hidden($0) } }
    private var recent: [RecentItem] { allRecent.filter { !settings.hidden($0) } }

    private var searching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        ScrollView {
            if searching {
                SearchResultsView(query: query.trimmingCharacters(in: .whitespaces))
            } else {
                VStack(alignment: .leading, spacing: 24) {
                    if failed && latest.isEmpty && shelfCount == nil {
                        ErrorBanner(text: "无法加载内容，请检查网络后下拉刷新")
                    }
                    if settings.homeLayout.showHero, let first = recent.first {
                        hero(first)
                    }
                    if settings.homeLayout.showStats { tiles }
                    if settings.homeLayout.showRecommended, !recommended.isEmpty {
                        section("为你推荐", more: .shelf) {
                            ForEach(recommended) { b in bookLink(b) }
                        }
                    }
                    if settings.homeLayout.showRecentlyAdded {
                        if !latest.isEmpty {
                            section("最近上新", more: .shelf) {
                                ForEach(latest) { b in bookLink(b) }
                            }
                        } else if shelfCount == nil && !failed {
                            HStack { Spacer(); ProgressView(); Spacer() }
                        }
                    }
                    if settings.homeLayout.showRecent, !recent.isEmpty {
                        section("最近收听", more: .history) {
                            ForEach(recent.prefix(4).map { $0 }) { item in
                                NavigationLink(value: BookRoute(id: item.bookId)) {
                                    BookCard(
                                        title: item.bookTitle ?? "未命名",
                                        subtitle: item.chapterTitle,
                                        cover: APIClient.shared.coverURL(item.coverUrl, libraryId: item.libraryId, bookId: item.bookId, width: 300)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if settings.homeLayout.showCollections, !playlists.isEmpty || !series.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("书单与系列").font(.title2.bold())
                                Spacer()
                                moreButton(.playlists)
                            }
                            .padding(.horizontal, 16)
                            ForEach(playlists.prefix(4).map { $0 }) { p in
                                NavigationLink(value: PlaylistRoute(id: p.id)) {
                                    collectionRow("music.note.list", p.title, "\(p.count) 本")
                                }
                            }
                            ForEach(series.prefix(2).map { $0 }) { s in
                                NavigationLink(value: SeriesRoute(id: s.id)) {
                                    collectionRow("books.vertical", s.displayTitle, s.author ?? "")
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    if shelfCount == 0 {
                        ErrorBanner(text: "还没有书籍")
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("首页")
        .navigationDestination(for: BookRoute.self) { BookDetailView(bookId: $0.id) }
        .navigationDestination(for: PlaylistRoute.self) { PlaylistDetailView(playlistId: $0.id) {} }
        .navigationDestination(for: SeriesRoute.self) { SeriesDetailView(seriesId: $0.id) }
        .searchable(text: $query, prompt: "搜索书名、作者、演播者")
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await load() }
        .task { await load() }
    }

    // MARK: - 组件

    private func hero(_ item: RecentItem) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Label("继续收听", systemImage: "headphones")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(.orange)
                Text(item.bookTitle ?? "未命名")
                    .font(.title3.bold())
                    .lineLimit(2)
                if let c = item.chapterTitle, !c.isEmpty {
                    Text(c).font(.footnote).foregroundColor(.secondary).lineLimit(1)
                }
                Button {
                    resume(item)
                } label: {
                    if starting {
                        ProgressView()
                    } else {
                        Label("继续播放", systemImage: "play.fill").font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(starting)
            }
            Spacer(minLength: 0)
            NavigationLink(value: BookRoute(id: item.bookId)) {
                CoverView(
                    url: APIClient.shared.coverURL(item.coverUrl, libraryId: item.libraryId, bookId: item.bookId, width: 400),
                    corner: 14
                )
                .frame(width: 112, height: 112)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
        .padding(.horizontal, 16)
    }

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            Button { router.selection = 1 } label: {
                tile("books.vertical.fill", "书架", count(shelfCount))
            }
            NavigationLink { FavoritesView() } label: {
                tile("heart.fill", "我的收藏", count(favCount))
            }
            NavigationLink { HistoryView() } label: {
                tile("clock.arrow.circlepath", "最近收听", recentReady ? "\(recent.count) 项" : "加载中")
            }
            Button { router.selection = 2 } label: {
                tile("music.note.list", "书单", count(playlistCount))
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    private var recommended: [Book] {
        var seen = Set<String>()
        return (favorites + latest).filter { seen.insert($0.id).inserted }.prefix(6).map { $0 }
    }

    private func collectionRow(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundColor(.orange).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundColor(.primary).lineLimit(1)
                if !sub.isEmpty { Text(sub).font(.caption).foregroundColor(.secondary).lineLimit(1) }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
        .padding(.horizontal, 16)
    }

    private func count(_ n: Int?) -> String {
        n.map { "\($0) 项" } ?? "加载中"
    }

    private func tile(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(.orange)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundColor(.primary)
                Text(sub).font(.caption).foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
    }

    private func bookLink(_ b: Book) -> some View {
        NavigationLink(value: BookRoute(id: b.id)) {
            BookCard(
                title: b.displayTitle,
                subtitle: b.author,
                cover: coverFor(b, width: 300),
                badge: settings.progressEnabled ? b.progressBadge : nil,
                online: b.libraryType == "source",
                ratio: settings.coverRatio
            )
        }
        .buttonStyle(.plain)
    }

    private enum MoreTarget { case shelf, history, playlists }

    @ViewBuilder
    private func moreButton(_ t: MoreTarget) -> some View {
        switch t {
        case .shelf:
            Button { router.selection = 1 } label: { moreLabel }
        case .playlists:
            Button { router.selection = 2 } label: { moreLabel }
        case .history:
            NavigationLink { HistoryView() } label: { moreLabel }
        }
    }

    private var moreLabel: some View {
        HStack(spacing: 2) { Text("更多"); Image(systemName: "chevron.right").font(.caption2) }
            .font(.subheadline).foregroundColor(.orange)
    }

    private func section<Content: View>(_ title: String, more: MoreTarget, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.title2.bold())
                Spacer()
                moreButton(more)
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    content()
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - 数据

    private func resume(_ item: RecentItem) {
        starting = true
        Task {
            _ = await PlayLauncher.play(bookId: item.bookId, chapterId: item.chapterId, position: item.position)
            starting = false
        }
    }

    private func load() async {
        let api = APIClient.shared
        async let a: Bool = api.loadCached(PageResponse<Book>.self, "/api/books/page", query: ["page_size": "12", "sort": "created"]) { p in
            allLatest = p.items
            shelfCount = p.total ?? p.items.count
        }
        async let b: Bool = api.loadCached([RecentItem].self, "/api/progress/recent") { r in
            var seen = Set<String>()
            allRecent = r.filter { seen.insert($0.bookId).inserted }.prefix(10).map { $0 }
            recentReady = true
        }
        async let c: Bool = api.loadCached([Book].self, "/api/favorites") { f in
            allFavorites = Array(f.prefix(20))
            favCount = f.count
        }
        async let d: Bool = api.loadCached([Playlist].self, "/api/playlists") { p in
            playlistCount = p.count
            playlists = p
        }
        async let e: Bool = api.loadCached([Series].self, "/api/v1/series") { series = $0 }
        let (ra, rb, _, _, _) = await (a, b, c, d, e)
        failed = !ra
        if rb { recentReady = true }
    }
}
