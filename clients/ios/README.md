# 橙子听书 iOS 客户端

[橙子听书（FnOS-OrangeAudiobook）](https://github.com/qianyueping1211/FnOS-OrangeAudiobook) 的 iOS 原生客户端，SwiftUI 编写，仅包含听书功能，不含管理端。代码在本仓库的 `clients/ios/` 目录。

## 功能

- 登录：服务器地址（NAS 公网地址或局域网地址，自动识别协议和端口）、用户名、密码；通过飞牛网关访问时会先完成一次飞牛登录
- 首页：继续收听、书架 / 收藏 / 最近收听 / 书单概览、最近上新、全局搜索
- 书架：按媒体库筛选、排序（最近添加 / 书名 / 作者）、网格或列表显示、搜索
- 书单：新建、查看、删除、移除书籍，在书籍详情里加入书单
- 书签：在播放页保存当前位置和备注，按书籍查看，点击跳转播放
- 播放：后台播放、锁屏与控制中心、倍速、定时关闭、章节选择、进度与服务器同步
- 设置：我的历史、我的书签、我的收藏，默认倍速、快进快退秒数
- 最低 iOS 16

## 直连端口（可选）

默认只走飞牛网关。想让 App 直连听书自己的端口，在 NAS 上执行：

```
echo 3000 > /vol1/@appdata/ting-reader/direct-port
```

然后重启听书应用。

## 安装

在本仓库 Releases 里找标签为 `ios-build-N` 的版本，下载 `OrangeAudiobook.ipa`（未签名），用 AltStore / SideStore / Sideloadly / TrollStore 等自行签名安装。
