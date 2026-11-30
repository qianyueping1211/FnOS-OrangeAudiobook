import SwiftUI

struct BookmarkBooksRoute: Hashable {
    let bookId: String
    let title: String
}

/// 设置里的「我的书签」：方案 B 毛玻璃卡片列表。
struct BookmarkBooksView: View {
    @State private var items: [ActivityBook] = []
    @State private var loaded = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if loaded && items.isEmpty {
                    ErrorBanner(text: "还没有书签。在播放页点「书签」即可记录当前位置")
                        .padding(.top, 48)
                }
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, it in
                    NavigationLink(value: BookmarkBooksRoute(bookId: it.bookId, title: it.bookTitle ?? "未命名")) {
                        HStack(spacing: 12) {
                            CoverView(url: APIClient.shared.coverURL(it.coverUrl, libraryId: it.libraryId, bookId: it.bookId, width: 200), corner: DS.Radius.coverSm)
                                .frame(width: 56, height: 56)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(it.bookTitle ?? "未命名")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.primary)
                                    .lineLimit(2)
                                if let c = it.latestChapterTitle, !c.isEmpty {
                                    Text(c)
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
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if idx < items.count - 1 {
                        HairlineDivider(leading: 84)
                    }
                }
            }
            .padding(.vertical, 8)
        }
        .background(PageBackdrop())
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
        ScrollView {
            LazyVStack(spacing: 0) {
                if loaded && items.isEmpty {
                    ErrorBanner(text: "这本书还没有书签")
                        .padding(.top, 48)
                }
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, b in
                    Button {
                        Haptic.tap()
                        Task {
                            if !(await PlayLauncher.play(bookId: bookId, chapterId: b.chapterId, position: b.position)) {
                                errorText = "无法开始播放"
                            }
                        }
                    } label: {
                        HStack(spacing: DS.Space.md) {
                            Image(systemName: "bookmark.fill")
                                .foregroundColor(Theme.accent)
                                .frame(width: 34, height: 34)
                                .background(Theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: DS.Radius.coverSm, style: .continuous))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(b.chapterTitle ?? "章节")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                HStack(spacing: 6) {
                                    Text(formatTime(b.position))
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                        .foregroundColor(Theme.accent)
                                    if let n = b.note, !n.isEmpty {
                                        Text("· " + n)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill")
                                .font(.title3)
                                .foregroundColor(Theme.accent)
                        }
                        .padding(.horizontal, DS.Space.page)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) { deleteItem(b) } label: {
                            Label("删除书签", systemImage: "trash")
                        }
                    }
                    if idx < items.count - 1 {
                        HairlineDivider(leading: 62)
                    }
                }
            }
            .padding(.vertical, 8)
        }
        .background(PageBackdrop())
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

    private func deleteItem(_ b: BookmarkItem) {
        items.removeAll { $0.id == b.id }
        Task {
            _ = try? await APIClient.shared.raw("DELETE", "/api/bookmarks/\(b.id)")
        }
    }

    private func load() async {
        if let p = await APIClient.shared.fetch(PageResponse<BookmarkItem>.self, "/api/bookmarks/books/\(bookId)", query: ["page_size": "100"]) {
            items = p.items
        }
        loaded = true
    }
}
