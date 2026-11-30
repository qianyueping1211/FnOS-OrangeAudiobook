import SwiftUI

/// 个性化设置：方案 B 毛玻璃分组卡片 + 胶囊选择器，和设置主页、鸿蒙版视觉完全统一。
struct PersonalizationView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var speed = 1.0
    @State private var back = Prefs.skipBack
    @State private var forward = Prefs.skipForward
    @State private var visual = Prefs.playerVisual

    private let speeds: [Double] = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    private func layoutBinding(_ kp: WritableKeyPath<HomeLayout, Bool>) -> Binding<Bool> {
        Binding(
            get: { settings.homeLayout[keyPath: kp] },
            set: { v in
                var h = settings.homeLayout
                h[keyPath: kp] = v
                settings.setHomeLayout(h)
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                // 外观
                sectionCard(title: "外观") {
                    chipRow(
                        title: "主题",
                        options: [("system", "跟随系统"), ("light", "浅色"), ("dark", "深色")],
                        selected: settings.theme
                    ) { settings.setTheme($0) }
                }

                // 书架
                sectionCard(title: "书架", footer: "书架设置和网页端同步，修改后两边都会生效。") {
                    toggleRow("封面显示阅读进度", isOn: Binding(get: { settings.progressEnabled }, set: { settings.setProgress($0) }))
                    HairlineDivider(leading: 16)
                    chipRow(
                        title: "封面形状",
                        options: [("square", "方形"), ("rect", "竖版")],
                        selected: settings.coverShape
                    ) { settings.setCoverShape($0) }
                    HairlineDivider(leading: 16)
                    chipRow(
                        title: "图标大小",
                        options: [("small", "小"), ("medium", "中"), ("large", "大")],
                        selected: settings.iconSize
                    ) { settings.setIconSize($0) }
                    HairlineDivider(leading: 16)
                    chipRow(
                        title: "默认视图",
                        options: [("grid", "网格"), ("list", "列表")],
                        selected: settings.viewMode
                    ) { settings.setViewMode($0) }
                }

                // 首页模块
                sectionCard(title: "首页模块") {
                    toggleRow("继续收听大卡片", isOn: layoutBinding(\.showHero))
                    HairlineDivider(leading: 16)
                    toggleRow("快捷入口", isOn: layoutBinding(\.showStats))
                    HairlineDivider(leading: 16)
                    toggleRow("为你推荐", isOn: layoutBinding(\.showRecommended))
                    HairlineDivider(leading: 16)
                    toggleRow("最近上新", isOn: layoutBinding(\.showRecentlyAdded))
                    HairlineDivider(leading: 16)
                    toggleRow("最近收听", isOn: layoutBinding(\.showRecent))
                    HairlineDivider(leading: 16)
                    toggleRow("书单与系列", isOn: layoutBinding(\.showCollections))
                }

                // 播放偏好
                sectionCard(title: "播放偏好", footer: "默认倍速和预加载同步到账号；播放页样式与快进快退仅保存于本机。") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("默认倍速")
                                .font(.subheadline)
                            Spacer()
                            Text(String(format: "%.2gx", speed))
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundColor(Theme.accent)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(speeds, id: \.self) { r in
                                    Button {
                                        Haptic.tap()
                                        speed = r
                                        settings.setSpeed(r)
                                    } label: {
                                        DSChip(title: String(format: "%.2gx", r), active: abs(speed - r) < 0.01)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)

                    HairlineDivider(leading: 16)
                    toggleRow("预加载下一集", isOn: Binding(get: { settings.autoPreload }, set: { settings.setAutoPreload($0) }))
                    HairlineDivider(leading: 16)
                    chipRow(
                        title: "播放页样式",
                        options: [("classic", "大封面"), ("vinyl", "黑胶")],
                        selected: visual
                    ) { visual = $0 }
                    HairlineDivider(leading: 16)
                    intChipRow(title: "快退", options: [10, 15, 30], selected: back) { back = $0 }
                    HairlineDivider(leading: 16)
                    intChipRow(title: "快进", options: [15, 30, 45, 60], selected: forward) { forward = $0 }
                }

                // 在线书籍
                sectionCard(title: "在线书籍") {
                    toggleRow("启用在线书籍", isOn: Binding(get: { settings.onlineBooks }, set: { settings.setOnlineBooks($0) }))
                }
            }
            .padding(16)
            .padding(.bottom, 20)
        }
        .background(PageBackdrop())
        .navigationTitle("个性化设置")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
        .onAppear { speed = settings.playbackSpeed }
        .onChange(of: settings.playbackSpeed) { speed = $0 }
        .onChange(of: back) {
            Prefs.skipBack = $0
            PlayerManager.shared.refreshRemoteIntervals()
        }
        .onChange(of: forward) {
            Prefs.skipForward = $0
            PlayerManager.shared.refreshRemoteIntervals()
        }
        .onChange(of: visual) { Prefs.playerVisual = $0 }
        .alert("保存失败", isPresented: Binding(get: { settings.saveError != nil }, set: { if !$0 { settings.saveError = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(settings.saveError ?? "")
        }
    }

    // MARK: - 方案 B 卡片与行组件

    @ViewBuilder
    private func sectionCard<Content: View>(title: String, footer: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundColor(.secondary)
                .padding(.horizontal, 6)
            VStack(spacing: 0) {
                content()
            }
            .glassSurface(cornerRadius: DS.Radius.card)
            if let f = footer {
                Text(f)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 6)
            }
        }
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .font(.subheadline)
            .tint(Theme.accent)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
    }

    private func chipRow(title: String, options: [(String, String)], selected: String, onSelect: @escaping (String) -> Void) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.subheadline)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(options, id: \.0) { opt in
                    Button {
                        Haptic.tap()
                        onSelect(opt.0)
                    } label: {
                        DSChip(title: opt.1, active: selected == opt.0)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private func intChipRow(title: String, options: [Int], selected: Int, onSelect: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.subheadline)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(options, id: \.self) { sec in
                    Button {
                        Haptic.tap()
                        onSelect(sec)
                    } label: {
                        DSChip(title: "\(sec)s", active: selected == sec)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}
