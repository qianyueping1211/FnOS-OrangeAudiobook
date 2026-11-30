import SwiftUI

struct MineView: View {
    @EnvironmentObject var auth: AuthStore
    @State private var confirmLogout = false
    @State private var summary: HistorySummary?
    @State private var favCount: Int?

    private var displayServer: String {
        guard let comps = URLComponents(string: auth.server),
              let scheme = comps.scheme,
              let host = comps.host else {
            return auth.server
        }
        if let port = comps.port {
            return "\(scheme)://\(host):\(port)"
        }
        return "\(scheme)://\(host)"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // 方案 B 毛玻璃账号名片卡
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Theme.accent.opacity(0.20))
                            .frame(width: 58, height: 58)
                            .overlay(Circle().stroke(Theme.accent.opacity(0.45), lineWidth: 1))
                        Text(String(auth.username.prefix(1)).uppercased())
                            .font(.title2.bold())
                            .foregroundColor(Theme.accent)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(auth.username.isEmpty ? "听书用户" : auth.username)
                            .font(.title3.bold())
                        Text(displayServer)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(16)
                .glassSurface(cornerRadius: DS.Radius.card)

                // 我的内容
                VStack(alignment: .leading, spacing: 8) {
                    Text("我的内容")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                    VStack(spacing: 0) {
                        NavigationLink { HistoryView() } label: {
                            row("clock.fill", .purple, "我的历史", summary?.text ?? "最近收听的书和章节")
                        }
                        Divider().opacity(0.18).padding(.leading, 56)
                        NavigationLink { BookmarkBooksView() } label: {
                            row("bookmark.fill", Theme.accent, "我的书签", "按书籍查看保存的位置和备注")
                        }
                        Divider().opacity(0.18).padding(.leading, 56)
                        NavigationLink { FavoritesView() } label: {
                            row("heart.fill", .red, "我的收藏", favCount.map { "收藏夹里有 \($0) 部作品" } ?? "收藏的作品")
                        }
                    }
                    .buttonStyle(.plain)
                    .glassSurface(cornerRadius: DS.Radius.card)
                }

                // 设置
                VStack(alignment: .leading, spacing: 8) {
                    Text("偏好设置")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                    NavigationLink { PersonalizationView() } label: {
                        row("slider.horizontal.3", .blue, "个性化设置", "主题、书架、播放偏好")
                    }
                    .buttonStyle(.plain)
                    .glassSurface(cornerRadius: DS.Radius.card)
                }

                // 关于
                VStack(alignment: .leading, spacing: 8) {
                    Text("关于")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                    VStack(spacing: 0) {
                        HStack {
                            Text("服务器").font(.subheadline)
                            Spacer()
                            Text(displayServer).font(.caption).foregroundColor(.secondary).lineLimit(1)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        Divider().opacity(0.18).padding(.leading, 16)
                        HStack {
                            Text("App 版本").font(.subheadline)
                            Spacer()
                            Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-")
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                    }
                    .glassSurface(cornerRadius: DS.Radius.card)
                }

                // 退出登录
                Button {
                    confirmLogout = true
                } label: {
                    Text("退出登录")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .glassSurface(cornerRadius: 16)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .padding(16)
        }
        .background(PageBackdrop())
        .navigationTitle("设置")
        .navigationDestination(for: BookRoute.self) { BookDetailView(bookId: $0.id) }
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .task {
            summary = await APIClient.shared.fetch(HistorySummary.self, "/api/history/summary")
            if let f = await APIClient.shared.fetch([Book].self, "/api/favorites") { favCount = f.count }
        }
        .confirmationDialog("确定要退出登录吗？", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) { auth.logout() }
            Button("取消", role: .cancel) {}
        }
    }

    private func row(_ icon: String, _ color: Color, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(color)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color.opacity(0.16)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.primary)
                Text(sub)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

struct FavoritesView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var allBooks: [Book] = []
    private var books: [Book] { allBooks.filter { !settings.hidden($0) } }
    @State private var loaded = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if loaded && books.isEmpty {
                    ErrorBanner(text: "还没有收藏的书")
                        .padding(.top, 48)
                }
                ForEach(Array(books.enumerated()), id: \.element.id) { idx, b in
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
                    if idx < books.count - 1 {
                        HairlineDivider(leading: 84)
                    }
                }
            }
            .padding(.vertical, 8)
        }
        .background(PageBackdrop())
        .navigationTitle("我的收藏")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        if let b = await APIClient.shared.fetch([Book].self, "/api/favorites") { allBooks = b }
        loaded = true
    }
}

struct HistoryView: View {
    @State private var items: [RecentItem] = []
    @State private var summary: HistorySummary?
    @State private var loaded = false
    @State private var confirmClear = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if let s = summary {
                    HStack(spacing: 8) {
                        Image(systemName: "waveform")
                            .foregroundColor(Theme.accent)
                        Text(s.text)
                            .font(.caption.weight(.medium))
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                    .padding(12)
                    .glassSurface(cornerRadius: DS.Radius.card)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                }
                if loaded && items.isEmpty {
                    ErrorBanner(text: "还没有收听记录")
                        .padding(.top, 48)
                }
                LazyVStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, it in
                        NavigationLink(value: BookRoute(id: it.bookId)) {
                            HStack(spacing: 12) {
                                CoverView(url: APIClient.shared.coverURL(it.coverUrl, libraryId: it.libraryId, bookId: it.bookId, width: 200), corner: DS.Radius.coverSm)
                                    .frame(width: 56, height: 56)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(it.bookTitle ?? "未命名")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.primary)
                                        .lineLimit(2)
                                    HStack(spacing: 6) {
                                        if let c = it.chapterTitle, !c.isEmpty { Text(c).lineLimit(1) }
                                        if let p = it.position, p > 0 {
                                            Text("· " + formatTime(p))
                                                .foregroundColor(Theme.accent)
                                        }
                                    }
                                    .font(.caption)
                                    .foregroundColor(.secondary)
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
                        .contextMenu {
                            Button(role: .destructive) { removeItem(it) } label: {
                                Label("删除这条记录", systemImage: "trash")
                            }
                        }
                        if idx < items.count - 1 {
                            HairlineDivider(leading: 84)
                        }
                    }
                }
            }
            .padding(.vertical, 10)
        }
        .background(PageBackdrop())
        .navigationTitle("收听历史")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !items.isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("清空") { confirmClear = true }
                        .foregroundColor(Theme.accent)
                }
            }
        }
        .confirmationDialog("清空全部收听历史？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("清空", role: .destructive) { clearAll() }
            Button("取消", role: .cancel) {}
        }
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await load() }
        .task { await load() }
    }

    private func removeItem(_ item: RecentItem) {
        items.removeAll { $0.bookId == item.bookId }
        Task {
            _ = try? await APIClient.shared.raw("POST", "/api/progress/recent/delete", body: ["book_ids": [item.bookId]])
            summary = await APIClient.shared.fetch(HistorySummary.self, "/api/history/summary")
        }
    }

    private func clearAll() {
        items = []
        Task {
            _ = try? await APIClient.shared.raw("POST", "/api/progress/recent/delete", body: ["all": true])
            summary = await APIClient.shared.fetch(HistorySummary.self, "/api/history/summary")
        }
    }

    private func load() async {
        summary = await APIClient.shared.fetch(HistorySummary.self, "/api/history/summary")
        if let r = await APIClient.shared.fetch([RecentItem].self, "/api/progress/recent") {
            var seen = Set<String>()
            items = r.filter { !SettingsStore.shared.hidden($0) && seen.insert($0.bookId).inserted }
        }
        loaded = true
    }
}
