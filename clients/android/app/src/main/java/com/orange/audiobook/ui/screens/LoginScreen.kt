package com.orange.audiobook.ui.screens

import android.annotation.SuppressLint
import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Dns
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import com.orange.audiobook.R
import com.orange.audiobook.data.APIClient
import com.orange.audiobook.data.AuthStore
import com.orange.audiobook.data.ProbeState
import com.orange.audiobook.ui.theme.DS
import com.orange.audiobook.ui.theme.DSPrimaryButton
import com.orange.audiobook.ui.theme.DSTextField
import com.orange.audiobook.ui.theme.LocalOrangePalette
import com.orange.audiobook.ui.theme.OrangeColors
import com.orange.audiobook.ui.theme.PageBackdrop
import com.orange.audiobook.ui.theme.glassSurface
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

@Composable
fun LoginScreen() {
    val auth by AuthStore.state.collectAsState()
    val p = LocalOrangePalette.current
    val scope = rememberCoroutineScope()

    var lanServer by remember(auth.lanInput) { mutableStateOf(auth.lanInput) }
    var wanServer by remember(auth.wanInput) { mutableStateOf(auth.wanInput) }
    var username by remember(auth.username) { mutableStateOf(auth.username) }
    var password by remember(auth.savedPassword) { mutableStateOf(auth.savedPassword) }
    var rememberPassword by remember(auth.rememberPassword) { mutableStateOf(auth.rememberPassword) }
    var busy by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf<String?>(null) }

    val hasAnyServer = lanServer.trim().isNotEmpty() || wanServer.trim().isNotEmpty()
    val canSubmit = hasAnyServer && username.isNotEmpty() && password.isNotEmpty() && !busy

    fun submit() {
        if (!canSubmit) return
        errorText = null
        busy = true
        scope.launch {
            try {
                AuthStore.login(
                    rawLan = lanServer,
                    rawWan = wanServer,
                    username = username.trim(),
                    password = password,
                    rememberPassword = rememberPassword
                )
            } catch (e: Exception) {
                errorText = e.localizedMessage ?: "登录失败"
            } finally {
                busy = false
            }
        }
    }

    PageBackdrop(warmGlow = true) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp, vertical = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(22.dp)
        ) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.padding(top = 18.dp)
            ) {
                Image(
                    painter = painterResource(id = R.drawable.brand_logo),
                    contentDescription = "橙子听书",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .size(84.dp)
                        .clip(RoundedCornerShape(22.dp))
                )
                Text(
                    text = "橙子听书",
                    color = p.textPrimary,
                    fontSize = 30.sp,
                    fontWeight = FontWeight.Bold
                )
                Text(
                    text = "连接你的飞牛 fnOS 有声书库",
                    color = p.textSecondary,
                    fontSize = 14.sp
                )
            }

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .glassSurface(DS.Radius.card)
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = "内网地址（优先）",
                        color = p.textSecondary,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                    DSTextField(
                        value = lanServer,
                        onValueChange = { lanServer = it },
                        placeholder = "如 192.168.3.11:3000（内网可达时优先走内网）",
                        icon = Icons.Rounded.Dns,
                        keyboardType = KeyboardType.Uri,
                        imeAction = ImeAction.Next
                    )
                }

                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = "外网地址（内网不可达时自动切换）",
                        color = p.textSecondary,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                    DSTextField(
                        value = wanServer,
                        onValueChange = { wanServer = it },
                        placeholder = "如 nas.example.com:5666（可选）",
                        icon = Icons.Rounded.Language,
                        keyboardType = KeyboardType.Uri,
                        imeAction = ImeAction.Next
                    )
                }

                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        text = "账号与密码",
                        color = p.textSecondary,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                    DSTextField(
                        value = username,
                        onValueChange = { username = it },
                        placeholder = "用户名",
                        icon = Icons.Rounded.Person,
                        imeAction = ImeAction.Next
                    )
                    DSTextField(
                        value = password,
                        onValueChange = { password = it },
                        placeholder = "密码",
                        icon = Icons.Rounded.Lock,
                        isPassword = true,
                        imeAction = ImeAction.Go,
                        onImeAction = { submit() }
                    )
                }

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { rememberPassword = !rememberPassword },
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Checkbox(
                        checked = rememberPassword,
                        onCheckedChange = { rememberPassword = it },
                        colors = CheckboxDefaults.colors(
                            checkedColor = OrangeColors.Accent,
                            checkmarkColor = Color.White,
                            uncheckedColor = p.textSecondary
                        )
                    )
                    Text(
                        text = "记住用户名和密码",
                        color = p.textPrimary,
                        fontSize = 14.sp
                    )
                }

                errorText?.let { err ->
                    Text(
                        text = err,
                        color = p.danger,
                        fontSize = 12.sp,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(DS.Radius.input))
                            .background(p.danger.copy(alpha = 0.12f))
                            .padding(10.dp)
                    )
                }

                DSPrimaryButton(
                    title = if (busy) "正在连接…" else "登录",
                    onClick = { submit() },
                    loading = busy,
                    enabled = canSubmit
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun GatewayLoginDialog(
    base: String,
    onFinish: (Boolean) -> Unit
) {
    val p = LocalOrangePalette.current

    // 每 1.5 秒同步 WebView Cookie 并探测 /api/health，登录成功后自动继续
    LaunchedEffect(base) {
        while (isActive) {
            delay(1500)
            APIClient.cookieJar.syncFromWebView(base)
            val res = APIClient.probe(base)
            if (res.state is ProbeState.Ok) {
                onFinish(true)
                return@LaunchedEffect
            }
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("登录飞牛 NAS", fontSize = 17.sp, fontWeight = FontWeight.SemiBold) },
                navigationIcon = {
                    IconButton(onClick = { onFinish(false) }) {
                        Icon(Icons.Rounded.Close, contentDescription = "取消")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = p.sheetBg,
                    titleContentColor = p.textPrimary,
                    navigationIconContentColor = p.textPrimary
                )
            )
        },
        bottomBar = {
            Text(
                text = "请使用飞牛账号登录，登录成功后会自动继续",
                color = p.textSecondary,
                fontSize = 12.sp,
                modifier = Modifier
                    .fillMaxWidth()
                    .background(p.sheetBg)
                    .navigationBarsPadding()
                    .padding(horizontal = 16.dp, vertical = 10.dp)
            )
        }
    ) { padding ->
        AndroidView(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
            factory = { ctx ->
                WebView(ctx).apply {
                    CookieManager.getInstance().setAcceptCookie(true)
                    CookieManager.getInstance().setAcceptThirdPartyCookies(this, true)
                    settings.javaScriptEnabled = true
                    settings.domStorageEnabled = true
                    settings.databaseEnabled = true
                    webViewClient = object : WebViewClient() {
                        override fun shouldOverrideUrlLoading(
                            view: WebView?,
                            request: WebResourceRequest?
                        ): Boolean = false

                        override fun onPageFinished(view: WebView?, url: String?) {
                            super.onPageFinished(view, url)
                            APIClient.cookieJar.syncFromWebView(base)
                        }
                    }
                    loadUrl("$base/")
                }
            }
        )
    }
}
