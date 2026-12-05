# 橙子听书 · 微信小程序

橙子听书的微信小程序客户端，只做「听书」（不含管理端）。原生 WXML / JS，不依赖 npm 和构建工具，用微信开发者工具直接导入本目录即可。接口见 [`docs/client-api.md`](../../docs/client-api.md)，功能范围和 iOS 客户端对齐。

## 功能

登录、首页（继续收听 / 为你推荐 / 最近上新 / 最近收听）、书架（分页、书库、排序）、搜索（书架 + 在线书源）、书籍详情（正文 / 番外、分组、继续播放、收藏、加入书单、书签）、后台播放（锁屏控制）、倍速、定时关闭（按分钟 / 按集数）、书单（新建、重命名、删除、移出、搜索）、最近收听、收藏、书签、「在线书籍」开关（与网页端、iOS 共用账号设置）。

## 使用前必须满足

1. **服务器地址**：小程序只能请求在小程序后台配置过的合法域名，要求 **已备案、HTTPS、443 端口**，不能带端口、不能是 IP。
2. **不能走飞牛网关**：网关地址（`/app/ting-reader/`）需要飞牛登录 Cookie，小程序拿不到。需要在 NAS 上启用直连端口（`direct-port`，例如 `3000`），再用反向代理（飞牛自带的反向代理、Nginx 或 Caddy 均可）把一个**独立子域名**的 443 转发到 `http://NAS:3000`，例如 `https://ting.yueping.cc`（本项目默认值）。
3. **合法域名**：小程序后台 → 开发管理 → 开发设置 → 服务器域名，把上面的域名加入 `request 合法域名` 和 `downloadFile 合法域名`。
4. 小程序后台 → 开发设置里开启「后台音频播放」所需能力（本项目 `app.json` 已声明 `requiredBackgroundModes: ["audio"]`）。

## 本地运行

1. 微信开发者工具 → 导入项目 → 目录选 `clients/wechat`，填入你自己的 AppID（个人主体即可）。
2. 想先调试可在开发者工具「详情 → 本地设置」勾选「不校验合法域名、web-view…」。
3. 编辑 `config.js` 的 `defaultServer`，或直接在登录页填写服务器地址。

## 发布说明

- **个人主体**的小程序没有音频、听书类目资质，不能公开上架。自己和家人使用请用「开发版 / 体验版」：在小程序后台把家人加为体验成员即可。
- 要公开上架需要企业主体和相应类目资质，这不是代码能解决的。

## 目录

```
app.js / app.json / app.wxss   入口、页面和 tabBar
config.js                      默认服务器地址
utils/api.js                   接口封装、封面和音频地址
utils/player.js                全局播放器（背景音频管理器）
utils/settings.js              账号设置同步、在线书籍隐藏
components/                    书籍卡片、迷你播放条
pages/                         home shelf search book player playlists playlist history favorites bookmarks mine login
```

## 已知限制

- 首版，未经真机逐项验证。
- 书单只能在书籍详情页添加书；系列条目在书单里可见但不能展开。
- 不做下载 / 离线。

## 图标来源

导航、首页入口、播放页快退/快进图标取自 [Material Design Icons](https://pictogrammers.com/library/mdi/)（Apache-2.0），渲染为 PNG 放在 `images/` 下。

## 飞牛打印

「我的 → 飞牛打印」：选文件（只支持 Word / PDF，来自微信聊天；手机本地文件先发给「文件传输助手」），可预览，选打印方向、页码范围、份数，`wx.uploadFile` 以字段 `file` POST 到打印接口 `/api/print`（可选 `printer`、`copies`、`paper_size`、`orientation`、`duplex`、`color_mode`、`page_range`），成功返回 `{"success": true, "job_id": 123}`，失败 HTTP 400 与原因。

- **打印地址由服务器提供**：页面启动时调用听书服务器的 `GET /api/print/info`，拿到本机内网地址（如 `http://192.168.x.x:6310/api/print`），在家时手机直连。微信允许小程序访问同一局域网内的 IP，无需配置合法域名、也不要求 https。
- **不在家时**：直连失败会自动改走听书服务器的 `POST /api/print`（带登录令牌），由服务器转给本机打印服务。
- 以上两个接口需要听书服务器带打印转发功能（后端 PR #5）。容器等环境识别不出正确内网 IP 时，服务器设置环境变量 `PRINT_PUBLIC_URL`；打印服务不在本机 6310 时设置 `PRINT_SERVICE_URL`。
- 也可以在页面「更多设置 → 打印地址」手动填写。选项取值定义在 `pages/chat-file/index.js` 顶部。
