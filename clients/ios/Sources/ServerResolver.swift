import Foundation

enum ProbeState {
    case ok
    case needsGateway
    case fail(String)
}

struct ProbeResult {
    let base: String
    let state: ProbeState

    var detail: String {
        switch state {
        case .ok: return "OK"
        case .needsGateway: return "需要先登录飞牛"
        case .fail(let s): return s
        }
    }
}

extension APIClient {
    /// 根据用户输入的地址生成候选服务地址（直连端口 / 协议 / 网关路径）。
    static func candidates(for raw: String) -> [String] {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return [] }
        let lower = s.lowercased()
        var schemes: [String]
        if lower.hasPrefix("https://") {
            schemes = ["https://"]
            s = String(s.dropFirst(8))
        } else if lower.hasPrefix("http://") {
            schemes = ["http://"]
            s = String(s.dropFirst(7))
        } else {
            schemes = ["http://", "https://"]
        }
        var host = s
        var path = ""
        if let i = s.firstIndex(of: "/") {
            host = String(s[..<i])
            path = String(s[i...])
        }
        var out: [String] = []
        func add(_ c: String) { if !out.contains(c) { out.append(c) } }

        let hasPort = host.hasPrefix("[") ? host.contains("]:") : host.contains(":")
        if path.isEmpty || path == "/" {
            // 直连听书服务的 TCP 端口（未写端口时默认 3000）
            if !hasPort {
                for sch in schemes { add(sch + host + ":3000") }
            }
            for sch in schemes { add(sch + host) }
        }

        var prefixes: [String] = []
        if let r = path.range(of: "^/app/[^/]+", options: .regularExpression) {
            prefixes = [String(path[r])]
        } else {
            let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if !trimmed.isEmpty { prefixes.append("/" + trimmed) }
            prefixes.append("/app/ting-reader")
        }
        for sch in schemes {
            for p in prefixes { add(sch + host + p) }
        }
        return out
    }

    /// 飞牛网关对未登录请求会返回 HTTP 200 + 纯文本 invalid token。
    static func looksLikeGatewayReject(_ data: Data) -> Bool {
        guard data.count < 200 else { return false }
        if (try? JSONSerialization.jsonObject(with: data)) != nil { return false }
        let text = String(data: data, encoding: .utf8)?.lowercased() ?? ""
        return text.contains("invalid token")
    }

    static func probe(_ base: String) async -> ProbeResult {
        guard let url = URL(string: base + "/api/health") else {
            return ProbeResult(base: base, state: .fail("地址格式无效"))
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: req)
        } catch {
            let ns = error as NSError
            return ProbeResult(base: base, state: .fail("连接失败(\(ns.code)) \(ns.localizedDescription)"))
        }
        guard let http = result.1 as? HTTPURLResponse else {
            return ProbeResult(base: base, state: .fail("响应无效"))
        }
        let isJSON = (try? JSONSerialization.jsonObject(with: result.0)) is [String: Any]
        if (200..<500).contains(http.statusCode) && isJSON {
            return ProbeResult(base: base, state: .ok)
        }
        if http.statusCode == 200 && looksLikeGatewayReject(result.0) {
            return ProbeResult(base: base, state: .needsGateway)
        }
        let snippet = String(data: result.0.prefix(60), encoding: .utf8)?
            .replacingOccurrences(of: "\n", with: " ") ?? ""
        return ProbeResult(base: base, state: .fail("HTTP \(http.statusCode)，不是听书接口 \(snippet)"))
    }

    /// 并发探测候选地址。优先返回可直接使用的；其次返回“需要先登录飞牛”的网关地址。
    static func resolveBase(_ raw: String) async -> (base: String?, needsGateway: Bool, report: [String]) {
        let list = candidates(for: raw)
        if list.isEmpty { return (nil, false, []) }
        let results = await withTaskGroup(of: (Int, ProbeResult).self) { group -> [(Int, ProbeResult)] in
            for (i, c) in list.enumerated() {
                group.addTask { (i, await APIClient.probe(c)) }
            }
            var all: [(Int, ProbeResult)] = []
            for await r in group { all.append(r) }
            return all.sorted { $0.0 < $1.0 }
        }
        for r in results {
            if case .ok = r.1.state { return (r.1.base, false, []) }
        }
        for r in results {
            if case .needsGateway = r.1.state { return (r.1.base, true, []) }
        }
        return (nil, false, results.map { "\($0.1.base)/api/health → \($0.1.detail)" })
    }
}
