package com.orange.audiobook.data

import android.content.Context
import android.content.SharedPreferences
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class GatewayRequest(val base: String)

data class AuthState(
    val isLoggedIn: Boolean = false,
    val username: String = "",
    val savedPassword: String = "",
    val rememberPassword: Boolean = true,
    val server: String = "",
    val lanInput: String = "",
    val wanInput: String = "",
    val activeRouteLabel: String = "", // "内网" / "外网" / ""
    val gatewayRequest: GatewayRequest? = null
)

object AuthStore {
    private lateinit var prefs: SharedPreferences
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private val _state = MutableStateFlow(AuthState())
    val state: StateFlow<AuthState> = _state.asStateFlow()

    private var gatewayDeferred: CompletableDeferred<Boolean>? = null
    var onLogoutStopPlayer: (() -> Unit)? = null

    fun init(context: Context) {
        prefs = context.getSharedPreferences("orange_auth_store", Context.MODE_PRIVATE)
        val server = prefs.getString("server", "").orEmpty()
        val legacyInput = prefs.getString("server_input", "").orEmpty()
        val lanInput = prefs.getString("lan_input", null)
            ?: if (looksLikeLan(legacyInput)) legacyInput else ""
        val wanInput = prefs.getString("wan_input", null)
            ?: if (!looksLikeLan(legacyInput)) legacyInput else ""
        val activeRoute = prefs.getString("active_route", "").orEmpty()
        val username = prefs.getString("username", "").orEmpty()
        val remember = prefs.getBoolean("remember_password", true)
        val savedPassword = if (remember) prefs.getString("password", "").orEmpty() else ""
        val token = prefs.getString("token", "").orEmpty()

        if (token.isNotEmpty() && server.isNotEmpty()) {
            APIClient.baseURL = server
            APIClient.token = token
            _state.value = AuthState(
                isLoggedIn = true,
                username = username,
                savedPassword = savedPassword,
                rememberPassword = remember,
                server = server,
                lanInput = lanInput,
                wanInput = wanInput,
                activeRouteLabel = activeRoute
            )
            scope.launch {
                selectBestRoute()
                validate()
            }
        } else {
            _state.value = AuthState(
                isLoggedIn = false,
                username = username,
                savedPassword = savedPassword,
                rememberPassword = remember,
                server = server,
                lanInput = lanInput,
                wanInput = wanInput,
                activeRouteLabel = activeRoute
            )
        }
    }

    private fun looksLikeLan(raw: String): Boolean {
        val s = raw.trim().lowercase()
        return s.contains("192.168.") || s.contains("10.") || s.contains("172.16.") ||
            s.contains("127.0.0.1") || s.contains("localhost") || s.endsWith(".local")
    }

    suspend fun ensureGateway(base: String): Boolean {
        if (_state.value.gatewayRequest != null) return false
        val deferred = CompletableDeferred<Boolean>()
        gatewayDeferred = deferred
        _state.update { it.copy(gatewayRequest = GatewayRequest(base)) }
        return deferred.await()
    }

    fun finishGateway(ok: Boolean) {
        _state.update { it.copy(gatewayRequest = null) }
        gatewayDeferred?.let {
            gatewayDeferred = null
            if (!it.isCompleted) it.complete(ok)
        }
    }

    /**
     * 已登录状态下自动择优切换：
     * 优先快速探测内网地址（3秒超时）；内网可达直接切内网，不可达则切外网。
     */
    suspend fun selectBestRoute() {
        val cur = _state.value
        if (!cur.isLoggedIn) return
        val lanRaw = cur.lanInput.trim()
        val wanRaw = cur.wanInput.trim()
        if (lanRaw.isEmpty() && wanRaw.isEmpty()) return

        if (lanRaw.isNotEmpty()) {
            val lanRes = APIClient.resolveBase(lanRaw, fast = wanRaw.isNotEmpty())
            if (lanRes.base != null) {
                if (lanRes.needsGateway) ensureGateway(lanRes.base)
                applyActiveServer(lanRes.base, "内网")
                return
            }
        }
        if (wanRaw.isNotEmpty()) {
            val wanRes = APIClient.resolveBase(wanRaw, fast = false)
            if (wanRes.base != null) {
                if (wanRes.needsGateway) ensureGateway(wanRes.base)
                applyActiveServer(wanRes.base, "外网")
            }
        }
    }

    private fun applyActiveServer(base: String, routeLabel: String) {
        APIClient.baseURL = base
        prefs.edit()
            .putString("server", base)
            .putString("active_route", routeLabel)
            .apply()
        _state.update { it.copy(server = base, activeRouteLabel = routeLabel) }
    }

    suspend fun validate() {
        try {
            val (text, _) = APIClient.raw("GET", "/api/me")
            if (APIClient.looksLikeGatewayReject(text)) {
                ensureGateway(_state.value.server)
            }
        } catch (e: APIError) {
            if (e.status == 401) logout()
        } catch (_: Exception) {
        }
    }

    suspend fun login(
        rawLan: String,
        rawWan: String,
        username: String,
        password: String,
        rememberPassword: Boolean = true
    ) {
        val lanTrim = rawLan.trim()
        val wanTrim = rawWan.trim()
        if (lanTrim.isEmpty() && wanTrim.isEmpty()) {
            throw APIError(0, "请至少填写内网地址或外网地址")
        }
        if (username.isEmpty() || password.isEmpty()) {
            throw APIError(0, "请输入用户名和密码")
        }

        // 先保存用户输入的双地址，方便下次重试无需重输
        prefs.edit()
            .putString("lan_input", lanTrim)
            .putString("wan_input", wanTrim)
            .apply()
        _state.update { it.copy(lanInput = lanTrim, wanInput = wanTrim) }

        val report = mutableListOf<String>()
        var chosenBase: String? = null
        var needsGateway = false
        var routeLabel = ""

        // 1. 若填了内网地址，优先探测内网（同时有外网时用 3 秒快速超时）
        if (lanTrim.isNotEmpty()) {
            val lanRes = APIClient.resolveBase(lanTrim, fast = wanTrim.isNotEmpty())
            if (lanRes.base != null) {
                chosenBase = lanRes.base
                needsGateway = lanRes.needsGateway
                routeLabel = "内网"
            } else {
                report.add("【内网探测失败】")
                report.addAll(lanRes.report)
            }
        }

        // 2. 内网不可用或未填内网时，回退探测外网地址
        if (chosenBase == null && wanTrim.isNotEmpty()) {
            val wanRes = APIClient.resolveBase(wanTrim, fast = false)
            if (wanRes.base != null) {
                chosenBase = wanRes.base
                needsGateway = wanRes.needsGateway
                routeLabel = "外网"
            } else {
                report.add("【外网探测失败】")
                report.addAll(wanRes.report)
            }
        }

        val base = chosenBase ?: throw APIError(0, "无法连接到服务器。\n\n诊断信息：\n${report.joinToString("\n")}")

        if (needsGateway) {
            val ok = ensureGateway(base)
            if (!ok) throw APIError(0, "未完成飞牛账号登录")
        }

        val oldBase = APIClient.baseURL
        val oldToken = APIClient.token
        APIClient.baseURL = base
        APIClient.token = ""
        try {
            val r = APIClient.post<LoginResponse>(
                "/api/auth/login",
                mapOf("username" to username, "password" to password)
            )
            APIClient.token = r.token
            val editor = prefs.edit()
                .putString("token", r.token)
                .putString("server", base)
                .putString("lan_input", lanTrim)
                .putString("wan_input", wanTrim)
                .putString("active_route", routeLabel)
                .putString("username", r.user.username.ifEmpty { username })
                .putBoolean("remember_password", rememberPassword)
            if (rememberPassword) {
                editor.putString("password", password)
            } else {
                editor.remove("password")
            }
            editor.apply()
            _state.update {
                it.copy(
                    isLoggedIn = true,
                    server = base,
                    lanInput = lanTrim,
                    wanInput = wanTrim,
                    activeRouteLabel = routeLabel,
                    username = r.user.username.ifEmpty { username },
                    savedPassword = if (rememberPassword) password else "",
                    rememberPassword = rememberPassword
                )
            }
        } catch (e: APIError) {
            APIClient.baseURL = oldBase
            APIClient.token = oldToken
            if (e.status == 401 || e.status == 400) {
                throw APIError(e.status, "听书账号的用户名或密码错误")
            }
            throw e
        } catch (e: Exception) {
            APIClient.baseURL = oldBase
            APIClient.token = oldToken
            throw e
        }
    }

    fun logout() {
        onLogoutStopPlayer?.invoke()
        prefs.edit().remove("token").apply()
        APIClient.token = ""
        DiskCache.clear()
        _state.update { it.copy(isLoggedIn = false) }
    }
}
