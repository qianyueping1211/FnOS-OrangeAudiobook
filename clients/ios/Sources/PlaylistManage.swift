import SwiftUI

/// 书单「管理内容」：统一胶囊分段 + 无框通透列表 + 未输入时自动展示书架最近书籍方便一键勾选。
struct PlaylistManageSheet: View {
    let playlistId: String
    let initial: [PlaylistItem]
    let onSaved: (Playlist) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var settings: SettingsStore
    @State private var selected: [PlaylistItem] = []
    @State private var tab = 1          // 0 已选 / 1 搜索
    @State private var query = ""
    @State private var suggested: [Book] = []
    @State private var local: [Book] = []
    @State private var online: [OnlineBookItem] = []
    @State private var busy = false
    @State private var onlineError = ""
    @State private var importing = ""
    @State private var saving = false
    @State private var error: String?

    private func has(_ id: String) -> Bool {
        selected.contains { $0.itemType == "book" && $0.itemId == id }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                OrangeSegmentedControl(
                    titles: ["已选 (\(selected.count))", "搜索添加"],
                    selection: $tab
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)

                if tab == 0 {
                    selectedList
                } else {
                    searchList
                }
            }
            .background(PageBackdrop())
            .navigationTitle("管理内容")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(saving ? "保存中…" : "保存") { save() }
                        .fontWeight(.semibold)
                        .disabled(saving)
                }
            }
            .alert("保存失败", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("好", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
        .onAppear { if selected.isEmpty { selected = initial } }
        .task {
            if let p = await APIClient.shared.fetch(PageResponse<Book>.self, "/api/books/page", query: ["page_size": "24", "sort": "created"]) {
                suggested = p.items.filter { $0.libraryType != "source" }
            }
        }
    }

    private var selectedList: some View {
        List {
            if selected.isEmpty {
                ErrorBanner(text: "还没有内容，去「搜索添加」里挑选")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            ForEach(selected) { it in
                HStack(spacing: 12) {
                    if it.isSeries {
                        CoverView(url: it.series?.cover, corner: 8).frame(width: 48, height: 48)
                    } else if let b = it.book {
                        CoverView(url: coverFor(b, width: 150), corner: 8).frame(width: 48, height: 48)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(it.title)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(2)
                        if it.isSeries {
                            Text("系列").font(.caption).foregroundColor(Theme.accent)
                        } else if let a = it.book?.author, !a.isEmpty {
                            Text(a).font(.caption).foregroundColor(.secondary).lineLimit(1)
                        }
                    }
                    Spacer()
                }
                .listRowBackground(Color.clear)
            }
            .onMove { selected.move(fromOffsets: $0, toOffset: $1) }
            .onDelete { selected.remove(atOffsets: $0) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, .constant(.active))
    }

    private var searchList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 统一圆角搜索栏
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField("搜索书名、作者或演播者", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .glassSurface(cornerRadius: 12)
                .padding(.horizontal, 16)

                let trimmed = query.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty {
                    Text("从书架快速添加")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 16)

                    if suggested.isEmpty {
                        HStack { Spacer(); ProgressView().tint(Theme.accent); Spacer() }.padding(.top, 24)
                    } else {
                        bookSelectionList(suggested)
                    }
                } else {
                    Text("本地书架")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 16)

                    if busy && local.isEmpty {
                        HStack { Spacer(); ProgressView().tint(Theme.accent); Spacer() }.padding(.vertical, 12)
                    } else if local.isEmpty {
                        ErrorBanner(text: "书架里没有匹配的书").padding(.horizontal, 16)
                    } else {
                        bookSelectionList(local)
                    }

                    if settings.onlineBooks {
                        Text("在线书源")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 16)
                            .padding(.top, 6)

                        if busy && online.isEmpty {
                            HStack { Spacer(); ProgressView().tint(Theme.accent); Spacer() }.padding(.vertical, 12)
                        } else if online.isEmpty {
                            ErrorBanner(text: onlineError.isEmpty ? "没有在线结果" : onlineError).padding(.horizontal, 16)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(online.enumerated()), id: \.element.id) { idx, it in
                                    Button { Task { await addOnline(it) } } label: {
                                        HStack(spacing: 12) {
                                            CoverView(url: it.coverUrl.flatMap { URL(string: $0) }, corner: 9)
                                                .frame(width: 50, height: 50)
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(it.title ?? "未命名")
                                                    .font(.subheadline.weight(.medium))
                                                    .foregroundColor(.primary)
                                                    .lineLimit(2)
                                                    .multilineTextAlignment(.leading)
                                                if !it.creditText.isEmpty {
                                                    Text(it.creditText)
                                                        .font(.caption)
                                                        .foregroundColor(.secondary)
                                                        .lineLimit(1)
                                                }
                                            }
                                            Spacer()
                                            if importing == it.id {
                                                ProgressView().tint(Theme.accent)
                                            } else {
                                                Image(systemName: "plus.circle")
                                                    .font(.title3)
                                                    .foregroundColor(.secondary)
                                            }
                                        }
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(!importing.isEmpty)
                                    if idx < online.count - 1 {
                                        HairlineDivider(leading: 78)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .task(id: query) { await runSearch() }
    }

    private func bookSelectionList(_ books: [Book]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(books.enumerated()), id: \.element.id) { idx, b in
                Button { toggle(b) } label: {
                    HStack(spacing: 12) {
                        CoverView(url: coverFor(b, width: 150), corner: 9)
                            .frame(width: 50, height: 50)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(b.displayTitle)
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(.primary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            if let a = b.author, !a.isEmpty {
                                Text(a)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        Image(systemName: has(b.id) ? "checkmark.circle.fill" : "plus.circle")
                            .font(.title3)
                            .foregroundColor(has(b.id) ? Theme.accent : .secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if idx < books.count - 1 {
                    HairlineDivider(leading: 78)
                }
            }
        }
    }

    private func toggle(_ b: Book) {
        Haptic.tap()
        if let i = selected.firstIndex(where: { $0.itemType == "book" && $0.itemId == b.id }) {
            selected.remove(at: i)
        } else {
            selected.append(PlaylistItem(itemType: "book", itemId: b.id, book: b))
        }
    }

    private func addOnline(_ it: OnlineBookItem) async {
        importing = it.id
        defer { importing = "" }
        guard let id = await OnlineSearcher.importBook(it) else { onlineError = "打开这本书失败"; return }
        if let b = await APIClient.shared.fetch(Book.self, "/api/books/\(id)"), !has(id) {
            selected.append(PlaylistItem(itemType: "book", itemId: id, book: b))
            Haptic.done()
        }
    }

    private func runSearch() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { local = []; online = []; return }
        try? await Task.sleep(nanoseconds: 300_000_000)
        if Task.isCancelled { return }
        busy = true
        defer { busy = false }
        async let l = APIClient.shared.fetch(PageResponse<Book>.self, "/api/books/page", query: ["search": q, "page_size": "30"])
        if let p = await l, !Task.isCancelled {
            local = p.items.filter { $0.libraryType != "source" && ($0.title ?? "").lowercased().contains(q.lowercased()) }
        }
        if settings.onlineBooks {
            let r = await OnlineSearcher.search(q)
            if Task.isCancelled { return }
            online = r.items
            onlineError = r.error
        }
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                let (data, _) = try await APIClient.shared.raw("PUT", "/api/playlists/\(playlistId)", body: ["items": selected.map { $0.payload }])
                if let p = try? APIClient.shared.decoder.decode(Playlist.self, from: data) { onSaved(p) }
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
