import SwiftUI

/// 个性化设置：和网页端的「个性化设置」一致，账号级设置会同步到网页端。
struct PersonalizationView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var speed = 1.0
    @State private var back = Prefs.skipBack
    @State private var forward = Prefs.skipForward
    @State private var visual = Prefs.playerVisual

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
        Form {
            Section(header: Text("外观")) {
                Picker("主题", selection: Binding(get: { settings.theme }, set: { settings.setTheme($0) })) {
                    Text("跟随系统").tag("system")
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                }
            }

            Section(header: Text("书架"), footer: Text("书架设置和网页端是同一份，修改后两边都会生效。")) {
                Toggle("封面显示阅读进度", isOn: Binding(get: { settings.progressEnabled }, set: { settings.setProgress($0) }))
                Picker("封面形状", selection: Binding(get: { settings.coverShape }, set: { settings.setCoverShape($0) })) {
                    Text("方形").tag("square")
                    Text("竖版").tag("rect")
                }
                Picker("图标大小", selection: Binding(get: { settings.iconSize }, set: { settings.setIconSize($0) })) {
                    Text("小").tag("small")
                    Text("中").tag("medium")
                    Text("大").tag("large")
                }
                Picker("默认视图", selection: Binding(get: { settings.viewMode }, set: { settings.setViewMode($0) })) {
                    Text("网格").tag("grid")
                    Text("列表").tag("list")
                }
            }

            Section(header: Text("首页")) {
                Toggle("继续收听大卡片", isOn: layoutBinding(\.showHero))
                Toggle("快捷入口统计", isOn: layoutBinding(\.showStats))
                Toggle("为你推荐", isOn: layoutBinding(\.showRecommended))
                Toggle("最近上新", isOn: layoutBinding(\.showRecentlyAdded))
                Toggle("最近收听", isOn: layoutBinding(\.showRecent))
                Toggle("书单与系列", isOn: layoutBinding(\.showCollections))
            }

            Section(header: Text("播放"), footer: Text("默认倍速和预加载同步到账号；播放页样式、快退快进秒数只保存在这台设备上。")) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("默认倍速")
                        Spacer()
                        Text(String(format: "%.1fx", speed)).foregroundColor(.secondary).monospacedDigit()
                    }
                    Slider(value: $speed, in: 0.5...3.0, step: 0.1) { editing in
                        if !editing { settings.setSpeed(speed) }
                    }
                }
                Toggle("预加载下一集", isOn: Binding(get: { settings.autoPreload }, set: { settings.setAutoPreload($0) }))
                Picker("播放页样式", selection: $visual) {
                    Text("方形书封").tag("classic")
                    Text("黑胶唱片").tag("vinyl")
                }
                Picker("快退", selection: $back) {
                    ForEach([10, 15, 30], id: \.self) { Text("\($0) 秒").tag($0) }
                }
                Picker("快进", selection: $forward) {
                    ForEach([15, 30, 45, 60], id: \.self) { Text("\($0) 秒").tag($0) }
                }
            }

            Section(header: Text("在线书籍")) {
                Toggle("启用在线书籍", isOn: Binding(get: { settings.onlineBooks }, set: { settings.setOnlineBooks($0) }))
            }
        }
        .scrollContentBackground(.hidden)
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
}
