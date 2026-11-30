import SwiftUI

struct CoverView: View {
    let url: URL?
    var corner: CGFloat = DS.Radius.coverMd
    var badge: String? = nil
    var online = false
    var ratio: CGFloat = 1

    var body: some View {
        // 先定好容器宽高比，图片只做填充裁剪，不再撑出自己的比例去盖住下面的文字
        Color(.secondarySystemFill)
            .aspectRatio(ratio, contentMode: .fit)
            .overlay(
                CachedCoverImage(url: url)
            )
            .overlay(alignment: .bottomLeading) {
                if let badge = badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.58))
                                .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 0.5))
                        )
                        .padding(7)
                }
            }
            .overlay(alignment: .topTrailing) {
                if online {
                    Label("在线", systemImage: "cloud")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.52))
                                .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 0.5))
                        )
                        .padding(7)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 0.75)
            )
            .shadow(color: .black.opacity(0.22), radius: 8, y: 4)
    }
}

func coverFor(_ book: Book, width: Int = 400) -> URL? {
    APIClient.shared.coverURL(book.coverUrl, libraryId: book.libraryId, bookId: book.id, width: width)
}

/// 长文本慢速轮播组件：文字未超出容器宽度时静止左对齐，超出时停顿后平滑慢速滚动（带边缘柔化）
struct MarqueeText: View {
    let text: String
    var font: Font = .subheadline.weight(.semibold)
    var color: Color = .primary
    var speed: Double = 22 // pt/s 慢速滚动
    var pause: Double = 1.8

    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    @State private var animating = false

    private var overflow: CGFloat {
        max(0, textWidth - containerWidth)
    }

    var body: some View {
        GeometryReader { geo in
            let cw = geo.size.width
            ZStack(alignment: .leading) {
                Text(text)
                    .font(font)
                    .foregroundColor(color)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .background(
                        GeometryReader { tg in
                            Color.clear
                                .onAppear {
                                    textWidth = tg.size.width
                                    containerWidth = cw
                                    restartIfNeeded()
                                }
                                .onChange(of: text) { _ in
                                    textWidth = tg.size.width
                                    containerWidth = cw
                                    restartIfNeeded()
                                }
                                .onChange(of: tg.size.width) { newW in
                                    textWidth = newW
                                    containerWidth = cw
                                    restartIfNeeded()
                                }
                        }
                    )
                    .offset(x: offset)
            }
            .frame(width: cw, alignment: .leading)
            .clipped()
            .onChange(of: cw) { newCW in
                containerWidth = newCW
                restartIfNeeded()
            }
        }
        .frame(height: 20)
        .onDisappear {
            animating = false
            offset = 0
        }
    }

    private func restartIfNeeded() {
        offset = 0
        guard overflow > 4 else {
            animating = false
            return
        }
        let distance = overflow + 14
        let duration = max(2.2, Double(distance) / speed)
        animating = true
        DispatchQueue.main.asyncAfter(deadline: .now() + pause) {
            guard animating, overflow > 4 else { return }
            withAnimation(.linear(duration: duration).repeatForever(autoreverses: true)) {
                offset = -distance
            }
        }
    }
}

struct BookCard: View {
    let title: String
    let subtitle: String?
    let cover: URL?
    var size: CGFloat = 132
    var badge: String? = nil
    var online = false
    var ratio: CGFloat = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // 严格锁死宽高（width: size, height: size / ratio），彻底避免横滑容器压缩导致海报高低不齐
            CoverView(url: cover, badge: badge, online: online, ratio: ratio)
                .frame(width: size, height: size / max(ratio, 0.5))
            MarqueeText(text: title, font: .subheadline.weight(.semibold), color: .primary)
            if let s = subtitle, !s.isEmpty {
                Text(s)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(width: size, alignment: .leading)
    }
}

struct BookRow: View {
    let book: Book

    var body: some View {
        HStack(spacing: DS.Space.md) {
            CoverView(url: coverFor(book, width: 200), corner: DS.Radius.coverSm)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(book.displayTitle)
                    .font(.body.weight(.medium))
                    .lineLimit(2)
                if let a = book.author, !a.isEmpty {
                    Text(a)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

/// 封面模糊流光背景：播放页、详情页顶部用
struct BlurBackdrop: View {
    let url: URL?
    var body: some View {
        AmbientGlowBackdrop(url: url)
    }
}

enum Haptic {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func strong() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func done() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

struct MiniPlayerBar: View {
    @ObservedObject private var player = PlayerManager.shared
    @Environment(\.colorScheme) private var scheme
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        if let book = player.book {
            VStack(spacing: 0) {
                HStack(spacing: 11) {
                    CoverView(url: coverFor(book, width: 150), corner: DS.Radius.coverSm)
                        .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        MarqueeText(text: player.chapterTitle, font: .subheadline.weight(.semibold), color: .primary)
                        Text(book.displayTitle)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Button {
                        Haptic.tap()
                        player.togglePlay()
                    } label: {
                        if player.isBuffering {
                            ProgressView()
                                .tint(Theme.accent)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.title3)
                                .foregroundColor(Theme.accent)
                        }
                    }
                    .buttonStyle(.plain)
                    .frame(width: 34, height: 34)
                    Button {
                        Haptic.tap()
                        player.next()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.primary)
                    }
                    .buttonStyle(.plain)
                    .frame(width: 30, height: 34)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08))
                        Capsule()
                            .fill(Theme.accent)
                            .frame(width: g.size.width * CGFloat(min(1, max(0, player.currentTime / max(player.duration, 1)))))
                    }
                }
                .frame(height: 2.5)
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            }
            .foregroundColor(.primary)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(scheme == .dark ? Color(red: 0.14, green: 0.13, blue: 0.15).opacity(0.72) : Color.clear)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.glassStroke(scheme), lineWidth: 1)
            )
            .shadow(color: .black.opacity(scheme == .dark ? 0.42 : 0.14), radius: 14, y: 5)
            .padding(.horizontal, 12)
            .padding(.bottom, 4)
            .offset(x: dragOffset * 0.25)
            .contentShape(Rectangle())
            .onTapGesture { player.showFullPlayer = true }
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onChanged { value in
                        if abs(value.translation.width) > abs(value.translation.height) {
                            dragOffset = value.translation.width
                        }
                    }
                    .onEnded { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            dragOffset = 0
                        }
                        if dy < -40 && abs(dy) > abs(dx) {
                            player.showFullPlayer = true
                        } else if dx < -55 {
                            Haptic.tap()
                            player.next()
                        } else if dx > 55 {
                            Haptic.tap()
                            player.previous()
                        }
                    }
            )
        }
    }
}

struct ErrorBanner: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity)
    }
}
