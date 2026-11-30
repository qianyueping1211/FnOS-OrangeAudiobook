# 客户端接口说明

原生客户端（iOS / Android / 鸿蒙）用到的服务端接口。所有请求带 `Authorization: Bearer <token>`；流媒体和封面可以用查询参数 `token=<token>`。

通用约定：

- 服务端响应字段为 snake_case（如 `library_id`、`cover_url`），客户端按此解析。
- 分页接口参数 `page`（从 1 开始）、`page_size`（最大 100），响应 `{ items, total, page, page_size }`。
- 已有接口只增字段，不改名、不删除。

## 登录与用户

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/health` | 健康检查，返回 JSON（用于探测服务器地址是否可用） |
| POST | `/api/auth/login` | 请求 `{username, password}`，返回 `{token, user}` |
| GET | `/api/me` | 当前用户，用于检查 token 是否有效 |

## 书籍

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/books` | 全部可见书籍，可选参数 `search`、`tag`、`library_id` |
| GET | `/api/books/{id}` | 书籍详情 |
| GET | `/api/books/{id}/chapters` | 章节列表（按 `chapter_index` 排序） |
| GET | `/api/libraries` | 媒体库列表 `{id, name, library_type}` |
| GET | `/api/proxy/cover` | 封面，参数 `path`、`library_id`、`book_id`、`w`、`token` |
| GET | `/api/stream/{chapterId}` | 音频流，参数 `token`；`library_type = "source"` 的在线书先带 `prepare=true` 请求直到就绪 |

## 进度与历史

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | `/api/progress` | 上报播放进度 |
| GET | `/api/progress/{bookId}` | 某本书的最近进度 |
| GET | `/api/progress/recent` | 最近收听 |
| POST | `/api/progress/recent/delete` | 删除历史 `{all, book_ids, progress_ids, chapter_ids, clear_progress}`，均可省略 |
| GET | `/api/history/summary` | `{books, chapters, position_seconds}` |
| GET | `/api/history/books` | 分页的收听历史书籍 |

## 收藏

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/favorites` | 收藏的书籍 |
| POST / DELETE | `/api/favorites/{bookId}` | 添加 / 取消收藏 |

## 书单

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/playlists` | 书单列表；`books` 只含前几本，数量以 `book_count` 为准 |
| GET | `/api/playlists/{id}` | 书单详情，`books` 为完整列表 |
| POST | `/api/playlists` | 新建 `{title, description?, book_ids}` |
| PUT | `/api/playlists/{id}` | 修改 `{title?, description?, book_ids?}`，传 `book_ids` 表示整体替换 |
| DELETE | `/api/playlists/{id}` | 删除书单（不删除书籍） |

## 书签

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/bookmarks/books` | 有书签的书籍（分页） |
| GET | `/api/bookmarks/books/{bookId}` | 某本书的书签（分页） |
| POST | `/api/bookmarks` | 新建 `{book_id, chapter_id, position, note}`，不允许多余字段 |
| PUT | `/api/bookmarks/{id}` | 修改备注 `{note}` |
| DELETE | `/api/bookmarks/{id}` | 删除书签 |

## 网关访问

经飞牛网关访问时，路径前缀为 `/app/ting-reader`，且需要带飞牛登录后的会话 Cookie；音频播放器请求也要带这个 Cookie。直连端口没有前缀，也不需要 Cookie。
