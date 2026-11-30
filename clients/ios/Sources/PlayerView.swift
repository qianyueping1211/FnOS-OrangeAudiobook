import SwiftUI

struct PlayerView: View {
    @ObservedObject private var player = PlayerManager.shared
    @State private var scrub: Double?
    @State private var showChapters = false
    @State private var showBookmarkAlert = false
    @State private var bookmarkNote = ""
    @State private var toast: String?

    private let rates: [Float] = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    var body: some View {
        VStack(spacing: 20) {
            Capsule()
                .fill(Color.secondary.opacity(0.4))
                .frame(width: 40, height: 5)
                .padding(.top, 8)

            Spacer(minLength: 0)

            if let book = player.book {
                CoverView(url: coverFor(book, width: 800), corner: 16)
                    .frame(maxWidth: 320, maxHeight: 320)
                    .shadow(color: .black.opacity(0.25), radius: 18, y: 10)
                    .scaleEffect(player.isPlaying ? 1.0 : 0.9)
                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: player.isPlaying)
                    .padding(.horizontal, 32)

                VStack(spacing: 4) {
                    Text(player.chapterTitle)
                        .font(.title3.bold())
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    Text(book.displayTitle)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 24)
            }

            if let e = player.errorText {
                Text(e).font(.footnote).foregroundColor(.red)
            }

            VStack(spacing: 4) {
                Slider(
                    value: Binding(
                        get: { scrub ?? player.currentTime },
                        set: { scrub = $0 }
                    ),
                    in: 0...max(player.duration, 1)
                ) { editing in
                    if !editing, let v = scrub {
                        player.seek(to: v)
                        scrub = nil
                    }
                }
                HStack {
                    Text(formatTime(scrub ?? player.currentTime))
                    Spacer()
                    Text("-" + formatTime(max(0, player.duration - (scrub ?? player.currentTime))))
                }
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
            }
            .padding(.horizontal, 28)

            HStack(spacing: 30) {
                Button { player.previous() } label: {
                    Image(systemName: "backward.fill").font(.title2)
                }
                Button { player.skip(-Double(Prefs.skipBack)) } label: {
                    Image(systemName: "gobackward.\(Prefs.skipBack)").font(.title)
                }
                Button { player.togglePlay() } label: {
                    if player.isBuffering {
                        ProgressView().scaleEffect(1.6).frame(width: 64, height: 64)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 64))
                    }
                }
                Button { player.skip(Double(Prefs.skipForward)) } label: {
                    Image(systemName: "goforward.\(Prefs.skipForward)").font(.title)
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.title2)
                }
            }
            .foregroundColor(.primary)

            HStack {
                Menu {
                    ForEach(rates, id: \.self) { r in
                        Button(rateLabel(r)) { player.setRate(r) }
                    }
                } label: {
                    Label(rateLabel(player.rate), systemImage: "speedometer")
                }
                Spacer()
                Menu {
                    ForEach([15, 30, 45, 60, 90], id: \.self) { m in
                        Button("\(m) 分钟后") { player.setSleep(minutes: m) }
                    }
                    Button("播完本章后") { player.setSleepAtChapterEnd() }
                    if player.sleepEnd != nil || player.sleepAtChapterEnd {
                        Button("关闭定时", role: .destructive) { player.cancelSleep() }
                    }
                } label: {
                    Label(sleepLabel, systemImage: "moon.zzz")
                }
                Spacer()
                Button {
                    bookmarkNote = ""
                    showBookmarkAlert = true
                } label: {
                    Label("书签", systemImage: "bookmark")
                }
                Spacer()
                Button {
                    showChapters = true
                } label: {
                    Label("章节", systemImage: "list.bullet")
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
        }
        .sheet(isPresented: $showChapters) { chapterSheet }
        .alert("添加书签", isPresented: $showBookmarkAlert) {
            TextField("备注（可选）", text: $bookmarkNote)
            Button("保存") { addBookmark() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("记录当前播放位置 \(formatTime(player.currentTime))")
        }
        .overlay(alignment: .top) {
            if let t = toast {
                Text(t)
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.top, 24)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: toast)
    }

    private func addBookmark() {
        guard let book = player.book, player.chapters.indices.contains(player.index) else { return }
        let chapterId = player.chapters[player.index].id
        let position = player.currentTime
        let note = bookmarkNote.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do {
                try await APIClient.shared.raw("POST", "/api/bookmarks", body: [
                    "book_id": book.id,
                    "chapter_id": chapterId,
                    "position": position,
                    "note": note
                ])
                toast = "已添加书签"
            } catch {
                toast = error.localizedDescription
            }
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            toast = nil
        }
    }

    private var sleepLabel: String {
        if player.sleepAtChapterEnd { return "本章结束" }
        if let end = player.sleepEnd {
            let mins = max(1, Int(end.timeIntervalSinceNow / 60) + 1)
            return "\(mins) 分钟"
        }
        return "定时"
    }

    private func rateLabel(_ r: Float) -> String {
        if r == r.rounded() { return "\(Int(r))x" }
        return String(format: "%.2gx", r)
    }

    private var chapterSheet: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(Array(player.chapters.enumerated()), id: \.element.id) { i, ch in
                        Button {
                            player.load(index: i, start: 0)
                            showChapters = false
                        } label: {
                            HStack {
                                Text(ch.displayTitle(i + 1))
                                    .foregroundColor(i == player.index ? .orange : .primary)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                                if i == player.index {
                                    Image(systemName: "speaker.wave.2.fill").foregroundColor(.orange)
                                }
                            }
                        }
                        .id(i)
                    }
                }
                .listStyle(.plain)
                .onAppear { proxy.scrollTo(player.index, anchor: .center) }
            }
            .navigationTitle("章节")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { showChapters = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
