import SwiftUI

// MARK: - 黑胶唱片

/// 圆形封面的黑胶唱片，播放时转动、落针；和网页端「黑胶唱片」样式对应。
struct VinylCover: View {
    let url: URL?
    let playing: Bool
    var size: CGFloat = 280

    @State private var angle: Double = 0
    private let timer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            ZStack {
                Circle().fill(Color(white: 0.07))
                ForEach(0..<7, id: \.self) { i in
                    Circle()
                        .stroke(Color.white.opacity(0.05), lineWidth: 1)
                        .padding(CGFloat(10 + i * 9))
                }
                Circle()
                    .fill(
                        AngularGradient(
                            colors: [.clear, Color.white.opacity(0.10), .clear, Color.white.opacity(0.10), .clear],
                            center: .center
                        )
                    )
                Color(.secondarySystemFill)
                    .overlay(
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let img): img.resizable().scaledToFill()
                            default: Image(systemName: "headphones").foregroundColor(.secondary)
                            }
                        }
                    )
                    .frame(width: size * 0.56, height: size * 0.56)
                    .clipShape(Circle())
                Circle().fill(Color.black).frame(width: size * 0.04, height: size * 0.04)
            }
            .frame(width: size, height: size)
            .rotationEffect(.degrees(angle))
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8)

            // 唱针
            ZStack(alignment: .top) {
                Capsule()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: 5, height: size * 0.5)
                Circle().fill(Color.white).frame(width: 18, height: 18)
            }
            .frame(width: 18, height: size * 0.5, alignment: .top)
            .rotationEffect(.degrees(playing ? 24 : -4), anchor: .top)
            .animation(.easeInOut(duration: 0.5), value: playing)
            .offset(x: size * 0.42, y: -size * 0.5)
        }
        .frame(width: size, height: size)
        .onReceive(timer) { _ in
            if playing { angle = (angle + 1.2).truncatingRemainder(dividingBy: 360) }
        }
    }
}

// MARK: - 定时关闭

struct SleepSheet: View {
    @ObservedObject private var player = PlayerManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var customMinutes = 20
    @State private var customEpisodes = 4

    var body: some View {
        NavigationStack {
            List {
                if player.sleepEnd != nil || player.sleepAtChapterEnd || player.sleepEpisodes > 0 {
                    Section {
                        Button(role: .destructive) {
                            player.cancelSleep()
                            dismiss()
                        } label: {
                            Label("取消定时", systemImage: "xmark.circle")
                        }
                    }
                }
                Section(header: Text("按时间")) {
                    ForEach([15, 30, 45, 60], id: \.self) { m in
                        Button("\(m) 分钟后") { player.setSleep(minutes: m); dismiss() }
                    }
                    Stepper(value: $customMinutes, in: 1...600, step: 5) {
                        Text("自定义 \(customMinutes) 分钟")
                    }
                    Button("按 \(customMinutes) 分钟定时") { player.setSleep(minutes: customMinutes); dismiss() }
                }
                Section(header: Text("按集数")) {
                    ForEach([1, 2, 3, 4], id: \.self) { n in
                        Button(n == 1 ? "播完当前这一集" : "播完 \(n) 集") { player.setSleep(episodes: n); dismiss() }
                    }
                    Stepper(value: $customEpisodes, in: 1...200) {
                        Text("自定义 \(customEpisodes) 集")
                    }
                    Button("按 \(customEpisodes) 集定时") { player.setSleep(episodes: customEpisodes); dismiss() }
                }
            }
            .navigationTitle("定时关闭")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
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
                                    Image(systemName: "bookmark.fill").foregroundColor(.orange)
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
