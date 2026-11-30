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

    /// 去重拼接作者与演播者，避免出现「米小圈 · 米小圈」重复
    var creditText: String {
        let a = (author ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let n = (narrator ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !a.isEmpty && !n.isEmpty && a != n {
            return "\(a) · \(n)"
        }
        return !a.isEmpty ? a : n
    }
}

struct BookSource: Decodable { let id: String; let name: String?; let bookSource: Bool? }
struct SourcesResponse: Decodable { let sources: [BookSource]? }
struct OnlineSearchResponse: Decodable { let items: [OnlineBookItem]? }
struct ImportResponse: Decodable { let bookId: String? }

/// 搜索结果：方案 B 玻璃卡片 + 橙色胶囊切换 + 作者/演播去重 + 结果计数
struct SearchResultsView: View {
    let query: String
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.colorScheme) private var scheme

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
                OrangeSegmentedControl(
                    titles: [
                        "全部",
                        "书架\(local.isEmpty ? "" : " (\(local.count))")",
                        "在线\(online.isEmpty ? "" : " (\(online.count))")"
                    ],
                    selection: $mode
                )
                .padding(.horizontal, 16)
            }

            if showLocal { filterBar }

            if showLocal {
                sectionTitle("本地书架", count: local.count, busy: localBusy)
                if localBusy && local.isEmpty {
                    HStack { Spacer(); ProgressView().tint(Theme.accent); Spacer() }.padding(.vertical, 16)
                } else if local.isEmpty {
                    ErrorBanner(text: "本地书架没有匹配结果").padding(.horizontal, 16)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(local.enumerated()), id: \.element.id) { idx, b in
                            NavigationLink(value: BookRoute(id: b.id)) {
                                HStack(spacing: 12) {
                                    CoverView(url: coverFor(b, width: 200), corner: 10)
                                        .frame(width: 56, height: 56)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(b.displayTitle)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.primary)
                                            .lineLimit(2)
                                        let sub = [b.author, b.narrator]
                                            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                                            .filter { !$0.isEmpty }
                                        let dedup = sub.count == 2 && sub[0] == sub[1] ? [sub[0]] : sub
                                        if !dedup.isEmpty {
                                            Text(dedup.joined(separator: " · "))
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    if let badge = b.progressBadge {
                                        Text(badge)
                                            .font(.caption2.weight(.semibold).monospacedDigit())
                                            .foregroundColor(badge == "已读" ? .green : Theme.accent)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background((badge == "已读" ? Color.green : Theme.accent).opacity(0.15), in: Capsule())
                                    }
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundColor(.secondary.opacity(0.6))
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if idx < local.count - 1 {
                                HairlineDivider(leading: 84)
                            }
                        }
                    }
                }
            }

            if showOnline {
                sectionTitle("在线书源", count: online.count, busy: onlineBusy)
                    .padding(.top, showLocal ? 8 : 0)
                if onlineBusy {
                    HStack { Spacer(); ProgressView().tint(Theme.accent); Spacer() }.padding(.vertical, 16)
                } else if online.isEmpty {
                    ErrorBanner(text: onlineError.isEmpty ? "没有找到在线书源结果" : onlineError).padding(.horizontal, 16)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(online.enumerated()), id: \.element.id) { idx, item in
                            Button {
                                Haptic.tap()
                                Task { await open(item) }
                            } label: {
                                HStack(spacing: 12) {
                                    CoverView(url: item.coverUrl.flatMap { URL(string: $0) }, corner: 10)
                                        .frame(width: 56, height: 56)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.title ?? "未命名")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.primary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        HStack(spacing: 6) {
                                            Text("在线")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundColor(Theme.accent)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Theme.accent.opacity(0.16), in: Capsule())
                                            if !item.creditText.isEmpty {
                                                Text(item.creditText)
                                                    .font(.caption)
                                                    .foregroundColor(.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    if openingId == item.id {
                                        ProgressView().tint(Theme.accent)
                                    } else {
                                        Image(systemName: "chevron.right")
                                            .font(.caption2)
                                            .foregroundColor(.secondary.opacity(0.6))
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!openingId.isEmpty)
                            if idx < online.count - 1 {
                                HairlineDivider(leading: 84)
                            }
                        }
                    }
                }
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 28)
        .navigationDestination(isPresented: $showOpened) {
            if let b = openedBook { BookDetailView(bookId: b.id) }
        }
        .task { await loadFilters() }
        .task(id: key) { await runSearch() }
    }

    private func modePill(_ title: String, index: Int) -> some View {
        let active = (mode == index)
        return Button {
            Haptic.tap()
            withAnimation(.easeInOut(duration: 0.18)) { mode = index }
        } label: {
            Text(title)
                .font(.caption.weight(active ? .bold : .medium))
                .foregroundColor(active ? .white : .secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Theme.chipFill(scheme, active: active), in: Capsule())
                .overlay(Capsule().stroke(active ? Color.clear : Theme.glassStroke(scheme), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func sectionTitle(_ title: String, count: Int, busy: Bool) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundColor(.primary)
            if count > 0 {
                Text("\(count)")
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Theme.glassFill(scheme), in: Capsule())
            }
            if busy {
                ProgressView().scaleEffect(0.7).tint(Theme.accent)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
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
        .font(.caption.weight(active ? .bold : .medium))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Theme.chipFill(scheme, active: active), in: Capsule())
        .overlay(Capsule().stroke(active ? Color.clear : Theme.glassStroke(scheme), lineWidth: 1))
        .foregroundColor(active ? .white : .secondary)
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
