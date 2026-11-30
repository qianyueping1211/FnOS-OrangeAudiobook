import SwiftUI
import AVKit
import UIKit

// MARK: - 方案 B · 沉浸流媒体风设计令牌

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

    static func glassFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color(.secondarySystemGroupedBackground)
    }

    static func glassStroke(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.13) : Color.black.opacity(0.06)
    }

    static func chipFill(_ scheme: ColorScheme, active: Bool) -> Color {
        if active { return accent }
        return scheme == .dark ? Color.white.opacity(0.09) : Color(.secondarySystemFill)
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
                    colors: [Theme.accent.opacity(0.20), Color.clear],
                    center: .topLeading,
                    startRadius: 10,
                    endRadius: 340
                )
            }
        }
        .ignoresSafeArea()
    }
}

struct GlassSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var cornerRadius: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Theme.glassFill(scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Theme.glassStroke(scheme), lineWidth: 1)
            )
    }
}

extension View {
    func glassSurface(cornerRadius: CGFloat = 18) -> some View {
        modifier(GlassSurfaceModifier(cornerRadius: cornerRadius))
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

// MARK: - 沉浸流光封面背景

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
                    .blur(radius: 68)
                    .saturation(darkMode ? 1.35 : 1.15)
                    .opacity(darkMode ? 0.58 : 0.32)
                    .scaleEffect(1.25)
            } else if darkMode {
                RadialGradient(
                    colors: [Theme.accent.opacity(0.32), Color.clear],
                    center: .top,
                    startRadius: 20,
                    endRadius: 360
                )
            }

            LinearGradient(
                colors: darkMode
                    ? [Color.black.opacity(0.28), Theme.darkCanvas.opacity(0.76), Theme.darkCanvas]
                    : [Color.clear, Color(.systemGroupedBackground).opacity(0.82), Color(.systemGroupedBackground)],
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
