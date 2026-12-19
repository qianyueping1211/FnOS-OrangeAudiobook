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
    val lastInput: String = "",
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
        val lastInput = prefs.getString("server_input", server).orEmpty()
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
                lastInput = lastInput
            )
            scope.launch { validate() }
        } else {
            _state.value = AuthState(
                isLoggedIn = false,
                username = username,
                savedPassword = savedPassword,
                rememberPassword = remember,
                server = server,
                lastInput = lastInput
            )
        }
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
        rawServer: String,
        username: String,
        password: String,
        rememberPassword: Boolean = true
    ) {
        if (rawServer.trim().isEmpty()) throw APIError(0, "请输入服务器地址")
        if (username.isEmpty() || password.isEmpty()) throw APIError(0, "请输入用户名和密码")

        val resolved = APIClient.resolveBase(rawServer)
        val base = resolved.base ?: run {
            val detail = resolved.report.joinToString("\n")
            throw APIError(0, "无法连接到服务器。\n\n诊断信息：\n$detail")
        }
        if (resolved.needsGateway) {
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
                .putString("server_input", rawServer)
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
                    lastInput = rawServer,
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
