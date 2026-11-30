import SwiftUI

// MARK: - 章节编辑（对齐飞牛网页端 PUT /api/books/:id/chapters/batch）

private struct ChapterDraft: Identifiable {
    let id: String
    var title: String
    var chapterIndex: Int
    var isExtra: Int
    var modified: Bool = false
}

struct ChapterManagerSheet: View {
    let bookId: String
    let initialChapters: [Chapter]
    var onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var drafts: [ChapterDraft] = []
    @State private var search = ""
    @State private var editingDraftId: String?
    @State private var showBatchReplace = false
    @State private var findText = ""
    @State private var replaceText = ""
    @State private var saving = false
    @State private var errorText: String?

    private var modifiedCount: Int {
        drafts.filter(\.modified).count
    }

    private var visibleIndices: [Int] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return Array(drafts.indices) }
        return drafts.indices.filter { drafts[$0].title.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // 搜索 + 批量快捷工具栏
                VStack(spacing: 10) {
                    DSSearchField(placeholder: "筛选章节标题", text: $search)
                    HStack(spacing: 8) {
                        Button {
                            Haptic.tap()
                            reindexAll()
                        } label: {
                            DSChip(title: "一键重排编号", active: false)
                        }
                        .buttonStyle(.plain)

                        Button {
                            Haptic.tap()
                            showBatchReplace.toggle()
                        } label: {
                            DSChip(title: "批量替换标题", active: showBatchReplace)
                        }
                        .buttonStyle(.plain)

                        Spacer()
                        if modifiedCount > 0 {
                            DSTag(title: "已改 \(modifiedCount) 项")
                        }
                    }

                    if showBatchReplace {
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                DSTextField(placeholder: "查找文本", text: $findText)
                                DSTextField(placeholder: "替换为（留空即删除）", text: $replaceText)
                            }
                            DSSecondaryButton(title: "应用批量替换", icon: "wand.and.stars") {
                                applyBatchReplace()
                            }
                        }
                        .padding(12)
                        .glassSurface(cornerRadius: DS.Radius.card)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                if let e = errorText {
                    Text(e)
                        .font(.caption)
                        .foregroundColor(.red)
                        .padding(.horizontal, 16)
                }

                // 章节列表
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(visibleIndices.enumerated()), id: \.element) { pos, idx in
                            let item = drafts[idx]
                            VStack(spacing: 0) {
                                HStack(spacing: 10) {
                                    Text("\(item.chapterIndex)")
                                        .font(.caption.monospacedDigit().weight(.semibold))
                                        .foregroundColor(item.modified ? Theme.accent : .secondary)
                                        .frame(width: 30, alignment: .center)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title.isEmpty ? "第 \(item.chapterIndex) 章" : item.title)
                                            .font(.subheadline.weight(item.modified ? .semibold : .regular))
                                            .foregroundColor(item.modified ? Theme.accent : .primary)
                                            .lineLimit(1)
                                        if item.isExtra == 1 {
                                            Text("番外")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundColor(Theme.accent)
                                        }
                                    }

                                    Spacer()

                                    Button {
                                        Haptic.tap()
                                        drafts[idx].isExtra = item.isExtra == 1 ? 0 : 1
                                        drafts[idx].modified = true
                                    } label: {
                                        Text(item.isExtra == 1 ? "番外" : "正文")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(item.isExtra == 1 ? .white : .secondary)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(
                                                Capsule().fill(item.isExtra == 1 ? Theme.accent : Color.white.opacity(0.10))
                                            )
                                    }
                                    .buttonStyle(.plain)

                                    Image(systemName: "pencil")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    editingDraftId = item.id
                                }

                                if pos < visibleIndices.count - 1 {
                                    HairlineDivider(leading: 54)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
            .background(SheetBackdrop())
            .navigationTitle("章节编辑 (\(drafts.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }.foregroundColor(.secondary)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(saving ? "保存中…" : "保存") {
                        saveAll()
                    }
                    .fontWeight(.semibold)
                    .foregroundColor(Theme.accent)
                    .disabled(saving || modifiedCount == 0)
                }
            }
            .sheet(isPresented: Binding(get: { editingDraftId != nil }, set: { if !$0 { editingDraftId = nil } })) {
                if let id = editingDraftId, let idx = drafts.firstIndex(where: { $0.id == id }) {
                    SingleChapterEditSheet(draft: $drafts[idx])
                }
            }
            .onAppear {
                if drafts.isEmpty {
                    drafts = initialChapters.enumerated().map { idx, ch in
                        ChapterDraft(
                            id: ch.id,
                            title: ch.title ?? ch.displayTitle(index: idx),
                            chapterIndex: ch.chapterIndex ?? (idx + 1),
                            isExtra: ch.isExtra ?? 0
                        )
                    }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func reindexAll() {
        for i in drafts.indices {
            let expected = i + 1
            if drafts[i].chapterIndex != expected {
                drafts[i].chapterIndex = expected
                drafts[i].modified = true
            }
        }
    }

    private func applyBatchReplace() {
        let f = findText
        guard !f.isEmpty else { return }
        for i in drafts.indices {
            if drafts[i].title.contains(f) {
                drafts[i].title = drafts[i].title.replacingOccurrences(of: f, with: replaceText)
                drafts[i].modified = true
            }
        }
        Haptic.done()
    }

    private func saveAll() {
        let changed = drafts.filter(\.modified)
        guard !changed.isEmpty else { return }
        saving = true
        errorText = nil
        let updates: [[String: Any]] = changed.map { d in
            [
                "id": d.id,
                "title": d.title,
                "chapter_index": d.chapterIndex,
                "is_extra": d.isExtra
            ]
        }
        Task {
            do {
                try await APIClient.shared.raw("PUT", "/api/books/\(bookId)/chapters/batch", body: ["updates": updates])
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

private struct SingleChapterEditSheet: View {
    @Binding var draft: ChapterDraft
    @Environment(\.dismiss) private var dismiss
    @State private var title: String = ""
    @State private var indexText: String = ""
    @State private var isExtra: Int = 0

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("章节标题").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                DSTextField(placeholder: "章节标题", text: $title, icon: "text.alignleft")

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("章节序号").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                        DSTextField(placeholder: "序号", text: $indexText, keyboard: .numberPad)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("章节类型").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                        OrangeSegmentedControl(titles: ["正文", "番外"], selection: $isExtra)
                            .frame(height: 48)
                    }
                }

                DSPrimaryButton(title: "确定") {
                    draft.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let n = Int(indexText.trimmingCharacters(in: .whitespaces)), n >= 0 {
                        draft.chapterIndex = n
                    }
                    draft.isExtra = isExtra
                    draft.modified = true
                    dismiss()
                }
                .padding(.top, 4)
                Spacer()
            }
            .padding(18)
            .background(SheetBackdrop())
            .navigationTitle("编辑章节")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }.foregroundColor(.secondary)
                }
            }
            .onAppear {
                title = draft.title
                indexText = "\(draft.chapterIndex)"
                isExtra = draft.isExtra
            }
        }
        .presentationDetents([.height(310)])
    }
}

// MARK: - 在线刮削（对齐飞牛网页端 POST /api/books/:id/scrape-diff & scrape-apply）

private struct ScrapeMetadataDTO: Decodable {
    let title: String?
    let author: String?
    let narrator: String?
    let description: String?
    let coverUrl: String?
    let tags: [String]?
    let genre: String?
}

private struct ScrapeDiffDTO: Decodable {
    let current: ScrapeMetadataDTO
    let scraped: ScrapeMetadataDTO
}

struct ScrapeBookSheet: View {
    let book: Book
    var onApplied: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""
    @State private var author: String = ""
    @State private var narrator: String = ""
    @State private var loading = false
    @State private var applying = false
    @State private var errorText: String?
    @State private var diff: ScrapeDiffDTO?

    @State private var selCover = true
    @State private var selTitle = true
    @State private var selAuthor = true
    @State private var selNarrator = true
    @State private var selGenre = true
    @State private var selTags = true
    @State private var selDesc = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 搜索刮削输入区
                    VStack(alignment: .leading, spacing: 10) {
                        Text("刮削关键词").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                        DSTextField(placeholder: "输入书名进行在线刮削", text: $query, icon: "magnifyingglass", submit: .search)
                        HStack(spacing: 10) {
                            DSTextField(placeholder: "作者（可选）", text: $author)
                            DSTextField(placeholder: "演播者（可选）", text: $narrator)
                        }
                        DSPrimaryButton(
                            title: loading ? "正在刮削…" : (diff == nil ? "开始在线刮削" : "重新刮削"),
                            icon: "sparkles",
                            loading: loading,
                            disabled: query.trimmingCharacters(in: .whitespaces).isEmpty
                        ) {
                            runScrape()
                        }
                    }
                    .padding(16)
                    .glassSurface(cornerRadius: DS.Radius.card)

                    if let e = errorText {
                        Text(e)
                            .font(.caption)
                            .foregroundColor(.red)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.input, style: .continuous))
                    }

                    // 刮削结果对比卡片
                    if let d = diff {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("勾选需要应用的刮削字段")
                                .font(.caption.weight(.bold))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 4)

                            if let cover = d.scraped.coverUrl, !cover.isEmpty {
                                HStack(spacing: 14) {
                                    CoverView(url: URL(string: cover), corner: DS.Radius.coverSm)
                                        .frame(width: 64, height: 64)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("封面图片").font(.subheadline.weight(.semibold))
                                        Text("使用刮削到的新封面").font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Toggle("", isOn: $selCover).labelsHidden().tint(Theme.accent)
                                }
                                .padding(14)
                                .glassSurface(cornerRadius: DS.Radius.card)
                            }

                            VStack(spacing: 0) {
                                diffRow("书名", current: d.current.title, scraped: d.scraped.title, selected: $selTitle)
                                HairlineDivider(leading: 16)
                                diffRow("作者", current: d.current.author, scraped: d.scraped.author, selected: $selAuthor)
                                HairlineDivider(leading: 16)
                                diffRow("演播者", current: d.current.narrator, scraped: d.scraped.narrator, selected: $selNarrator)
                                HairlineDivider(leading: 16)
                                diffRow("分类", current: d.current.genre, scraped: d.scraped.genre, selected: $selGenre)
                                HairlineDivider(leading: 16)
                                diffRow("标签", current: d.current.tags?.joined(separator: ", "), scraped: d.scraped.tags?.joined(separator: ", "), selected: $selTags)
                                HairlineDivider(leading: 16)
                                diffRow("简介", current: d.current.description, scraped: d.scraped.description, selected: $selDesc, multiline: true)
                            }
                            .glassSurface(cornerRadius: DS.Radius.card)

                            DSPrimaryButton(
                                title: applying ? "正在应用…" : "应用选中的刮削结果",
                                icon: "checkmark.circle.fill",
                                loading: applying
                            ) {
                                applyScrape(d)
                            }
                            .padding(.top, 4)
                        }
                    }
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .background(SheetBackdrop())
            .navigationTitle("在线刮削")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }.foregroundColor(.secondary)
                }
            }
            .onAppear {
                if query.isEmpty { query = book.title ?? "" }
                if author.isEmpty { author = book.author ?? "" }
                if narrator.isEmpty { narrator = book.narrator ?? "" }
            }
        }
        .presentationDetents([.large])
    }

    @ViewBuilder
    private func diffRow(_ label: String, current: String?, scraped: String?, selected: Binding<Bool>, multiline: Bool = false) -> some View {
        let sVal = (scraped ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !sVal.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(label).font(.caption.weight(.bold)).foregroundColor(Theme.accent)
                    if let c = current, !c.isEmpty, c != sVal {
                        Text("原：\(c)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(multiline ? 2 : 1)
                    }
                    Text(sVal)
                        .font(.subheadline)
                        .foregroundColor(.primary)
                        .lineLimit(multiline ? 4 : 2)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: selected).labelsHidden().tint(Theme.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
    }

    private func runScrape() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        loading = true
        errorText = nil
        var body: [String: Any] = ["query": q]
        let a = author.trimmingCharacters(in: .whitespacesAndNewlines)
        let n = narrator.trimmingCharacters(in: .whitespacesAndNewlines)
        if !a.isEmpty { body["author"] = a }
        if !n.isEmpty { body["narrator"] = n }

        Task {
            do {
                let res: ScrapeDiffDTO = try await APIClient.shared.post("/api/books/\(book.id)/scrape-diff", body: body)
                diff = res
                Haptic.done()
            } catch {
                errorText = error.localizedDescription
            }
            loading = false
        }
    }

    private func applyScrape(_ d: ScrapeDiffDTO) {
        applying = true
        errorText = nil
        var fields: [String: [String: Any]] = [:]
        if selCover, let v = d.scraped.coverUrl, !v.isEmpty { fields["cover_url"] = ["value": v] }
        if selTitle, let v = d.scraped.title, !v.isEmpty { fields["title"] = ["value": v] }
        if selAuthor, let v = d.scraped.author, !v.isEmpty { fields["author"] = ["value": v] }
        if selNarrator, let v = d.scraped.narrator, !v.isEmpty { fields["narrator"] = ["value": v] }
        if selGenre, let v = d.scraped.genre, !v.isEmpty { fields["genre"] = ["value": v] }
        if selTags, let v = d.scraped.tags, !v.isEmpty { fields["tags"] = ["value": v] }
        if selDesc, let v = d.scraped.description, !v.isEmpty { fields["description"] = ["value": v] }

        guard !fields.isEmpty else {
            applying = false
            return
        }
        let body: [String: Any] = [
            "fields": fields,
            "apply_metadata": true
        ]
        Task {
            do {
                try await APIClient.shared.raw("POST", "/api/books/\(book.id)/scrape-apply", body: body)
                Haptic.done()
                onApplied()
                dismiss()
            } catch {
                errorText = error.localizedDescription
            }
            applying = false
        }
    }
}
