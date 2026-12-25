# Glass Music Android 更新日志

Android（Flutter）客户端从 0.1.10 起与 iOS 共用版本号。首个 Android 版本从本条目开始记录；正式发版时请把此文件首条版本与 `project.yml`、`flutter/pubspec.yaml`、iOS 更新日志一起升到下个版本。

## 0.1.10

首个 Android MVP（Flutter）：

- 三平台：网易云 / QQ 音乐 / 酷狗 搜索、榜单 / 推荐歌单 / 歌单详情、每日推荐（网易云）、歌词（含翻译）。
- 账号：网易云扫码 / Cookie，QQ 网页登录（WebView + Native CookieManager）/ Cookie，酷狗 Cookie；多账号切换、安全存储、Cookie 失效校验。
- 播放：后台播放 + 通知栏 / 锁屏媒体控制、队列、列表循环 / 单曲循环 / 随机、0.5x–2x 倍速、睡眠定时、播放失败自动跳过（连续 3 首停止提示）、听歌时长、恢复上次播放。
- 本地：收藏（按平台）、本地歌单、播放历史、搜索历史。
- 界面：按方向 A「浮光 Tidal Glass」重做液体玻璃 UI——环境背景 + 悬浮玻璃迷你播放器 / Dock、封面取光每日推荐卡、玻璃镜面播放键、播放器实时歌词预览、玻璃音乐库与搜索页；默认深色，浅色为奶雾玻璃，仍支持跟随系统与 9 套主题色、中文 / English。
- 更新：`android.json` 检查更新（失败回退 GitHub Releases）、启动 / 回前台自动检查（release）、App 内下载 APK、大小与 SHA-256 校验、系统安装器、清理下载包。
- 工程：Flutter 3.50.4 / compileSdk 37 / minSdk 24；Flutter CI 与 Android 发布工作流、`android.json` 发布脚本、版本一致性检查脚本。

尚未包含（P2/P3）：MusicFree / LX / HTTP 第三方音源、歌曲下载、均衡器、评论、歌手 / 专辑详情页、壁纸 / 字体 / 自定义头像、网易云网页登录、酷狗扫码 / 网页登录、播放器皮肤与布局自定义、圣诞主题、日志查看器。详见 `docs/parity.md`。
