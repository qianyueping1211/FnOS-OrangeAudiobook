package com.orange.audiobook.data

import android.content.Context
import android.content.SharedPreferences
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * 本机播放偏好（不需要服务器参与，与 iOS Prefs.swift 一致）。
 */
object Prefs {
    private lateinit var prefs: SharedPreferences

    private val _skipBack = MutableStateFlow(15)
    val skipBackFlow: StateFlow<Int> = _skipBack.asStateFlow()

    private val _skipForward = MutableStateFlow(30)
    val skipForwardFlow: StateFlow<Int> = _skipForward.asStateFlow()

    private val _playerVisual = MutableStateFlow("classic")
    val playerVisualFlow: StateFlow<String> = _playerVisual.asStateFlow()

    fun init(context: Context) {
        prefs = context.getSharedPreferences("orange_local_prefs", Context.MODE_PRIVATE)
        _skipBack.value = prefs.getInt("pref_skip_back", 15).takeIf { it > 0 } ?: 15
        _skipForward.value = prefs.getInt("pref_skip_forward", 30).takeIf { it > 0 } ?: 30
        _playerVisual.value = if (prefs.getString("pref_player_visual", "classic") == "vinyl") "vinyl" else "classic"
    }

    var skipBack: Int
        get() = _skipBack.value
        set(value) {
            _skipBack.value = value
            prefs.edit().putInt("pref_skip_back", value).apply()
        }

    var skipForward: Int
        get() = _skipForward.value
        set(value) {
            _skipForward.value = value
            prefs.edit().putInt("pref_skip_forward", value).apply()
        }

    var playerVisual: String
        get() = _playerVisual.value
        set(value) {
            val v = if (value == "vinyl") "vinyl" else "classic"
            _playerVisual.value = v
            prefs.edit().putString("pref_player_visual", v).apply()
        }
}
