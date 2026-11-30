import SwiftUI

struct CoverView: View {
    let url: URL?
    var corner: CGFloat = 10
    var badge: String? = nil
    var online = false
    var ratio: CGFloat = 1

    var body: some View {
        // 先定好一个正方形，图片只做填充裁剪，不再撑出自己的比例去盖住下面的文字
        Color(.secondarySystemFill)
            .aspectRatio(ratio, contentMode: .fit)
            .overlay(
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().scaledToFill()
                    default:
                        Image(systemName: "headphones")
                            .font(.title)
                            .foregroundColor(.secondary)
                    }
                }
            )
            .overlay(alignment: .bottomLeading) {
                if let badge = badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 6)
                        .padding(.top, 18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            LinearGradient(colors: [.clear, Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                        )
                }
            }
            .overlay(alignment: .topTrailing) {
                if online {
                    Label("在线", systemImage: "cloud")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                        .padding(6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .stroke(Color.black.opacity(0.08), lineWidth: 0.5)
            )
    }
}

func coverFor(_ book: Book, width: Int = 400) -> URL? {
    APIClient.shared.coverURL(book.coverUrl, libraryId: book.libraryId, bookId: book.id, width: width)
}

struct BookCard: View {
    let title: String
    let subtitle: String?
    let cover: URL?
    var size: CGFloat = 130
    var badge: String? = nil
    var online = false
    var ratio: CGFloat = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoverView(url: cover, badge: badge, online: online, ratio: ratio)
                .frame(width: size, height: size)
            Text(title)
                .font(.subheadline.weight(.medium))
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
        HStack(spacing: 12) {
            CoverView(url: coverFor(book, width: 200), corner: 8)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(book.displayTitle)
                    .font(.body)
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

struct MiniPlayerBar: View {
    @ObservedObject private var player = PlayerManager.shared

    var body: some View {
        if let book = player.book {
            HStack(spacing: 12) {
                CoverView(url: coverFor(book, width: 150), corner: 6)
                    .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.chapterTitle)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    Text(book.displayTitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    player.togglePlay()
                } label: {
                    if player.isBuffering {
                        ProgressView()
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title2)
                    }
                }
                .buttonStyle(.plain)
                .frame(width: 36)
                Button {
                    player.next()
                } label: {
                    Image(systemName: "forward.fill").font(.title3)
                }
                .buttonStyle(.plain)
            }
            .foregroundColor(.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.regularMaterial)
            .contentShape(Rectangle())
            .onTapGesture { player.showFullPlayer = true }
            .overlay(Divider(), alignment: .top)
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
