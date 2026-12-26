# Glass Music — Android（Flutter）

这是 Glass Music 的 Android 客户端，位于仓库根目录的 `flutter/` 下。现有 iOS（SwiftUI）客户端保持不变；两端共享版本号、更新服务器约定与 MIT 许可。

- Flutter 版本：**3.50.4**（Dart 3.14.4），见 `.fvmrc`
- JDK：**21**（AGP 9.3 的 release lint 需要 JDK 21；CI 使用 Temurin 21）
- Android applicationId / namespace：`com.liudubin.glassmusic`
- minSdk：24（Android 7.0）；targetSdk：36（Flutter 默认）；**compileSdk：37**（`permission_handler_android` 14.2.1 要求；本地 / CI 需要 `platforms;android-37.0`）
- UI：**完全复刻 iOS 默认视觉**（浅色白底 / 深色黑底、琥珀强调色浅深两套 token、iOS 26 液态玻璃以模糊 + 半透明近似、iOS 同款圆角 / 间距 / 字号、ktClay 贴纸图标与系统符号两套图标风格），信息架构与 iOS 对齐（平台入口、推荐 / 排行榜 / 歌单广场、热搜榜与热门歌单、音乐库分区、我的卡片、歌单页、设置页）；默认跟随系统外观，支持浅色 / 深色与 9 套主题色。基础组件基于 Material 3（`package:material_ui`）
- 当前阶段：**MVP**（详情见 [docs/parity.md](docs/parity.md)）

## 快速开始

```bash
cd flutter
flutter pub get
flutter gen-l10n
flutter analyze
flutter test

# debug / release 包（本机需要 Android SDK / JDK 21）
flutter build apk --debug
flutter build apk --release
```

> Windows 本机如果遇到 Kotlin 增量缓存关闭失败（`Could not close incremental caches ... .tab`），在 `flutter/android/gradle.properties` 临时加一行 `kotlin.incremental=false` 再构建即可；CI（Linux）不需要。JDK 17 在 release lint 阶段会因 `List.removeLast()` 报 `NoSuchMethodError`，请用 JDK 21。

CI（`Flutter CI`）会在 ubuntu-latest 上运行 format / analyze / test / debug APK，不占用 macOS runner。

## 版本与发布

- 版本名与 iOS 保持一致：`project.yml` 的 `MARKETING_VERSION`、`flutter/pubspec.yaml` 的 `version:`、iOS `AboutSupport.swift` 首条更新日志、`flutter/CHANGELOG.md` 首条标题必须一致。
- 构建号：Android 使用 `Android` 工作流的 `github.run_number` 作为 versionCode（CI 通过 `--build-number` 传入），不要求与 iOS 构建号一致。
- 本地校验：`python3 tools/check_versions.py`（`--print-version` 输出共享版本名）。
- 发布：把版本名统一升到下个版本（当前基线 0.1.10，首个 Android 版本预计 0.1.11）→ 提交 → 打 `v*` tag。`Android` 和 `IPA` 工作流会分别把 APK / IPA 追加到同一个 GitHub Release，并各自更新自建更新服务器。
- 手动触发 `Android` 工作流（不带 tag）产出到 `ci-latest` 预发布；`deploy_to_server` 默认关闭，且没有签名 Secrets 时只产出 debug 签名测试包。

## 签名（正式包必须配置）

自更新要求**同一个签名密钥**连续签名，否则系统无法覆盖安装。仓库不保存任何密钥；在 GitHub 仓库 Settings → Secrets and variables → Actions 添加：

| Secret | 说明 |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | keystore 文件的 Base64（单行，无换行） |
| `ANDROID_KEYSTORE_PASSWORD` | storePassword |
| `ANDROID_KEY_ALIAS` | key alias |
| `ANDROID_KEY_PASSWORD` | keyPassword |

生成示例（只在本机执行，妥善保管）：

```bash
keytool -genkeypair -v -keystore glassmusic-release.jks -alias glassmusic \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -storepass '<storePassword>' -keypass '<keyPassword>' \
  -dname "CN=Glass Music, OU=Android, O=liudubin, C=CN"

base64 -w0 glassmusic-release.jks    # Windows PowerShell: [Convert]::ToBase64String([IO.File]::ReadAllBytes("glassmusic-release.jks"))
```

- 未配置签名 Secrets 时，tag 构建会**直接失败**（避免发布无法升级的"正式"包）；手动触发仍可产出 `-debug.apk` 用于安装测试。
- `flutter/android/key.properties`、`*.jks` 已被 `.gitignore` 忽略，永远不要提交。

## 更新服务器（android.json）

- App 内置固定地址：`http://8.163.69.242/glassmusic/android.json`（与 iOS 的 `update.json` 分开，互不影响）；失败回退 GitHub Releases（查找 `.apk` 资产）。
- 开发测试可用 `flutter build apk --dart-define=GLASS_ANDROID_UPDATE_URL=http://.../android.json` 覆盖；MVP 不提供用户可改地址的设置。
- 发布脚本：`server/publish_android_update.py`（由 `Android` 工作流调用），会计算 APK 的 SHA-256 与大小并写入 `android.json`。
- `android.json` 示例：

```json
{
  "version": "0.1.11",
  "build": 270,
  "name": "GlassMusicv0.1.11",
  "apk_url": "http://8.163.69.242/glassmusic/GlassMusicAndroid-v0.1.11-270.apk",
  "apk_name": "GlassMusicAndroid-v0.1.11-270.apk",
  "sha256": "…",
  "size": 12345678,
  "min_sdk": 24,
  "notes": "…"
}
```

- 工作流通过 `GLASSMUSIC_SSH_KEY`（与 iOS 共用）上传 APK 与 `android.json` 到 `/var/www/glassmusic/glassmusic/`。
- nginx 需要能正确提供 `.apk`（参考 `server/nginx-glassmusic.conf` 中新增的 `.apk` location）。更新下载后会校验大小与 SHA-256，再调用系统安装器；首次需要在系统设置里允许 Glass Music 安装未知应用。
- 更新流程：启动 / 回前台自动检查（仅 release 构建，启动/回前台有防重复提示）+ 设置页手动检查 → 发现新版本弹窗 → 下载 → 安装。

## 目录与架构

```
lib/
  main.dart                 SharedPreferences / AudioService.init / ProviderContainer 装配
  app.dart                  MaterialApp.router + 主题 / 语言
  core/                     主题、l10n 扩展、设置存储、导航、格式化、l10n 生成文件
  data/
    api/                    网易云 / QQ / 酷狗接口客户端（MVP 子集）+ ApiException
    crypto/                 网易云 weapi / eapi 加密
    models/                 Song / Playlist / TopList / Lyric / UserProfile / AudioQuality
    accounts/               多平台多账号、Cookie 导入、当前账号切换（flutter_secure_storage）
    library/                收藏 / 本地歌单 / 历史 / 听歌时长 / 搜索历史
  features/                 discover / search / collection / library / profile / auth / player / settings
  services/playback/        GlassAudioHandler（audio_service + just_audio）+ Riverpod providers
  services/update/          android.json / GitHub 检查、下载、SHA-256 校验、安装
test/                       单元测试 + Widget 测试（不访问网络）
tool/                       手动 API 冒烟脚本（不参与 CI）
```

- 状态管理：`flutter_riverpod`（Notifier / AsyncNotifier / FutureProvider / StreamProvider，不使用代码生成）。
- 播放：`audio_service`（后台服务 + 通知 / 锁屏控制）+ `just_audio` + `audio_session`；`GlassAudioHandler` 持有队列、模式、倍速、睡眠定时、失败自动跳过与持久化；UI 通过 `playerStateProvider` / `playerPositionProvider` 订阅。进度流与曲目状态分开，迷你播放器不被 5Hz 进度刷屏。
- 听歌时长只统计 `playing && ready` 的墙钟时间（缓冲 / 暂停不计），暂停、停止与后台切换会落盘。
- 倍速在每次加载新音源后重新下发 `setSpeed`，避免恢复播放时被重置。
- 播放失败自动跳过；连续 3 首失败停止并提示（`glass.playback.autoSkipOnFailure`，默认开）。
- 播放队列 / 当前曲目 / 进度 / 播放模式存于与 iOS 相同的 `glass.player.*` 键（JSON 结构对齐，尽量方便未来迁移）。
- 音频地址解析：网易云（weapi 优先，eapi 兜底 + 音质降级）、QQ（vkey + 音质档位链）、酷狗（v5/url → 网页 getdata → trackercdn i/v2）。网易云 / 酷狗搜索直连；QQ 搜索在 musicu 被风控时使用 smartbox + play_single_song 补全，结果数量有限。
- API 解析失败统一抛 `ApiException`，UI 展示可重试错误；网络请求超时 15–30 秒。媒体 / 更新源存在 HTTP 地址，因此 manifest 开启 `usesCleartextTraffic`（对应 iOS 的 ATS 任意加载）。

## 与 iOS 的差异 / 当前限制

- 登录：网易云支持扫码 + 粘贴 Cookie；QQ 支持网页登录（WebView + Android CookieManager 读取 Cookie）+ 粘贴 Cookie；酷狗目前是粘贴 Cookie。网易云网页登录、酷狗扫码 / 网页登录、QQ 扫码在后续版本接入。
- 第三方音源（MusicFree / LX / HTTP 订阅 / 内置音源）尚未接入（P2）；VIP / 版权歌曲在未登录或官方返回试听时无法完整播放。
- 歌曲下载、均衡器、壁纸 / 字体 / 自定义头像、评论、歌手 / 专辑详情页、播放器皮肤与布局自定义、歌词滚动 / 歌词特效、圣诞主题、日志查看器等在 P2/P3。
- QQ 推荐歌单接口在风控时可能返回空；Discover 仍会显示 QQ 榜单。QQ 搜索的结果数量受 smartbox 限制。
- 不包含 Android Auto / Wear / 平板分栏 / 云同步 / 应用商店上架。

## 测试

- `test/netease_crypto_test.dart`：MD5 / AES-CBC / AES-ECB / raw RSA / weapi & eapi 输出形态。
- `test/models_test.dart`：歌词解析、翻译合并、Cookie 解析、QQ / 酷狗歌曲解析、JSON round-trip、稳定哈希。
- `test/app_shell_test.dart`：四标签切换、主题 / 语言 / 音质 / 开关持久化（使用假 API 与假播放器状态，不访问网络）。
- `test/update_service_test.dart`：`android.json` 解析、同版本 build 比较、GitHub Release 回退、双源失败。
- 手动 API 冒烟：`dart run tool/api_smoke.dart`、`tool/collection_smoke.dart`、`tool/qr_debug.dart`（需要外网，不纳入 CI）。

## 计划与对齐进度

见 [docs/parity.md](docs/parity.md)。已完成 P0 骨架与本节 MVP；后续按 P2（第三方音源 / 下载 / 均衡器 / 网页登录 / 个性化）与 P3（播放器皮肤 / 布局 / 完整对齐）迭代。
