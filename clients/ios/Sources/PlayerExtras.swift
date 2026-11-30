import SwiftUI

// MARK: - 网易云风格黑胶唱片（外层磨砂光环 + 顶部居中弯折唱臂 + 120Hz 丝滑旋转）

/// 拟真弯折唱臂路径（从顶部中心轴出发，平滑弯折落到黑胶外圈纹路）
private struct TonearmPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let start = CGPoint(x: rect.midX, y: rect.minY + 10)
        let bend = CGPoint(x: rect.midX + rect.width * 0.14, y: rect.height * 0.58)
        let tip = CGPoint(x: rect.midX + rect.width * 0.42, y: rect.height * 0.88)
        p.move(to: start)
        p.addQuadCurve(to: bend, control: CGPoint(x: rect.midX + rect.width * 0.04, y: rect.height * 0.36))
        p.addLine(to: tip)
        return p
    }
}

/// 网易云风格黑胶唱片与唱针；使用 TimelineView 驱动 120Hz 丝滑旋转。
struct VinylCover: View {
    let url: URL?
    let playing: Bool
    var size: CGFloat = 264

    @State private var accumulated: Double = 0
    @State private var lastDate: Date? = nil

    private var ringSize: CGFloat { size + 24 }
    private var armTopOffset: CGFloat { -(ringSize * 0.5 + 34) }

    var body: some View {
        TimelineView(.animation(paused: !playing)) { context in
            let angle = currentAngle(at: context.date)
            ZStack(alignment: .center) {
                // 1. 外层半透明磨砂托盘环（网易云标志性光环）
                Circle()
                    .fill(Color.white.opacity(0.07))
                    .overlay(
                        Circle().stroke(Color.white.opacity(0.09), lineWidth: 1)
                    )
                    .frame(width: ringSize, height: ringSize)

                // 2. 旋转的黑胶唱片 + 大尺寸圆形封面
                ZStack {
                    // 黑胶基底
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(white: 0.13), Color(white: 0.04), Color(white: 0.09), Color(white: 0.03)],
                                center: .center,
                                startRadius: size * 0.30,
                                endRadius: size * 0.50
                            )
                        )

                    // 细腻同心音轨纹路
                    ForEach(0..<10, id: \.self) { i in
                        Circle()
                            .stroke(Color.white.opacity(i % 2 == 0 ? 0.045 : 0.02), lineWidth: 0.8)
                            .padding(CGFloat(6 + i * 4.5))
                    }

                    // 唱片斜向金属光泽反光
                    Circle()
                        .fill(
                            AngularGradient(
                                colors: [
                                    .clear, Color.white.opacity(0.13), .clear,
                                    .clear, Color.white.opacity(0.10), .clear
                                ],
                                center: .center,
                                angle: .degrees(-35)
                            )
                        )

                    // 外圈高光描边
                    Circle()
                        .stroke(Color.black.opacity(0.75), lineWidth: 2)

                    // 居中大封面（占比 64%，清晰完整无遮挡黑点）
                    Color(white: 0.12)
                        .overlay(CachedCoverImage(url: url))
                        .frame(width: size * 0.64, height: size * 0.64)
                        .clipShape(Circle())
                        .overlay(
                            Circle().stroke(Color.black.opacity(0.55), lineWidth: 2.5)
                        )
                }
                .frame(width: size, height: size)
                .drawingGroup()
                .rotationEffect(.degrees(angle))
                .shadow(color: .black.opacity(0.55), radius: 24, y: 12)

                // 3. 顶部居中弯折唱臂（落针/抬针围绕顶部白圆轴平滑旋转）
                ZStack(alignment: .top) {
                    // 弯折白色唱杆
                    TonearmPath()
                        .stroke(
                            Color.white.opacity(0.95),
                            style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round)
                        )
                        .shadow(color: .black.opacity(0.42), radius: 6, y: 4)

                    // 唱头（矩形带质感细线，精准落在唱臂末端）
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 14, height: 24)
                        .overlay(
                            VStack(spacing: 3) {
                                Capsule().fill(Color.black.opacity(0.22)).frame(width: 8, height: 1.5)
                                Capsule().fill(Color.black.opacity(0.22)).frame(width: 8, height: 1.5)
                            }
                        )
                        .rotationEffect(.degrees(-42))
                        .offset(x: 42, y: 100)
                        .shadow(color: .black.opacity(0.45), radius: 4, y: 2)

                    // 顶部中心金属转轴
                    ZStack {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 22, height: 22)
                            .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
                        Circle()
                            .fill(Color(white: 0.78))
                            .frame(width: 9, height: 9)
                    }
                }
                .frame(width: 112, height: 122, alignment: .top)
                .rotationEffect(.degrees(playing ? 0 : -26), anchor: UnitPoint(x: 0.5, y: 0.09))
                .animation(.spring(response: 0.55, dampingFraction: 0.80), value: playing)
                .offset(x: 0, y: armTopOffset + 61)
            }
            .padding(.top, 46)
            .frame(width: ringSize, height: ringSize + 46)
        }
        .onChange(of: playing) { isNowPlaying in
            if isNowPlaying {
                lastDate = Date()
            } else if let start = lastDate {
                accumulated = (accumulated + Date().timeIntervalSince(start) * 28.0).truncatingRemainder(dividingBy: 360)
                lastDate = nil
            }
        }
        .onAppear {
            if playing { lastDate = Date() }
        }
    }

    private func currentAngle(at date: Date) -> Double {
        guard playing, let start = lastDate else { return accumulated }
        return (accumulated + max(0, date.timeIntervalSince(start)) * 28.0).truncatingRemainder(dividingBy: 360)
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

            Picker("", selection: $byEpisodes) {
                Text("按时间").tag(false)
                Text("按集数").tag(true)
            }
            .pickerStyle(.segmented)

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

            HStack(spacing: 10) {
                TextField(byEpisodes ? "自定义集数" : "自定义分钟", text: byEpisodes ? $customEpisodes : $customMinutes)
                    .keyboardType(.numberPad)
                    .padding(.horizontal, 12).padding(.vertical, 12)
                    .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Button {
                    if byEpisodes, let n = Int(customEpisodes), n > 0 { player.setSleep(episodes: n); dismiss() }
                    if !byEpisodes, let n = Int(customMinutes), n > 0 { player.setSleep(minutes: n); dismiss() }
                } label: {
                    Text("开始").font(.headline).foregroundColor(.white)
                        .padding(.horizontal, 22).padding(.vertical, 12)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
    }

    private func preset(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            Text(title)
                .font(.body.weight(.medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 播放页书签管理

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
            List {
                Section(header: Text("在当前位置添加")) {
                    Text("\(player.chapterTitle) · \(formatTime(player.currentTime))")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                    TextField("备注（可选）", text: $newNote)
                    Button {
                        add()
                    } label: {
                        Label("添加书签", systemImage: "bookmark.fill")
                    }
                }
                Section(header: Text("这本书的书签")) {
                    if loaded && items.isEmpty {
                        Text("还没有书签").foregroundColor(.secondary)
                    }
                    ForEach(items) { b in
                        Button {
                            jump(to: b)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(b.chapterTitle ?? "章节").foregroundColor(.primary).lineLimit(1)
                                HStack(spacing: 6) {
                                    Image(systemName: "bookmark.fill").foregroundColor(Theme.accent)
                                    Text(formatTime(b.position))
                                    Text((b.note ?? "").isEmpty ? "无备注" : "· " + (b.note ?? ""))
                                        .lineLimit(2)
                                }
                                .font(.caption)
                                .foregroundColor(.secondary)
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { delete(b) } label: { Label("删除", systemImage: "trash") }
                            Button { editing = b; editNote = b.note ?? "" } label: { Label("备注", systemImage: "pencil") }
                                .tint(.blue)
                        }
                    }
                }
                if let m = message {
                    Section { Text(m).font(.footnote).foregroundColor(.secondary) }
                }
            }
            .navigationTitle("书签")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .alert("编辑备注", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
                TextField("备注", text: $editNote)
                Button("保存") { saveNote() }
                Button("取消", role: .cancel) {}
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
