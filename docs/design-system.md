# 橙子听书 · 设计规范（Design System）

> 适用于 **iOS 原生客户端（`clients/ios/`）** 与 **飞牛 fnOS 网页端（`frontend/`）** 的统一视觉与交互规范。  
> 风格基调：**沉浸流媒体风（Apple Music / Apple Podcasts 标准）**——深邃低噪底色、无框大封面、通透列表、克制高亮。

---

## 1. 色彩令牌（Color Tokens）

| 语义令牌 | 深色模式（默认沉浸） | 浅色模式 | CSS 变量建议 | 用途 |
|---|---|---|---|---|
| `accent` | `#FF7A1A` | `#FF7A1A` | `--oa-accent` | 品牌亮橙、主操作按钮、播放进度、选中态（同屏主按钮最多 1 个） |
| `accent-soft` | `rgba(255, 122, 26, 0.16)` | `rgba(255, 122, 26, 0.14)` | `--oa-accent-soft` | 只读标签底色、当前播放章节高亮底色 |
| `canvas` | `#0D0E12` | `#F2F2F7` | `--oa-bg-canvas` | 页面底层画布 |
| `surface` | `rgba(255, 255, 255, 0.055)` | `#FFFFFF` | `--oa-bg-surface` | 分组卡片、输入框、次按钮底色 |
| `surface-elevated` | `rgba(255, 255, 255, 0.085)` | `#FFFFFF` | `--oa-bg-elevated` | 悬浮迷你播放条、底部工具坞、弹出层 |
| `stroke` | `rgba(255, 255, 255, 0.075)` | `rgba(0, 0, 0, 0.06)` | `--oa-border` | 容器极细描边（`0.75px` / `1px`） |
| `divider` | `rgba(255, 255, 255, 0.08)` | `rgba(0, 0, 0, 0.08)` | `--oa-divider` | 列表行间 `0.5px` 分割线 |
| `text-primary` | `#F7F8FA` | `#1C1C1E` | `--oa-text-primary` | 主标题、正文、输入框内容 |
| `text-secondary` | `#9A9FA8` | `#6C6C70` | `--oa-text-secondary` | 作者、演播者、时长、副标题 |
| `success` | `#34C759` | `#28A745` | `--oa-success` | 「已听完」「已读」状态 |
| `danger` | `#FF453A` | `#FF3B30` | `--oa-danger` | 删除、清空、退出登录、错误提示 |

### 流光背景防发灰规则（Ambient Glow Rule）
- 书籍/书单/系列详情页及播放页顶部使用封面模糊流光背景。
- **严禁直接把高亮度模糊图叠在深色底上**（会导致白色封面把上半屏染成脏灰色）。
- 深色模式下必须叠加：**模糊 `75px` + 饱和度 `1.55` + 亮度 `-0.26` + 透明度 `0.34`**，再盖一层从 `canvas 25% → 78% → 100%` 的垂直压暗渐变。

---

## 2. 栅格与间距（4pt / 8pt Grid）

| 令牌 | 数值 | 用途 |
|---|---|---|
| `space-xs` | `4 pt` | 图标与文字紧凑间距、徽章内间距 |
| `space-sm` | `8 pt` | 胶囊横排间距、标题与副标题间距 |
| `space-md` | `12 pt` | 并排按钮间距、表单项间距、列表封面与文字间距 |
| `space-page` | `16 pt` | **全应用页面左右标准边距**（播放页沉浸区为 `24 pt`） |
| `space-grid` | `14 pt` | 书架/书单网格列间距（行间距 `20 pt`） |
| `space-section` | `24 pt` | 页面各主区块之间的垂直间距 |
| `touch-min` | `44 × 44 pt` | **iOS 最小可点击热区**（所有图标按钮视觉可小，热区必须 ≥ 44pt） |

---

## 3. 圆角规范（Corner Radius — 严禁随意发明新圆角）

| 令牌 | 数值 | 适用元素 |
|---|---|---|
| `radius-cover-sm` | `8 pt` | 小封面（`40~56 pt`，列表行、迷你条、弹窗） |
| `radius-cover-md` | `12 pt` | 中封面（`110~160 pt`，首页/书架/书单网格卡片） |
| `radius-cover-lg` | `16 pt` | 大封面（`172~184 pt`，书籍/书单/系列详情页） |
| `radius-cover-xl` | `20 pt` | 超大封面（`300 pt`，全屏播放页） |
| `radius-input` | `12 pt` | 所有输入框、搜索框 |
| `radius-button` | `14 pt` | 主按钮、次按钮 |
| `radius-card` | `16 pt` | 分组卡片、简介卡片、弹窗内容块 |
| `radius-floating` | `18 pt` | 悬浮迷你播放条、底部毛玻璃工具坞 |
| `radius-pill` | `999 pt`（Capsule） | 筛选胶囊、分段器、只读标签、播放圆钮 |

---

## 4. 核心控件高度与规范（Components）

### 4.1 输入框与搜索框
| 组件 | 固定高度 | 圆角 | 内边距 | 字号 | 交互要求 |
|---|---|---|---|---|---|
| `DSTextField`（标准输入） | **48 pt** | `12 pt` | 水平 `14 pt` | `16 pt` | 文字 ≥ 16pt 防缩放；统一 `surface` 底 + `stroke` 描边 |
| `DSSearchField`（内嵌搜索） | **40 pt** | `12 pt` | 水平 `12 pt` | `15 pt` | 左侧 `15pt` 放大镜，输入非空时右侧显示一键清空 `xmark.circle.fill` |
| 导航栏搜索 | 系统原生 `.searchable` | — | — | — | 仅用于主导航页（首页、书架、书单详情） |

### 4.2 选择标签、只读徽章与分段器
| 组件 | 固定高度 | 圆角 | 内边距 | 字号 | 区分原则 |
|---|---|---|---|---|---|
| `DSChip`（可点筛选胶囊） | **32 pt** | Capsule | 水平 `14 pt` | `13 pt Medium/Bold` | **可点击交互**：媒体库切换、50 章分组、搜索下拉筛选 |
| `DSTag`（只读信息标签） | **22 pt** | Capsule | 水平 `8 pt` | `11 pt Semibold` | **不可点击展示**：书籍分类标签、`在线` 标签、进度角标 |
| `OrangeSegmentedControl` | **36 pt** | Capsule | 外槽 `3 pt` | `13 pt Medium/Bold` | 2~3 项互斥切换，禁止使用原生灰色 `Picker(.segmented)` |

### 4.3 按钮体系
| 组件 | 固定高度 | 圆角 | 字号 | 规则 |
|---|---|---|---|---|
| `DSPrimaryButton` | **48 pt** | `14 pt` | `16 pt Semibold` | 实心 `accent` + 白字；同屏最多出现 1 个 |
| `DSSecondaryButton` | **48 pt** | `14 pt` | `15 pt Medium` | `surface` + `stroke`；与主按钮并排时**必须等高同圆角** |
| `DSCompactButton` | **32 pt** | Capsule | `13 pt Semibold` | 局部快捷操作（定位当前、创建并加入） |

### 4.4 列表与网格（核心防「套娃灰框」铁律）
1. **网格卡片（首页 / 书架 / 书单 / 系列）**：统一**无外框大封面** + 下方 2 行标题 + 1 行副标题，**严禁在封面外再套一层灰色卡片框**。书单 4 本及以上自动展示 2×2 四宫格拼图封面。
2. **详情页头部（书籍 / 书单 / 系列）**：封面、标题、操作栏**直接悬浮在流光背景上**，不套外框。
3. **列表行（书籍列表 / 书单内容 / 搜索结果 / 收藏 / 历史 / 书签）**：**严禁每行套独立边框盒子**。统一为标准 `72 pt` 行高（`56×56` 封面 + 上下 `8 pt` 留白）+ 左缩进 `84 pt` 的 `0.5 pt` `HairlineDivider`。
4. **设置与分组菜单**：同一组菜单放入**单个 `16 pt` 圆角容器**内，行间用左缩进 `56 pt` 的 `HairlineDivider` 分隔，单行高 `52 pt`。

---

## 5. 字体层级（5 档体系）

| 层级 | iOS (SwiftUI) | Web (CSS) | 用途 |
|---|---|---|---|
| **页面标题** | `.largeTitle.bold()` | `28px / 700` | Tab 主页标题 |
| **区块标题** | `.title3.bold()` (`20pt`) | `20px / 700` | 「为你推荐」「最近上新」「系列」 |
| **卡片/行主标题** | `.subheadline.weight(.semibold)` (`15pt`) | `15px / 600` | 书名、章节名、书单名 |
| **辅助信息** | `.caption` (`12pt`) | `12px / 400` | 作者、演播者、时长、简介预览 |
| **角标/数字** | `.caption2.weight(.semibold).monospacedDigit()` (`11pt`) | `11px / 600; tabular-nums` | 进度百分比、播放时间、书签位置 |

---

## 6. iOS 代码映射速查

所有组件集中在 `clients/ios/Sources/DesignSystem.swift` 与 `Theme.swift`：

- 常量：`DS.Space.*` / `DS.Radius.*` / `DS.Height.*`
- 输入：`DSTextField` / `DSSearchField`
- 标签：`DSChip` / `DSTag` / `OrangeSegmentedControl`
- 按钮：`DSPrimaryButton` / `DSSecondaryButton` / `DSCompactButton`
- 布局：`PageBackdrop` / `AmbientGlowBackdrop` / `HairlineDivider` / `DSSectionHeader` / `PlaylistCollageCover`
