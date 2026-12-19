package com.orange.audiobook.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.json.Json
import kotlinx.serialization.serializer
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.TimeUnit

class APIError(val status: Int, override val message: String) : Exception(message)

sealed class ProbeState {
    data object Ok : ProbeState()
    data object NeedsGateway : ProbeState()
    data class Fail(val detail: String) : ProbeState()
}

data class ProbeResult(val base: String, val state: ProbeState) {
    val detail: String
        get() = when (state) {
            ProbeState.Ok -> "OK"
            ProbeState.NeedsGateway -> "需要先登录飞牛"
            is ProbeState.Fail -> state.detail
        }
}

data class ResolveResult(
    val base: String?,
    val needsGateway: Boolean,
    val report: List<String>
)

object DiskCache {
    private lateinit var dir: File

    fun init(context: Context) {
        dir = File(context.cacheDir, "api-cache")
        dir.mkdirs()
    }

    private fun file(key: String): File {
        var h = 14695981039346656037UL
        for (b in key.toByteArray(Charsets.UTF_8)) {
            h = h xor (b.toUByte().toULong())
            h *= 1099511628211UL
        }
        return File(dir, h.toString(16))
    }

    fun read(key: String): String? = runCatching {
        val f = file(key)
        if (f.exists()) f.readText(Charsets.UTF_8) else null
    }.getOrNull()

    fun write(key: String, text: String) {
        runCatching {
            if (!dir.exists()) dir.mkdirs()
            file(key).writeText(text, Charsets.UTF_8)
        }
    }

    fun clear() {
        runCatching {
            if (::dir.isInitialized) {
                dir.deleteRecursively()
                dir.mkdirs()
            }
        }
    }
}

object APIClient {
    @Volatile
    var baseURL: String = ""

    @Volatile
    var token: String = ""

    lateinit var cookieJar: GatewayCookieJar
        private set

    lateinit var okHttp: OkHttpClient
        private set

    private lateinit var probeHttp: OkHttpClient
    private lateinit var fastProbeHttp: OkHttpClient

    val json = Json {
        ignoreUnknownKeys = true
        isLenient = true
        coerceInputValues = true
        explicitNulls = false
    }

    private val jsonMediaType = "application/json; charset=utf-8".toMediaType()

    fun init(context: Context) {
        DiskCache.init(context)
        cookieJar = GatewayCookieJar(context)
        okHttp = OkHttpClient.Builder()
            .cookieJar(cookieJar)
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .writeTimeout(30, TimeUnit.SECONDS)
            .build()
        probeHttp = okHttp.newBuilder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(10, TimeUnit.SECONDS)
            .build()
        fastProbeHttp = okHttp.newBuilder()
            .connectTimeout(3, TimeUnit.SECONDS)
            .readTimeout(3, TimeUnit.SECONDS)
            .build()
    }

    fun makeURL(path: String, query: Map<String, String> = emptyMap()): String? {
        val full = (baseURL.trimEnd('/') + path).toHttpUrlOrNull() ?: return null
        if (query.isEmpty()) return full.toString()
        val builder = full.newBuilder()
        for ((k, v) in query.toSortedMap()) {
            builder.addQueryParameter(k, v)
        }
        return builder.build().toString()
    }

    fun streamURL(chapterId: String): String? {
        val q = if (token.isNotEmpty()) mapOf("token" to token) else emptyMap()
        return makeURL("/api/stream/$chapterId", q)
    }

    fun coverURL(cover: String?, libraryId: String?, bookId: String?, width: Int? = null): String? {
        if (cover.isNullOrBlank()) return null
        if (cover.startsWith("http") && !cover.contains("#referer=")) return cover
        if (libraryId == null && !cover.startsWith("http")) {
            return baseURL.trimEnd('/') + if (cover.startsWith("/")) cover else "/$cover"
        }
        val q = linkedMapOf("path" to cover)
        if (libraryId != null) q["library_id"] = libraryId
        if (bookId != null) q["book_id"] = bookId
        if (width != null) q["w"] = width.toString()
        if (token.isNotEmpty()) q["token"] = token
        return makeURL("/api/proxy/cover", q)
    }

    fun coverFor(book: Book, width: Int = 400): String? =
        coverURL(book.coverUrl, book.libraryId, book.id, width)

    fun coverFor(series: Series, width: Int = 400): String? =
        coverURL(series.coverUrl, series.libraryId, null, width)

    suspend fun raw(
        method: String,
        path: String,
        query: Map<String, String> = emptyMap(),
        body: Any? = null
    ): Pair<String, Int> = withContext(Dispatchers.IO) {
        val url = makeURL(path, query) ?: throw APIError(0, "服务器地址无效")
        val reqBuilder = Request.Builder().url(url)
        if (token.isNotEmpty()) {
            reqBuilder.header("Authorization", "Bearer $token")
        }
        val requestBody = when (body) {
            null -> if (method == "POST" || method == "PUT") "{}".toRequestBody(jsonMediaType) else null
            is String -> body.toRequestBody(jsonMediaType)
            is JSONObject -> body.toString().toRequestBody(jsonMediaType)
            is Map<*, *> -> toJsonObject(body).toString().toRequestBody(jsonMediaType)
            else -> body.toString().toRequestBody(jsonMediaType)
        }
        reqBuilder.method(method, requestBody)
        val resp = try {
            okHttp.newCall(reqBuilder.build()).execute()
        } catch (e: Exception) {
            throw APIError(0, "无法连接服务器：${e.localizedMessage ?: e.javaClass.simpleName}")
        }
        resp.use { r ->
            val text = r.body?.string().orEmpty()
            val status = r.code
            if (status !in 200..299) {
                throw APIError(status, extractErrorMessage(text, status))
            }
            text to status
        }
    }

    private fun extractErrorMessage(text: String, status: Int): String {
        runCatching {
            val obj = JSONObject(text)
            val err = obj.opt("error")
            if (err is String && err.isNotBlank()) return err
            if (err is JSONObject) {
                val m = err.optString("message")
                if (m.isNotBlank()) return m
            }
            val msg = obj.optString("message")
            if (msg.isNotBlank()) return msg
        }
        return "请求失败（$status）"
    }

    suspend fun <T> get(
        deserializer: DeserializationStrategy<T>,
        path: String,
        query: Map<String, String> = emptyMap()
    ): T {
        val (text, _) = raw("GET", path, query)
        return try {
            json.decodeFromString(deserializer, text)
        } catch (e: Exception) {
            throw APIError(0, "数据解析失败")
        }
    }

    suspend inline fun <reified T> get(path: String, query: Map<String, String> = emptyMap()): T =
        get(serializer<T>(), path, query)

    suspend fun <T> post(
        deserializer: DeserializationStrategy<T>,
        path: String,
        body: Any?
    ): T {
        val (text, _) = raw("POST", path, body = body)
        return try {
            json.decodeFromString(deserializer, text)
        } catch (e: Exception) {
            throw APIError(0, "数据解析失败")
        }
    }

    suspend inline fun <reified T> post(path: String, body: Any?): T =
        post(serializer<T>(), path, body)

    suspend inline fun <reified T> fetch(path: String, query: Map<String, String> = emptyMap()): T? =
        runCatching { get<T>(path, query) }.getOrNull()

    private fun cacheKey(path: String, query: Map<String, String>): String {
        val qs = query.toSortedMap().entries.joinToString("&") { "${it.key}=${it.value}" }
        return "$baseURL|$path|$qs"
    }

    suspend fun <T> loadCached(
        deserializer: DeserializationStrategy<T>,
        path: String,
        query: Map<String, String> = emptyMap(),
        apply: suspend (T) -> Unit
    ): Boolean {
        val key = cacheKey(path, query)
        val cached = withContext(Dispatchers.IO) { DiskCache.read(key) }
        if (cached != null) {
            runCatching { json.decodeFromString(deserializer, cached) }
                .getOrNull()
                ?.let { apply(it) }
        }
        return try {
            val (text, _) = raw("GET", path, query)
            val parsed = json.decodeFromString(deserializer, text)
            withContext(Dispatchers.IO) { DiskCache.write(key, text) }
            apply(parsed)
            true
        } catch (_: Exception) {
            false
        }
    }

    suspend inline fun <reified T> loadCached(
        path: String,
        query: Map<String, String> = emptyMap(),
        noinline apply: suspend (T) -> Unit
    ): Boolean = loadCached(serializer<T>(), path, query, apply)

    // MARK: - ServerResolver (与 iOS ServerResolver.swift 完全一致)

    fun candidates(raw: String): List<String> {
        var s = raw.trim()
        if (s.isEmpty()) return emptyList()
        val lower = s.lowercase()
        val schemes: List<String>
        when {
            lower.startsWith("https://") -> {
                schemes = listOf("https://")
                s = s.substring(8)
            }
            lower.startsWith("http://") -> {
                schemes = listOf("http://")
                s = s.substring(7)
            }
            else -> {
                schemes = listOf("http://", "https://")
            }
        }
        var host = s
        var path = ""
        val slash = s.indexOf('/')
        if (slash >= 0) {
            host = s.substring(0, slash)
            path = s.substring(slash)
        }
        val out = LinkedHashSet<String>()
        val hasPort = if (host.startsWith("[")) host.contains("]:") else host.contains(":")
        if (path.isEmpty() || path == "/") {
            if (!hasPort) {
                for (sch in schemes) out.add("$sch$host:3000")
            }
            for (sch in schemes) out.add("$sch$host")
        }
        val prefixes = mutableListOf<String>()
        val appMatch = Regex("^/app/[^/]+").find(path)
        if (appMatch != null) {
            prefixes.add(appMatch.value)
        } else {
            val trimmed = path.trim('/')
            if (trimmed.isNotEmpty()) prefixes.add("/$trimmed")
            prefixes.add("/app/ting-reader")
        }
        for (sch in schemes) {
            for (p in prefixes) out.add("$sch$host$p")
        }
        return out.toList()
    }

    fun looksLikeGatewayReject(text: String): Boolean {
        if (text.length >= 200) return false
        if (runCatching { JSONObject(text) }.isSuccess) return false
        return text.lowercase().contains("invalid token")
    }

    suspend fun probe(base: String, fast: Boolean = false): ProbeResult = withContext(Dispatchers.IO) {
        val url = "$base/api/health"
        if (url.toHttpUrlOrNull() == null) {
            return@withContext ProbeResult(base, ProbeState.Fail("地址格式无效"))
        }
        val req = Request.Builder().url(url).get().build()
        val client = if (fast) fastProbeHttp else probeHttp
        val resp = try {
            client.newCall(req).execute()
        } catch (e: Exception) {
            return@withContext ProbeResult(base, ProbeState.Fail("连接失败 ${e.localizedMessage ?: e.javaClass.simpleName}"))
        }
        resp.use { r ->
            val bodyText = r.body?.string().orEmpty()
            val isJsonObj = runCatching { JSONObject(bodyText) }.isSuccess
            if (r.code in 200..499 && isJsonObj) {
                return@withContext ProbeResult(base, ProbeState.Ok)
            }
            if (r.code == 200 && looksLikeGatewayReject(bodyText)) {
                return@withContext ProbeResult(base, ProbeState.NeedsGateway)
            }
            val snippet = bodyText.take(60).replace("\n", " ")
            ProbeResult(base, ProbeState.Fail("HTTP ${r.code}，不是听书接口 $snippet"))
        }
    }

    suspend fun resolveBase(raw: String, fast: Boolean = false): ResolveResult = coroutineScope {
        val list = candidates(raw)
        if (list.isEmpty()) return@coroutineScope ResolveResult(null, false, emptyList())
        val results = list.mapIndexed { idx, candidate ->
            async { idx to probe(candidate, fast = fast) }
        }.awaitAll().sortedBy { it.first }

        for ((_, res) in results) {
            if (res.state is ProbeState.Ok) {
                return@coroutineScope ResolveResult(res.base, false, emptyList())
            }
        }
        for ((_, res) in results) {
            if (res.state is ProbeState.NeedsGateway) {
                return@coroutineScope ResolveResult(res.base, true, emptyList())
            }
        }
        ResolveResult(
            null,
            false,
            results.map { "${it.second.base}/api/health → ${it.second.detail}" }
        )
    }

    fun toJsonObject(map: Map<*, *>): JSONObject {
        val obj = JSONObject()
        for ((k, v) in map) {
            if (k == null) continue
            obj.put(k.toString(), toJsonValue(v))
        }
        return obj
    }

    private fun toJsonValue(v: Any?): Any? = when (v) {
        null -> JSONObject.NULL
        is Map<*, *> -> toJsonObject(v)
        is List<*> -> JSONArray().apply { v.forEach { put(toJsonValue(it)) } }
        else -> v
    }
}

object OnlineSearcher {
    suspend fun search(query: String): Pair<List<OnlineBookItem>, String> {
        val src = APIClient.fetch<SourcesResponse>("/api/scraper/sources")
            ?: return emptyList<OnlineBookItem>() to "检索在线书源失败"
        val ids = src.sources.orEmpty().filter { it.bookSource == true }.map { it.id }
        if (ids.isEmpty()) return emptyList<OnlineBookItem>() to "没有可用的在线书源"
        val all = mutableListOf<OnlineBookItem>()
        val seen = hashSetOf<String>()
        var failed = false
        val kw = query.lowercase()
        for (sid in ids) {
            try {
                val r = APIClient.post<OnlineSearchResponse>(
                    "/api/v1/scraper/search",
                    mapOf("source" to sid, "query" to query, "page" to 1, "page_size" to 20)
                )
                for (item in r.items.orEmpty()) {
                    if (!(item.title ?: "").lowercase().contains(kw)) continue
                    val withSource = item.copy(sourceId = sid)
                    if (seen.add("$sid:${item.id}")) all.add(withSource)
                }
            } catch (_: Exception) {
                failed = true
            }
        }
        val err = if (all.isEmpty() && failed) "检索在线书源失败" else ""
        return all to err
    }

    suspend fun importBook(item: OnlineBookItem): String? {
        val sid = item.sourceId ?: return null
        val r = runCatching {
            APIClient.post<ImportResponse>(
                "/api/v1/scraper/books",
                mapOf("source" to sid, "book" to mapOf("id" to item.id))
            )
        }.getOrNull()
        return r?.bookId
    }
}
