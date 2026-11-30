import SwiftUI

struct MineView: View {
    @EnvironmentObject var auth: AuthStore
    @State private var confirmLogout = false
    @State private var summary: HistorySummary?
    @State private var favCount: Int?
    @State private var rate: Float = Prefs.defaultRate
    @State private var back: Int = Prefs.skipBack
    @State private var forward: Int = Prefs.skipForward

    private let rates: [Float] = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 52))
                        .foregroundColor(.orange)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(auth.username).font(.headline)
                        Text(auth.server)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, 6)
            }

            Section(header: Text("我的内容")) {
                NavigationLink {
                    HistoryView()
                } label: {
                    row("clock.fill", .purple, "我的历史", summary?.text ?? "最近收听的书和章节")
                }
                NavigationLink {
                    BookmarkBooksView()
                } label: {
                    row("bookmark.fill", .orange, "我的书签", "按书籍查看保存的位置和备注")
                }
                NavigationLink {
                    FavoritesView()
                } label: {
                    row("heart.fill", .red, "我的收藏", favCount.map { "收藏夹里有 \($0) 部作品" } ?? "收藏的作品")
                }
            }

            Section(header: Text("播放偏好"), footer: Text("这些设置只保存在这台设备上。")) {
                Picker("默认倍速", selection: $rate) {
                    ForEach(rates, id: \.self) { r in
                        Text(r == r.rounded() ? "\(Int(r))x" : String(format: "%.2gx", r)).tag(r)
                    }
                }
                Picker("快退", selection: $back) {
                    ForEach([10, 15, 30], id: \.self) { Text("\($0) 秒").tag($0) }
                }
                Picker("快进", selection: $forward) {
                    ForEach([15, 30, 45, 60], id: \.self) { Text("\($0) 秒").tag($0) }
                }
            }

            Section(header: Text("关于")) {
                HStack {
                    Text("服务器")
                    Spacer()
                    Text(auth.server).foregroundColor(.secondary).lineLimit(1)
                }
                HStack {
                    Text("App 版本")
                    Spacer()
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-")
                        .foregroundColor(.secondary)
                }
            }

            Section {
                Button(role: .destructive) {
                    confirmLogout = true
                } label: {
                    HStack { Spacer(); Text("退出登录"); Spacer() }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("设置")
        .navigationDestination(for: BookRoute.self) { BookDetailView(bookId: $0.id) }
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .onChange(of: rate) { Prefs.defaultRate = $0 }
        .onChange(of: back) { Prefs.skipBack = $0 }
        .onChange(of: forward) { Prefs.skipForward = $0 }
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
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color.opacity(0.15)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(sub).font(.caption).foregroundColor(.secondary).lineLimit(1)
            }
        }
    }
}

struct FavoritesView: View {
    @State private var books: [Book] = []
    @State private var loaded = false

    var body: some View {
        List {
            if loaded && books.isEmpty {
                ErrorBanner(text: "还没有收藏的书").listRowBackground(Color.clear)
            }
            ForEach(books) { b in
                NavigationLink(value: BookRoute(id: b.id)) { BookRow(book: b) }
            }
        }
        .listStyle(.plain)
        .navigationTitle("我的收藏")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        if let b = await APIClient.shared.fetch([Book].self, "/api/favorites") { books = b }
        loaded = true
    }
}

struct HistoryView: View {
    @State private var items: [RecentItem] = []
    @State private var summary: HistorySummary?
    @State private var loaded = false
    @State private var confirmClear = false

    var body: some View {
        List {
            if let s = summary {
                Section { Text(s.text).font(.footnote).foregroundColor(.secondary) }
            }
            if loaded && items.isEmpty {
                ErrorBanner(text: "还没有收听记录").listRowBackground(Color.clear)
            }
            ForEach(items) { it in
                NavigationLink(value: BookRoute(id: it.bookId)) {
                    HStack(spacing: 12) {
                        CoverView(url: APIClient.shared.coverURL(it.coverUrl, libraryId: it.libraryId, bookId: it.bookId, width: 200), corner: 8)
                            .frame(width: 56, height: 56)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(it.bookTitle ?? "未命名").lineLimit(2)
                            HStack(spacing: 6) {
                                if let c = it.chapterTitle, !c.isEmpty { Text(c).lineLimit(1) }
                                if let p = it.position, p > 0 { Text("· " + formatTime(p)) }
                            }
                            .font(.caption)
                            .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .onDelete { offsets in remove(offsets) }
        }
        .listStyle(.plain)
        .navigationTitle("收听历史")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !items.isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("清空") { confirmClear = true }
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

    private func remove(_ offsets: IndexSet) {
        let ids = offsets.map { items[$0].bookId }
        items.remove(atOffsets: offsets)
        Task {
            _ = try? await APIClient.shared.raw("POST", "/api/progress/recent/delete", body: ["book_ids": ids])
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
            items = r.filter { seen.insert($0.bookId).inserted }
        }
        loaded = true
    }
}
