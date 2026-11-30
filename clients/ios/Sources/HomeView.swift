import SwiftUI

final class TabRouter: ObservableObject {
    @Published var selection = 0
}

struct HomeView: View {
    @EnvironmentObject private var router: TabRouter
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.colorScheme) private var scheme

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
    @State private var libs: [LibraryInfo] = []
    @State private var failed = false
    @State private var query = ""
    @State private var starting = false

    private var latest: [Book] { allLatest.filter { $0.libraryType != "source" && !settings.hidden($0) } }
    private var favorites: [Book] { allFavorites.filter { !settings.hidden($0) } }
    private var recent: [RecentItem] { allRecent.filter { !settings.hidden($0) } }
    private var visibleLibs: [LibraryInfo] { libs.filter { $0.libraryType != "source" } }

    private var searching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        ScrollView {
            if searching {
                SearchResultsView(query: query.trimmingCharacters(in: .whitespaces))
            } else {
                VStack(alignment: .leading, spacing: 22) {
                    if failed && latest.isEmpty && shelfCount == nil {
                        ErrorBanner(text: "无法加载内容，请检查网络后下拉刷新")
                    }

                    if !visibleLibs.isEmpty {
                        libraryChips
                    }

                    if settings.homeLayout.showHero, let first = recent.first {
                        hero(first)
                    }

                    if settings.homeLayout.showRecommended, !recommended.isEmpty {
                        section("为你推荐", more: .shelf) {
                            ForEach(recommended) { b in bookLink(b) }
                        }
                    }

                    if settings.homeLayout.showStats {
                        quickEntryStrip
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
                            ForEach(recent.prefix(6).map { $0 }) { item in
                                NavigationLink(value: BookRoute(id: item.bookId)) {
                                    BookCard(
                                        title: item.bookTitle ?? "未命名",
                                        subtitle: item.chapterTitle,
                                        cover: APIClient.shared.coverURL(item.coverUrl, libraryId: item.libraryId, bookId: item.bookId, width: 300),
                                        size: 128
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if settings.homeLayout.showCollections, !playlists.isEmpty || !series.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("书单与系列").font(.title3.bold())
                                Spacer()
                                moreButton(.playlists)
                            }
                            .padding(.horizontal, DS.Space.page)
                            let pItems = Array(playlists.prefix(4))
                            let sItems = Array(series.prefix(2))
                            VStack(spacing: 0) {
                                ForEach(Array(pItems.enumerated()), id: \.element.id) { idx, p in
                                    NavigationLink(value: PlaylistRoute(id: p.id)) {
                                        collectionRow("music.note.list", p.title, "\(p.count) 本")
                                    }
                                    if idx < pItems.count - 1 || !sItems.isEmpty {
                                        HairlineDivider(leading: 56)
                                    }
                                }
                                ForEach(Array(sItems.enumerated()), id: \.element.id) { idx, s in
                                    NavigationLink(value: SeriesRoute(id: s.id)) {
                                        collectionRow("books.vertical", s.displayTitle, s.author ?? "")
                                    }
                                    if idx < sItems.count - 1 {
                                        HairlineDivider(leading: 56)
                                    }
                                }
                            }
                            .glassSurface(cornerRadius: DS.Radius.card)
                            .padding(.horizontal, DS.Space.page)
                        }
                        .buttonStyle(.plain)
                    }

                    if shelfCount == 0 {
                        ErrorBanner(text: "还没有书籍")
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 20)
            }
        }
        .background(homeBackdrop)
        .navigationTitle("现在收听")
        .navigationDestination(for: BookRoute.self) { BookDetailView(bookId: $0.id) }
        .navigationDestination(for: PlaylistRoute.self) { PlaylistDetailView(playlistId: $0.id) {} }
        .navigationDestination(for: SeriesRoute.self) { SeriesDetailView(seriesId: $0.id) }
        .searchable(text: $query, prompt: "搜索书名、作者、演播者")
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await load() }
        .task { await load() }
    }

    // MARK: - 方案 B 沉浸式组件

    private var homeBackdrop: some View {
        ZStack(alignment: .topLeading) {
            Theme.canvas(scheme)
            if scheme == .dark {
                RadialGradient(
                    colors: [Theme.accent.opacity(0.24), Color.clear],
                    center: .topLeading,
                    startRadius: 10,
                    endRadius: 340
                )
            }
        }
        .ignoresSafeArea()
    }

    private var libraryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chipButton(title: "全部书库", active: settings.libraryId == nil) {
                    settings.setLibrary(nil)
                    router.selection = 1
                }
                ForEach(visibleLibs) { lib in
                    chipButton(title: lib.name, active: settings.libraryId == lib.id) {
                        settings.setLibrary(lib.id)
                        router.selection = 1
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func chipButton(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            DSChip(title: title, active: active)
        }
        .buttonStyle(.plain)
    }

    private func hero(_ item: RecentItem) -> some View {
        let ratio = min(1, max(0, (item.position ?? 0) / max(item.duration ?? 1, 1)))
        let remain = max(0, (item.duration ?? 0) - (item.position ?? 0))

        return HStack(spacing: 14) {
            NavigationLink(value: BookRoute(id: item.bookId)) {
                CoverView(
                    url: APIClient.shared.coverURL(item.coverUrl, libraryId: item.libraryId, bookId: item.bookId, width: 400),
                    corner: DS.Radius.coverMd
                )
                .frame(width: 96, height: 96)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform")
                        .font(.caption2.weight(.bold))
                    Text(remain > 60 ? "继续收听 · 剩 \(Int(remain / 60)) 分钟" : "继续收听")
                        .font(.caption.weight(.bold))
                }
                .foregroundColor(Theme.accent)

                Text(item.bookTitle ?? "未命名")
                    .font(.headline.weight(.bold))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                if let c = item.chapterTitle, !c.isEmpty {
                    Text(c)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                // 章节收听进度条
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(scheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.08))
                        Capsule()
                            .fill(Theme.accent)
                            .frame(width: g.size.width * CGFloat(ratio))
                    }
                }
                .frame(height: 4)
                .padding(.top, 2)
            }

            Button {
                Haptic.strong()
                resume(item)
            } label: {
                ZStack {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 42, height: 42)
                        .shadow(color: Theme.accent.opacity(0.35), radius: 10, y: 4)
                    if starting {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "play.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(.white)
                            .offset(x: 1)
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(starting)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: scheme == .dark
                            ? [Color(red: 0.30, green: 0.14, blue: 0.08).opacity(0.86), Color(red: 0.13, green: 0.11, blue: 0.15).opacity(0.92)]
                            : [Theme.accent.opacity(0.12), Color(.secondarySystemGroupedBackground)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Theme.glassStroke(scheme), lineWidth: 1)
        )
        .padding(.horizontal, 16)
    }

    private var quickEntryStrip: some View {
        HStack(spacing: 10) {
            NavigationLink { FavoritesView() } label: {
                quickPill("heart.fill", "收藏", favCount.map(String.init) ?? "")
            }
            NavigationLink { HistoryView() } label: {
                quickPill("clock.arrow.circlepath", "历史", recentReady ? "\(recent.count)" : "")
            }
            Button { router.selection = 2 } label: {
                quickPill("music.note.list", "书单", playlistCount.map(String.init) ?? "")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    private func quickPill(_ icon: String, _ title: String, _ count: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
                .foregroundColor(Theme.accent)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.primary)
                .lineLimit(1)
            if !count.isEmpty {
                Text(count)
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .glassSurface(cornerRadius: 14)
    }

    private var recommended: [Book] {
        var seen = Set<String>()
        return (favorites + latest).filter { seen.insert($0.id).inserted }.prefix(8).map { $0 }
    }

    private func collectionRow(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(spacing: DS.Space.md) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.accent)
                .frame(width: 30, height: 30)
                .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                if !sub.isEmpty {
                    Text(sub)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundColor(.secondary.opacity(0.6))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private func bookLink(_ b: Book) -> some View {
        NavigationLink(value: BookRoute(id: b.id)) {
            BookCard(
                title: b.displayTitle,
                subtitle: b.author,
                cover: coverFor(b, width: 320),
                size: 132,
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
        HStack(spacing: 2) {
            Text("查看全部")
            Image(systemName: "chevron.right").font(.caption2)
        }
        .font(.subheadline.weight(.medium))
        .foregroundColor(Theme.accent)
    }

    private func section<Content: View>(_ title: String, more: MoreTarget, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.title3.bold())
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
        async let f: Bool = api.loadCached([LibraryInfo].self, "/api/libraries") { libs = $0 }
        let (ra, rb, _, _, _, _) = await (a, b, c, d, e, f)
        failed = !ra
        if rb { recentReady = true }
    }
}
