import SwiftUI

final class TabRouter: ObservableObject {
    @Published var selection = 0
}

struct HomeView: View {
    @EnvironmentObject private var router: TabRouter

    @State private var recent: [RecentItem] = []
    @State private var all: [Book] = []
    @State private var favorites: [Book] = []
    @State private var playlistCount = 0
    @State private var loaded = false
    @State private var failed = false
    @State private var query = ""
    @State private var starting = false

    private var latest: [Book] {
        Array(all.sorted { ($0.createdAt ?? "") > ($1.createdAt ?? "") }.prefix(20))
    }

    private var searching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var results: [Book] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return all.filter {
            $0.displayTitle.lowercased().contains(q)
                || ($0.author ?? "").lowercased().contains(q)
                || ($0.narrator ?? "").lowercased().contains(q)
        }
    }

    var body: some View {
        ScrollView {
            if searching {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if results.isEmpty {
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
                    if failed && all.isEmpty {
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
                    }
                    if !favorites.isEmpty {
                        section("我的收藏") {
                            ForEach(favorites) { b in bookLink(b) }
                        }
                    }
                    if loaded && !failed && all.isEmpty {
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
        .task { if !loaded { await load() } }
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
                tile("books.vertical.fill", "书架", "\(all.count) 项")
            }
            NavigationLink { FavoritesView() } label: {
                tile("heart.fill", "我的收藏", "\(favorites.count) 项")
            }
            NavigationLink { HistoryView() } label: {
                tile("clock.arrow.circlepath", "最近收听", "\(recent.count) 项")
            }
            Button { router.selection = 2 } label: {
                tile("music.note.list", "书单", "\(playlistCount) 项")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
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
            BookCard(title: b.displayTitle, subtitle: b.author, cover: coverFor(b, width: 300))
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

    private func load() async {
        let api = APIClient.shared
        async let r = api.fetch([RecentItem].self, "/api/progress/recent")
        async let b = api.fetch([Book].self, "/api/books")
        async let f = api.fetch([Book].self, "/api/favorites")
        async let p = api.fetch([Playlist].self, "/api/playlists")
        let (rr, bb, ff, pp) = await (r, b, f, p)
        if let rr = rr {
            var seen = Set<String>()
            recent = rr.filter { seen.insert($0.bookId).inserted }.prefix(10).map { $0 }
        }
        if let bb = bb { all = bb }
        if let ff = ff { favorites = ff }
        if let pp = pp { playlistCount = pp.count }
        failed = (bb == nil)
        loaded = true
    }
}
