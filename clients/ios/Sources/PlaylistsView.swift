import SwiftUI

struct PlaylistsView: View {
    @State private var lists: [Playlist] = []
    @State private var loaded = false
    @State private var showNew = false
    @State private var newTitle = ""
    @State private var errorText: String?

    var body: some View {
        ScrollView {
            if loaded && lists.isEmpty {
                ErrorBanner(text: "还没有书单，点右上角 + 新建一个")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16, alignment: .top)], spacing: 20) {
                ForEach(lists) { p in
                    NavigationLink(value: PlaylistRoute(id: p.id)) { card(p) }
                        .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .navigationTitle("书单")
        .navigationDestination(for: PlaylistRoute.self) { r in
            PlaylistDetailView(playlistId: r.id) { Task { await load() } }
        }
        .navigationDestination(for: BookRoute.self) { BookDetailView(bookId: $0.id) }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    newTitle = ""
                    showNew = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .alert("新建书单", isPresented: $showNew) {
            TextField("书单名称", text: $newTitle)
            Button("创建") { create() }
            Button("取消", role: .cancel) {}
        }
        .alert("出错了", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await load() }
        .task { await load() }
    }

    private func card(_ p: Playlist) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CoverView(url: p.books?.first.flatMap { coverFor($0, width: 300) }, corner: 14)
            Text(p.title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.primary)
                .lineLimit(1)
            Text("\(p.count) 本书")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private func create() {
        let t = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        Task {
            do {
                try await APIClient.shared.raw("POST", "/api/playlists", body: ["title": t, "book_ids": [String]()])
                await load()
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func load() async {
        if let r = await APIClient.shared.fetch([Playlist].self, "/api/playlists") { lists = r }
        loaded = true
    }
}

struct PlaylistDetailView: View {
    let playlistId: String
    var onChange: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var playlist: Playlist?
    @State private var confirmDelete = false
    @State private var showRename = false
    @State private var renameText = ""
    @State private var errorText: String?

    var body: some View {
        List {
            if let p = playlist {
                if let d = p.description, !d.isEmpty {
                    Section { Text(d).foregroundColor(.secondary) }
                }
                Section(header: Text("共 \(p.count) 本")) {
                    ForEach(p.books ?? []) { b in
                        NavigationLink(value: BookRoute(id: b.id)) { BookRow(book: b) }
                    }
                    .onDelete { offsets in remove(offsets) }
                }
            } else {
                HStack { Spacer(); ProgressView(); Spacer() }
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(playlist?.title ?? "书单")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        renameText = playlist?.title ?? ""
                        showRename = true
                    } label: {
                        Label("重命名", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label("删除书单", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .alert("重命名书单", isPresented: $showRename) {
            TextField("书单名称", text: $renameText)
            Button("保存") { rename() }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("确定要删除这个书单吗？书籍本身不会被删除。", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除书单", role: .destructive) { deleteList() }
            Button("取消", role: .cancel) {}
        }
        .alert("出错了", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await load() }
        .task { await load() }
    }

    private func remove(_ offsets: IndexSet) {
        guard let p = playlist else { return }
        var ids = (p.books ?? []).map { $0.id }
        ids.remove(atOffsets: offsets)
        Task {
            do {
                try await APIClient.shared.raw("PUT", "/api/playlists/\(playlistId)", body: ["book_ids": ids])
                await load()
                onChange()
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func rename() {
        let t = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        Task {
            do {
                try await APIClient.shared.raw("PUT", "/api/playlists/\(playlistId)", body: ["title": t])
                await load()
                onChange()
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func deleteList() {
        Task {
            do {
                try await APIClient.shared.raw("DELETE", "/api/playlists/\(playlistId)")
                onChange()
                dismiss()
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func load() async {
        if let p = await APIClient.shared.fetch(Playlist.self, "/api/playlists/\(playlistId)") { playlist = p }
    }
}

/// 在书籍详情页里把书加入书单。
struct AddToPlaylistSheet: View {
    let bookId: String

    @Environment(\.dismiss) private var dismiss
    @State private var lists: [Playlist] = []
    @State private var newTitle = ""
    @State private var message: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            List {
                Section(header: Text("新建书单")) {
                    HStack {
                        TextField("书单名称", text: $newTitle)
                        Button("创建并加入") { createAndAdd() }
                            .disabled(busy || newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section(header: Text("加入已有书单")) {
                    if lists.isEmpty {
                        Text("还没有书单").foregroundColor(.secondary)
                    }
                    ForEach(lists) { p in
                        Button {
                            add(to: p)
                        } label: {
                            HStack {
                                Text(p.title).foregroundColor(.primary)
                                Spacer()
                                Text("\(p.count) 本").font(.caption).foregroundColor(.secondary)
                            }
                        }
                        .disabled(busy)
                    }
                }
                if let m = message {
                    Section { Text(m).font(.footnote).foregroundColor(.secondary) }
                }
            }
            .navigationTitle("加入书单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .task { await load() }
        }
        .presentationDetents([.medium, .large])
    }

    private func load() async {
        if let r = await APIClient.shared.fetch([Playlist].self, "/api/playlists") { lists = r }
    }

    private func add(to p: Playlist) {
        busy = true
        Task {
            defer { busy = false }
            // 列表接口只带前几本，这里取完整书单再追加
            guard let full = await APIClient.shared.fetch(Playlist.self, "/api/playlists/\(p.id)") else {
                message = "读取书单失败"
                return
            }
            var ids = (full.books ?? []).map { $0.id }
            if ids.contains(bookId) {
                message = "「\(p.title)」里已经有这本书了"
                return
            }
            ids.append(bookId)
            do {
                try await APIClient.shared.raw("PUT", "/api/playlists/\(p.id)", body: ["book_ids": ids])
                message = "已加入「\(p.title)」"
                await load()
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func createAndAdd() {
        let t = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await APIClient.shared.raw("POST", "/api/playlists", body: ["title": t, "book_ids": [bookId]])
                message = "已创建「\(t)」并加入"
                newTitle = ""
                await load()
            } catch {
                message = error.localizedDescription
            }
        }
    }
}
