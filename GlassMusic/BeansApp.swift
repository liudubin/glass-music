import SwiftUI
import UIKit

@main
struct BeansApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var auth = AuthStore()
    @StateObject private var player = PlayerManager()
    @StateObject private var theme = ThemeStore.shared
    @StateObject private var favorites = FavoritesStore.shared
    /// 免责声明确认状态：未确认前主界面在模糊层下方可见，确认后移除门禁
    @AppStorage("beans.disclaimerAccepted") private var disclaimerAccepted = false
    @AppStorage("beans.language") private var languageRaw = AppLanguage.chinese.rawValue
    /// 自定义启动封面：仅当用户上传过自定义封面时才在启动时额外展示一段时间
    @State private var showLaunchCover = LaunchCoverStore.hasCustomImage

    init() {
        // 闪退检测：优先初始化，检测上次异常退出并安装崩溃捕获
        _ = CrashReporter.shared
        // 主页暂停只应在设置页打开期间生效，避免异常退出后把暂停状态永久写入本地。
        UserDefaults.standard.set(false, forKey: "beans.pauseHomeRendering")
        // 新安装默认开启高刷新率；老用户保留自己手动关闭的选择。
        HighRefreshKeeper.registerDefaults()
        HighRefreshKeeper.shared.configureFromDefaults()
        UserDefaults.standard.register(defaults: [
            "beans.uiStyle": BeansUIStyle.nativeClean.rawValue,
            "beans.coverPlayerStyle": BeansCoverPlayerStyle.classic.rawValue,
            "beans.appleMusic.showVolume": false,
            "beans.homeHideUsername": true,
            "beans.homeHeaderHideSort": true,
            "beans.homeHeaderHideRefresh": true,
            PlatformPreferenceStore.hidePickerKey: true,
            "beans.homeWallpaperBlur": 0.0,
            "beans.haptics.enabled": true,
            "beans.playback.autoResumeLast": false,
            "beans.playback.autoSkipOnFailure": true
        ])
        // UI 测试 / 截图模式：注入本地演示数据（不联网、不登录）
        DemoMode.install()
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .environmentObject(auth)
                    .environmentObject(player)
                    .environmentObject(theme)
                    .environmentObject(favorites)
                // 未确认前展示首次使用引导页（分页引导 + 免责确认）
                if !disclaimerAccepted {
                    OnboardingView { disclaimerAccepted = true }
                }
                // 自定义启动封面（位于最上层，短暂展示后淡出）
                if showLaunchCover {
                    LaunchCoverView()
                        .transition(.opacity)
                        .zIndex(100)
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
                if showLaunchCover {
                    try? await Task.sleep(nanoseconds: 1_100_000_000)
                    withAnimation(.easeOut(duration: 0.35)) {
                        showLaunchCover = false
                    }
                }
            }
            .onChange(of: scenePhase) { phase in
                // 回到前台 / 进入后台时刷新锁屏与灵动岛的正在播放信息
                if phase == .active || phase == .background {
                    player.refreshNowPlaying()
                }
            }
        }
    }
}
