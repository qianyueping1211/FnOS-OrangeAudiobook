import SwiftUI
import WebKit

struct GatewayRequest: Identifiable {
    let id = UUID()
    let base: String
}

enum GatewayCookies {
    private static let key = "gateway_cookies"

    /// 把上次保存的飞牛网关 Cookie 恢复到系统 Cookie 存储
    static func restore() {
        guard let arr = UserDefaults.standard.array(forKey: key) as? [[String: Any]] else { return }
        for d in arr {
            var props: [HTTPCookiePropertyKey: Any] = [:]
            for (k, v) in d { props[HTTPCookiePropertyKey(k)] = v }
            if let c = HTTPCookie(properties: props) {
                HTTPCookieStorage.shared.setCookie(c)
            }
        }
    }

    static func save(_ cookies: [HTTPCookie]) {
        var arr: [[String: Any]] = []
        for c in cookies {
            guard let props = c.properties else { continue }
            var d: [String: Any] = [:]
            for (k, v) in props {
                if v is String || v is Date || v is NSNumber || v is Bool {
                    d[k.rawValue] = v
                }
            }
            arr.append(d)
        }
        UserDefaults.standard.set(arr, forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
        for c in HTTPCookieStorage.shared.cookies ?? [] {
            HTTPCookieStorage.shared.deleteCookie(c)
        }
    }

    @MainActor
    static func sync(from web: WKWebView) async {
        let cookies: [HTTPCookie] = await withCheckedContinuation { cont in
            web.configuration.websiteDataStore.httpCookieStore.getAllCookies { cont.resume(returning: $0) }
        }
        for c in cookies { HTTPCookieStorage.shared.setCookie(c) }
        if !cookies.isEmpty { save(cookies) }
    }
}

final class WebHolder: ObservableObject {
    var web: WKWebView?
}

struct GatewayWebView: UIViewRepresentable {
    let url: URL?
    let holder: WebHolder

    func makeUIView(context: Context) -> WKWebView {
        let w = WKWebView(frame: .zero)
        holder.web = w
        if let url = url { w.load(URLRequest(url: url)) }
        return w
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct GatewayLoginView: View {
    let base: String
    let onFinish: (Bool) -> Void
    @StateObject private var holder = WebHolder()

    var body: some View {
        NavigationStack {
            GatewayWebView(url: URL(string: base + "/"), holder: holder)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("登录飞牛 NAS")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { onFinish(false) }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    Text("请使用飞牛账号登录，登录成功后会自动继续")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .padding(8)
                        .frame(maxWidth: .infinity)
                        .background(.bar)
                }
        }
        .task { await watch() }
    }

    private func watch() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let web = holder.web else { continue }
            await GatewayCookies.sync(from: web)
            let r = await APIClient.probe(base)
            if case .ok = r.state {
                onFinish(true)
                return
            }
        }
    }
}
