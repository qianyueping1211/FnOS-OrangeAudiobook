import Foundation
import Security

struct APIError: LocalizedError {
    let message: String
    let status: Int
    var errorDescription: String? { message }
}

final class APIClient {
    static let shared = APIClient()
    var baseURL = ""
    var token = ""

    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 30
        return URLSession(configuration: c)
    }()

    let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    static func normalize(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return s }
        let lower = s.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") { s = "http://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    func makeURL(_ path: String, _ query: [String: String] = [:]) -> URL? {
        guard var comps = URLComponents(string: baseURL + path) else { return nil }
        if !query.isEmpty {
            comps.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        return comps.url
    }

    func streamURL(_ chapterId: String) -> URL? {
        makeURL("/api/stream/\(chapterId)", token.isEmpty ? [:] : ["token": token])
    }

    func coverURL(_ cover: String?, libraryId: String?, bookId: String?, width: Int? = nil) -> URL? {
        guard let cover = cover, !cover.isEmpty else { return nil }
        if cover.hasPrefix("http") && !cover.contains("#referer=") { return URL(string: cover) }
        if libraryId == nil && !cover.hasPrefix("http") {
            return URL(string: baseURL + (cover.hasPrefix("/") ? cover : "/" + cover))
        }
        var q: [String: String] = ["path": cover]
        if let l = libraryId { q["library_id"] = l }
        if let b = bookId { q["book_id"] = b }
        if let w = width { q["w"] = String(w) }
        if !token.isEmpty { q["token"] = token }
        return makeURL("/api/proxy/cover", q)
    }

    @discardableResult
    func raw(_ method: String, _ path: String, query: [String: String] = [:], body: [String: Any]? = nil) async throws -> (Data, Int) {
        guard let url = makeURL(path, query) else {
            throw APIError(message: "服务器地址无效", status: 0)
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        if !token.isEmpty { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body = body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: req)
        } catch {
            throw APIError(message: "无法连接服务器：\(error.localizedDescription)", status: 0)
        }
        let status = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        if !(200..<300).contains(status) {
            throw APIError(message: Self.message(from: result.0, status: status), status: status)
        }
        return (result.0, status)
    }

    private static func message(from data: Data, status: Int) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let e = obj["error"] as? String, !e.isEmpty { return e }
            if let e = obj["error"] as? [String: Any], let m = e["message"] as? String { return m }
            if let m = obj["message"] as? String, !m.isEmpty { return m }
        }
        return "请求失败（\(status)）"
    }

    func get<T: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> T {
        let (data, _) = try await raw("GET", path, query: query)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError(message: "数据解析失败", status: 0)
        }
    }

    func post<T: Decodable>(_ path: String, body: [String: Any]) async throws -> T {
        let (data, _) = try await raw("POST", path, body: body)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError(message: "数据解析失败", status: 0)
        }
    }

    func fetch<T: Decodable>(_ type: T.Type, _ path: String, query: [String: String] = [:]) async -> T? {
        try? await get(path, query: query)
    }
}

// MARK: - 本机缓存：先显示上次的数据，再在后台刷新

enum DiskCache {
    private static let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("api-cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private static func file(_ key: String) -> URL {
        var h: UInt64 = 14695981039346656037
        for b in key.utf8 {
            h ^= UInt64(b)
            h = h &* 1099511628211
        }
        return dir.appendingPathComponent(String(h, radix: 16))
    }

    static func read(_ key: String) -> Data? {
        try? Data(contentsOf: file(key))
    }

    static func write(_ key: String, _ data: Data) {
        try? data.write(to: file(key), options: .atomic)
    }

    static func clear() {
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
}

extension APIClient {
    private func cacheKey(_ path: String, _ query: [String: String]) -> String {
        baseURL + "|" + path + "|" + query.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
    }

    /// 有本机缓存时立刻回调一次，再请求服务器，成功后更新缓存并再次回调。返回网络请求是否成功。
    @MainActor
    @discardableResult
    func loadCached<T: Decodable>(_ type: T.Type, _ path: String, query: [String: String] = [:], apply: @MainActor (T) -> Void) async -> Bool {
        let key = cacheKey(path, query)
        if let data = DiskCache.read(key), let v = try? decoder.decode(T.self, from: data) {
            apply(v)
        }
        do {
            let (data, _) = try await raw("GET", path, query: query)
            guard let v = try? decoder.decode(T.self, from: data) else { return false }
            DiskCache.write(key, data)
            apply(v)
            return true
        } catch {
            return false
        }
    }
}

enum Keychain {
    private static func base(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.orange.audiobook",
            kSecAttrAccount as String: key
        ]
    }

    @discardableResult
    static func set(_ value: String, for key: String) -> Bool {
        SecItemDelete(base(key) as CFDictionary)
        var q = base(key)
        q[kSecValueData as String] = Data(value.utf8)
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func get(_ key: String) -> String? {
        var q = base(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func delete(_ key: String) {
        SecItemDelete(base(key) as CFDictionary)
    }
}
