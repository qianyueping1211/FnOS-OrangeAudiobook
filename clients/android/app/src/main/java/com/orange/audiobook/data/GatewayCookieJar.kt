package com.orange.audiobook.data

import android.content.Context
import android.webkit.CookieManager
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import org.json.JSONArray
import org.json.JSONObject

/**
 * 同步 WebView CookieManager、本地持久化存储与 OkHttp CookieJar，
 * 确保飞牛网关会话 Cookie 在 API、封面加载与 ExoPlayer 音频流中无缝共享。
 */
class GatewayCookieJar(context: Context) : CookieJar {
    private val prefs = context.getSharedPreferences("gateway_cookies_store", Context.MODE_PRIVATE)
    private val lock = Any()
    private val memory = mutableMapOf<String, MutableList<Cookie>>()

    init {
        restore()
    }

    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
        if (cookies.isEmpty()) return
        synchronized(lock) {
            val host = url.host
            val list = memory.getOrPut(host) { mutableListOf() }
            for (c in cookies) {
                list.removeAll { it.name == c.name && it.domain == c.domain && it.path == c.path }
                list.add(c)
            }
            persistLocked()
        }
        runCatching {
            val cm = CookieManager.getInstance()
            val urlStr = url.toString()
            for (c in cookies) {
                cm.setCookie(urlStr, c.toString())
            }
            cm.flush()
        }
    }

    override fun loadForRequest(url: HttpUrl): List<Cookie> {
        val result = linkedMapOf<String, Cookie>()
        synchronized(lock) {
            val now = System.currentTimeMillis()
            for ((_, list) in memory) {
                val iter = list.iterator()
                while (iter.hasNext()) {
                    val c = iter.next()
                    if (c.expiresAt < now) {
                        iter.remove()
                    } else if (c.matches(url)) {
                        result[c.name] = c
                    }
                }
            }
        }
        // 同时合并 WebView CookieManager 里的实时 Cookie
        runCatching {
            val raw = CookieManager.getInstance().getCookie(url.toString())
            if (!raw.isNullOrBlank()) {
                for (pair in raw.split(";")) {
                    val idx = pair.indexOf('=')
                    if (idx > 0) {
                        val name = pair.substring(0, idx).trim()
                        val value = pair.substring(idx + 1).trim()
                        if (name.isNotEmpty()) {
                            val cookie = Cookie.Builder()
                                .name(name)
                                .value(value)
                                .domain(url.host)
                                .path("/")
                                .build()
                            result[name] = cookie
                        }
                    }
                }
            }
        }
        return result.values.toList()
    }

    /**
     * 把 WebView 登录飞牛后的 Cookie 同步并持久化。
     */
    fun syncFromWebView(baseUrl: String) {
        val httpUrl = baseUrl.toHttpUrlOrNull() ?: return
        runCatching {
            val cm = CookieManager.getInstance()
            cm.flush()
            val urlsToCheck = listOf(
                baseUrl,
                "$baseUrl/",
                "${httpUrl.scheme}://${httpUrl.host}" + if (httpUrl.port != 80 && httpUrl.port != 443) ":${httpUrl.port}" else ""
            )
            val parsed = mutableListOf<Cookie>()
            for (u in urlsToCheck) {
                val raw = cm.getCookie(u) ?: continue
                for (pair in raw.split(";")) {
                    val idx = pair.indexOf('=')
                    if (idx > 0) {
                        val name = pair.substring(0, idx).trim()
                        val value = pair.substring(idx + 1).trim()
                        if (name.isNotEmpty()) {
                            parsed.add(
                                Cookie.Builder()
                                    .name(name)
                                    .value(value)
                                    .domain(httpUrl.host)
                                    .path("/")
                                    .expiresAt(System.currentTimeMillis() + 30L * 24 * 3600 * 1000)
                                    .build()
                            )
                        }
                    }
                }
            }
            if (parsed.isNotEmpty()) {
                synchronized(lock) {
                    val list = memory.getOrPut(httpUrl.host) { mutableListOf() }
                    for (c in parsed) {
                        list.removeAll { it.name == c.name && it.domain == c.domain }
                        list.add(c)
                    }
                    persistLocked()
                }
            }
        }
    }

    fun clear() {
        synchronized(lock) {
            memory.clear()
            prefs.edit().remove("cookies_json").apply()
        }
        runCatching {
            val cm = CookieManager.getInstance()
            cm.removeAllCookies(null)
            cm.flush()
        }
    }

    private fun restore() {
        val raw = prefs.getString("cookies_json", null) ?: return
        runCatching {
            val arr = JSONArray(raw)
            val now = System.currentTimeMillis()
            synchronized(lock) {
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    val expiresAt = obj.optLong("expiresAt", now + 30L * 24 * 3600 * 1000)
                    if (expiresAt < now) continue
                    val domain = obj.optString("domain")
                    val name = obj.optString("name")
                    val value = obj.optString("value")
                    val path = obj.optString("path", "/")
                    if (domain.isBlank() || name.isBlank()) continue
                    val b = Cookie.Builder()
                        .name(name)
                        .value(value)
                        .domain(domain)
                        .path(path)
                        .expiresAt(expiresAt)
                    if (obj.optBoolean("secure", false)) b.secure()
                    if (obj.optBoolean("httpOnly", false)) b.httpOnly()
                    val cookie = b.build()
                    memory.getOrPut(domain) { mutableListOf() }.add(cookie)
                }
            }
        }
    }

    private fun persistLocked() {
        val arr = JSONArray()
        val now = System.currentTimeMillis()
        for ((_, list) in memory) {
            for (c in list) {
                if (c.expiresAt < now) continue
                val obj = JSONObject()
                obj.put("name", c.name)
                obj.put("value", c.value)
                obj.put("domain", c.domain)
                obj.put("path", c.path)
                obj.put("expiresAt", c.expiresAt)
                obj.put("secure", c.secure)
                obj.put("httpOnly", c.httpOnly)
                arr.put(obj)
            }
        }
        prefs.edit().putString("cookies_json", arr.toString()).apply()
    }
}
