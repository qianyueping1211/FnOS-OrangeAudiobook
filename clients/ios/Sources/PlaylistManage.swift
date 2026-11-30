import SwiftUI

/// 书单「管理内容」：和网页端一致，分「已选」和「搜索添加」两页；可搜本地书架，开启在线书籍后也能搜在线书源，已选可拖动排序、删除。
struct PlaylistManageSheet: View {
    let playlistId: String
    let initial: [PlaylistItem]
    let onSaved: (Playlist) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: SettingsStore
    @State private var selected: [PlaylistItem] = []
    @State private var tab = 1          // 0 已选 / 1 搜索
    @State private var query = ""
    @State private var local: [Book] = []
    @State private var online: [OnlineBookItem] = []
    @State private var busy = false
    @State private var onlineError = ""
    @State private var importing = ""
    @State private var saving = false
    @State private var error: String?

    private func has(_ id: String) -> Bool { selected.contains { $0.itemType == "book" && $0.itemId == id } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text("已选（\(selected.count)）").tag(0)
                    Text("搜索添加").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16).padding(.vertical, 8)

                if tab == 0 { selectedList } else { searchList }
            }
            .navigationTitle("管理内容")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(saving ? "保存中…" : "保存") { save() }.disabled(saving)
                }
            }
            .alert("保存失败", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("好", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
        .onAppear { if selected.isEmpty { selected = initial } }
    }

    private var selectedList: some View {
        List {
            if selected.isEmpty {
                Text("还没有内容，去「搜索添加」里挑选").foregroundColor(.secondary)
            }
            ForEach(selected) { it in
                HStack(spacing: 12) {
                    if it.isSeries {
                        CoverView(url: it.series?.cover, corner: 8).frame(width: 48, height: 48)
                    } else if let b = it.book {
                        CoverView(url: coverFor(b, width: 150), corner: 8).frame(width: 48, height: 48)
                    }
                    Text(it.title).lineLimit(2)
                    Spacer()
                    if it.isSeries { Text("系列").font(.caption).foregroundColor(.secondary) }
                }
            }
            .onMove { selected.move(fromOffsets: $0, toOffset: $1) }
            .onDelete { selected.remove(atOffsets: $0) }
        }
        .listStyle(.plain)
        .environment(\.editMode, .constant(.active))
    }

    private var searchList: some View {
        List {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("搜索书名", text: $query)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
            }
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("输入书名搜索，点击即可加入或移出书单").foregroundColor(.secondary).font(.footnote)
            } else {
                Section(header: Text("书架")) {
                    if busy && local.isEmpty { ProgressView() }
                    else if local.isEmpty { Text("没有匹配的书").foregroundColor(.secondary) }
                    ForEach(local) { b in
                        Button { toggle(b) } label: {
                            HStack(spacing: 12) {
                                CoverView(url: coverFor(b, width: 150), corner: 8).frame(width: 48, height: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(b.displayTitle).foregroundColor(.primary).lineLimit(2)
                                    if let a = b.author, !a.isEmpty { Text(a).font(.caption).foregroundColor(.secondary) }
                                }
                                Spacer()
                                Image(systemName: has(b.id) ? "checkmark.circle.fill" : "plus.circle")
                                    .foregroundColor(has(b.id) ? .orange : .secondary)
                            }
                        }
                    }
                }
                if settings.onlineBooks {
                    Section(header: Text("在线书源")) {
                        if busy && online.isEmpty { ProgressView() }
                        else if online.isEmpty { Text(onlineError.isEmpty ? "没有在线结果" : onlineError).foregroundColor(.secondary) }
                        ForEach(online) { it in
                            Button { Task { await addOnline(it) } } label: {
                                HStack(spacing: 12) {
                                    CoverView(url: it.coverUrl.flatMap { URL(string: $0) }, corner: 8).frame(width: 48, height: 48)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(it.title ?? "未命名").foregroundColor(.primary).lineLimit(2)
                                        Text([it.author, it.narrator].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    if importing == it.id { ProgressView() } else { Image(systemName: "plus.circle").foregroundColor(.secondary) }
                                }
                            }
                            .disabled(!importing.isEmpty)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .task(id: query) { await runSearch() }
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
