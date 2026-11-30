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
}
