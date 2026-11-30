import SwiftUI

final class TabRouter: ObservableObject {
    @Published var selection = 0
}

struct HomeView: View {
    @EnvironmentObject private var router: TabRouter
    @EnvironmentObject private var settings: SettingsStore

    // 每一块数据独立加载、独立显示；打开时先用上次缓存的内容，不再等全部请求完成
    @State private var recent: [RecentItem] = []
    @State private var recentReady = false
    @State private var latest: [Book] = []
    @State private var shelfCount: Int?
    @State private var favorites: [Book] = []
    @State private var favCount: Int?
    @State private var playlistCount: Int?
    @State private var failed = false
    @State private var query = ""
    @State private var results: [Book] = []
    @State private var searchBusy = false
    @State private var starting = false

    private var searching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        ScrollView {
            if searching {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if searchBusy && results.isEmpty {
                        HStack { Spacer(); ProgressView(); Spacer() }.padding(.top, 24)
                    } else if results.isEmpty {
                        ErrorBanner(text: "没有找到相关书籍")
                    }
                    ForEach(results) { b in
                        NavigationLink(value: BookRoute(id: b.id)) {
                            BookRow(book: b).padding(.horizontal, 16)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 8)
            } else {
                VStack(alignment: .leading, spacing: 24) {
                    if failed && latest.isEmpty && shelfCount == nil {
                        ErrorBanner(text: "无法加载内容，请检查网络后下拉刷新")
                    }
                    if let first = recent.first {
                        hero(first)
                    }
                    tiles
                    if recent.count > 1 {
                        section("继续收听") {
                            ForEach(recent.dropFirst().map { $0 }) { item in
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
                    if !latest.isEmpty {
                        section("最近上新") {
                            ForEach(latest) { b in bookLink(b) }
                        }
                    } else if shelfCount == nil && !failed {
                        HStack { Spacer(); ProgressView(); Spacer() }
                    }
                    if !favorites.isEmpty {
                        section("我的收藏") {
                            ForEach(favorites) { b in bookLink(b) }
                        }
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
        .searchable(text: $query, prompt: "搜索书名、作者、演播者")
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await load() }
        .task { await load() }
        .task(id: query) { await search() }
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

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title2.bold())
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

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else {
            results = []
            return
        }
        searchBusy = true
        try? await Task.sleep(nanoseconds: 300_000_000)
        if Task.isCancelled { return }
        if let p = await APIClient.shared.fetch(PageResponse<Book>.self, "/api/books/page", query: ["search": q, "page_size": "40"]) {
            if Task.isCancelled { return }
            results = p.items
        }
        searchBusy = false
    }

    private func load() async {
        let api = APIClient.shared
        async let a: Bool = api.loadCached(PageResponse<Book>.self, "/api/books/page", query: ["page_size": "12", "sort": "created"]) { p in
            latest = p.items
            shelfCount = p.total ?? p.items.count
        }
        async let b: Bool = api.loadCached([RecentItem].self, "/api/progress/recent") { r in
            var seen = Set<String>()
            recent = r.filter { seen.insert($0.bookId).inserted }.prefix(10).map { $0 }
            recentReady = true
        }
        async let c: Bool = api.loadCached([Book].self, "/api/favorites") { f in
            favorites = Array(f.prefix(20))
            favCount = f.count
        }
        async let d: Bool = api.loadCached([Playlist].self, "/api/playlists") { p in
            playlistCount = p.count
        }
        let (ra, rb, _, _) = await (a, b, c, d)
        failed = !ra
        if rb { recentReady = true }
    }
}
