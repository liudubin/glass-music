import SwiftUI
import UIKit

@main
struct GlassApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var auth = AuthStore()
    @StateObject private var player = PlayerManager()
    @StateObject private var theme = ThemeStore.shared
    @StateObject private var favorites = FavoritesStore.shared
    /// 免责声明确认状态：未确认前主界面在模糊层下方可见，确认后移除门禁
    @AppStorage("glass.disclaimerAccepted") private var disclaimerAccepted = false
    @AppStorage("glass.language") private var languageRaw = AppLanguage.chinese.rawValue

    init() {
        // 旧版「Beans」命名的本机数据（UserDefaults / 目录）先迁到「Glass」，再读任何设置
        LegacyMigration.runIfNeeded()
        // 闪退检测：优先初始化，检测上次异常退出并安装崩溃捕获
        _ = CrashReporter.shared
        // 主页暂停只应在设置页打开期间生效，避免异常退出后把暂停状态永久写入本地。
        UserDefaults.standard.set(false, forKey: "glass.pauseHomeRendering")
        UserDefaults.standard.register(defaults: [
            "glass.uiStyle": GlassUIStyle.nativeClean.rawValue,
            "glass.coverPlayerStyle": GlassCoverPlayerStyle.classic.rawValue,
            "glass.appleMusic.showVolume": false,
            "glass.homeHideUsername": true,
            "glass.homeHeaderHideSort": true,
            "glass.homeHeaderHideRefresh": true,
            PlatformPreferenceStore.hidePickerKey: true,
            "glass.homeWallpaperBlur": 0.0,
            "glass.haptics.enabled": true,
            "glass.playback.autoResumeLast": false,
            "glass.playback.autoSkipOnFailure": true
        ])
        // UI 测试 / 截图模式：注入本地演示数据（不联网、不登录）
        DemoMode.install()
    }

    @ViewBuilder
    private var launchView: some View {
        #if DEBUG
        if DemoMode.isEnabled && ProcessInfo.processInfo.arguments.contains("-UITestPlayerSettings") {
            PlayerSettingsTestHost()
        } else {
            RootView()
        }
        #else
        RootView()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                launchView
                    .environmentObject(auth)
                    .environmentObject(player)
                    .environmentObject(theme)
                    .environmentObject(favorites)
                // 未确认前展示首次使用引导页（分页引导 + 免责确认）
                if !disclaimerAccepted {
                    OnboardingView { disclaimerAccepted = true }
                        .environmentObject(theme)
                }
            }
            .environment(\.locale, Locale(identifier: languageRaw))
            .task {
                // 先让系统完成首帧，再恢复仅影响已安装用户的数据与媒体偏好。
                await Task.yield()
                player.restorePersistedPlayMode()
                player.resumePersistedPlaybackIfEnabled()
                FontManager.reinstallIfNeeded()
                theme.restoreWallpapersIfNeeded()
            }
            .onChange(of: scenePhase) { phase in
                switch phase {
                case .active:
                    // 回到前台：恢复音频会话、结束后台任务、刷新锁屏 / 灵动岛；停掉后台保活的无声音频
                    BackgroundKeepAlive.shared.stop()
                    player.appDidBecomeActive()
                case .background:
                    // 进入后台：落盘听歌时长；开启后台播放时保持音频会话与后台执行时间
                    player.appDidEnterBackground()
                    // 后台保活（设置里可选）：没在播放时循环一段无声音频，避免被系统挂起
                    BackgroundKeepAlive.shared.startIfEnabled(isPlaying: player.isPlaying)
                case .inactive:
                    player.persistListeningSeconds()
                @unknown default:
                    break
                }
            }
        }
    }
}
