import SwiftUI

struct PlayerView: View {
    @ObservedObject private var player = PlayerManager.shared
    @State private var scrub: Double?
    @State private var showChapters = false
    @State private var showBookmarks = false
    @State private var showSleep = false
    @State private var activeTab = 0          // 0 正文 / 1 番外
    @State private var group = 0
    @State private var ascending = true
    @AppStorage("pref_player_visual") private var visual = "classic"

    private let rates: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]
    private let groupSize = 50

    var body: some View {
        content
            .background(BlurBackdrop(url: player.book.flatMap { coverFor($0, width: 400) }))
    }

    private var content: some View {
        VStack(spacing: 20) {
            Capsule()
                .fill(Color.secondary.opacity(0.4))
                .frame(width: 40, height: 5)
                .padding(.top, 8)

            Spacer().frame(height: 8)

            if let book = player.book {
                if visual == "vinyl" {
                    VinylCover(url: coverFor(book, width: 800), playing: player.isPlaying, size: 280)
                        .frame(height: 300)
                } else {
                    CoverView(url: coverFor(book, width: 800), corner: 16)
                        .frame(maxWidth: 320, maxHeight: 320)
                        .shadow(color: .black.opacity(0.25), radius: 18, y: 10)
                        .scaleEffect(player.isPlaying ? 1.0 : 0.9)
                        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: player.isPlaying)
                        .padding(.horizontal, 32)
                }

                VStack(spacing: 4) {
                    Text(player.chapterTitle)
                        .font(.title2.bold())
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    Text(book.displayTitle)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 24)
            }

            Spacer(minLength: 0)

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
                Button { Haptic.tap(); player.previous() } label: {
                    Image(systemName: "backward.fill").font(.title2)
                }
                Button { Haptic.tap(); player.skip(-Double(Prefs.skipBack)) } label: {
                    Image(systemName: "gobackward.\(Prefs.skipBack)").font(.title)
                }
                Button { Haptic.strong(); player.togglePlay() } label: {
                    if player.isBuffering {
                        ProgressView().scaleEffect(1.6).frame(width: 64, height: 64)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 72))
                            .foregroundColor(.orange)
                    }
                }
                Button { Haptic.tap(); player.skip(Double(Prefs.skipForward)) } label: {
                    Image(systemName: "goforward.\(Prefs.skipForward)").font(.title)
                }
                Button { Haptic.tap(); player.next() } label: {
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
                Button { showSleep = true } label: {
                    Label(sleepLabel, systemImage: "moon.zzz")
                }
                Spacer()
                Button {
                    showBookmarks = true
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
        .sheet(isPresented: $showSleep) { SleepSheet().presentationDetents([.height(520)]) }
        .sheet(isPresented: $showBookmarks) {
            if let id = player.book?.id { BookmarkManagerSheet(bookId: id).presentationDetents([.medium, .large]) }
        }
    }

    private var sleepLabel: String {
        if player.sleepEpisodes > 0 { return "\(player.sleepEpisodes) 集后" }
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

    private var extraIdx: [Int] { player.chapters.indices.filter { player.chapters[$0].isExtra == 1 } }
    private var mainIdx: [Int] { player.chapters.indices.filter { player.chapters[$0].isExtra != 1 } }
    private var tabIdx: [Int] { activeTab == 1 && !extraIdx.isEmpty ? extraIdx : mainIdx }
    private var groups: [[Int]] {
        let all = tabIdx
        return stride(from: 0, to: all.count, by: groupSize).map { Array(all[$0..<min($0 + groupSize, all.count)]) }
    }

    private func progressText(_ ch: Chapter) -> String? {
        guard let p = ch.progressPosition, p > 0 else { return nil }
        if let d = ch.duration, d > 0, p / d >= 0.95 { return "已听完" }
        return "已听 " + formatTime(p)
    }

    private var chapterSheet: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !extraIdx.isEmpty {
                    Picker("", selection: $activeTab) {
                        Text("正文").tag(0)
                        Text("番外").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal).padding(.top, 8)
                    .onChange(of: activeTab) { _ in group = 0 }
                }
                if groups.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(groups.indices, id: \.self) { gi in
                                Button {
                                    group = gi
                                } label: {
                                    Text("\(gi * groupSize + 1)-\(gi * groupSize + groups[gi].count)")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 12).padding(.vertical, 6)
                                        .background(group == gi ? Color.orange : Color(.secondarySystemFill), in: Capsule())
                                        .foregroundColor(group == gi ? .white : .primary)
                                }
                            }
                        }
                        .padding(.horizontal).padding(.vertical, 8)
                    }
                }
                ScrollViewReader { proxy in
                    List {
                        let items = groups.indices.contains(group) ? groups[group] : []
                        ForEach(ascending ? items : items.reversed(), id: \.self) { i in
                            let ch = player.chapters[i]
                            Button {
                                player.load(index: i, start: 0)
                                showChapters = false
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(ch.displayTitle(i + 1))
                                            .foregroundColor(i == player.index ? .orange : .primary)
                                            .multilineTextAlignment(.leading)
                                        HStack(spacing: 8) {
                                            if let d = ch.duration, d > 0 {
                                                Label(formatTime(d), systemImage: "clock")
                                                    .labelStyle(.titleAndIcon)
                                            }
                                            if let t = progressText(ch) {
                                                Text(t)
                                                    .padding(.horizontal, 6).padding(.vertical, 1)
                                                    .background((t == "已听完" ? Color.green : Color.orange).opacity(0.15), in: Capsule())
                                                    .foregroundColor(t == "已听完" ? .green : .orange)
                                            }
                                        }
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    if i == player.index {
                                        Image(systemName: player.isPlaying ? "waveform" : "speaker.wave.2.fill")
                                            .foregroundColor(.orange)
                                    }
                                }
                            }
                            .id(i)
                        }
                    }
                    .listStyle(.plain)
                    .onAppear {
                        if let gi = groups.firstIndex(where: { $0.contains(player.index) }) { group = gi }
                        DispatchQueue.main.async { proxy.scrollTo(player.index, anchor: .center) }
                    }
                }
            }
            .navigationTitle("章节列表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        ascending.toggle()
                    } label: {
                        Label(ascending ? "正序" : "倒序", systemImage: ascending ? "arrow.down" : "arrow.up")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { showChapters = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
