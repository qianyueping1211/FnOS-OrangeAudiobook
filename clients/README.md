# 客户端

橙子听书的原生客户端，都只做「听书」，不含管理端。服务端和飞牛安装包在仓库根目录的 `backend/`、`frontend/`、`.github/ting-reader-fpk-native/`，客户端互相独立，各自一个目录、一套打包流程、一份版本号。

| 平台 | 目录 | 状态 | 安装包 |
|---|---|---|---|
| iOS | [`ios/`](ios/) | 可用 | Releases 中标签为 `ios-build-N` 的未签名 IPA |
| Android | [`android/`](android/) | 可用 | Releases 中标签为 `android-v<版本>-build-<流水号>` 的 APK（Android 5.0+） |
| 微信小程序 | [`wechat/`](wechat/) | 首版（未经真机验证） | 微信开发者工具导入目录，个人主体用体验版 |
| 鸿蒙 | [`harmony/`](harmony/) | 可用 | HarmonyOS 5.0+ (API 12+)，包名 `com.fnos.orangeaudiobook` |
| ESP32-S3 圆屏 | [`esp32-amoled-1.75/`](esp32-amoled-1.75/) | 可用 | ESP-IDF v5.5 本地编译烧录（Waveshare 1.75" 圆形 AMOLED 触控版，支持 DLNA 与本地语音搜书） |

## 约定

- **接口**：统一按 [`docs/client-api.md`](../docs/client-api.md) 对接。服务端只增加字段，不改动、不删除已有接口，旧版客户端不会因升级服务端而失效。
- **打包流程**：每个客户端一个 `.github/workflows/build-<平台>.yml`，只在自己目录变化时触发。
- **发布标签**：`<平台>-build-N`，发布时必须加 `--latest=false`。fnOS 的版本检查和应用内更新读取的是 GitHub「最新发布」，客户端发布不能占用这个位置。
- **版本号和更新日志**：各自放在 `clients/<平台>/` 下，不写进根目录 `CHANGELOG.md`（飞牛打包流程会读取它，改动会触发飞牛重新打包）。
- **新增平台**：复制 `clients/ios/` 的目录布局和 `build-ios.yml` 即可，登录流程、地址识别、功能范围参考 iOS 版本。

## 登录与地址

客户端需要同时支持两种访问方式：

1. 飞牛网关：`https://NAS公网地址/app/ting-reader/`。未登录时网关对 `/api/*` 返回 HTTP 200 的文本 `invalid token`，需要先完成一次飞牛登录（网页登录，保存网关 Cookie），再登录听书账号。
2. 直连端口：在 NAS 数据目录写入 `direct-port` 文件（如 `3000`）并重启应用后，可直接访问 `http://NAS地址:3000`，只需要听书账号。

自动识别流程见 `clients/ios/Sources/ServerResolver.swift`。
