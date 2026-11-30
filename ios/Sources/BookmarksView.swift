import SwiftUI

struct BookmarkBooksRoute: Hashable {
    let bookId: String
    let title: String
}

/// 设置里的「我的书签」：按书籍分组。
struct BookmarkBooksView: View {
    @State private var items: [ActivityBook] = []
    @State private var loaded = false

    var body: some View {
        List {
            if loaded && items.isEmpty {
                ErrorBanner(text: "还没有书签。在播放页点「书签」即可记录当前位置").listRowBackground(Color.clear)
            }
            ForEach(items) { it in
                NavigationLink(value: BookmarkBooksRoute(bookId: it.bookId, title: it.bookTitle ?? "未命名")) {
                    HStack(spacing: 12) {
                        CoverView(url: APIClient.shared.coverURL(it.coverUrl, libraryId: it.libraryId, bookId: it.bookId, width: 200), corner: 8)
                            .frame(width: 56, height: 56)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(it.bookTitle ?? "未命名").lineLimit(2)
                            if let c = it.latestChapterTitle, !c.isEmpty {
                                Text(c).font(.caption).foregroundColor(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("我的书签")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: BookmarkBooksRoute.self) { BookmarkListView(bookId: $0.bookId, title: $0.title) }
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        if let p = await APIClient.shared.fetch(PageResponse<ActivityBook>.self, "/api/bookmarks/books", query: ["page_size": "100"]) {
            items = p.items
        }
        loaded = true
    }
}

struct BookmarkListView: View {
    let bookId: String
    let title: String

    @State private var items: [BookmarkItem] = []
    @State private var loaded = false
    @State private var errorText: String?

    var body: some View {
        List {
            if loaded && items.isEmpty {
                ErrorBanner(text: "这本书还没有书签").listRowBackground(Color.clear)
            }
            ForEach(items) { b in
                Button {
                    Task {
                        if !(await PlayLauncher.play(bookId: bookId, chapterId: b.chapterId, position: b.position)) {
                            errorText = "无法开始播放"
                        }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(b.chapterTitle ?? "章节")
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        HStack(spacing: 8) {
                            Image(systemName: "bookmark.fill").foregroundColor(.orange)
                            Text(formatTime(b.position))
                            if let n = b.note, !n.isEmpty { Text("· " + n).lineLimit(2) }
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                }
            }
            .onDelete { offsets in delete(offsets) }
        }
        .listStyle(.plain)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .alert("出错了", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await load() }
        .task { await load() }
    }

    private func delete(_ offsets: IndexSet) {
        let targets = offsets.map { items[$0] }
        items.remove(atOffsets: offsets)
        Task {
            for t in targets {
                _ = try? await APIClient.shared.raw("DELETE", "/api/bookmarks/\(t.id)")
            }
        }
    }

    private func load() async {
        if let p = await APIClient.shared.fetch(PageResponse<BookmarkItem>.self, "/api/bookmarks/books/\(bookId)", query: ["page_size": "100"]) {
            items = p.items
        }
        loaded = true
    }
}
