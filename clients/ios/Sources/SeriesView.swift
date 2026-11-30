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

/// 系列详情：方案 B 流光头图 + 毛玻璃简介卡 + 书籍网格。
struct SeriesDetailView: View {
    let seriesId: String
    @EnvironmentObject private var settings: SettingsStore
    @State private var series: Series?
    @State private var loading = true
    @State private var expanded = false

    private var heroURL: URL? {
        series?.cover ?? series?.books?.first.flatMap { coverFor($0, width: 600) }
    }

    var body: some View {
        ScrollView {
            if let s = series {
                VStack(spacing: 16) {
                    VStack(spacing: 12) {
                        CoverView(url: heroURL, corner: 16, ratio: settings.coverRatio)
                            .frame(width: 172)
                            .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
                        Text(s.displayTitle)
                            .font(.title2.bold())
                            .multilineTextAlignment(.center)
                        let credit = [s.author, s.narrator].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                        if !credit.isEmpty {
                            Text(credit).font(.subheadline).foregroundColor(.secondary)
                        }
                        if let d = s.description, !d.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(d)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                    .lineLimit(expanded ? nil : 3)
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                                } label: {
                                    Text(expanded ? "收起简介" : "展开全部 ›")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(Theme.accent)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .glassSurface(cornerRadius: 16)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: settings.gridMinWidth), spacing: 14, alignment: .top)], spacing: 18) {
                        ForEach(s.books ?? []) { b in
                            NavigationLink(value: BookRoute(id: b.id)) {
                                VStack(alignment: .leading, spacing: 6) {
                                    CoverView(url: coverFor(b, width: 300), badge: settings.progressEnabled ? b.progressBadge : nil, ratio: settings.coverRatio)
                                    Text(b.displayTitle)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.primary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            } else if loading {
                ProgressView().padding(.top, 60)
            } else {
                ErrorBanner(text: "加载失败，请返回重试")
            }
        }
        .background(AmbientGlowBackdrop(url: heroURL))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .task {
            await APIClient.shared.loadCached(Series.self, "/api/v1/series/\(seriesId)") { series = $0 }
            loading = false
        }
    }
}
