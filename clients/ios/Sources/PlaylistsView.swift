import SwiftUI

struct PlaylistsView: View {
    @State private var lists: [Playlist] = []
    @State private var loaded = false
    @State private var showNew = false
    @State private var newTitle = ""
    @State private var newDesc = ""
    @State private var errorText: String?

    var body: some View {
        ScrollView {
            if loaded && lists.isEmpty {
                ErrorBanner(text: "还没有书单，点右上角 + 新建一个")
                    .padding(.top, 48)
            }
            // 与首页、书架完全统一的「无外框大封面 + 下方文字」网格规范
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: 16, alignment: .top)], spacing: 22) {
                ForEach(lists) { p in
                    NavigationLink(value: PlaylistRoute(id: p.id)) { card(p) }
                        .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .background(PageBackdrop())
        .navigationTitle("书单")
        .navigationDestination(for: PlaylistRoute.self) { r in
            PlaylistDetailView(playlistId: r.id) { Task { await load() } }
        }
        .navigationDestination(for: BookRoute.self) { BookDetailView(bookId: $0.id) }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    newTitle = ""
                    newDesc = ""
                    showNew = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundColor(Theme.accent)
                }
            }
        }
        .sheet(isPresented: $showNew) {
            NavigationStack {
                VStack(spacing: 14) {
                    DSTextField(placeholder: "书单名称", text: $newTitle, icon: "music.note.list", submit: .next)
                    DSTextField(placeholder: "简介（可选）", text: $newDesc, icon: "text.alignleft", submit: .done)
                    DSPrimaryButton(
                        title: "创建书单",
                        disabled: newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ) {
                        create()
                    }
                    .padding(.top, 4)
                    Spacer()
                }
                .padding(18)
                .background(SheetBackdrop())
                .navigationTitle("新建书单")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("取消") { showNew = false }.foregroundColor(.secondary)
                    }
                }
            }
            .presentationDetents([.height(280)])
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
        let coverURLs: [URL?] = (p.books ?? []).prefix(4).map { coverFor($0, width: 300) }
        return VStack(alignment: .leading, spacing: 8) {
            PlaylistCollageCover(urls: coverURLs, corner: DS.Radius.coverMd)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(p.description?.isEmpty == false ? p.description! : "\(p.count) 部有声书")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private func create() {
        let t = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let d = newDesc.trimmingCharacters(in: .whitespacesAndNewlines)
        showNew = false
        Task {
            do {
                var body: [String: Any] = ["title": t, "book_ids": [String]()]
                if !d.isEmpty { body["description"] = d }
                try await APIClient.shared.raw("POST", "/api/playlists", body: body)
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
    @State private var showManage = false
    @State private var showEdit = false
    @State private var editDesc = ""
    @State private var search = ""

    private var shown: [PlaylistItem] {
        let all = playlist?.entries ?? []
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? all : all.filter { $0.title.lowercased().contains(q) }
    }

    private var collageURLs: [URL?] {
        guard let p = playlist else { return [] }
        let fromEntries: [URL?] = p.entries.prefix(4).map { it in
            if it.isSeries { return it.series?.cover }
            return it.book.flatMap { coverFor($0, width: 320) }
        }
        if !fromEntries.isEmpty { return fromEntries }
        return (p.books ?? []).prefix(4).map { coverFor($0, width: 320) }
    }

    private var heroCoverURL: URL? {
        collageURLs.compactMap { $0 }.first
    }

    var body: some View {
        ScrollView {
            if let p = playlist {
                VStack(spacing: 20) {
                    // 悬浮无框头部（与书籍详情页、系列详情页完全统一）
                    VStack(spacing: 14) {
                        PlaylistCollageCover(urls: collageURLs, corner: DS.Radius.coverLg)
                            .frame(width: 180, height: 180)
                            .shadow(color: .black.opacity(0.42), radius: 22, y: 12)

                        VStack(spacing: 5) {
                            Text(p.title)
                                .font(.title2.bold())
                                .multilineTextAlignment(.center)
                            Text("共 \(p.entries.count) 项" + ((p.description ?? "").isEmpty ? "" : " · \(p.description!)"))
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                        }

                        // 统一 48pt 等高双操作栏（与书籍详情页完全一致）
                        HStack(spacing: DS.Space.md) {
                            DSPrimaryButton(title: "管理内容", icon: "plus") {
                                showManage = true
                            }
                            DSSecondaryButton(title: "编辑", icon: "pencil") {
                                renameText = p.title
                                editDesc = p.description ?? ""
                                showEdit = true
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    // Apple Music 风格无框通透列表 + 细腻左缩进分割线
                    if p.entries.isEmpty {
                        ErrorBanner(text: "书单还是空的，点上方「管理内容」添加书籍")
                            .padding(.top, 20)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(shown.enumerated()), id: \.element.id) { idx, it in
                                VStack(spacing: 0) {
                                    if it.isSeries {
                                        NavigationLink(value: SeriesRoute(id: it.itemId)) {
                                            HStack(spacing: 12) {
                                                CoverView(url: it.series?.cover, corner: DS.Radius.coverSm)
                                                    .frame(width: 56, height: 56)
                                                VStack(alignment: .leading, spacing: 3) {
                                                    Text(it.title)
                                                        .font(.body.weight(.medium))
                                                        .foregroundColor(.primary)
                                                        .lineLimit(2)
                                                    Text("系列")
                                                        .font(.caption.weight(.medium))
                                                        .foregroundColor(Theme.accent)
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
                                    } else if let b = it.book {
                                        NavigationLink(value: BookRoute(id: b.id)) {
                                            HStack(spacing: 12) {
                                                BookRow(book: b)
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
                                    }
                                    if idx < shown.count - 1 {
                                        HairlineDivider(leading: 84)
                                    }
                                }
                                .contextMenu {
                                    Button(role: .destructive) {
                                        removeItem(it)
                                    } label: {
                                        Label("从书单移除", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 24)
            } else {
                HStack { Spacer(); ProgressView(); Spacer() }.padding(.top, 60)
            }
        }
        .background(AmbientGlowBackdrop(url: heroCoverURL))
        .navigationTitle(playlist?.title ?? "书单")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "在书单中搜索")
        .navigationDestination(for: SeriesRoute.self) { SeriesDetailView(seriesId: $0.id) }
        .sheet(isPresented: $showManage) {
            PlaylistManageSheet(playlistId: playlistId, initial: playlist?.entries ?? []) { updated in
                playlist = updated
                onChange()
            }
        }
        .sheet(isPresented: $showEdit) {
            NavigationStack {
                VStack(spacing: 14) {
                    DSTextField(placeholder: "书单名称", text: $renameText, icon: "music.note.list", submit: .next)
                    DSTextField(placeholder: "简介（可选）", text: $editDesc, icon: "text.alignleft", submit: .done)
                    DSPrimaryButton(
                        title: "保存修改",
                        disabled: renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ) {
                        saveInfo()
                    }
                    .padding(.top, 4)
                    Spacer()
                }
                .padding(18)
                .background(SheetBackdrop())
                .navigationTitle("编辑书单")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("取消") { showEdit = false }.foregroundColor(.secondary)
                    }
                }
            }
            .presentationDetents([.height(280)])
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button { showManage = true } label: {
                        Label("管理内容 / 添加书籍", systemImage: "plus.circle")
                    }
                    Button {
                        renameText = playlist?.title ?? ""
                        editDesc = playlist?.description ?? ""
                        showEdit = true
                    } label: {
                        Label("编辑信息", systemImage: "pencil")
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

    private func saveInfo() {
        let t = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        showEdit = false
        Task {
            do {
                try await APIClient.shared.raw("PUT", "/api/playlists/\(playlistId)", body: ["title": t, "description": editDesc])
                await load()
                onChange()
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func removeItem(_ item: PlaylistItem) {
        guard let p = playlist else { return }
        let keep = p.entries.filter { $0.id != item.id }.map { $0.payload }
        Task {
            do {
                try await APIClient.shared.raw("PUT", "/api/playlists/\(playlistId)", body: ["items": keep])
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
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.page) {
                    VStack(alignment: .leading, spacing: DS.Space.sm) {
                        Text("新建书单")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.secondary)
                        HStack(spacing: DS.Space.sm) {
                            DSTextField(placeholder: "书单名称", text: $newTitle)
                            DSPrimaryButton(
                                title: "创建",
                                loading: busy,
                                disabled: newTitle.trimmingCharacters(in: .whitespaces).isEmpty
                            ) {
                                createAndAdd()
                            }
                            .frame(width: 88)
                        }
                    }
                    .padding(.horizontal, DS.Space.page)

                    if let m = message {
                        Text(m)
                            .font(.caption)
                            .foregroundColor(Theme.accent)
                            .padding(.horizontal, DS.Space.page)
                    }

                    VStack(alignment: .leading, spacing: DS.Space.sm) {
                        Text("加入已有书单")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, DS.Space.page)

                        if lists.isEmpty {
                            ErrorBanner(text: "还没有书单")
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(lists.enumerated()), id: \.element.id) { idx, p in
                                    Button {
                                        Haptic.tap()
                                        add(to: p)
                                    } label: {
                                        HStack(spacing: DS.Space.md) {
                                            Image(systemName: "music.note.list")
                                                .foregroundColor(Theme.accent)
                                                .frame(width: 32, height: 32)
                                                .background(Theme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: DS.Radius.coverSm, style: .continuous))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(p.title)
                                                    .font(.subheadline.weight(.medium))
                                                    .foregroundColor(.primary)
                                                    .lineLimit(1)
                                                Text("\(p.count) 本")
                                                    .font(.caption)
                                                    .foregroundColor(.secondary)
                                            }
                                            Spacer()
                                            Image(systemName: "plus.circle")
                                                .font(.title3)
                                                .foregroundColor(Theme.accent)
                                        }
                                        .padding(.horizontal, DS.Space.page)
                                        .padding(.vertical, 11)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(busy)
                                    if idx < lists.count - 1 {
                                        HairlineDivider(leading: 60)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(SheetBackdrop())
            .navigationTitle("加入书单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundColor(Theme.accent)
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
            guard let full = await APIClient.shared.fetch(Playlist.self, "/api/playlists/\(p.id)") else {
                message = "读取书单失败"
                return
            }
            var items = full.entries.map { $0.payload }
            if full.entries.contains(where: { $0.itemType == "book" && $0.itemId == bookId }) {
                message = "「\(p.title)」里已经有这本书了"
                return
            }
            items.append(["item_type": "book", "item_id": bookId])
            do {
                try await APIClient.shared.raw("PUT", "/api/playlists/\(p.id)", body: ["items": items])
                Haptic.done()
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
                Haptic.done()
                message = "已创建「\(t)」并加入"
                newTitle = ""
                await load()
            } catch {
                message = error.localizedDescription
            }
        }
    }
}
