# Glass Music

iOS 多平台音乐播放器（网易云音乐 / QQ 音乐 / 酷狗音乐），iOS 26 液态玻璃界面，120Hz，支持多账号同时登录（电脑版网页登录）、导入第三方音源（MusicFree 插件 / LX 脚本 / HTTP 订阅）、自定义壁纸背景与字体、全局字号缩放。

基于 [Beans Music](https://github.com/XIaodou0416/Beans-Music)（MIT）修改，见 [NOTICE](NOTICE) 与 [LICENSE](LICENSE)。仅供个人学习与自用；音乐版权归各平台所有。

## 功能

- **三平台聚合**：网易云 / QQ 音乐 / 酷狗的搜索、歌单、排行榜、每日推荐、歌词（含翻译）。
- **多账号同时登录**：每个平台可保存多个账号，在「我的 → 账号」里一键切换；登录走 App 内的电脑版网页（扫码 / 手机号 / 微信 / QQ 任选），也可扫码或粘贴 Cookie。
- **第三方音源**：粘贴 URL / 选文件 / 粘贴文本导入，自动识别 MusicFree 插件（搜索 + 播放 + 歌词）、LX 脚本（播放地址兜底）与 HTTP 订阅；脚本在独立线程的 JavaScriptCore 中运行，带超时保护。
- **外观**：多张壁纸（亮 / 暗分开）、自定义背景色、全局背景同步、导入 ttf/otf/ttc 字体、全局字号缩放、9 套主题色；「降低透明度 / 减弱动态效果」下自动退化。
- **播放**：后台播放、锁屏 / 控制中心控制、队列、随机 / 循环、倍速、睡眠定时、下载、评论、均衡器。
- **120Hz**：ProMotion 设备上全界面高刷；DEBUG 构建可在「我的 → 设置 → 调试」打开帧率浮层验证。

## 开发方式

本仓库在 Windows 上开发，所有编译、测试、截图、出包都在 GitHub Actions 的 `macos-26` 机器（Xcode 26.6）上完成：

| 工作流 | 触发 | 做什么 |
|---|---|---|
| CI | 每次 push / PR | XcodeGen 生成工程 → 模拟器编译 → 单元测试 + UI 冒烟测试 → SwiftLint 报告 |
| IPA | 打 tag `v*` / 手动 | Release 未签名 IPA → GitHub Release（`ci-latest` 或对应 tag） |

工程文件（`.xcodeproj`）不入库，由 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 根据 `project.yml` 生成。

## 安装

1. 到 [Releases](../../releases) 下载 `GlassMusic-<构建号>-unsigned.ipa`（未签名、无 entitlement）。
2. 用轻松签 / 全能签 / Sideloadly / AltStore 等工具重签后安装到 iPhone。
3. 首次启动请在「我的」里登录各平台账号（电脑版网页登录），按需导入第三方音源。

## 目录

```
project.yml              XcodeGen 工程定义（App + 单元测试 + UI 测试）
GlassMusic/              App 源码（SwiftUI）
Tests/GlassMusicTests/   单元测试（@testable import GlassMusic）
Tests/GlassMusicUITests/ UI 测试（冒烟 / 截图）
.github/workflows/       CI / IPA / 截图工作流
```
