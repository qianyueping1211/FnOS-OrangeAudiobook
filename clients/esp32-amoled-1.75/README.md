# 橙子听书 · ESP32-S3 1.75" 圆形触控版

面向 **Waveshare ESP32-S3-Touch-AMOLED-1.75**（466×466 圆形 AMOLED + 电容触控 + ES8311 音频 + 16MB Flash + 8MB PSRAM）的独立有声书固件。

开机自动连接 Wi-Fi 并自动登录橙子听书服务端，直接进入圆形听书播放器，支持 **DLNA 一键投屏至小爱音箱** 与 **本机喇叭播放**。

## 功能特性

- **零登录页**：编译前在本地 `main/secrets.h`（已加入 `.gitignore`）配置 Wi-Fi、服务端地址与账号密码，开机直达听书。
- **466×466 圆形 AMOLED 原生左右滑动 4 页交互（LVGL 9.4 `lv_tileview`）**：
  - **播放页**：贴合圆屏边缘的 5px 暖橙弧形进度环、174px 黑胶光晕圆形封面（轻点封面呼出选集）、大触控 `上一集 / 播放暂停 / 下一集`、右侧按住「搜」键语音搜书。
  - **书架页**：`最近` / `全部` / `收藏` 切换，圆屏适配暗黑圆角卡片列表。
  - **书单页**：接入 `/api/playlists` 与 `/api/playlists/{id}`，支持进入书单直接选书播放。
  - **设置页**：`小爱音箱 (DLNA)` ↔ `本机喇叭 (ES8311)` 切换、音量、亮度、睡眠定时与网络信息。
- **本地离线语音搜书**：按住播放页右侧「搜」键说话（如“找一下樊登的非暴力沟通”），通过内网 SenseVoice-Small ASR 识别并提取固定作者与书名，自动跳转匹配书架页。
- **播放进度双向同步**：定时向 `/api/progress` 上报进度，与手机/PC 端无缝续播。

## 本地构建与烧录

1. 安装 **ESP-IDF v5.5+**（需包含 `esp32s3` 工具链）。
2. 复制凭证模板并填入你自己的配置（`main/secrets.h` 不会被 Git 提交）：
   ```bash
   cp main/secrets.example.h main/secrets.h
   ```
3. 将任意中文字体（TrueType `.ttf`，建议裁剪至 5MB 以内）放到 `spiffs_data/font.ttf`。
4. 编译并烧录：
   ```bash
   idf.py set-target esp32s3
   idf.py build
   idf.py -p COM3 -b 921600 flash monitor
   ```
