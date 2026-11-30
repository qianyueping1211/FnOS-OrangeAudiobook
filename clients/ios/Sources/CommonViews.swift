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
            // 修复竖版封面被强制压成正方形的问题：仅固定宽度，由 CoverView 按 ratio 自适应高度
            CoverView(url: cover, badge: badge, online: online, ratio: ratio)
                .frame(width: size)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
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
                        Text(player.chapterTitle)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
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
