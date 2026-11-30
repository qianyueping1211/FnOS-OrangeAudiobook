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

    private var sleepActive: Bool {
        player.sleepEnd != nil || player.sleepAtChapterEnd || player.sleepEpisodes > 0
    }

    var body: some View {
        content
            .background(
                AmbientGlowBackdrop(
                    url: player.book.flatMap { coverFor($0, width: 400) },
                    alwaysImmersiveDark: true
                )
            )
            .preferredColorScheme(.dark)
    }

    private var content: some View {
        VStack(spacing: 18) {
            Capsule()
                .fill(Color.white.opacity(0.32))
                .frame(width: 40, height: 5)
                .padding(.top, 10)

            // 顶部工具栏：书名绝对居中 + 左侧「大封面 / 黑胶」切换 + 右侧 AirPlay
            ZStack {
                if let book = player.book {
                    Text(book.displayTitle)
                        .font(.caption.weight(.medium))
                        .foregroundColor(.white.opacity(0.68))
                        .lineLimit(1)
                        .padding(.horizontal, 110)
                }
                HStack {
                    HStack(spacing: 2) {
                        modeToggleChip("大封面", selected: visual != "vinyl") {
                            Haptic.tap()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { visual = "classic" }
                        }
                        modeToggleChip("黑胶", selected: visual == "vinyl") {
                            Haptic.tap()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { visual = "vinyl" }
                        }
                    }
                    .padding(3)
                    .background(Color.white.opacity(0.10), in: Capsule())

                    Spacer()

                    AirPlayRouteButton(tint: .white)
                        .frame(width: 30, height: 30)
                }
            }
            .padding(.horizontal, DS.Space.playerPage)

            Spacer(minLength: 4)

            // 居中超大封面 / 网易云风格黑胶唱片
            if let book = player.book {
                if visual == "vinyl" {
                    VinylCover(url: coverFor(book, width: 800), playing: player.isPlaying, size: 266)
                        .frame(height: 360)
                } else {
                    CoverView(url: coverFor(book, width: 800), corner: DS.Radius.coverXl)
                        .frame(maxWidth: 312, maxHeight: 312)
                        .shadow(color: Theme.accent.opacity(0.28), radius: 32, y: 18)
                        .shadow(color: .black.opacity(0.5), radius: 22, y: 14)
                        .scaleEffect(player.isPlaying ? 1.0 : 0.90)
                        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: player.isPlaying)
                        .padding(.horizontal, 28)
                }
            }

            Spacer(minLength: 4)

            // Apple Music 风格：左对齐标题 + 右侧毛玻璃收藏 / 书签快捷按钮
            if let book = player.book {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(player.chapterTitle)
                            .font(.title3.bold())
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Text(subtitleText(book))
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.62))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 10) {
                        glassIconButton(
                            systemName: (book.isFavorite ?? false) ? "heart.fill" : "heart",
                            tint: (book.isFavorite ?? false) ? Theme.accent : .white
                        ) {
                            Haptic.tap()
                            player.toggleCurrentBookFavorite()
                        }
                        glassIconButton(
                            systemName: player.currentChapterBookmarks.isEmpty ? "bookmark" : "bookmark.fill",
                            tint: player.currentChapterBookmarks.isEmpty ? .white : Theme.accent
                        ) {
                            Haptic.tap()
                            showBookmarks = true
                        }
                    }
                }
                .padding(.horizontal, 26)
            }

            if let e = player.errorText {
                Text(e)
                    .font(.footnote)
                    .foregroundColor(.red)
                    .padding(.horizontal, 26)
            }

            // 沉浸式听书进度条（含缓冲轨 + 本章书签刻度）
            VStack(spacing: 6) {
                AudiobookScrubber(
                    currentTime: player.currentTime,
                    bufferedTime: player.bufferedTime,
                    duration: player.duration,
                    bookmarkPositions: player.currentChapterBookmarks.map(\.position),
                    scrubValue: $scrub
                ) { target in
                    player.seek(to: target)
                }

                HStack {
                    Text(formatTime(scrub ?? player.currentTime))
                    Spacer()
                    Text(statusBadgeText)
                        .font(.caption2.weight(.medium))
                        .foregroundColor(.white.opacity(0.72))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.10), in: Capsule())
                    Spacer()
                    Text("-" + formatTime(max(0, player.duration - (scrub ?? player.currentTime))))
                }
                .font(.caption.monospacedDigit())
                .foregroundColor(.white.opacity(0.62))
            }
            .padding(.horizontal, 26)

            // 极简高对比白色主播放控制区
            HStack(spacing: 28) {
                Button { Haptic.tap(); player.previous() } label: {
                    Image(systemName: "backward.end.fill").font(.title3)
                }
                Button { Haptic.tap(); player.skip(-Double(Prefs.skipBack)) } label: {
                    Image(systemName: "gobackward.\(Prefs.skipBack)").font(.title)
                }
                Button { Haptic.strong(); player.togglePlay() } label: {
                    ZStack {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 72, height: 72)
                            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                        if player.isBuffering {
                            ProgressView()
                                .tint(Theme.darkCanvas)
                                .scaleEffect(1.2)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(Theme.darkCanvas)
                                .offset(x: player.isPlaying ? 0 : 2)
                        }
                    }
                }
                Button { Haptic.tap(); player.skip(Double(Prefs.skipForward)) } label: {
                    Image(systemName: "goforward.\(Prefs.skipForward)").font(.title)
                }
                Button { Haptic.tap(); player.next() } label: {
                    Image(systemName: "forward.end.fill").font(.title3)
                }
            }
            .foregroundColor(.white)
            .padding(.vertical, 4)

            // 底部毛玻璃工具坞
            HStack(spacing: 0) {
                Menu {
                    ForEach(rates, id: \.self) { r in
                        Button {
                            Haptic.tap()
                            player.setRate(r)
                        } label: {
                            if abs(player.rate - r) < 0.01 {
                                Label(rateLabel(r), systemImage: "checkmark")
                            } else {
                                Text(rateLabel(r))
                            }
                        }
                    }
                } label: {
                    dockItem(icon: "speedometer", title: rateLabel(player.rate), active: abs(player.rate - 1.0) > 0.01)
                }
                .frame(maxWidth: .infinity)

                Button {
                    Haptic.tap()
                    showSleep = true
                } label: {
                    dockItem(icon: "moon.zzz", title: sleepLabel, active: sleepActive)
                }
                .frame(maxWidth: .infinity)

                Button {
                    Haptic.tap()
                    showBookmarks = true
                } label: {
                    let count = player.bookmarks.count
                    dockItem(icon: "bookmark", title: count > 0 ? "书签 \(count)" : "书签", active: false)
                }
                .frame(maxWidth: .infinity)

                Button {
                    Haptic.tap()
                    showChapters = true
                } label: {
                    dockItem(icon: "list.bullet", title: "章节", active: false)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    )
            )
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
        }
        .sheet(isPresented: $showChapters) { chapterSheet }
        .sheet(isPresented: $showSleep) { SleepSheet().presentationDetents([.height(520)]) }
        .sheet(isPresented: $showBookmarks) {
            if let id = player.book?.id { BookmarkManagerSheet(bookId: id).presentationDetents([.medium, .large]) }
        }
    }

    private func modeToggleChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(selected ? .bold : .regular))
                .foregroundColor(selected ? .white : .white.opacity(0.58))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(selected ? Color.white.opacity(0.18) : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func glassIconButton(systemName: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(tint)
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.11), in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 0.75))
        }
        .buttonStyle(.plain)
    }

    private func dockItem(icon: String, title: String, active: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.subheadline.weight(.medium))
            Text(title)
                .font(.caption2.weight(active ? .bold : .regular))
                .lineLimit(1)
        }
        .foregroundColor(active ? Theme.accent : .white.opacity(0.75))
    }

    private func subtitleText(_ book: Book) -> String {
        let a = (book.author ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let n = (book.narrator ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !a.isEmpty && !n.isEmpty && a != n {
            return "\(a) · \(n)"
        }
        if !a.isEmpty { return a }
        if !n.isEmpty { return n }
        return book.displayTitle
    }

    private var statusBadgeText: String {
        var parts = [rateLabel(player.rate)]
        if sleepActive { parts.append(sleepLabel) }
        else if !player.currentChapterBookmarks.isEmpty {
            parts.append("\(player.currentChapterBookmarks.count) 个书签")
        }
        return parts.joined(separator: " · ")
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
                    OrangeSegmentedControl(titles: ["正文", "番外"], selection: $activeTab)
                        .padding(.horizontal).padding(.top, 8)
                        .onChange(of: activeTab) { _ in group = 0 }
                }
                if groups.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: DS.Space.sm) {
                            ForEach(groups.indices, id: \.self) { gi in
                                Button {
                                    Haptic.tap()
                                    group = gi
                                } label: {
                                    DSChip(
                                        title: "\(gi * groupSize + 1)-\(gi * groupSize + groups[gi].count)",
                                        active: group == gi
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, DS.Space.page).padding(.vertical, 8)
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
                                            .foregroundColor(i == player.index ? Theme.accent : .primary)
                                            .multilineTextAlignment(.leading)
                                        HStack(spacing: 8) {
                                            if let d = ch.duration, d > 0 {
                                                Label(formatTime(d), systemImage: "clock")
                                                    .labelStyle(.titleAndIcon)
                                            }
                                            if let t = progressText(ch) {
                                                Text(t)
                                                    .padding(.horizontal, 6).padding(.vertical, 1)
                                                    .background((t == "已听完" ? Color.green : Theme.accent).opacity(0.15), in: Capsule())
                                                    .foregroundColor(t == "已听完" ? .green : Theme.accent)
                                            }
                                        }
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    if i == player.index {
                                        Image(systemName: player.isPlaying ? "waveform" : "speaker.wave.2.fill")
                                            .foregroundColor(Theme.accent)
                                    }
                                }
                            }
                            .id(i)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .onAppear {
                        if let gi = groups.firstIndex(where: { $0.contains(player.index) }) { group = gi }
                        DispatchQueue.main.async { proxy.scrollTo(player.index, anchor: .center) }
                    }
                }
            }
            .background(SheetBackdrop())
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
