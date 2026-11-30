import SwiftUI

/// 书架数据：和网页端一样按页向服务器要，筛选、排序、搜索都在服务器完成，滚到底自动加载下一页。
@MainActor
final class LibraryModel: ObservableObject {
    @Published var items: [Book] = []
    @Published var total = 0
    @Published var loading = false
    @Published var loadingMore = false
    @Published var failed = false

    private var page = 1
    private var rawLoaded = 0
    private let pageSize = 30
    private var generation = 0
    private var libraryId: String?
    private var sort = "created"
    private var query = ""

    private func params(page: Int) -> [String: String] {
        var q = ["page": String(page), "page_size": String(pageSize), "sort": sort]
        if let l = libraryId, !l.isEmpty { q["library_id"] = l }
        if !query.isEmpty { q["search"] = query }
        return q
    }

    func reload(libraryId: String?, sort: String, query: String) async {
        self.libraryId = libraryId
        self.sort = sort
        self.query = query
        await reload()
    }

    func reload() async {
        generation += 1
        let g = generation
        failed = false
        loading = items.isEmpty
        let ok = await APIClient.shared.loadCached(PageResponse<Book>.self, "/api/books/page", query: params(page: 1)) { [weak self] p in
            guard let self = self, g == self.generation else { return }
            self.items = p.items.filter { $0.libraryType != "source" }
            self.rawLoaded = p.items.count
            self.total = p.total ?? p.items.count
            self.page = 1
        }
        if g == generation {
            loading = false
            failed = !ok && items.isEmpty
        }
    }

    func loadMoreIfNeeded(current: Book) async {
        guard !loadingMore, !loading, rawLoaded < total,
              let idx = items.firstIndex(where: { $0.id == current.id }),
              idx >= items.count - 8 else { return }
        loadingMore = true
        let g = generation
        let next = page + 1
        if let p = await APIClient.shared.fetch(PageResponse<Book>.self, "/api/books/page", query: params(page: next)), g == generation {
            let existing = Set(items.map { $0.id })
            items += p.items.filter { $0.libraryType != "source" && !existing.contains($0.id) }
            rawLoaded += p.items.count
            page = next
            total = p.total ?? total
        }
        loadingMore = false
    }
}

struct LibraryView: View {
    private static let sortNames: [(key: String, name: String)] = [
        ("createdAt", "最近添加"), ("title", "书名"), ("author", "作者"), ("year", "年份")
    ]

    private func apiSort(_ key: String) -> String { key == "createdAt" ? "created" : key }

    @StateObject private var model = LibraryModel()
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.colorScheme) private var scheme
    @State private var libs: [LibraryInfo] = []
    @State private var series: [Series] = []
    @State private var query = ""

    private var grid: Bool { settings.viewMode != "list" }

    private var filterKey: String {
        "\(settings.libraryId ?? "")|\(settings.sortBy)"
    }

    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        Group {
            if searching {
                ScrollView { SearchResultsView(query: query.trimmingCharacters(in: .whitespaces)) }
                    .background(PageBackdrop())
            } else if grid {
                gridBody
            } else {
                listBody
            }
        }
        .navigationTitle("书架")
        .navigationDestination(for: BookRoute.self) { BookDetailView(bookId: $0.id) }
        .navigationDestination(for: SeriesRoute.self) { SeriesDetailView(seriesId: $0.id) }
        .searchable(text: $query, prompt: "搜索书名、作者、演播者")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Picker("媒体库", selection: Binding(get: { settings.libraryId }, set: { settings.setLibrary($0) })) {
                        Text("所有媒体库").tag(String?.none)
                        ForEach(libs) { l in
                            Text(l.name).tag(String?.some(l.id))
                        }
                    }
                    Picker("排序", selection: Binding(get: { settings.sortBy }, set: { settings.setSort($0) })) {
                        ForEach(Self.sortNames, id: \.key) { s in Text(s.name).tag(s.key) }
                    }
                    Toggle(isOn: Binding(get: { grid }, set: { settings.setViewMode($0 ? "grid" : "list") })) {
                        Label("网格显示", systemImage: "square.grid.2x2")
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                }
            }
        }
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await model.reload() }
        .task(id: filterKey) {
            await model.reload(libraryId: settings.libraryId, sort: apiSort(settings.sortBy), query: "")
        }
        .task {
            await APIClient.shared.loadCached([LibraryInfo].self, "/api/libraries") { libs = $0 }
        }
        .task(id: settings.libraryId) {
            let q: [String: String] = settings.libraryId.map { ["library_id": $0] } ?? [:]
            await APIClient.shared.loadCached([Series].self, "/api/v1/series", query: q) { series = $0 }
        }
    }

    @ViewBuilder
    private var banner: some View {
        if model.loading && model.items.isEmpty {
            HStack { Spacer(); ProgressView(); Spacer() }.padding(.top, 40)
        } else if model.failed {
            ErrorBanner(text: "无法加载书架，请下拉刷新")
        } else if !model.loading && model.items.isEmpty {
            ErrorBanner(text: query.isEmpty ? "书架还是空的" : "没有找到相关书籍")
        }
    }

    @ViewBuilder
    private var libraryChipBar: some View {
        let visible = libs.filter { $0.libraryType != "source" }
        if !visible.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    libChip("全部书库", active: settings.libraryId == nil) { settings.setLibrary(nil) }
                    ForEach(visible) { l in
                        libChip(l.name, active: settings.libraryId == l.id) { settings.setLibrary(l.id) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
            }
        }
    }

    private func libChip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(active ? .bold : .medium))
                .foregroundColor(active ? .white : .secondary)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(Capsule().fill(Theme.chipFill(scheme, active: active)))
                .overlay(Capsule().stroke(active ? Color.clear : Theme.glassStroke(scheme), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var seriesRow: some View {
        if !series.isEmpty && query.trimmingCharacters(in: .whitespaces).isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("系列")
                    .font(.title3.bold())
                    .padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(series) { s in
                            NavigationLink(value: SeriesRoute(id: s.id)) {
                                BookCard(title: s.displayTitle,
                                         subtitle: s.author,
                                         cover: s.cover,
                                         size: 122,
                                         badge: "\(s.books?.count ?? 0) 本",
                                         ratio: settings.coverRatio)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.top, 10)
        }
    }

    private var footer: some View {
        Group {
            if model.loadingMore {
                HStack { Spacer(); ProgressView(); Spacer() }.padding(.vertical, 12)
            }
        }
    }

    private var gridBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                libraryChipBar
                seriesRow
                banner
                LazyVGrid(columns: [GridItem(.adaptive(minimum: settings.gridMinWidth), spacing: 14, alignment: .top)], spacing: 18) {
                    ForEach(model.items) { b in
                        NavigationLink(value: BookRoute(id: b.id)) {
                            VStack(alignment: .leading, spacing: 6) {
                                CoverView(url: coverFor(b, width: 300), badge: settings.progressEnabled ? b.progressBadge : nil, online: b.libraryType == "source", ratio: settings.coverRatio)
                                Text(b.displayTitle)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.primary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                if let a = b.author, !a.isEmpty {
                                    Text(a).font(.caption).foregroundColor(.secondary).lineLimit(1)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .onAppear { Task { await model.loadMoreIfNeeded(current: b) } }
                    }
                }
                .padding(16)
                footer
            }
        }
        .background(PageBackdrop())
    }

    private var listBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                libraryChipBar
                seriesRow
                banner
                LazyVStack(spacing: 0) {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { idx, b in
                        VStack(spacing: 0) {
                            NavigationLink(value: BookRoute(id: b.id)) {
                                HStack(spacing: 12) {
                                    BookRow(book: b)
                                    Spacer(minLength: 4)
                                    if settings.progressEnabled, let badge = b.progressBadge {
                                        Text(badge)
                                            .font(.caption2.weight(.semibold).monospacedDigit())
                                            .foregroundColor(badge == "已读" ? .green : Theme.accent)
                                            .padding(.horizontal, 8)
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
                            .onAppear { Task { await model.loadMoreIfNeeded(current: b) } }
                            if idx < model.items.count - 1 {
                                HairlineDivider(leading: 84)
                            }
                        }
                    }
                }
                .padding(.top, 6)
                footer
            }
            .padding(.bottom, 16)
        }
        .background(PageBackdrop())
    }
}
