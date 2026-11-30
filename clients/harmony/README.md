# 橙子听书 HarmonyOS NEXT 客户端

[橙子听书（FnOS-OrangeAudiobook）](https://github.com/qianyueping1211/FnOS-OrangeAudiobook) 的纯血鸿蒙原生客户端（HarmonyOS 5.0+ / API 12+，ArkTS Stage 模型），视觉与交互严格遵循 [`docs/design-system.md`](../../docs/design-system.md)，功能对齐 iOS v1.3.2。

- **包名（Bundle Name）**：`com.fnos.orangeaudiobook`
- **最低系统**：HarmonyOS 5.0.0（API 12）

## 核心特性

- **统一设计系统**：`DesignSystem.ets` 完整落地 4pt/8pt 间距、4 档封面圆角、48vp 输入框与等高主次按钮、34vp 橙色胶囊分段器、无框通透列表 + 细腻分割线。
- **双模式登录**：支持直连端口与飞牛网关自动识别（`/app/ting-reader` 内置 `ArkWeb` 飞牛账号登录并自动提取同步 Cookie）。
- **原生音频与后台保活**：基于 `@kit.MediaKit`（`AVPlayer`）+ `@kit.AVSessionKit`（锁屏与播控中心/蓝牙耳机控制）+ `@kit.BackgroundTasksKit`（音频后台长时任务）。
- **网易云风黑胶唱盘**：外层磨砂光环 + 67% 大圆形封面 + 高悬居中弯折唱臂（暂停时 `-34°` 完全抬离黑胶盘），支持「大封面 / 黑胶」随时切换。
- **全功能同步**：首页「现在收听」、书架（媒体库速切胶囊 + 网格/列表切换 + 3:4 竖版封面）、书籍详情（50 章分组 + 正文/番外）、书单（2×2 拼图封面）、全局搜索（本地 + 在线书源）、收藏、历史、书签、倍速、定时关闭（最后 5 秒音量渐弱）与 `/api/settings` 跨端同步。

## Windows 本地运行与验证

1. 安装华为官方 **DevEco Studio 5.0+**（原生支持 Windows，免费）。
2. 用 DevEco Studio 打开本目录 `clients/harmony/`。
3. **签名配置**：
   - 真机调试：点击 `File -> Project Structure -> Signing Configs`，勾选 `Automatically generate signature` 登录华为开发者账号即可一键自动签名安装到鸿蒙手机。
   - 模拟器调试：点击 `Tools -> Device Manager` 创建一台 HarmonyOS 5.0 本地模拟器，点右上角 `▶ Run` 即可直接运行验证。
4. **注意**：如从 AGC 下载了 `agconnect-services.json`，仅放本地调试使用，`.gitignore` 已忽略，切勿提交到公开仓库。
