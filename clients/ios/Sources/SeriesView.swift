import SwiftUI

struct SeriesRoute: Hashable { let id: String }

struct Series: Decodable, Identifiable, Hashable {
    let id: String
    var libraryId: String?
    var title: String?
    var author: String?
    var narrator: String?
    var description: String?
    var coverUrl: String?
    var books: [Book]?

    var displayTitle: String { (title?.isEmpty == false) ? title! : "未命名系列" }
    var cover: URL? { APIClient.shared.coverURL(coverUrl, libraryId: libraryId, bookId: nil, width: 400) }
}

/// 系列详情：和网页端一致，展示系列信息和其中的书籍。
struct SeriesDetailView: View {
    let seriesId: String
    @EnvironmentObject private var settings: SettingsStore
    @State private var series: Series?
    @State private var loading = true
    @State private var expanded = false

    var body: some View {
        ScrollView {
            if let s = series {
                VStack(spacing: 12) {
                    CoverView(url: s.cover ?? s.books?.first.flatMap { coverFor($0, width: 600) }, corner: 14, ratio: settings.coverRatio)
                        .frame(width: 180)
                        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
                    Text(s.displayTitle).font(.title2.bold()).multilineTextAlignment(.center)
                    let credit = [s.author, s.narrator].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                    if !credit.isEmpty { Text(credit).font(.subheadline).foregroundColor(.secondary) }
                    if let d = s.description, !d.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(d).font(.subheadline).foregroundColor(.secondary).lineLimit(expanded ? nil : 3)
                            Button(expanded ? "收起" : "更多") { expanded.toggle() }.font(.subheadline)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(16)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: settings.gridMinWidth), spacing: 14, alignment: .top)], spacing: 18) {
                    ForEach(s.books ?? []) { b in
                        NavigationLink(value: BookRoute(id: b.id)) {
                            VStack(alignment: .leading, spacing: 6) {
                                CoverView(url: coverFor(b, width: 300), badge: settings.progressEnabled ? b.progressBadge : nil, ratio: settings.coverRatio)
                                Text(b.displayTitle).font(.subheadline.weight(.medium)).foregroundColor(.primary).lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            } else if loading {
                ProgressView().padding(.top, 40)
            } else {
                ErrorBanner(text: "加载失败，请返回重试")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .task {
            await APIClient.shared.loadCached(Series.self, "/api/v1/series/\(seriesId)") { series = $0 }
            loading = false
        }
    }
}
