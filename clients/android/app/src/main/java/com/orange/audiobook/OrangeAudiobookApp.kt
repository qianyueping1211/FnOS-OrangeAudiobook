package com.orange.audiobook

import android.app.Application
import coil.ImageLoader
import coil.ImageLoaderFactory
import coil.disk.DiskCache
import coil.memory.MemoryCache
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.AuthStore
import com.orange.audiobook.data.Prefs
import com.orange.audiobook.data.SettingsStore
import com.orange.audiobook.player.PlayerManager

class OrangeAudiobookApp : Application(), ImageLoaderFactory {
    override fun onCreate() {
        super.onCreate()
        APIClient.init(this)
        Prefs.init(this)
        SettingsStore.init(this)
        PlayerManager.init(this)
        AuthStore.onLogoutStopPlayer = { PlayerManager.stop() }
        SettingsStore.onSpeedChanged = { PlayerManager.setRate(it) }
        AuthStore.init(this)
    }

    override fun newImageLoader(): ImageLoader {
        return ImageLoader.Builder(this)
            .okHttpClient { APIClient.okHttp }
            .memoryCache {
                MemoryCache.Builder(this)
                    .maxSizePercent(0.25)
                    .build()
            }
            .diskCache {
                DiskCache.Builder()
                    .directory(cacheDir.resolve("cover_cache"))
                    .maxSizeBytes(120L * 1024 * 1024)
                    .build()
            }
            .crossfade(true)
            .build()
    }
}
