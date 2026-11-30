import SwiftUI

/// 在线书源返回的条目
struct OnlineBookItem: Decodable, Identifiable, Hashable {
    let id: String
    var title: String?
    var author: String?
    var narrator: String?
    var coverUrl: String?
    var intro: String?
    var sourceId: String?

    enum CodingKeys: String, CodingKey { case id, title, author, narrator, coverUrl, intro }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .id) {
            id = s
        } else if let n = try? c.decode(Int.self, forKey: .id) {
            id = String(n)
        } else {
            id = UUID().uuidString
        }
        title = try? c.decode(String.self, forKey: .title)
        author = try? c.decode(String.self, forKey: .author)
        narrator = try? c.decode(String.self, forKey: .narrator)
        coverUrl = try? c.decode(String.self, forKey: .coverUrl)
        intro = try? c.decode(String.self, forKey: .intro)
    }
}

struct BookSource: Decodable { let id: String; let name: String?; let bookSource: Bool? }
struct SourcesResponse: Decodable { let sources: [BookSource]? }
struct OnlineSearchResponse: Decodable { let items: [OnlineBookItem]? }
struct ImportResponse: Decodable { let bookId: String? }

/// 搜索结果：和网页「搜索」页一致——按书名匹配，可按书库 / 标签筛选，开启「在线书籍」后同时检索在线书源。
struct SearchResultsView: View {
    let query: String
    @EnvironmentObject private var settings: SettingsStore

    @State private var local: [Book] = []
    @State private var localBusy = false
    @State private var libraries: [LibraryInfo] = []
    @State private var tags: [String] = []
    @State private var mode = 0   // 0 全部 / 1 书架 / 2 在线
    @State private var libraryId = ""
    @State private var tag = ""

    @State private var online: [OnlineBookItem] = []
    @State private var onlineBusy = false
    @State private var onlineError = ""
    @State private var openingId = ""
    @State private var openedBook: BookRoute?
    @State private var showOpened = false

    private var key: String { "\(query)|\(libraryId)|\(tag)|\(settings.onlineBooks)|\(mode)" }
    private var showLocal: Bool { !settings.onlineBooks || mode != 2 }
    private var showOnline: Bool { settings.onlineBooks && mode != 1 }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            if settings.onlineBooks {
                Picker("来源", selection: $mode) {
                    Text("全部").tag(0)
                    Text("书架").tag(1)
                    Text("在线").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
            }
            if showLocal { filterBar }
            if showLocal { Text("本地书架").font(.headline).padding(.horizontal, 16) }
            if showLocal && localBusy && local.isEmpty {
                HStack { Spacer(); ProgressView(); Spacer() }.padding(.top, 12)
            } else if showLocal && local.isEmpty {
                ErrorBanner(text: "没有找到相关书籍").padding(.horizontal, 16)
            }
            ForEach(showLocal ? local : []) { b in
                NavigationLink(value: BookRoute(id: b.id)) {
                    BookRow(book: b).padding(.horizontal, 16)
                }
                .buttonStyle(.plain)
            }

            if showOnline {
                Text("在线书源").font(.headline).padding(.horizontal, 16).padding(.top, 8)
                if onlineBusy {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if online.isEmpty {
                    ErrorBanner(text: onlineError.isEmpty ? "没有在线结果" : onlineError).padding(.horizontal, 16)
                }
                ForEach(online) { item in
                    Button {
                        Task { await open(item) }
                    } label: {
                        HStack(spacing: 12) {
                            CoverView(url: item.coverUrl.flatMap { URL(string: $0) }, corner: 8)
                                .frame(width: 56, height: 56)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title ?? "未命名").font(.body).foregroundColor(.primary).lineLimit(2)
                                Text([item.author, item.narrator].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption).foregroundColor(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if openingId == item.id { ProgressView() }
                        }
                        .padding(.horizontal, 16)
                    }
                    .buttonStyle(.plain)
                    .disabled(!openingId.isEmpty)
                }
            }
        }
        .padding(.vertical, 8)
        .navigationDestination(isPresented: $showOpened) {
            if let b = openedBook { BookDetailView(bookId: b.id) }
        }
        .task { await loadFilters() }
        .task(id: key) { await runSearch() }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Button("全部书库") { libraryId = "" }
                    ForEach(libraries) { l in Button(l.name) { libraryId = l.id } }
                } label: {
                    chip(libraries.first(where: { $0.id == libraryId })?.name ?? "全部书库", active: !libraryId.isEmpty)
                }
                Menu {
                    Button("全部标签") { tag = "" }
                    ForEach(tags, id: \.self) { t in Button(t) { tag = t } }
                } label: {
                    chip(tag.isEmpty ? "全部标签" : tag, active: !tag.isEmpty)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func chip(_ text: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Text(text).lineLimit(1)
            Image(systemName: "chevron.down").font(.caption2)
        }
        .font(.subheadline)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(active ? Color.orange : Color(.secondarySystemFill), in: Capsule())
        .foregroundColor(active ? .white : .primary)
    }

    private func loadFilters() async {
        if let l = await APIClient.shared.fetch([LibraryInfo].self, "/api/libraries") { libraries = l.filter { $0.libraryType != "source" } }
        if let t = await APIClient.shared.fetch([String].self, "/api/tags") { tags = t }
    }

    private func runSearch() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        try? await Task.sleep(nanoseconds: 300_000_000)
        if Task.isCancelled { return }
        async let l: Void = searchLocalIfNeeded(q)
        async let o: Void = searchOnlineIfNeeded(q)
        _ = await (l, o)
    }

    private func searchLocalIfNeeded(_ q: String) async { if showLocal { await searchLocal(q) } }
    private func searchOnlineIfNeeded(_ q: String) async { if showOnline { await searchOnline(q) } }

    private func searchLocal(_ q: String) async {
        localBusy = true
        var qs = ["search": q]
        if !libraryId.isEmpty { qs["library_id"] = libraryId }
        if !tag.isEmpty { qs["tag"] = tag }
        if let all = await APIClient.shared.fetch([Book].self, "/api/books", query: qs) {
            if Task.isCancelled { return }
            let kw = q.lowercased()
            local = all.filter { $0.libraryType != "source" && ($0.title ?? "").lowercased().contains(kw) }
        }
        localBusy = false
    }

    private func searchOnline(_ q: String) async {
        guard settings.onlineBooks else { online = []; return }
        onlineBusy = true
        onlineError = ""
        defer { onlineBusy = false }
        guard let src = await APIClient.shared.fetch(SourcesResponse.self, "/api/scraper/sources") else {
            online = []
            onlineError = "检索在线书源失败"
            return
        }
        let ids = (src.sources ?? []).filter { $0.bookSource == true }.map { $0.id }
        if ids.isEmpty { online = []; onlineError = "没有可用的在线书源"; return }
        var all: [OnlineBookItem] = []
        var seen = Set<String>()
        var failed = false
        for sid in ids {
            do {
                let r: OnlineSearchResponse = try await APIClient.shared.post(
                    "/api/v1/scraper/search",
                    body: ["source": sid, "query": q, "page": 1, "page_size": 20])
                for var it in r.items ?? [] {
                    guard (it.title ?? "").lowercased().contains(q.lowercased()) else { continue }
                    it.sourceId = sid
                    if seen.insert("\(sid):\(it.id)").inserted { all.append(it) }
                }
            } catch {
                failed = true
            }
        }
        if Task.isCancelled { return }
        online = all
        if all.isEmpty && failed { onlineError = "检索在线书源失败" }
    }

    private func open(_ item: OnlineBookItem) async {
        guard let sid = item.sourceId else { return }
        openingId = item.id
        defer { openingId = "" }
        do {
            let r: ImportResponse = try await APIClient.shared.post(
                "/api/v1/scraper/books",
                body: ["source": sid, "book": ["id": item.id]])
            if let id = r.bookId { openedBook = BookRoute(id: id); showOpened = true }
        } catch {
            onlineError = "打开这本书失败"
        }
    }
}


/// 在线书源检索和导入（搜索页、书单管理共用）
enum OnlineSearcher {
    static func search(_ q: String) async -> (items: [OnlineBookItem], error: String) {
        guard let src = await APIClient.shared.fetch(SourcesResponse.self, "/api/scraper/sources") else {
            return ([], "检索在线书源失败")
        }
        let ids = (src.sources ?? []).filter { $0.bookSource == true }.map { $0.id }
        if ids.isEmpty { return ([], "没有可用的在线书源") }
        var all: [OnlineBookItem] = []
        var seen = Set<String>()
        var failed = false
        for sid in ids {
            do {
                let r: OnlineSearchResponse = try await APIClient.shared.post(
                    "/api/v1/scraper/search",
                    body: ["source": sid, "query": q, "page": 1, "page_size": 20])
                for var it in r.items ?? [] {
                    guard (it.title ?? "").lowercased().contains(q.lowercased()) else { continue }
                    it.sourceId = sid
                    if seen.insert("\(sid):\(it.id)").inserted { all.append(it) }
                }
            } catch {
                failed = true
            }
        }
        return (all, all.isEmpty && failed ? "检索在线书源失败" : "")
    }

    /// 把在线书导入成本地条目，返回 book id
    static func importBook(_ item: OnlineBookItem) async -> String? {
        guard let sid = item.sourceId else { return nil }
        let r: ImportResponse? = try? await APIClient.shared.post(
            "/api/v1/scraper/books", body: ["source": sid, "book": ["id": item.id]])
        return r?.bookId
    }
}
