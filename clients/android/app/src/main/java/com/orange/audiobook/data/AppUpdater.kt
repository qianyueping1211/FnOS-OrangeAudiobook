package com.orange.audiobook.data

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import com.orange.audiobook.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import java.io.File
import java.io.FileOutputStream
import java.net.InetSocketAddress
import java.net.Proxy
import java.util.concurrent.TimeUnit

data class UpdateReleaseInfo(
    val version: String,
    val buildNumber: Int,
    val tagName: String,
    val title: String,
    val notes: String,
    val apkUrl: String,
    val apkName: String,
    val apkSize: Long,
    val usedProxy: Boolean
) {
    val isNewer: Boolean
        get() = AppUpdater.isVersionNewer(
            remoteVersion = version,
            remoteBuild = buildNumber,
            localVersion = BuildConfig.VERSION_NAME,
            localBuild = BuildConfig.BUILD_NUMBER
        )
}

/**
 * 应用内更新器：
 * - 内置优先通过 NAS 代理 192.168.3.11:7890 访问 GitHub Releases 与下载 APK（免配置）
 * - 当不在局域网导致代理不可达时自动回退直连
 */
object AppUpdater {
    const val PROXY_HOST = "192.168.3.11"
    const val PROXY_PORT = 7890
    private const val REPO = "qianyueping1211/FnOS-OrangeAudiobook"
    private const val RELEASES_API = "https://api.github.com/repos/$REPO/releases?per_page=30"

    private val proxyClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .proxy(Proxy(Proxy.Type.HTTP, InetSocketAddress(PROXY_HOST, PROXY_PORT)))
            .connectTimeout(4, TimeUnit.SECONDS)
            .readTimeout(25, TimeUnit.SECONDS)
            .followRedirects(true)
            .followSslRedirects(true)
            .build()
    }

    private val directClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .proxy(Proxy.NO_PROXY)
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(25, TimeUnit.SECONDS)
            .followRedirects(true)
            .followSslRedirects(true)
            .build()
    }

    private val proxyDownloadClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .proxy(Proxy(Proxy.Type.HTTP, InetSocketAddress(PROXY_HOST, PROXY_PORT)))
            .connectTimeout(6, TimeUnit.SECONDS)
            .readTimeout(60, TimeUnit.SECONDS)
            .followRedirects(true)
            .followSslRedirects(true)
            .build()
    }

    private val directDownloadClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .proxy(Proxy.NO_PROXY)
            .connectTimeout(12, TimeUnit.SECONDS)
            .readTimeout(60, TimeUnit.SECONDS)
            .followRedirects(true)
            .followSslRedirects(true)
            .build()
    }

    suspend fun checkLatest(): UpdateReleaseInfo = withContext(Dispatchers.IO) {
        val req = Request.Builder()
            .url(RELEASES_API)
            .header("Accept", "application/vnd.github+json")
            .header("User-Agent", "OrangeAudiobook-Android/${BuildConfig.VERSION_NAME}")
            .get()
            .build()

        var usedProxy = true
        val bodyText = try {
            executeText(proxyClient, req)
        } catch (proxyErr: Exception) {
            usedProxy = false
            try {
                executeText(directClient, req)
            } catch (directErr: Exception) {
                throw Exception("检查更新失败（代理 $PROXY_HOST:$PROXY_PORT：${proxyErr.localizedMessage}；直连：${directErr.localizedMessage}）")
            }
        }

        val arr = JSONArray(bodyText)
        val candidates = mutableListOf<UpdateReleaseInfo>()
        for (i in 0 until arr.length()) {
            val rel = arr.getJSONObject(i)
            if (rel.optBoolean("draft", false)) continue
            val tag = rel.optString("tag_name")
            if (!tag.startsWith("android-v")) continue
            val assets = rel.optJSONArray("assets") ?: continue
            var apkUrl = ""
            var apkName = ""
            var apkSize = 0L
            for (j in 0 until assets.length()) {
                val a = assets.getJSONObject(j)
                val name = a.optString("name")
                if (name.endsWith(".apk", ignoreCase = true)) {
                    apkUrl = a.optString("browser_download_url")
                    apkName = name
                    apkSize = a.optLong("size", 0L)
                    break
                }
            }
            if (apkUrl.isBlank()) continue
            val (ver, build) = parseTag(tag)
            candidates.add(
                UpdateReleaseInfo(
                    version = ver,
                    buildNumber = build,
                    tagName = tag,
                    title = rel.optString("name").ifBlank { tag },
                    notes = rel.optString("body").trim(),
                    apkUrl = apkUrl,
                    apkName = apkName,
                    apkSize = apkSize,
                    usedProxy = usedProxy
                )
            )
        }

        candidates.maxWithOrNull(compareBy<UpdateReleaseInfo> { versionTuple(it.version)[0] }
            .thenBy { versionTuple(it.version)[1] }
            .thenBy { versionTuple(it.version)[2] }
            .thenBy { it.buildNumber }
        ) ?: throw Exception("未找到 Android 发布版本")
    }

    private fun executeText(client: OkHttpClient, req: Request): String {
        client.newCall(req).execute().use { resp ->
            val text = resp.body?.string().orEmpty()
            if (!resp.isSuccessful) throw Exception("HTTP ${resp.code}")
            return text
        }
    }

    suspend fun downloadApk(
        context: Context,
        info: UpdateReleaseInfo,
        onProgress: (downloaded: Long, total: Long) -> Unit
    ): File = withContext(Dispatchers.IO) {
        val dir = File(context.cacheDir, "updates").apply { mkdirs() }
        // 清理旧安装包
        dir.listFiles()?.forEach { it.delete() }
        val target = File(dir, info.apkName.ifBlank { "OrangeAudiobook-update.apk" })
        val req = Request.Builder()
            .url(info.apkUrl)
            .header("User-Agent", "OrangeAudiobook-Android/${BuildConfig.VERSION_NAME}")
            .get()
            .build()

        val clients = if (info.usedProxy) {
            listOf(proxyDownloadClient, directDownloadClient)
        } else {
            listOf(directDownloadClient, proxyDownloadClient)
        }

        var lastError: Exception? = null
        for (client in clients) {
            try {
                client.newCall(req).execute().use { resp ->
                    if (!resp.isSuccessful) throw Exception("HTTP ${resp.code}")
                    val body = resp.body ?: throw Exception("空响应体")
                    val total = body.contentLength().takeIf { it > 0 } ?: info.apkSize
                    var downloaded = 0L
                    body.byteStream().use { input ->
                        FileOutputStream(target).use { output ->
                            val buf = ByteArray(16 * 1024)
                            while (true) {
                                val read = input.read(buf)
                                if (read < 0) break
                                output.write(buf, 0, read)
                                downloaded += read
                                onProgress(downloaded, total)
                            }
                            output.flush()
                        }
                    }
                    return@withContext target
                }
            } catch (e: Exception) {
                lastError = e
                target.delete()
            }
        }
        throw lastError ?: Exception("下载失败")
    }

    /**
     * 调起系统安装器安装已下载的 APK。
     * 返回 false 表示需要先授权「允许安装未知应用」，已自动跳转系统授权页。
     */
    fun installApk(context: Context, apkFile: File): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !context.packageManager.canRequestPackageInstalls()) {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}")
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            return false
        }
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", apkFile)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
        return true
    }

    fun parseTag(tag: String): Pair<String, Int> {
        val m = Regex("""^android-v(\d+(?:\.\d+)*)(?:-build-(\d+))?$""").find(tag)
        val ver = m?.groupValues?.getOrNull(1)?.ifEmpty { "0.0.0" } ?: "0.0.0"
        val build = m?.groupValues?.getOrNull(2)?.toIntOrNull() ?: 0
        return ver to build
    }

    fun versionTuple(v: String): IntArray {
        val parts = v.split(".").map { it.toIntOrNull() ?: 0 }
        return intArrayOf(
            parts.getOrElse(0) { 0 },
            parts.getOrElse(1) { 0 },
            parts.getOrElse(2) { 0 }
        )
    }

    fun isVersionNewer(remoteVersion: String, remoteBuild: Int, localVersion: String, localBuild: Int): Boolean {
        val r = versionTuple(remoteVersion)
        val l = versionTuple(localVersion)
        for (i in 0..2) {
            if (r[i] != l[i]) return r[i] > l[i]
        }
        return localBuild > 0 && remoteBuild > localBuild
    }
}
