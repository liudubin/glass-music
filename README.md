# Glass Music

iOS 多平台音乐播放器：网易云 / QQ 音乐 / 酷狗三家聚合，iOS 26 液态玻璃界面，ProMotion 120Hz，支持多账号同时登录、导入第三方音源、深度自定义播放器外观。

## 功能

### 三平台聚合
- 网易云 / QQ 音乐 / 酷狗的搜索（歌曲 / 歌手 / 专辑）、歌单、排行榜、每日推荐、歌词（含翻译）、评论。
- 首页按平台切换：推荐卡片、排行榜（封面卡横滑）、推荐歌单；榜单 / 歌单 / 今日推荐详情页为全宽封面版式，背景跟随自定义壁纸。
- 搜索页有热搜与热门歌单，搜索记录可一键复用。

### 账号与音源
- **多账号同时登录**：每个平台可保存多个账号，「我的 → 账号」一键切换；登录走 App 内电脑版网页（扫码 / 手机号 / 微信 / QQ），也可扫码或粘贴 Cookie。
- **第三方音源**：粘贴 URL / 选文件 / 粘贴文本导入，自动识别 MusicFree 插件（搜索 + 播放 + 歌词）、LX 脚本（播放地址兜底）与 HTTP 订阅；脚本在独立线程的 JavaScriptCore 中运行，带超时保护。
- **可选单曲音源**：在音源管理的「链接」页选择 [Audius](https://docs.audius.co/api/) 或 [Openverse](https://openverse.org/)，点击「识别并导入」。启用后，搜索词会发往所选服务，结果按音源分组显示。可在音源列表中停用或删除。
- 本地音乐库、自建歌单、收藏与听歌记录。

### 播放
- 后台播放、锁屏 / 控制中心 / 灵动岛控制、播放队列、随机 / 循环、倍速、睡眠定时、均衡器（含自定义预设与前置增益）。
- **后台保活**（可选）：切后台后即使没在播放也保持 App 运行，不丢页面状态。
- 播放失败自动跳过、左右滑动切歌、第三方音源播放会员歌提醒。
- **下载**：单首或整张榜单 / 歌单下载到本地后分享或保存；顶部胶囊实时显示下载进度。

### 外观与个性化
- 多张壁纸（亮 / 暗分开）、自定义背景色、全局背景同步、9 套主题色、自定义强调色；「液态玻璃实时折射」可一键开关（关掉换回轻量磨砂，滑动更稳）。
- 导入 ttf / otf / ttc 字体，全局字号缩放。
- **播放器设置（半屏实时预览）**：经典封面 / Apple Music / 黑胶唱盘三种风格；封面圆形与旋转；歌词字号、行距、对齐、偏移、翻译、发光、模糊、3D 倾斜、自定义配色与渐变、歌词背景图；进度条 4 种样式、按钮样式与颜色、背景光晕、浮尘与 DJ 光效；组件自由布局（拖动 / 缩放）；Apple Music 样式下每个组件可单独调整位置与大小。
- 所有等待动画统一为「声波」加载指示（下拉刷新、区块加载），「减弱动态效果」下自动静态；「降低透明度」下玻璃自动退化。

### 其它
- 诊断日志：App 内查看 / 分享日志，记录播放链路、音频会话、前后台切换等，便于排查问题。
- 缓存清理按类别逐项显示与清理；运行环境信息（机型 / 系统版本 / 界面尺寸 / 设备标识）。
- 120Hz：ProMotion 设备由系统按需调节刷新率，封面和黑胶旋转自适应最高 120 帧，温度升高时降至最高 60 帧，低电量模式或关闭高刷时最高 30 帧，严重发热时暂停；DEBUG 构建可在「我的 → 设置 → 调试」打开帧率浮层。

## 界面预览

演示模式下截取（点击查看大图；亮 / 暗两套随每次截图工作流刷新到 [ci-latest](../../releases/tag/ci-latest)）：

| 首页 · 推荐 | 搜索 | 播放页 |
| --- | --- | --- |
| <a href="https://github.com/liudubin/glass-music/releases/download/ci-latest/01-discover-light.png"><img src="https://github.com/liudubin/glass-music/releases/download/ci-latest/01-discover-light.png" alt="首页 · 推荐" width="230"></a> | <a href="https://github.com/liudubin/glass-music/releases/download/ci-latest/02-search-light.png"><img src="https://github.com/liudubin/glass-music/releases/download/ci-latest/02-search-light.png" alt="搜索" width="230"></a> | <a href="https://github.com/liudubin/glass-music/releases/download/ci-latest/06-player-light.png"><img src="https://github.com/liudubin/glass-music/releases/download/ci-latest/06-player-light.png" alt="播放页" width="230"></a> |

| 我的 | 音乐库 | 设置 |
| --- | --- | --- |
| <a href="https://github.com/liudubin/glass-music/releases/download/ci-latest/03-profile-light.png"><img src="https://github.com/liudubin/glass-music/releases/download/ci-latest/03-profile-light.png" alt="我的" width="230"></a> | <a href="https://github.com/liudubin/glass-music/releases/download/ci-latest/04-library-light.png"><img src="https://github.com/liudubin/glass-music/releases/download/ci-latest/04-library-light.png" alt="音乐库" width="230"></a> | <a href="https://github.com/liudubin/glass-music/releases/download/ci-latest/08-settings-light.png"><img src="https://github.com/liudubin/glass-music/releases/download/ci-latest/08-settings-light.png" alt="设置" width="230"></a> |

## 安装

1. 到 [Releases](../../releases) 下载 `GlassMusic-<构建号>-unsigned.ipa`（未签名、无 entitlement）。
2. 用轻松签 / 全能签 / Sideloadly / AltStore 等工具重签后安装到 iPhone（iOS 15+，液态玻璃效果需 iOS 26）。
3. 首次启动在「我的」里登录各平台账号，按需导入第三方音源。

## 开发

工程文件（`.xcodeproj`）不入库，由 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 根据 `project.yml` 生成。编译、测试、截图、出包都在 GitHub Actions 的 `macos-26` 机器（Xcode 26.6）上完成：

| 工作流 | 触发 | 做什么 |
|---|---|---|
| CI | 每次 push / PR | XcodeGen 生成工程 → 模拟器编译 → 单元测试 + UI 冒烟测试 → SwiftLint 报告 |
| IPA | 打 tag `v*` / 手动 | Release 未签名 IPA → GitHub Release → 自动上传到更新服务器并刷新 `update.json` |
| Screenshots | 手动 | 演示模式下截取主要页面（亮色 + 暗色）发布到 Release |

本地只需改源码、推 tag，其余自动。

## 目录

```
project.yml              XcodeGen 工程定义（App + 单元测试 + UI 测试）
GlassMusic/              App 源码（SwiftUI）
Tests/GlassMusicTests/   单元测试
Tests/GlassMusicUITests/ UI 测试（冒烟 / 截图 / 演示播放）
server/                  自建更新服务器部署包（发布脚本 + nginx 配置 + 说明）
tools/                   图标 / 演示素材等资源生成脚本
.github/workflows/       CI / IPA / 截图工作流
```

## 隐私政策

本应用的信息处理方式见 [PRIVACY.md](PRIVACY.md)。

## 致谢与许可

- 基于 [Beans Music](https://github.com/XIaodou0416/Beans-Music)（MIT License）修改，修改说明见 [NOTICE](NOTICE)，许可见 [LICENSE](LICENSE)。
- 仅供个人学习与自用；音乐、商标及平台服务归各平台所有，请遵守各平台服务条款。
