import SwiftUI

struct LibraryView: View {
    enum Sort: String, CaseIterable, Identifiable {
        case recent = "最近添加"
        case title = "书名"
        case author = "作者"
        var id: String { rawValue }
    }

    @State private var books: [Book] = []
    @State private var libs: [LibraryInfo] = []
    @State private var selectedLib: String?
    @State private var sort: Sort = .recent
    @State private var query = ""
    @State private var loaded = false
    @State private var failed = false
    @AppStorage("library_grid") private var grid = true

    private var filtered: [Book] {
        var list = books
        if let l = selectedLib { list = list.filter { $0.libraryId == l } }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            list = list.filter {
                $0.displayTitle.lowercased().contains(q)
                    || ($0.author ?? "").lowercased().contains(q)
                    || ($0.narrator ?? "").lowercased().contains(q)
            }
        }
        switch sort {
        case .recent:
            return list.sorted { ($0.createdAt ?? "") > ($1.createdAt ?? "") }
        case .title:
            return list.sorted { $0.displayTitle.localizedStandardCompare($1.displayTitle) == .orderedAscending }
        case .author:
            return list.sorted { ($0.author ?? "").localizedStandardCompare($1.author ?? "") == .orderedAscending }
        }
    }

    var body: some View {
        Group {
            if grid { gridBody } else { listBody }
        }
        .navigationTitle("书架")
        .navigationDestination(for: BookRoute.self) { BookDetailView(bookId: $0.id) }
        .searchable(text: $query, prompt: "搜索书名、作者、演播者")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Picker("媒体库", selection: $selectedLib) {
                        Text("所有媒体库").tag(String?.none)
                        ForEach(libs) { l in
                            Text(l.name).tag(String?.some(l.id))
                        }
                    }
                    Picker("排序", selection: $sort) {
                        ForEach(Sort.allCases) { s in Text(s.rawValue).tag(s) }
                    }
                    Toggle(isOn: $grid) {
                        Label("网格显示", systemImage: "square.grid.2x2")
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                }
            }
        }
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .refreshable { await load() }
        .task { if !loaded { await load() } }
    }

    @ViewBuilder
    private var banner: some View {
        if failed && books.isEmpty {
            ErrorBanner(text: "无法加载书架，请下拉刷新")
        } else if loaded && filtered.isEmpty {
            ErrorBanner(text: query.isEmpty ? "书架还是空的" : "没有找到相关书籍")
        }
    }

    private var gridBody: some View {
        ScrollView {
            banner
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 14, alignment: .top)], spacing: 18) {
                ForEach(filtered) { b in
                    NavigationLink(value: BookRoute(id: b.id)) {
                        VStack(alignment: .leading, spacing: 6) {
                            CoverView(url: coverFor(b, width: 300))
                            Text(b.displayTitle)
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(.primary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            if let a = b.author, !a.isEmpty {
                                Text(a).font(.caption).foregroundColor(.secondary).lineLimit(1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
    }

    private var listBody: some View {
        List {
            banner.listRowBackground(Color.clear)
            ForEach(filtered) { b in
                NavigationLink(value: BookRoute(id: b.id)) { BookRow(book: b) }
            }
        }
        .listStyle(.plain)
    }

    private func load() async {
        let api = APIClient.shared
        async let b = api.fetch([Book].self, "/api/books")
        async let l = api.fetch([LibraryInfo].self, "/api/libraries")
        let (bb, ll) = await (b, l)
        if let bb = bb {
            books = bb
            failed = false
        } else {
            failed = true
        }
        if let ll = ll { libs = ll }
        loaded = true
    }
}
