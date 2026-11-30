import SwiftUI
import AVKit
import UIKit

// MARK: - 方案 B · 沉浸流媒体风统一设计规范（Apple Music / Podcasts 标准）

enum Theme {
    /// 主品牌亮橙 #FF7A1A
    static let accent = Color(red: 1.0, green: 0.478, blue: 0.102)
    /// 深邃暗夜画布 #0D0E12
    static let darkCanvas = Color(red: 0.051, green: 0.055, blue: 0.071)
    /// 浅色模式柔和画布
    static let lightCanvas = Color(.systemGroupedBackground)

    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkCanvas : lightCanvas
    }

    /// 柔和容器底色（深色模式下低对比度，避免生硬灰框感）
    static func glassFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.055) : Color(.secondarySystemGroupedBackground)
    }

    /// 极细轮廓线
    static func glassStroke(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.075) : Color.black.opacity(0.05)
    }

    static func chipFill(_ scheme: ColorScheme, active: Bool) -> Color {
        if active { return accent }
        return scheme == .dark ? Color.white.opacity(0.075) : Color(.secondarySystemFill)
    }

    static func divider(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08)
    }
}

/// 方案 B 通用页面背景：深邃暗夜基底 + 顶部微弱暖橙流光（浅色模式自动回退系统柔和底色）
struct PageBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.canvas(scheme)
            if scheme == .dark {
                RadialGradient(
                    colors: [Theme.accent.opacity(0.16), Color.clear],
                    center: .topLeading,
                    startRadius: 10,
                    endRadius: 300
                )
            }
        }
        .ignoresSafeArea()
    }
}

/// 方案 B 弹窗专用纯色背景：干净统一底色，不带左上角径向光斑（避免 Sheet 顶部出现发棕污渍感）
struct SheetBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Theme.canvas(scheme)
            .ignoresSafeArea()
    }
}

struct GlassSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var cornerRadius: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Theme.glassFill(scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Theme.glassStroke(scheme), lineWidth: 0.75)
            )
    }
}

extension View {
    func glassSurface(cornerRadius: CGFloat = 16) -> some View {
        modifier(GlassSurfaceModifier(cornerRadius: cornerRadius))
    }
}

/// 统一细腻分割线（Apple Music 风格列表行间使用，取代每行套边框）
struct HairlineDivider: View {
    @Environment(\.colorScheme) private var scheme
    var leading: CGFloat = 70

    var body: some View {
        Rectangle()
            .fill(Theme.divider(scheme))
            .frame(height: 0.5)
            .padding(.leading, leading)
    }
}

/// 统一全应用胶囊分段切换控件（严格 34pt 高度，取代所有原生灰色 SegmentedPicker）
struct OrangeSegmentedControl: View {
    let titles: [String]
    @Binding var selection: Int
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 3) {
            ForEach(titles.indices, id: \.self) { idx in
                let active = (selection == idx)
                Button {
                    Haptic.tap()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                        selection = idx
                    }
                } label: {
                    Text(titles[idx])
                        .font(.system(size: 13, weight: active ? .semibold : .medium))
                        .foregroundColor(active ? .white : .secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(
                            Capsule()
                                .fill(active ? Theme.accent : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .frame(height: 34)
        .background(
            Capsule()
                .fill(scheme == .dark ? Color.white.opacity(0.07) : Color(.secondarySystemFill))
        )
        .overlay(
            Capsule()
                .stroke(Theme.glassStroke(scheme), lineWidth: 0.75)
        )
    }
}

/// 书单四宫格拼图封面（多本书自动拼 2×2，单本/空书单优雅展示单封面）
struct PlaylistCollageCover: View {
    let urls: [URL?]
    var corner: CGFloat = 14

    private var validURLs: [URL] {
        urls.compactMap { $0 }
    }

    var body: some View {
        Group {
            if validURLs.count >= 4 {
                Color(.secondarySystemFill)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(
                        VStack(spacing: 1.5) {
                            HStack(spacing: 1.5) {
                                cell(validURLs[0])
                                cell(validURLs[1])
                            }
                            HStack(spacing: 1.5) {
                                cell(validURLs[2])
                                cell(validURLs[3])
                            }
                        }
                    )
                    .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
                    )
                    .shadow(color: .black.opacity(0.24), radius: 10, y: 5)
            } else {
                CoverView(url: validURLs.first, corner: corner)
            }
        }
    }

    private func cell(_ url: URL) -> some View {
        Color(.secondarySystemFill)
            .overlay(CachedCoverImage(url: url))
            .clipped()
    }
}

// MARK: - 封面内存 + 磁盘二级缓存（替代无持久缓存的 AsyncImage）

final class CoverImageCache {
    static let shared = CoverImageCache()

    private let memory = NSCache<NSString, UIImage>()
    private let diskDir: URL
    private let session: URLSession

    private init() {
        memory.countLimit = 220
        memory.totalCostLimit = 64 * 1024 * 1024
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        diskDir = base.appendingPathComponent("cover-cache-v1", isDirectory: true)
        try? FileManager.default.createDirectory(at: diskDir, withIntermediateDirectories: true)

        let cfg = URLSessionConfiguration.default
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        cfg.timeoutIntervalForRequest = 20
        session = URLSession(configuration: cfg)
    }

    /// 忽略会变化的 token 查询参数，确保重新登录后依然能命中磁盘缓存
    private func cacheKey(for url: URL) -> String {
        guard var comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url.absoluteString
        }
        if let items = comps.queryItems {
            comps.queryItems = items.filter { $0.name != "token" }
        }
        return comps.url?.absoluteString ?? url.absoluteString
    }

    private func diskFile(for key: String) -> URL {
        var h: UInt64 = 14695981039346656037
        for b in key.utf8 {
            h ^= UInt64(b)
            h = h &* 1099511628211
        }
        return diskDir.appendingPathComponent(String(h, radix: 16) + ".img")
    }

    func cachedImage(for url: URL) -> UIImage? {
        let key = cacheKey(for: url)
        if let img = memory.object(forKey: key as NSString) {
            return img
        }
        let file = diskFile(for: key)
        if let data = try? Data(contentsOf: file), let img = UIImage(data: data) {
            memory.setObject(img, forKey: key as NSString, cost: data.count)
            return img
        }
        return nil
    }

    func load(url: URL) async -> UIImage? {
        if let hit = cachedImage(for: url) { return hit }
        let key = cacheKey(for: url)
        do {
            let (data, resp) = try await session.data(from: url)
            if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                return nil
            }
            guard let img = UIImage(data: data) else { return nil }
            memory.setObject(img, forKey: key as NSString, cost: data.count)
            let file = diskFile(for: key)
            try? data.write(to: file, options: .atomic)
            return img
        } catch {
            return nil
        }
    }

    func clear() {
        memory.removeAllObjects()
        try? FileManager.default.removeItem(at: diskDir)
        try? FileManager.default.createDirectory(at: diskDir, withIntermediateDirectories: true)
    }
}

struct CachedCoverImage: View {
    let url: URL?
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let img = image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity.animation(.easeOut(duration: 0.18)))
            } else {
                Image(systemName: "headphones")
                    .font(.title2)
                    .foregroundColor(.secondary.opacity(0.7))
            }
        }
        .task(id: url) {
            guard let url = url else {
                image = nil
                return
            }
            if let hit = CoverImageCache.shared.cachedImage(for: url) {
                image = hit
                return
            }
            let loaded = await CoverImageCache.shared.load(url: url)
            if !Task.isCancelled {
                image = loaded
            }
        }
    }
}

// MARK: - 沉浸流光封面背景（压暗防白封发灰算法）

struct AmbientGlowBackdrop: View {
    let url: URL?
    /// 播放页使用全幅沉浸暗夜流光；详情页跟随系统浅/深色
    var alwaysImmersiveDark = false
    @Environment(\.colorScheme) private var scheme

    private var darkMode: Bool { alwaysImmersiveDark || scheme == .dark }

    var body: some View {
        ZStack {
            (darkMode ? Theme.darkCanvas : Color(.systemGroupedBackground))

            if let url = url {
                CachedCoverImage(url: url)
                    .blur(radius: 75)
                    .saturation(darkMode ? 1.55 : 1.15)
                    .brightness(darkMode ? -0.26 : 0.0)
                    .opacity(darkMode ? 0.34 : 0.22)
                    .scaleEffect(1.3)
            } else if darkMode {
                RadialGradient(
                    colors: [Theme.accent.opacity(0.24), Color.clear],
                    center: .top,
                    startRadius: 20,
                    endRadius: 340
                )
            }

            // 顶部到中下部平滑压暗至纯深邃基底，白色/浅色封面绝不发灰变脏
            LinearGradient(
                stops: darkMode
                    ? [
                        .init(color: Theme.darkCanvas.opacity(0.25), location: 0.0),
                        .init(color: Theme.darkCanvas.opacity(0.78), location: 0.42),
                        .init(color: Theme.darkCanvas, location: 0.72)
                    ]
                    : [
                        .init(color: Color.clear, location: 0.0),
                        .init(color: Color(.systemGroupedBackground).opacity(0.85), location: 0.45),
                        .init(color: Color(.systemGroupedBackground), location: 0.75)
                    ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .clipped()
        .ignoresSafeArea()
    }
}

// MARK: - AirPlay / 音频输出设备选择按钮

struct AirPlayRouteButton: UIViewRepresentable {
    var tint: UIColor = .white

    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = tint
        v.activeTintColor = UIColor(Theme.accent)
        v.prioritizesVideoDevices = false
        return v
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.tintColor = tint
    }
}
