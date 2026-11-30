import SwiftUI

// MARK: - 网易云风格黑胶唱片（高悬居中弯折唱臂 + 暂停完全抬离碟盘 + 120Hz 丝滑旋转）

/// 网易云拟真长弯折唱臂路径（从高悬顶部轴垂直偏右顺滑延展，中下部 42° 弯折落到黑胶外圈）
private struct TonearmPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let pivot = CGPoint(x: rect.midX, y: 11)
        let knee = CGPoint(x: rect.midX + 16, y: rect.height * 0.56)
        let tip = CGPoint(x: rect.midX + 58, y: rect.height * 0.87)
        p.move(to: pivot)
        p.addQuadCurve(to: knee, control: CGPoint(x: rect.midX + 5, y: rect.height * 0.34))
        p.addLine(to: tip)
        return p
    }
}

/// 网易云风格黑胶唱片与唱针；使用 TimelineView 驱动 120Hz 丝滑旋转。
struct VinylCover: View {
    let url: URL?
    let playing: Bool
    var size: CGFloat = 266

    @State private var accumulated: Double = 0
    @State private var lastDate: Date? = nil

    private var ringSize: CGFloat { size + 26 }
    private let pivotClearance: CGFloat = 68

    var body: some View {
        TimelineView(.animation(paused: !playing)) { context in
            ZStack(alignment: .top) {
                // 唱片整体下移，给顶部居中唱臂留出网易云同款呼吸高度
                ZStack {
                    outerHaloRing
                    vinylDisc(angle: currentAngle(at: context.date))
                }
                .padding(.top, pivotClearance)

                // 高悬顶部居中唱臂：播放时 0° 精准落针到黑胶纹路，暂停时 -34° 完全抬离黑胶盘
                tonearmView
            }
            .frame(width: ringSize, height: ringSize + pivotClearance)
        }
        .onChange(of: playing) { isNowPlaying in
            if isNowPlaying {
                lastDate = Date()
            } else if let start = lastDate {
                accumulated = (accumulated + Date().timeIntervalSince(start) * 26.0).truncatingRemainder(dividingBy: 360)
                lastDate = nil
            }
        }
        .onAppear {
            if playing { lastDate = Date() }
        }
    }

    private var outerHaloRing: some View {
        Circle()
            .fill(Color.white.opacity(0.08))
            .overlay(
                Circle().stroke(Color.white.opacity(0.11), lineWidth: 1)
            )
            .frame(width: ringSize, height: ringSize)
    }

    private func vinylDisc(angle: Double) -> some View {
        ZStack {
            // 深邃纯黑胶底盘 + 微弱同心渐变
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(white: 0.12), Color(white: 0.02), Color(white: 0.08), Color(white: 0.015)],
                        center: .center,
                        startRadius: size * 0.32,
                        endRadius: size * 0.50
                    )
                )

            // 细腻同心音轨纹路
            ForEach(0..<12, id: \.self) { i in
                Circle()
                    .stroke(Color.white.opacity(i % 2 == 0 ? 0.055 : 0.02), lineWidth: 0.75)
                    .padding(CGFloat(5) + CGFloat(i) * 3.8)
            }

            // 网易云式对角冷白高光反射
            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            .clear, Color.white.opacity(0.16), .clear,
                            .clear, Color.white.opacity(0.12), .clear
                        ],
                        center: .center,
                        angle: .degrees(-30)
                    )
                )

            Circle()
                .stroke(Color.black.opacity(0.85), lineWidth: 2)

            // 67% 大圆形封面，清晰完整
            Color(white: 0.10)
                .overlay(CachedCoverImage(url: url))
                .frame(width: size * 0.67, height: size * 0.67)
                .clipShape(Circle())
                .overlay(
                    Circle().stroke(Color.black.opacity(0.70), lineWidth: 3)
                )
        }
        .frame(width: size, height: size)
        .drawingGroup()
        .rotationEffect(.degrees(angle))
        .shadow(color: .black.opacity(0.60), radius: 26, y: 12)
    }

    private var tonearmView: some View {
        let armWidth: CGFloat = 156
        let armHeight: CGFloat = 166
        return ZStack(alignment: .top) {
            // 修长弯折白色唱杆
            TonearmPath()
                .stroke(
                    Color.white.opacity(0.96),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
                )
                .shadow(color: .black.opacity(0.45), radius: 6, y: 4)

            // 唱头底座与唱头（紧贴唱杆末端）
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color.white)
                .frame(width: 14, height: 26)
                .overlay(
                    VStack(spacing: 3) {
                        Capsule().fill(Color.black.opacity(0.24)).frame(width: 8, height: 1.5)
                        Capsule().fill(Color.black.opacity(0.24)).frame(width: 8, height: 1.5)
                    }
                )
                .rotationEffect(.degrees(-40))
                .offset(x: 61, y: 136)
                .shadow(color: .black.opacity(0.50), radius: 5, y: 3)

            // 顶部高悬白色中心转轴
            ZStack {
                Circle()
                    .fill(Color.white)
                    .frame(width: 22, height: 22)
                    .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
                Circle()
                    .fill(Color(white: 0.78))
                    .frame(width: 8, height: 8)
            }
        }
        .frame(width: armWidth, height: armHeight, alignment: .top)
        .rotationEffect(.degrees(playing ? 0 : -34), anchor: UnitPoint(x: 0.5, y: 11.0 / armHeight))
        .animation(.spring(response: 0.52, dampingFraction: 0.80), value: playing)
    }

    private func currentAngle(at date: Date) -> Double {
        guard playing, let start = lastDate else { return accumulated }
        return (accumulated + max(0, date.timeIntervalSince(start)) * 26.0).truncatingRemainder(dividingBy: 360)
    }
}

// MARK: - 方案 B 沉浸式听书进度条（支持缓冲轨 + 书签刻度 + 按压加粗）

struct AudiobookScrubber: View {
    let currentTime: Double
    let bufferedTime: Double
    let duration: Double
    let bookmarkPositions: [Double]
    @Binding var scrubValue: Double?
    let onCommit: (Double) -> Void

    @State private var dragging = false

    private var safeDuration: Double { max(duration, 1) }
    private var displayValue: Double { scrubValue ?? currentTime }
    private var progressRatio: CGFloat { CGFloat(min(1, max(0, displayValue / safeDuration))) }
    private var bufferRatio: CGFloat { CGFloat(min(1, max(0, bufferedTime / safeDuration))) }

    var body: some View {
        GeometryReader { g in
            let width = max(g.size.width, 1)
            let barHeight: CGFloat = dragging ? 11 : 7

            ZStack(alignment: .leading) {
                // 背景轨
                Capsule()
                    .fill(Color.white.opacity(0.18))
                    .frame(height: barHeight)

                // 缓冲轨
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: width * bufferRatio, height: barHeight)

                // 已播放轨
                Capsule()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: width * progressRatio, height: barHeight)

                // 本章书签刻度点
                ForEach(Array(bookmarkPositions.enumerated()), id: \.offset) { _, pos in
                    let x = width * CGFloat(min(1, max(0, pos / safeDuration)))
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: 3, height: barHeight + 4)
                        .offset(x: max(0, min(width - 3, x - 1.5)))
                }
            }
            .frame(height: 24)
            .contentShape(Rectangle())
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: dragging)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !dragging {
                            dragging = true
                            Haptic.tap()
                        }
                        let ratio = min(1, max(0, value.location.x / width))
                        scrubValue = Double(ratio) * safeDuration
                    }
                    .onEnded { value in
                        let ratio = min(1, max(0, value.location.x / width))
                        let target = Double(ratio) * safeDuration
                        dragging = false
                        scrubValue = nil
                        onCommit(target)
                    }
            )
        }
        .frame(height: 24)
    }
}

// MARK: - 定时关闭

struct SleepSheet: View {
    @ObservedObject private var player = PlayerManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var customMinutes = "20"
    @State private var customEpisodes = "4"
    @State private var byEpisodes = false

    private var active: Bool { player.sleepEnd != nil || player.sleepAtChapterEnd || player.sleepEpisodes > 0 }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("定时关闭").font(.headline)
                Spacer()
                if active {
                    Button("取消定时", role: .destructive) { player.cancelSleep(); dismiss() }
                        .font(.subheadline)
                }
                Button("完成") { dismiss() }.font(.subheadline.weight(.semibold))
            }
            .padding(.top, 18)

            OrangeSegmentedControl(
                titles: ["按时间", "按集数"],
                selection: Binding(get: { byEpisodes ? 1 : 0 }, set: { byEpisodes = ($0 == 1) })
            )

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                if byEpisodes {
                    ForEach([1, 2, 3, 4], id: \.self) { n in
                        preset(n == 1 ? "播完当前这一集" : "播完 \(n) 集") { player.setSleep(episodes: n); dismiss() }
                    }
                } else {
                    ForEach([15, 30, 45, 60], id: \.self) { m in
                        preset("\(m) 分钟后") { player.setSleep(minutes: m); dismiss() }
                    }
                }
            }

            HStack(spacing: DS.Space.md) {
                DSTextField(
                    placeholder: byEpisodes ? "自定义集数" : "自定义分钟",
                    text: byEpisodes ? $customEpisodes : $customMinutes,
                    keyboard: .numberPad
                )
                DSPrimaryButton(title: "开始") {
                    if byEpisodes, let n = Int(customEpisodes), n > 0 { player.setSleep(episodes: n); dismiss() }
                    if !byEpisodes, let n = Int(customMinutes), n > 0 { player.setSleep(minutes: n); dismiss() }
                }
                .frame(width: 100)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DS.Space.page)
        .background(SheetBackdrop())
    }

    private func preset(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundColor(.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .glassSurface(cornerRadius: DS.Radius.button)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 播放页书签管理（统一 SheetBackdrop + DSTextField + 无框通透列表）

struct BookmarkManagerSheet: View {
    let bookId: String
    @ObservedObject private var player = PlayerManager.shared
    @Environment(\.dismiss) private var dismiss

    @State private var items: [BookmarkItem] = []
    @State private var loaded = false
    @State private var newNote = ""
    @State private var editing: BookmarkItem?
    @State private var editNote = ""
    @State private var message: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.page) {
                    VStack(alignment: .leading, spacing: DS.Space.sm) {
                        Text("在当前位置添加")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.secondary)
                        Text("\(player.chapterTitle) · \(formatTime(player.currentTime))")
                            .font(.caption.monospacedDigit())
                            .foregroundColor(Theme.accent)
                        DSTextField(placeholder: "备注（可选）", text: $newNote, icon: "pencil")
                        DSPrimaryButton(title: "添加书签", icon: "bookmark.fill") {
                            add()
                        }
                    }
                    .padding(14)
                    .glassSurface(cornerRadius: DS.Radius.card)
                    .padding(.horizontal, DS.Space.page)

                    if let m = message {
                        Text(m)
                            .font(.caption)
                            .foregroundColor(Theme.accent)
                            .padding(.horizontal, DS.Space.page)
                    }

                    VStack(alignment: .leading, spacing: DS.Space.sm) {
                        Text("这本书的书签（\(items.count)）")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, DS.Space.page)

                        if loaded && items.isEmpty {
                            ErrorBanner(text: "还没有书签")
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { idx, b in
                                    Button {
                                        Haptic.tap()
                                        jump(to: b)
                                    } label: {
                                        HStack(spacing: DS.Space.md) {
                                            Image(systemName: "bookmark.fill")
                                                .foregroundColor(Theme.accent)
                                                .frame(width: 30, height: 30)
                                                .background(Theme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: DS.Radius.coverSm, style: .continuous))
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(b.chapterTitle ?? "章节")
                                                    .font(.subheadline.weight(.medium))
                                                    .foregroundColor(.primary)
                                                    .lineLimit(1)
                                                HStack(spacing: 6) {
                                                    Text(formatTime(b.position))
                                                        .font(.caption.weight(.semibold).monospacedDigit())
                                                        .foregroundColor(Theme.accent)
                                                    if let n = b.note, !n.isEmpty {
                                                        Text("· " + n)
                                                            .font(.caption)
                                                            .foregroundColor(.secondary)
                                                            .lineLimit(2)
                                                    }
                                                }
                                            }
                                            Spacer()
                                            Image(systemName: "play.circle.fill")
                                                .foregroundColor(Theme.accent)
                                        }
                                        .padding(.horizontal, DS.Space.page)
                                        .padding(.vertical, 11)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button { editing = b; editNote = b.note ?? "" } label: {
                                            Label("编辑备注", systemImage: "pencil")
                                        }
                                        Button(role: .destructive) { delete(b) } label: {
                                            Label("删除书签", systemImage: "trash")
                                        }
                                    }
                                    if idx < items.count - 1 {
                                        HairlineDivider(leading: 58)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(SheetBackdrop())
            .navigationTitle("书签")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundColor(Theme.accent)
                }
            }
            .sheet(isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
                NavigationStack {
                    VStack(spacing: 14) {
                        DSTextField(placeholder: "书签备注（可选）", text: $editNote, icon: "pencil", submit: .done)
                        DSPrimaryButton(title: "保存备注") {
                            saveNote()
                        }
                        Spacer()
                    }
                    .padding(18)
                    .background(SheetBackdrop())
                    .navigationTitle("编辑备注")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button("取消") { editing = nil }.foregroundColor(.secondary)
                        }
                    }
                }
                .presentationDetents([.height(220)])
            }
            .task { await load() }
        }
        .presentationDetents([.medium, .large])
    }

    private func load() async {
        if let p = await APIClient.shared.fetch(PageResponse<BookmarkItem>.self, "/api/bookmarks/books/\(bookId)", query: ["page_size": "100"]) {
            items = p.items
            if player.book?.id == bookId {
                player.bookmarks = p.items
            }
        }
        loaded = true
    }

    private func add() {
        guard player.chapters.indices.contains(player.index) else { return }
        let body: [String: Any] = [
            "book_id": bookId,
            "chapter_id": player.chapters[player.index].id,
            "position": player.currentTime,
            "note": newNote.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
        Task {
            do {
                try await APIClient.shared.raw("POST", "/api/bookmarks", body: body)
                newNote = ""
                Haptic.done()
                message = "已添加书签"
                await load()
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func saveNote() {
        guard let b = editing else { return }
        let note = editNote.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do {
                try await APIClient.shared.raw("PUT", "/api/bookmarks/\(b.id)", body: ["note": note])
                await load()
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func delete(_ b: BookmarkItem) {
        items.removeAll { $0.id == b.id }
        player.bookmarks.removeAll { $0.id == b.id }
        Task { _ = try? await APIClient.shared.raw("DELETE", "/api/bookmarks/\(b.id)") }
    }

    private func jump(to b: BookmarkItem) {
        if let i = player.chapters.firstIndex(where: { $0.id == b.chapterId }) {
            if i == player.index {
                player.seek(to: b.position)
            } else {
                player.load(index: i, start: b.position)
            }
            dismiss()
        } else {
            message = "找不到这个书签所在的章节"
        }
    }
}
