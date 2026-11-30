import Foundation

@MainActor
final class AuthStore: ObservableObject {
    @Published var isLoggedIn = false
    @Published var username = ""
    @Published var server = ""
    /// 用户上次输入的原始地址，用于登录页预填
    @Published var lastInput = ""
    /// 需要先登录飞牛时的请求（显示飞牛登录页）
    @Published var gatewayRequest: GatewayRequest?

    private var gatewayContinuation: CheckedContinuation<Bool, Never>?
    private let defaults = UserDefaults.standard

    init() {
        GatewayCookies.restore()
        server = defaults.string(forKey: "server") ?? ""
        lastInput = defaults.string(forKey: "server_input") ?? server
        username = defaults.string(forKey: "username") ?? ""
        let token = Keychain.get("token") ?? defaults.string(forKey: "token_fallback")
        if let token = token, !token.isEmpty, !server.isEmpty {
            APIClient.shared.baseURL = server
            APIClient.shared.token = token
            isLoggedIn = true
            Task { await validate() }
        }
    }

    // MARK: - 飞牛网关登录

    func ensureGateway(base: String) async -> Bool {
        if gatewayRequest != nil { return false }
        return await withCheckedContinuation { cont in
            gatewayContinuation = cont
            gatewayRequest = GatewayRequest(base: base)
        }
    }

    func finishGateway(_ ok: Bool) {
        gatewayRequest = nil
        if let c = gatewayContinuation {
            gatewayContinuation = nil
            c.resume(returning: ok)
        }
    }

    // MARK: - 会话

    func validate() async {
        do {
            let (data, _) = try await APIClient.shared.raw("GET", "/api/me")
            if APIClient.looksLikeGatewayReject(data) {
                _ = await ensureGateway(base: server)
            }
        } catch let e as APIError {
            if e.status == 401 { logout() }
        } catch {}
    }

    func login(server rawServer: String, username user: String, password: String) async throws {
        guard !rawServer.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw APIError(message: "请输入服务器地址", status: 0)
        }
        guard !user.isEmpty, !password.isEmpty else {
            throw APIError(message: "请输入用户名和密码", status: 0)
        }
        let resolved = await APIClient.resolveBase(rawServer)
        guard let base = resolved.base else {
            let detail = resolved.report.joined(separator: "\n")
            throw APIError(message: "无法连接到服务器。\n\n诊断信息：\n" + detail, status: 0)
        }
        if resolved.needsGateway {
            let ok = await ensureGateway(base: base)
            if !ok { throw APIError(message: "未完成飞牛账号登录", status: 0) }
        }
        let client = APIClient.shared
        let oldBase = client.baseURL
        let oldToken = client.token
        client.baseURL = base
        client.token = ""
        do {
            let r: LoginResponse = try await client.post("/api/auth/login", body: ["username": user, "password": password])
            client.token = r.token
            if !Keychain.set(r.token, for: "token") {
                defaults.set(r.token, forKey: "token_fallback")
            }
            defaults.set(base, forKey: "server")
            defaults.set(rawServer, forKey: "server_input")
            defaults.set(user, forKey: "username")
            server = base
            lastInput = rawServer
            username = r.user.username
            isLoggedIn = true
        } catch let e as APIError {
            client.baseURL = oldBase
            client.token = oldToken
            if e.status == 401 || e.status == 400 {
                throw APIError(message: "听书账号的用户名或密码错误", status: e.status)
            }
            throw e
        } catch {
            client.baseURL = oldBase
            client.token = oldToken
            throw error
        }
    }

    func logout() {
        PlayerManager.shared.stop()
        Keychain.delete("token")
        defaults.removeObject(forKey: "token_fallback")
        APIClient.shared.token = ""
        DiskCache.clear()
        CoverImageCache.shared.clear()
        isLoggedIn = false
    }
}
