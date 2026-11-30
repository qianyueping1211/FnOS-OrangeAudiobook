import SwiftUI

struct BookDetailView: View {
    let bookId: String

    @ObservedObject private var player = PlayerManager.shared
    @State private var book: Book?
    @State private var chapters: [Chapter] = []
    @State private var progress: RecentItem?
    @State private var loading = true
    @State private var failed = false
    @State private var expanded = false
    @State private var showAddList = false
    @State private var bookmarks: [BookmarkItem] = []

    private var isCurrent: Bool { player.book?.id == bookId }

    var body: some View {
        List {
            if let book = book {
                Section {
                    header(book)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
                if !bookmarks.isEmpty {
                    Section(header: Text("书签（\(bookmarks.count)）")) {
                        ForEach(bookmarks) { bm in
                            Button {
                                if let i = chapters.firstIndex(where: { $0.id == bm.chapterId }) {
                                    play(book: book, index: i, position: bm.position)
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "bookmark.fill").foregroundColor(.orange)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(bm.chapterTitle ?? "章节").foregroundColor(.primary).lineLimit(1)
                                        Text(formatTime(bm.position) + ((bm.note ?? "").isEmpty ? "" : " · " + (bm.note ?? "")))
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                            }
                        }
                    }
                }
                Section(header: Text("章节（\(chapters.count)）")) {
                    ForEach(Array(chapters.enumerated()), id: \.element.id) { i, ch in
                        Button {
                            play(book: book, index: i, position: 0)
                        } label: {
                            chapterRow(ch, i)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if loading {
                HStack { Spacer(); ProgressView(); Spacer() }
                    .listRowBackground(Color.clear)
            } else if failed {
                ErrorBanner(text: "加载失败，请返回重试")
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let book = book {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        Button {
                            showAddList = true
                        } label: {
                            Image(systemName: "text.badge.plus")
                        }
                        Button {
                            toggleFavorite(book)
                        } label: {
                            Image(systemName: (book.isFavorite ?? false) ? "heart.fill" : "heart")
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .sheet(isPresented: $showAddList) { AddToPlaylistSheet(bookId: bookId) }
        .task { await load() }
    }

    @ViewBuilder
    private func header(_ book: Book) -> some View {
        VStack(spacing: 12) {
            CoverView(url: coverFor(book, width: 600), corner: 14)
                .frame(width: 200, height: 200)
                .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
            Text(book.displayTitle)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            if let a = book.author, !a.isEmpty {
                Text(a).font(.subheadline).foregroundColor(.orange)
            }
            if let n = book.narrator, !n.isEmpty {
                Text("演播：\(n)").font(.footnote).foregroundColor(.secondary)
            }
            Button {
                mainAction(book)
            } label: {
                HStack {
                    Image(systemName: isCurrent && player.isPlaying ? "pause.fill" : "play.fill")
                    Text(mainButtonTitle)
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .disabled(chapters.isEmpty)

            if let d = book.description, !d.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(d)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(expanded ? nil : 4)
                    Button(expanded ? "收起" : "更多") { expanded.toggle() }
                        .font(.subheadline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var mainButtonTitle: String {
        if isCurrent { return player.isPlaying ? "暂停" : "继续播放" }
        return progress?.chapterId != nil ? "继续播放" : "开始播放"
    }

    @ViewBuilder
    private func chapterRow(_ ch: Chapter, _ i: Int) -> some View {
        let playingNow = isCurrent && player.index == i
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(ch.displayTitle(i + 1))
                    .font(.body)
                    .foregroundColor(playingNow ? .orange : .primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    if let d = ch.duration, d > 0 {
                        Text(formatTime(d))
                    }
                    if let p = ch.progressPosition, p > 5, let d = ch.duration, d > 0 {
                        Text("已听 \(min(100, Int(p / d * 100)))%")
                    }
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            Spacer()
            if playingNow {
                Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                    .foregroundColor(.orange)
            }
        }
        .contentShape(Rectangle())
    }

    private func mainAction(_ book: Book) {
        if isCurrent {
            player.togglePlay()
            player.showFullPlayer = true
            return
        }
        var idx = 0
        var pos: Double = 0
        if let cid = progress?.chapterId, let i = chapters.firstIndex(where: { $0.id == cid }) {
            idx = i
            pos = progress?.position ?? 0
        } else if let i = chapters.firstIndex(where: { ($0.progressPosition ?? 0) > 0 }) {
            idx = i
            pos = chapters[i].progressPosition ?? 0
        }
        play(book: book, index: idx, position: pos)
    }

    private func play(book: Book, index: Int, position: Double) {
        player.start(book: book, chapters: chapters, index: index, position: position)
        player.showFullPlayer = true
    }

    private func toggleFavorite(_ b: Book) {
        let now = !(b.isFavorite ?? false)
        book?.isFavorite = now
        Task {
            _ = try? await APIClient.shared.raw(now ? "POST" : "DELETE", "/api/favorites/\(b.id)")
        }
    }

    private func load() async {
        let api = APIClient.shared
        async let b = api.fetch(Book.self, "/api/books/\(bookId)")
        async let c = api.fetch([Chapter].self, "/api/books/\(bookId)/chapters")
        async let p = api.fetch(RecentItem.self, "/api/progress/\(bookId)")
        async let m = api.fetch(PageResponse<BookmarkItem>.self, "/api/bookmarks/books/\(bookId)", query: ["page_size": "100"])
        let (bb, cc, pp, mm) = await (b, c, p, m)
        bookmarks = mm?.items ?? []
        book = bb
        if let cc = cc {
            chapters = cc.enumerated().sorted { l, r in
                let li = l.element.chapterIndex ?? l.offset
                let ri = r.element.chapterIndex ?? r.offset
                return li < ri
            }.map { $0.element }
        }
        progress = pp
        failed = (bb == nil)
        loading = false
    }
}
