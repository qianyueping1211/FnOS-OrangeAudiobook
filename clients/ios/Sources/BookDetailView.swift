import SwiftUI

struct BookDetailView: View {
    let bookId: String

    @ObservedObject private var player = PlayerManager.shared
    @Environment(\.colorScheme) private var scheme
    @State private var book: Book?
    @State private var chapters: [Chapter] = []
    @State private var progress: RecentItem?
    @State private var loading = true
    @State private var failed = false
    @State private var expanded = false
    @State private var showAddList = false
    @State private var showEditBook = false
    @State private var showChapterManager = false
    @State private var showScrape = false
    @State private var bookmarks: [BookmarkItem] = []
    @State private var tab = 0          // 0 正文 / 1 番外
    @State private var group = 0
    @State private var ascending = true

    private let groupSize = 50
    private var isCurrent: Bool { player.book?.id == bookId }

    private var extraIdx: [Int] { chapters.indices.filter { chapters[$0].isExtra == 1 } }
    private var mainIdx: [Int] { chapters.indices.filter { chapters[$0].isExtra != 1 } }
    private var tabIdx: [Int] { (tab == 1 && !extraIdx.isEmpty) ? extraIdx : mainIdx }
    private var groups: [[Int]] {
        let all = tabIdx
        return stride(from: 0, to: all.count, by: groupSize).map { Array(all[$0..<min($0 + groupSize, all.count)]) }
    }
    private var visibleIndices: [Int] {
        guard groups.indices.contains(group) else { return [] }
        let items = groups[group]
        return ascending ? items : items.reversed()
    }

    private var targetChapterIndex: Int? {
        if isCurrent, chapters.indices.contains(player.index) { return player.index }
        return resumeIndex
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if let book = book {
                    VStack(spacing: 16) {
                        header(book)

                        if !bookmarks.isEmpty {
                            bookmarksCard(book)
                        }

                        chaptersCard(book, proxy: proxy)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                } else if loading {
                    HStack { Spacer(); ProgressView(); Spacer() }
                        .padding(.top, 80)
                } else if failed {
                    ErrorBanner(text: "加载失败，请返回重试")
                        .padding(.top, 60)
                }
            }
        }
        .background(AmbientGlowBackdrop(url: book.flatMap { coverFor($0, width: 400) }))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let book = book {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 14) {
                        Menu {
                            Button {
                                showEditBook = true
                            } label: {
                                Label("编辑元数据", systemImage: "pencil")
                            }
                            Button {
                                showChapterManager = true
                            } label: {
                                Label("章节编辑", systemImage: "list.bullet.rectangle")
                            }
                            Button {
                                showScrape = true
                            } label: {
                                Label("在线刮削", systemImage: "sparkles")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        Button {
                            showAddList = true
                        } label: {
                            Image(systemName: "text.badge.plus")
                        }
                        Button {
                            toggleFavorite(book)
                        } label: {
                            Image(systemName: (book.isFavorite ?? false) ? "heart.fill" : "heart")
                                .foregroundColor((book.isFavorite ?? false) ? Theme.accent : .primary)
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .sheet(isPresented: $showAddList) { AddToPlaylistSheet(bookId: bookId) }
        .sheet(isPresented: $showEditBook) {
            if let b = book {
                EditBookSheet(book: b) {
                    Task { await load() }
                }
            }
        }
        .sheet(isPresented: $showChapterManager) {
            ChapterManagerSheet(bookId: bookId, initialChapters: chapters) {
                Task { await load() }
            }
        }
        .sheet(isPresented: $showScrape) {
            if let b = book {
                ScrapeBookSheet(book: b) {
                    Task { await load() }
                }
            }
        }
        .task { await load() }
    }

    // MARK: - 方案 B 详情页头部

    @ViewBuilder
    private func header(_ book: Book) -> some View {
        VStack(spacing: 14) {
            CoverView(url: coverFor(book, width: 600), corner: DS.Radius.coverLg)
                .frame(width: 184, height: 184)
                .shadow(color: .black.opacity(scheme == .dark ? 0.52 : 0.25), radius: 22, y: 12)

            VStack(spacing: 6) {
                Text(book.displayTitle)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                HStack(spacing: 12) {
                    Label(book.author?.isEmpty == false ? book.author! : "未知作者", systemImage: "person")
                    Label(book.narrator?.isEmpty == false ? book.narrator! : "未知演播", systemImage: "mic")
                    Label("\(chapters.count) 章", systemImage: "music.note.list")
                }
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
            }

            if let tags = book.tags, !tags.isEmpty {
                let list = tags.split(whereSeparator: { $0 == "," || $0 == "，" })
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DS.Space.sm) {
                        ForEach(list, id: \.self) { t in
                            DSTag(title: t)
                        }
                    }
                }
            }

            // 统一 48pt 等高双操作栏
            HStack(spacing: DS.Space.md) {
                DSPrimaryButton(
                    title: mainButtonTitle,
                    icon: isCurrent && player.isPlaying ? "pause.fill" : "play.fill",
                    disabled: chapters.isEmpty
                ) {
                    mainAction(book)
                }

                DSSecondaryButton(title: "书单", icon: "text.badge.plus") {
                    showAddList = true
                }
            }

            if let d = book.description, !d.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(d)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(expanded ? nil : 3)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                    } label: {
                        Text(expanded ? "收起简介" : "展开全部 ›")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(Theme.accent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .glassSurface(cornerRadius: 16)
            }
        }
    }

    // MARK: - 书签卡片

    private func bookmarksCard(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("书签（\(bookmarks.count)）")
                .font(.subheadline.weight(.bold))
            ForEach(bookmarks) { bm in
                Button {
                    if let i = chapters.firstIndex(where: { $0.id == bm.chapterId }) {
                        play(book: book, index: i, position: bm.position)
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "bookmark.fill")
                            .foregroundColor(Theme.accent)
                            .font(.subheadline)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(bm.chapterTitle ?? "章节")
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                            Text(formatTime(bm.position) + ((bm.note ?? "").isEmpty ? "" : " · " + (bm.note ?? "")))
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Image(systemName: "play.circle")
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .glassSurface(cornerRadius: 18)
    }

    // MARK: - 章节列表（支持 50 章分组 + 定位当前章）

    private func chaptersCard(_ book: Book, proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if extraIdx.isEmpty {
                    Text("章节列表（\(chapters.count)）")
                        .font(.subheadline.weight(.bold))
                } else {
                    OrangeSegmentedControl(
                        titles: ["正文 (\(mainIdx.count))", "番外 (\(extraIdx.count))"],
                        selection: $tab
                    )
                    .frame(maxWidth: 190)
                    .onChange(of: tab) { _ in group = 0 }
                }

                Spacer(minLength: 4)

                if let target = targetChapterIndex {
                    Button {
                        Haptic.tap()
                        locateChapter(target, proxy: proxy)
                    } label: {
                        Label("定位当前", systemImage: "scope")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(Theme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Theme.accent.opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    Haptic.tap()
                    ascending.toggle()
                } label: {
                    Image(systemName: ascending ? "arrow.down" : "arrow.up")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                        .padding(7)
                        .background(Theme.glassFill(scheme), in: Circle())
                }
                .buttonStyle(.plain)
            }

            if groups.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DS.Space.sm) {
                        ForEach(groups.indices, id: \.self) { gi in
                            Button {
                                Haptic.tap()
                                group = gi
                            } label: {
                                DSChip(
                                    title: "\(gi * groupSize + 1)-\(gi * groupSize + groups[gi].count)",
                                    active: group == gi
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            LazyVStack(spacing: 6) {
                ForEach(visibleIndices, id: \.self) { i in
                    Button {
                        Haptic.tap()
                        play(book: book, index: i, position: 0)
                    } label: {
                        chapterRow(chapters[i], i)
                    }
                    .buttonStyle(.plain)
                    .id(i)
                }
            }
        }
        .padding(14)
        .glassSurface(cornerRadius: 18)
    }

    private func locateChapter(_ idx: Int, proxy: ScrollViewProxy) {
        if extraIdx.contains(idx) {
            tab = 1
        } else {
            tab = 0
        }
        if let gi = groups.firstIndex(where: { $0.contains(idx) }) {
            group = gi
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(.easeInOut(duration: 0.35)) {
                proxy.scrollTo(idx, anchor: .center)
            }
        }
    }

    private var resumeIndex: Int? {
        if let cid = progress?.chapterId, let i = chapters.firstIndex(where: { $0.id == cid }) { return i }
        return chapters.firstIndex(where: { ($0.progressPosition ?? 0) > 0 })
    }

    private var mainButtonTitle: String {
        if isCurrent {
            let t = player.chapters.indices.contains(player.index) ? player.chapters[player.index].displayTitle(player.index + 1) : ""
            return player.isPlaying ? "正在播放 · \(t)" : "继续播放 · \(t)"
        }
        if let i = resumeIndex { return "继续播放 · " + chapters[i].displayTitle(i + 1) }
        return "立即播放"
    }

    @ViewBuilder
    private func chapterRow(_ ch: Chapter, _ i: Int) -> some View {
        let playingNow = isCurrent && player.index == i
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(ch.displayTitle(i + 1))
                    .font(.subheadline.weight(playingNow ? .bold : .regular))
                    .foregroundColor(playingNow ? Theme.accent : .primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    if let d = ch.duration, d > 0 {
                        Text(formatTime(d))
                    }
                    if let p = ch.progressPosition, p > 5, let d = ch.duration, d > 0 {
                        let pct = min(100, Int(p / d * 100))
                        Text(pct >= 95 ? "已听完" : "已听 \(pct)%")
                            .foregroundColor(pct >= 95 ? .green : Theme.accent)
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
            }
            Spacer()
            if playingNow {
                Image(systemName: player.isPlaying ? "waveform" : "speaker.wave.2.fill")
                    .font(.subheadline)
                    .foregroundColor(Theme.accent)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(playingNow ? Theme.accent.opacity(0.16) : Color.clear)
        )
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
        Haptic.tap()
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
        // 自动切到当前进度所在分组
        if let target = targetChapterIndex, let gi = groups.firstIndex(where: { $0.contains(target) }) {
            group = gi
        }
    }
}

/// 方案 B 现代编辑书籍元数据弹窗（对齐飞牛网页端 PUT /api/books/:id）
struct EditBookSheet: View {
    let book: Book
    var onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var author: String
    @State private var narrator: String
    @State private var yearText: String
    @State private var genre: String
    @State private var tags: String
    @State private var skipIntroText: String
    @State private var skipOutroText: String
    @State private var description: String
    @State private var saving = false
    @State private var errorText: String?

    init(book: Book, onSaved: @escaping () -> Void) {
        self.book = book
        self.onSaved = onSaved
        _title = State(initialValue: book.title ?? "")
        _author = State(initialValue: book.author ?? "")
        _narrator = State(initialValue: book.narrator ?? "")
        _yearText = State(initialValue: book.year.map(String.init) ?? "")
        _genre = State(initialValue: book.genre ?? "")
        _tags = State(initialValue: book.tags ?? "")
        _skipIntroText = State(initialValue: book.skipIntro.map(String.init) ?? "0")
        _skipOutroText = State(initialValue: book.skipOutro.map(String.init) ?? "0")
        _description = State(initialValue: book.description ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    fieldGroup("书名") {
                        DSTextField(placeholder: "书籍标题", text: $title, icon: "book")
                    }
                    fieldGroup("作者") {
                        DSTextField(placeholder: "作者", text: $author, icon: "person")
                    }
                    fieldGroup("演播者") {
                        DSTextField(placeholder: "演播者", text: $narrator, icon: "mic")
                    }
                    HStack(spacing: 12) {
                        fieldGroup("年份") {
                            DSTextField(placeholder: "如 2024", text: $yearText, keyboard: .numberPad)
                        }
                        fieldGroup("分类") {
                            DSTextField(placeholder: "如 小说", text: $genre)
                        }
                    }
                    fieldGroup("标签（逗号分隔）") {
                        DSTextField(placeholder: "如 悬疑, 推理", text: $tags, icon: "tag")
                    }
                    HStack(spacing: 12) {
                        fieldGroup("跳过片头（秒）") {
                            DSTextField(placeholder: "0", text: $skipIntroText, keyboard: .numberPad)
                        }
                        fieldGroup("跳过片尾（秒）") {
                            DSTextField(placeholder: "0", text: $skipOutroText, keyboard: .numberPad)
                        }
                    }
                    fieldGroup("简介") {
                        TextField("书籍简介（可选）", text: $description, axis: .vertical)
                            .lineLimit(3...6)
                            .font(.subheadline)
                            .padding(12)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: DS.Radius.input, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: DS.Radius.input, style: .continuous)
                                    .stroke(Color.white.opacity(0.10), lineWidth: 1)
                            )
                    }

                    if let e = errorText {
                        Text(e)
                            .font(.caption)
                            .foregroundColor(.red)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.input, style: .continuous))
                    }

                    DSPrimaryButton(
                        title: saving ? "保存中…" : "保存修改",
                        loading: saving,
                        disabled: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ) {
                        save()
                    }
                    .padding(.top, 4)
                }
                .padding(18)
            }
            .background(SheetBackdrop())
            .navigationTitle("编辑书籍")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }.foregroundColor(.secondary)
                }
            }
        }
        .presentationDetents([.large])
    }

    @ViewBuilder
    private func fieldGroup<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func save() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        saving = true
        errorText = nil
        var body: [String: Any] = [
            "title": t,
            "author": author.trimmingCharacters(in: .whitespacesAndNewlines),
            "narrator": narrator.trimmingCharacters(in: .whitespacesAndNewlines),
            "genre": genre.trimmingCharacters(in: .whitespacesAndNewlines),
            "tags": tags.trimmingCharacters(in: .whitespacesAndNewlines),
            "description": description.trimmingCharacters(in: .whitespacesAndNewlines),
            "skip_intro": Int(skipIntroText.trimmingCharacters(in: .whitespaces)) ?? 0,
            "skip_outro": Int(skipOutroText.trimmingCharacters(in: .whitespaces)) ?? 0,
            "manual_corrected": true
        ]
        if let y = Int(yearText.trimmingCharacters(in: .whitespaces)), y > 0 {
            body["year"] = y
        }
        Task {
            do {
                try await APIClient.shared.raw("PUT", "/api/books/\(book.id)", body: body)
                Haptic.done()
                onSaved()
                dismiss()
            } catch {
                errorText = error.localizedDescription
            }
            saving = false
        }
    }
}
