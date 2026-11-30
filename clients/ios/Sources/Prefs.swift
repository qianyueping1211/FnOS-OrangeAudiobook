import Foundation

/// 本机的播放偏好（不需要服务器参与）。
enum Prefs {
    private static let d = UserDefaults.standard

    static var defaultRate: Float {
        get {
            let v = d.float(forKey: "pref_rate")
            return v > 0 ? v : 1.0
        }
        set { d.set(newValue, forKey: "pref_rate") }
    }

    static var skipBack: Int {
        get {
            let v = d.integer(forKey: "pref_skip_back")
            return v > 0 ? v : 15
        }
        set { d.set(newValue, forKey: "pref_skip_back") }
    }

    static var skipForward: Int {
        get {
            let v = d.integer(forKey: "pref_skip_forward")
            return v > 0 ? v : 30
        }
        set { d.set(newValue, forKey: "pref_skip_forward") }
    }

    /// 播放页样式：classic（方形书封）/ vinyl（黑胶唱片），只保存在本机
    static var playerVisual: String {
        get { d.string(forKey: "pref_player_visual") == "vinyl" ? "vinyl" : "classic" }
        set { d.set(newValue, forKey: "pref_player_visual") }
    }
}
