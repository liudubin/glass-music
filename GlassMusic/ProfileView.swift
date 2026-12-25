import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

struct ProfileView: View {
    @ObservedObject private var avatarStore = ProfileAvatarStore.shared
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var auth: AuthStore
    @EnvironmentObject private var player: PlayerManager
    @AppStorage("glass.themeMode") private var themeModeRaw = GlassThemeMode.system.rawValue
    @AppStorage("glass.uiStyle") private var uiStyleRaw = GlassUIStyle.liquid.rawValue
    @AppStorage("glass.homeHeaderHideSort") private var homeHeaderHideSort = false
    @AppStorage("glass.pauseHomeRendering") private var homeRenderingPaused = false

    @State private var showHistory = false

    /// 统一账号登录面板（网易云 + QQ 音乐整合）
    @State private var showAccountHub = false
    /// 设置页（外观 + 歌词翻译等）
    @State private var showSettings = false
    @State private var showFavoritesSheet = false
    @State private var showAvatarPicker = false
    @State private var avatarRefresh = 0
    @State private var showCustomFontSheet = false
    @State private var showSectionSort = false
    /// 我的界面板块顺序（账号 / 关于，可自定义）
    @State private var profileOrder = SectionOrderStore.load(SectionOrderStore.profileKey, defaults: SectionOrderStore.profileDefaults)
    @State private var didRefreshProfileAccount = false
    @ObservedObject private var qqAuth = QQMusicAuth.shared
    @ObservedObject private var kugouAuth = KugouMusicAuth.shared
    @ObservedObject private var platformPrefs = PlatformPreferenceStore.shared
    @AppStorage("glass.language") private var languageRaw = AppLanguage.chinese.rawValue
    @ObservedObject private var favorites = FavoritesStore.shared

    private var favoritesCount: Int {
        favorites.qqFavoriteSongs.count + favorites.neteaseFavoriteSongs.count
            + favorites.kugouFavoriteSongs.count + favorites.pluginFavoriteSongs.count
    }

    private var themeMode: GlassThemeMode {
        GlassThemeMode(rawValue: themeModeRaw) ?? .system
    }

    private var isNativeClean: Bool {
        GlassUIStyle(rawValue: uiStyleRaw) == .nativeClean
    }

    private var isEnglish: Bool { languageRaw == AppLanguage.english.rawValue }

    private var displayPlatformSummary: String {
        if !isEnglish { return platformPrefs.summaryText }
        return platformPrefs.enabledSearchProviders.map { provider in
            switch provider {
            case .netease: return "NetEase Cloud Music"
            case .qq: return "QQ Music"
            case .kugou: return "Kugou Music"
            }
        }.joined(separator: " / ")
    }

    private var appVersionText: String {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.1.7"
        return "Glass Music · \(ver)"
    }

    /// 登录状态的合并提示（展示各平台真实昵称）
    private var accountStatusLine: String {
        var parts: [String] = []
        if platformPrefs.isEnabled(SearchProvider.netease), auth.isLoggedIn {
            if let nick = auth.user?.nickname, !nick.isEmpty {
                parts.append("网易云音乐 \(nick)")
            } else {
                parts.append("网易云音乐 UID \(auth.user?.uid ?? 0)")
            }
        }
        if platformPrefs.isEnabled(SearchProvider.qq), qqAuth.isLoggedIn {
                parts.append(qqAuth.nickname.isEmpty ? (isEnglish ? "QQ Music Logged In" : "QQ 已登录") : qqAuth.nickname)
        }
        if platformPrefs.isEnabled(SearchProvider.kugou), kugouAuth.isLoggedIn {
                parts.append(kugouAuth.nickname.isEmpty ? (isEnglish ? "Kugou Music Logged In" : "酷狗已登录") : kugouAuth.nickname)
        }
        if parts.isEmpty {
            return isEnglish ? "Sign in to sync \(displayPlatformSummary) playlists" : "登录后可同步 \(platformPrefs.summaryText) 歌单"
        }
        return parts.joined(separator: " · ")
    }

    private var hasVisibleAccountLogin: Bool {
        (platformPrefs.isEnabled(SearchProvider.netease) && auth.isLoggedIn)
            || (platformPrefs.isEnabled(SearchProvider.qq) && qqAuth.isLoggedIn)
            || (platformPrefs.isEnabled(SearchProvider.kugou) && kugouAuth.isLoggedIn)
    }

    /// 顶部：我的 + 主题切换 + 设置
    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                Text("我的")
                    .font(GlassFont.appFont(34, .bold))
                    .foregroundStyle(Color.glassAmber)
                Spacer(minLength: 12)
                HStack(spacing: 10) {
                    Button {
                        GlassHaptics.select()
                        cycleThemeMode()
                    } label: {
                        ThemeModeIcon()
                            .frame(width: 40, height: 40)
                            .background { GlassPane(shape: Circle()) }
                    }
                    .buttonStyle(GlassPressButtonStyle(scale: 0.92))
                    .accessibilityIdentifier("profile-theme-button")

                    Button {
                        GlassHaptics.tap()
                        showSettings = true
                    } label: {
                        GlassIcon(slot: .settings, size: 38)
                            .clipShape(Circle())
                            .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
                    }
                    .buttonStyle(GlassPressButtonStyle(scale: 0.92))
                    .accessibilityIdentifier("profile-settings-button")
                }
            }
            Rectangle()
                .fill(Color.glassLabel.opacity(0.10))
                .frame(height: 1)
        }
        .padding(.top, 8)
    }

    private func cycleThemeMode() {
        let next: GlassThemeMode
        switch themeMode {
        case .system: next = .light
        case .light: next = .dark
        case .dark: next = .system
        }
        themeModeRaw = next.rawValue
        let title: String
        switch next {
        case .system: title = "跟随系统"
        case .light: title = "浅色模式"
        case .dark: title = "深色模式"
        }
        ToastCenter.shared.show("主题：\(title)")
    }

    var body: some View {
        let _ = theme.accent
        ZStack {
            GlassBackdrop(customColor: theme.backgroundSyncAll ? theme.customBackground : nil, snowfall: true)
            TabBarAppearanceConfigurator()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    header
                    profileCard
                    quickEntriesGrid
                    profileVersionFooter
                    profileFooterNote
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 190)
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity)
            }
            .glassScrollIndicatorsHidden()
        }
        .task {
            guard !didRefreshProfileAccount else { return }
            didRefreshProfileAccount = true
            await auth.refreshAccount()
            if qqAuth.isLoggedIn {
                await qqAuth.fetchVIPStatus()
            }
        }
        .sheet(isPresented: $showHistory) {
            HistoryView()
                .environmentObject(player)
                .environmentObject(auth)
                .environmentObject(theme)
        }
        .sheet(isPresented: $showAccountHub) {
            AccountHubSheet()
                .environmentObject(auth)
                .environmentObject(theme)
        }
        .fullScreenCover(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(theme)
                .environmentObject(auth)
                .environmentObject(player)
        }
        .sheet(isPresented: $showFavoritesSheet) {
            ProfileFavoritesSheet()
                .environmentObject(theme)
                .environmentObject(player)
        }
        .sheet(isPresented: $showAvatarPicker) {
            WallpaperPhotoPicker { data in
                if ProfileAvatarStore.save(data: data) {
                    avatarRefresh += 1
                    GlassHaptics.success()
                    ToastCenter.shared.show("头像已更新")
                } else {
                    ToastCenter.shared.show("头像保存失败")
                }
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $showCustomFontSheet) {
            CustomFontSheet()
                .environmentObject(theme)
        }
        .sheet(isPresented: $showSectionSort) {
            SectionOrderSheet(
                title: "我的板块排序",
                sections: SectionOrderStore.profileDefaults,
                order: $profileOrder,
                platformOrder: Binding(
                    get: { platformPrefs.orderedRaw },
                    set: { platformPrefs.orderedRaw = $0 }
                )
            )
                .onDisappear { SectionOrderStore.save(SectionOrderStore.profileKey, profileOrder) }
        }
    }

    /// 资料卡：头像（点击换头像）+ 昵称 / 专属 ID / 账号状态（点击进账号中心）+ 三项统计 + 已登录平台
    private var profileCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                Button {
                    GlassHaptics.tap()
                    showAvatarPicker = true
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        avatarView
                            .frame(width: 72, height: 72)
                            .clipShape(Circle())
                        Image(systemName: "camera.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.glassAmber))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5))
                            .offset(x: 2, y: 2)
                    }
                }
                .buttonStyle(GlassPressButtonStyle(scale: 0.96))
                .accessibilityIdentifier("profile-account-card")
                .accessibilityLabel("更换头像")
                .contextMenu {
                    if ProfileAvatarStore.hasCustomAvatar {
                        Button(role: .destructive) {
                            ProfileAvatarStore.clear()
                            avatarRefresh += 1
                            ToastCenter.shared.show("已恢复账号头像")
                        } label: {
                            Label("恢复账号头像", systemImage: "arrow.counterclockwise")
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        GlassHaptics.tap()
                        showAccountHub = true
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(profileNickname)
                                    .font(GlassFont.appFont(21, .semibold))
                                    .foregroundStyle(auth.isLoggedIn ? Color.glassAmber : Color.glassLabel)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                if auth.isLoggedIn, let badge = auth.user?.vipBadge {
                                    VIPBadgeView(text: badge)
                                }
                            }
                            Text(accountStatusLine)
                                .font(GlassFont.appFont(11.5))
                                .foregroundStyle(Color.glassComment)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profile-account-hub")

                    // 设备 ID（4 位数字，点击复制完整 ID）
                    Button {
                        GlassHaptics.tap()
                        UIPasteboard.general.string = DeviceIdentity.rawID
                        ToastCenter.shared.show("已复制ID")
                    } label: {
                        HStack(spacing: 4) {
                            Text("ID \(DeviceIdentity.displayID)")
                                .font(GlassFont.appFont(10.5, .medium))
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .opacity(0.6)
                        }
                        .foregroundStyle(Color.glassComment)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background { Capsule().fill(Color.glassLabel.opacity(0.07)) }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profile-device-id")
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.glassComment.opacity(0.6))
            }

            Divider().overlay(Color.glassComment.opacity(0.16))

            // 三项统计：听歌时长 / 最近播放 / 音乐收藏
            HStack(spacing: 0) {
                profileStat(value: listeningTimeText, label: "听歌时长", identifier: "profile-stat-time")
                profileStatDivider
                profileStat(value: "\(player.history.count)", unit: "首", label: "最近播放", identifier: "profile-stat-history")
                profileStatDivider
                profileStat(value: "\(favoritesCount)", unit: "首", label: "音乐收藏", identifier: "profile-stat-favorites")
            }

            if (platformPrefs.isEnabled(SearchProvider.qq) && qqAuth.isLoggedIn)
                || (platformPrefs.isEnabled(SearchProvider.kugou) && kugouAuth.isLoggedIn) {
                platformStatusRow
            }
        }
        .padding(18)
        .background {
            GlassPane(shape: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .glassCardShadow(radius: 10, y: 4)
    }

    private func profileStat(value: String, unit: String? = nil, label: String, identifier: String) -> some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(GlassFont.appFont(16, .bold))
                    .foregroundStyle(Color.glassLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let unit {
                    Text(unit)
                        .font(GlassFont.appFont(11, .medium))
                        .foregroundStyle(Color.glassComment)
                }
            }
            Text(label)
                .font(GlassFont.appFont(11))
                .foregroundStyle(Color.glassComment)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private var profileStatDivider: some View {
        Rectangle()
            .fill(Color.glassComment.opacity(0.16))
            .frame(width: 1, height: 26)
    }

    @ViewBuilder
    private var avatarView: some View {
        if let image = ProfileAvatarStore.loadImage() {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else if let url = profileAvatarURL {
            AsyncImage(url: url) { phase in
                if case .success(let image) = phase {
                    image.resizable().scaledToFill()
                } else {
                    avatarPlaceholderImage
                }
            }
        } else {
            avatarPlaceholderImage
        }
    }

    private var avatarPlaceholderImage: some View {
        ZStack {
            Color.glassLabel.opacity(0.08)
            Image(systemName: "person.fill")
                .font(.system(size: 30))
                .foregroundStyle(Color.glassComment)
        }
    }

    private var profileAvatarURL: URL? {
        auth.user?.avatarURL ?? KugouMusicAuth.shared.avatarURL
    }

    private var profileNickname: String {
        if let nick = auth.user?.nickname, !nick.isEmpty { return nick }
        if kugouAuth.isLoggedIn, !kugouAuth.nickname.isEmpty { return kugouAuth.nickname }
        if qqAuth.isLoggedIn, !qqAuth.nickname.isEmpty { return qqAuth.nickname }
        return "点击登录"
    }

    private func copyProfileUID() {
        guard auth.isLoggedIn, let uid = auth.user?.uid else { return }
        UIPasteboard.general.string = String(uid)
        ToastCenter.shared.show("已复制 ID")
        GlassHaptics.success()
    }

    private var listeningTimeText: String {
        let total = max(0, Int(player.totalListeningSeconds))
        let days = total / 86400
        let hours = (total % 86400) / 3600
        let minutes = (total % 3600) / 60
        if isEnglish {
            var parts: [String] = []
            if days > 0 { parts.append("\(days)d") }
            if hours > 0 { parts.append("\(hours)h") }
            parts.append("\(minutes)m")
            return parts.joined(separator: " ")
        }
        if days > 0 { return "\(days) 天 \(hours) 小时 \(minutes) 分钟" }
        if hours > 0 { return "\(hours) 小时 \(minutes) 分钟" }
        return "\(minutes) 分钟"
    }

    /// 快捷入口：2×2 卡片（音乐收藏 / 播放历史 / 自定义字体 / 账号与登录）
    private var quickEntriesGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            quickEntryCard(
                slot: .fav,
                title: "音乐收藏",
                subtitle: favoritesCount > 0 ? "\(favoritesCount) 首" : "还没有收藏",
                identifier: "profile-entry-favorites"
            ) { showFavoritesSheet = true }

            quickEntryCard(
                slot: .history,
                title: "播放历史",
                subtitle: player.history.isEmpty ? "暂无记录" : "\(player.history.count) 首",
                identifier: "profile-entry-history"
            ) { showHistory = true }

            quickEntryCard(
                slot: .font,
                title: "自定义字体",
                subtitle: FontManager.installedFontName == nil ? "默认字体" : "已启用",
                identifier: "profile-entry-font"
            ) { showCustomFontSheet = true }

            quickEntryCard(
                slot: .profile,
                title: "账号与登录",
                subtitle: hasVisibleAccountLogin ? accountStatusLine : "登录 \(platformPrefs.summaryText)",
                identifier: "profile-entry-accounts"
            ) {
                GlassHaptics.tap()
                showAccountHub = true
            }
        }
    }

    private func quickEntryCard(slot: GlassIconSlot, title: String, subtitle: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button {
            GlassHaptics.tap()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    GlassIcon(slot: slot, size: 40)
                        .shadow(color: .black.opacity(0.10), radius: 4, y: 2)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.glassComment.opacity(0.6))
                }
                Spacer(minLength: 4)
                Text(title)
                    .font(GlassFont.appFont(14.5, .semibold))
                    .foregroundStyle(Color.glassLabel)
                    .lineLimit(1)
                Text(subtitle)
                    .font(GlassFont.appFont(11))
                    .foregroundStyle(Color.glassComment)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
            .background {
                GlassPane(shape: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .glassCardShadow(radius: 8, y: 3)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(GlassPressButtonStyle(scale: 0.97))
        .accessibilityIdentifier(identifier)
    }

    private var profileFooterNote: some View {
        VStack(spacing: 4) {
            Text("Glass Music · 仅供学习交流")
                .font(GlassFont.appFont(11))
                .foregroundStyle(Color.glassComment.opacity(0.7))
            Text("接入网易云音乐、QQ 音乐等公开接口")
                .font(GlassFont.appFont(11))
                .foregroundStyle(Color.glassComment.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    /// 每个登录平台单独展示登录成功状态（网易云 / QQ 音乐）
    private var platformStatusRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            if platformPrefs.isEnabled(SearchProvider.netease), auth.isLoggedIn {
                platformChip(imageName: "BrandNetease", name: "网易云音乐", status: auth.user?.nickname ?? "已登录", badge: auth.user?.vipBadge)
            }
            if platformPrefs.isEnabled(SearchProvider.qq), qqAuth.isLoggedIn {
                platformChip(imageName: "BrandQQ", name: "QQ 音乐", status: qqAuth.nickname.isEmpty ? "已登录" : qqAuth.nickname, badge: qqAuth.vipBadge)
            }
            if platformPrefs.isEnabled(SearchProvider.kugou), kugouAuth.isLoggedIn {
                platformChip(imageName: "BrandKugou", name: "酷狗音乐", status: kugouAuth.nickname.isEmpty ? "已登录" : kugouAuth.nickname, badge: kugouAuth.vipBadge)
            }
        }
        .padding(.top, 2)
    }

    private func platformChip(imageName: String, name: String, status: String, badge: String?) -> some View {
        HStack(spacing: 6) {
            Image(imageName)
                .resizable()
                .scaledToFit()
                .frame(width: 16, height: 16)
            Text(name)
                .font(GlassFont.appFont(12, .semibold))
                .foregroundStyle(Color.glassLabel)
            Text(status)
                .font(GlassFont.appFont(11))
                .foregroundStyle(Color.glassComment)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let badge {
                VIPBadgeView(text: badge)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background { GlassSurface(shape: Capsule()) }
    }



    /// 壁纸格子：点击应用为当前背景；使用中的壁纸显示主题色边框+勾选；右上角删除
    private func wallpaperCell(path: String) -> some View {
        let isActive = path == theme.backgroundImagePath
        return ZStack(alignment: .topTrailing) {
            Button {
                GlassHaptics.tap()
                theme.applyWallpaper(at: path)
            } label: {
                Group {
                    if let img = GlassImageFileCache.image(at: path) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Color.glassGlassFill
                    }
                }
                .frame(height: 108)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    if isActive {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(Color.glassAmber)
                            .background { GlassSurface(shape: Circle()) }
                            .padding(5)
                    }
                }
            }
            .buttonStyle(.plain)

            Button {
                GlassHaptics.medium()
                theme.deleteWallpaper(at: path)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.glassComment)
                    .frame(width: 28, height: 28)
                    .background { GlassSurface(shape: Circle()) }
                    .clipShape(Circle())
                    .contentShape(Circle())
                    .padding(6)
            }
            .buttonStyle(.plain)
            .zIndex(2)
        }
    }

    /// 功能宫格：常用功能统一整合排版
    private var profileVersionFooter: some View {
        Text(appVersionText)
            .font(GlassFont.appFont(11))
            .foregroundStyle(Color.glassComment.opacity(0.7))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
    }
}

// MARK: - 统一账号登录面板（网易云 + QQ 音乐整合）

struct AccountHubSheet: View {
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var auth: AuthStore
    @ObservedObject private var qqAuth = QQMusicAuth.shared
    @ObservedObject private var kugouAuth = KugouMusicAuth.shared
    @ObservedObject private var platformPrefs = PlatformPreferenceStore.shared
    @AppStorage("glass.language") private var languageRaw = AppLanguage.chinese.rawValue
    @Environment(\.dismiss) private var dismiss

    @State private var showNeteaseLogin = false
    @State private var showQQLogin = false
    @State private var showKugouLogin = false
    @State private var logoutPrompt: SearchProvider?

    private var isEnglish: Bool { languageRaw == AppLanguage.english.rawValue }
    private var displayPlatformSummary: String {
        if !isEnglish { return platformPrefs.summaryText }
        return platformPrefs.enabledSearchProviders.map { provider in
            switch provider {
            case .netease: return "NetEase Cloud Music"
            case .qq: return "QQ Music"
            case .kugou: return "Kugou Music"
            }
        }.joined(separator: " / ")
    }

    var body: some View {
        GlassNavigationStack {
            ZStack {
                GlassBackdrop(frosted: true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeader(title: "账号")
                        if platformPrefs.isEnabled(SearchProvider.netease) {
                            neteaseCard
                            SavedAccountsSection(platform: .netease)
                                .environmentObject(auth)
                        }
                        if platformPrefs.isEnabled(SearchProvider.qq) {
                            qqCard
                            SavedAccountsSection(platform: .qq)
                                .environmentObject(auth)
                        }
                        if platformPrefs.isEnabled(SearchProvider.kugou) {
                            kugouCard
                            SavedAccountsSection(platform: .kugou)
                                .environmentObject(auth)
                        }
                        Text(isEnglish ? "Sign in to \(displayPlatformSummary) to sync playlists and improve playback availability" : "\(platformPrefs.summaryText) 登录后可同步歌单并提升可播成功率")
                            .font(GlassFont.appFont(11))
                            .foregroundStyle(Color.glassComment)
                            .padding(.horizontal, 4)
                    }
                    .padding(16)
                }
                .glassScrollIndicatorsHidden()

                if let platform = logoutPrompt {
                    Color.black.opacity(0.25)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) {
                                logoutPrompt = nil
                            }
                        }
                        .transition(.opacity)
                        .zIndex(40)

                    logoutPromptCard(platform)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, 150)
                        .padding(.horizontal, 24)
                        .zIndex(50)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
                }
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.9), value: logoutPrompt)
            .navigationTitle("账号登录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showNeteaseLogin) {
            LoginView()
                .environmentObject(auth)
                .environmentObject(theme)
        }
        .sheet(isPresented: $showQQLogin) {
            QQLoginSheet()
                .environmentObject(theme)
        }
        .sheet(isPresented: $showKugouLogin) {
            KugouWebLoginSheet()
                .environmentObject(theme)
        }
    }

    private func logoutPromptTitle(_ platform: SearchProvider) -> String {
        switch platform {
        case .netease: return isEnglish ? "Sign out of NetEase Cloud Music?" : "退出网易云登录？"
        case .qq: return isEnglish ? "Sign out of QQ Music?" : "退出 QQ 音乐？"
        case .kugou: return isEnglish ? "Sign out of Kugou Music?" : "退出酷狗音乐？"
        }
    }

    private func logoutPromptCard(_ platform: SearchProvider) -> some View {
        VStack(spacing: 12) {
            Text(logoutPromptTitle(platform))
                .font(GlassFont.appFont(17, .bold))
                .foregroundStyle(Color.glassLabel)
                .multilineTextAlignment(.center)
            Button {
                GlassHaptics.tap()
                withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) {
                    logoutPrompt = nil
                }
                switch platform {
                case .netease: showNeteaseLogin = true
                case .qq: showQQLogin = true
                case .kugou: showKugouLogin = true
                }
            } label: {
                logoutPromptRow("添加其他账号")
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.97))
            Button(role: .destructive) {
                GlassHaptics.medium()
                performLogout(platform)
                withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) {
                    logoutPrompt = nil
                }
            } label: {
                logoutPromptRow("退出登录", destructive: true)
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.97))
            Button {
                GlassHaptics.tap()
                withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) {
                    logoutPrompt = nil
                }
            } label: {
                logoutPromptRow("取消")
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.97))
        }
        .padding(16)
        .frame(maxWidth: 320)
        .background { GlassPane(shape: RoundedRectangle(cornerRadius: 24, style: .continuous)) }
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
        }
        .glassCardShadow(radius: 18, y: 8)
    }

    private func logoutPromptRow(_ title: String, destructive: Bool = false) -> some View {
        Text(title)
            .font(GlassFont.appFont(15, .semibold))
            .foregroundStyle(destructive ? Color.red : Color.glassLabel)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Capsule().fill(Color.glassLabel.opacity(0.09)))
            .contentShape(Capsule())
    }

    private func performLogout(_ platform: SearchProvider) {
        switch platform {
        case .netease:
            auth.logout()
            WebLoginDataCleaner.clearNetEase()
            ToastCenter.shared.show("已退出网易云账号")
        case .qq:
            qqAuth.logout()
            WebLoginDataCleaner.clearQQMusic()
            ToastCenter.shared.show("已退出 QQ 音乐")
        case .kugou:
            kugouAuth.logout()
            WebLoginDataCleaner.clearKugou()
            ToastCenter.shared.show("已退出酷狗音乐")
        }
    }

    /// 网易云账号卡片
    private var neteaseCard: some View {
        Button {
            GlassHaptics.tap()
            if auth.isLoggedIn { logoutPrompt = .netease } else { showNeteaseLogin = true }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.white.opacity(0.06))
                        .frame(width: 48, height: 48)
                    Image("BrandNetease")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("网易云音乐")
                        .font(GlassFont.appFont(15, .semibold))
                        .foregroundStyle(Color.glassLabel)
                    HStack(spacing: 6) {
                        Group {
                            if auth.isLoggedIn {
                                Text(auth.user?.nickname ?? NSLocalizedString("已登录", comment: ""))
                            } else {
                                Text(LocalizedStringKey("未登录 · 扫码登录同步歌单"))
                            }
                        }
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        if auth.isLoggedIn, let badge = auth.user?.vipBadge {
                            VIPBadgeView(text: badge)
                        }
                    }
                }
                Spacer()
                Text(auth.isLoggedIn ? "退出" : "登录")
                    .font(GlassFont.appFont(13, .medium))
                    .foregroundStyle(auth.isLoggedIn ? Color.red : Color.glassAmber)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background { GlassSurface(shape: Capsule()) }
            }
            .padding(14)
            .background {
                                GlassPane(shape: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassPressButtonStyle(scale: 0.97))
    }

    /// QQ 音乐账号卡片
    private var qqCard: some View {
        Button {
            GlassHaptics.tap()
            if qqAuth.isLoggedIn { logoutPrompt = .qq } else { showQQLogin = true }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.white.opacity(0.06))
                        .frame(width: 48, height: 48)
                    Image("BrandQQ")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("QQ 音乐")
                        .font(GlassFont.appFont(15, .semibold))
                        .foregroundStyle(Color.glassLabel)
                    HStack(spacing: 6) {
                        Group {
                            if qqAuth.isLoggedIn {
                                Text(qqAuth.nickname.isEmpty ? NSLocalizedString("已登录", comment: "") : qqAuth.nickname)
                            } else {
                                Text(LocalizedStringKey("未登录 · 网页 / 扫码 / Cookie 登录"))
                            }
                        }
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        if qqAuth.isLoggedIn, let badge = qqAuth.vipBadge {
                            VIPBadgeView(text: badge)
                        }
                    }
                }
                Spacer()
                Text(qqAuth.isLoggedIn ? "退出" : "登录")
                    .font(GlassFont.appFont(13, .medium))
                    .foregroundStyle(qqAuth.isLoggedIn ? Color.red : Color.glassAmber)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background { GlassSurface(shape: Capsule()) }
            }
            .padding(14)
            .background {
                                GlassPane(shape: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassPressButtonStyle(scale: 0.97))
    }

    private var kugouCard: some View {
        Button {
            GlassHaptics.tap()
            if kugouAuth.isLoggedIn { logoutPrompt = .kugou } else { showKugouLogin = true }
        } label: {
            HStack(spacing: 14) {
                Image("BrandKugou")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .shadow(color: Color(red: 0.08, green: 0.43, blue: 1.0).opacity(0.22), radius: 10, y: 4)
                VStack(alignment: .leading, spacing: 3) {
                    Text("酷狗音乐")
                        .font(GlassFont.appFont(15, .semibold))
                        .foregroundStyle(Color.glassLabel)
                    HStack(spacing: 6) {
                        Group {
                            if kugouAuth.isLoggedIn {
                                Text(kugouAuth.nickname.isEmpty ? NSLocalizedString("已登录", comment: "") : kugouAuth.nickname)
                            } else {
                                Text(LocalizedStringKey("未登录 · App 扫码同步歌单"))
                            }
                        }
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        if kugouAuth.isLoggedIn, let badge = kugouAuth.vipBadge {
                            VIPBadgeView(text: badge)
                        }
                    }
                }
                Spacer()
                Text(kugouAuth.isLoggedIn ? "退出" : "登录")
                    .font(GlassFont.appFont(13, .medium))
                    .foregroundStyle(kugouAuth.isLoggedIn ? Color.red : Color.glassAmber)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background { GlassSurface(shape: Capsule()) }
            }
            .padding(14)
            .background {
                GlassPane(shape: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassPressButtonStyle(scale: 0.97))
    }

}

// MARK: - 设置页（外观 + 歌词翻译，从「我的」右上角齿轮进入）

struct SettingsView: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("glass.themeMode") private var themeModeRaw = GlassThemeMode.system.rawValue
    @AppStorage("glass.language") private var languageRaw = AppLanguage.chinese.rawValue
    @AppStorage("glass.homeWallpaperBlur") private var homeWallpaperBlur = 0.0
    /// 底栏是否显示文字（关闭后只显示图标）
    @AppStorage("glass.tabLabelsVisible") private var tabLabelsVisible = true
    /// 图标风格（底栏 + 「我的」页快捷入口）
    @AppStorage("glass.iconStyle") private var iconStyleRaw = AppIconStyle.ktClay.rawValue
    @AppStorage("glass.legacyTabCornerRadius") private var legacyTabCornerRadius = 32.0
    @AppStorage("glass.legacyTabWidth") private var legacyTabWidth = 356.0
    @AppStorage("glass.legacyTabOffsetX") private var legacyTabOffsetX = 0.0
    @AppStorage("glass.legacyTabOffsetY") private var legacyTabOffsetY = 0.0
    /// 第三方音源播放会员歌成功时提醒，默认开启
    @AppStorage("glass.showThirdPartyVIPNotice") private var showThirdPartyVIPNotice = true
    @AppStorage("glass.showSongVIPBadge") private var showSongVIPBadge = true
    /// 高刷新率请求，默认开启
    @AppStorage("glass.enableHighRefresh") private var enableHighRefresh = true
    @AppStorage("glass.audio.mixothers.v1") private var mixesWithOthers = false
    @AppStorage("glass.audioQuality") private var playbackAudioQualityRaw = GlassAudioQuality.hires.rawValue
    @AppStorage(GlassHaptics.enabledKey) private var hapticsEnabled = true
    /// 圣诞氛围：全屏飘雪（仅四个主页面，弹层不挂）
    @AppStorage(SnowfallPreference.key) private var snowfallEnabled = true
    @AppStorage("glass.playback.autoResumeLast") private var autoResumeLastPlayback = false
    @AppStorage("glass.labelColorHex") private var labelColorHex = ""
    @AppStorage("glass.homeGreetingText") private var homeGreetingText = ""
    @AppStorage("glass.homeGreetingSize") private var homeGreetingSize = 30.0
    @AppStorage("glass.homeGreetingHeight") private var homeGreetingHeight = 0.0
    @AppStorage("glass.homeGreetingColorHex") private var homeGreetingColorHex = ""
    @AppStorage("glass.homeGreetingLine1Size") private var homeGreetingLine1Size = 0.0
    @AppStorage("glass.homeGreetingLine2Size") private var homeGreetingLine2Size = 0.0
    @AppStorage("glass.homeGreetingLine3Size") private var homeGreetingLine3Size = 0.0
    @AppStorage("glass.homeGreetingLine1ColorHex") private var homeGreetingLine1ColorHex = ""
    @AppStorage("glass.homeGreetingLine2ColorHex") private var homeGreetingLine2ColorHex = ""
    @AppStorage("glass.homeGreetingLine3ColorHex") private var homeGreetingLine3ColorHex = ""
    @AppStorage("glass.homeGreetingLine1OffsetY") private var homeGreetingLine1OffsetY = 0.0
    @AppStorage("glass.homeGreetingLine2OffsetY") private var homeGreetingLine2OffsetY = 0.0
    @AppStorage("glass.homeGreetingLine3OffsetY") private var homeGreetingLine3OffsetY = 0.0
    @AppStorage("glass.homeGreetingLine1GradientStartHex") private var homeGreetingLine1GradientStartHex = ""
    @AppStorage("glass.homeGreetingLine2GradientStartHex") private var homeGreetingLine2GradientStartHex = ""
    @AppStorage("glass.homeGreetingLine3GradientStartHex") private var homeGreetingLine3GradientStartHex = ""
    @AppStorage("glass.homeGreetingLine1GradientEndHex") private var homeGreetingLine1GradientEndHex = ""
    @AppStorage("glass.homeGreetingLine2GradientEndHex") private var homeGreetingLine2GradientEndHex = ""
    @AppStorage("glass.homeGreetingLine3GradientEndHex") private var homeGreetingLine3GradientEndHex = ""
    @AppStorage("glass.homeGreetingGlowEnabled") private var homeGreetingGlowEnabled = false
    @AppStorage("glass.homeGreetingGlowIntensity") private var homeGreetingGlowIntensity = 0.45
    @AppStorage("glass.homeGreetingUnderline") private var homeGreetingUnderline = false
    @AppStorage("glass.homeGreetingGradient") private var homeGreetingGradient = false
    @AppStorage("glass.homeGreetingGradientStartHex") private var homeGreetingGradientStartHex = ""
    @AppStorage("glass.homeGreetingGradientEndHex") private var homeGreetingGradientEndHex = ""
    @AppStorage("glass.homeGreetingFont") private var homeGreetingFontName = ""
    @AppStorage("glass.pauseHomeRendering") private var homeRenderingPaused = false
    /// 「液态玻璃实时折射」开关（与 GlassPane / GlassCard 共用同一个键与默认值）
    @AppStorage(GlassLiquidGlassPreference.key) private var liquidGlassEffects = GlassLiquidGlassPreference.defaultValue
    @State private var settingsVisible = false
    @AppStorage("glass.homeHideUsername") private var homeHideUsername = false
    @AppStorage("glass.homeHeaderHideSort") private var homeHeaderHideSort = false
    @AppStorage("glass.homeHeaderHideRefresh") private var homeHeaderHideRefresh = true
    @AppStorage(PlatformPreferenceStore.hidePickerKey) private var hidePlatformPicker = false
    @ObservedObject private var sourceStore = UnblockSourceStore.shared
    @ObservedObject private var equalizer = GlassEqualizer.shared
    @AppStorage(ThirdPartyAudioQuality.storageKey) private var thirdPartyAudioQualityRaw = ThirdPartyAudioQuality.kb320.rawValue
    @ObservedObject private var platformPrefs = PlatformPreferenceStore.shared

    @State private var appearanceExpanded = false
    @State private var platformExpanded = false
    @State private var playbackExpanded = false
    @State private var showWallpaperPicker = false
    @State private var wallpaperAppearanceTarget: GlassWallpaperAppearance = .light
    @State private var showFontImporter = false
    @State private var showGreetingFontImporter = false
    /// 全局字号缩放（0.85 ~ 1.3）
    @AppStorage(GlassFont.scaleKey) private var fontScale = 1.0
    /// DEBUG：显示帧率浮层
    @AppStorage("glass.debugFPS") private var debugFPSOverlay = false
    @State private var backupDoc: BackupDocument?
    @State private var showExportBackup = false
    @State private var showRestorePicker = false
    @State private var pendingRestore: [String: Any]?
    @State private var showRestoreConfirm = false
    @State private var showSourceManager = false
    @State private var showEqualizer = false
    @State private var backupExpanded = false
    @State private var backupIncludeAccounts = false
    @State private var backupIncludeWallpapers = false
    @State private var backupMessage: String?
    /// 日志
    @State private var showLogViewer = false
    @EnvironmentObject private var auth: AuthStore
    @State private var showAccountHubSheet = false
    @State private var settingsQuery = ""
    @State private var wallpaperExpanded = false
    @State private var sourceQualityExpanded = false
    @AppStorage("glass.playback.sourceMode") private var playbackSourceModeRaw = "auto"
    @AppStorage("glass.playback.qualityByNetwork") private var playbackQualityByNetwork = false
    @AppStorage("glass.playback.crossPlatformFallback") private var crossPlatformFallback = true
    @State private var showChangelog = false
    @State private var showDonationSheet = false
    @State private var showSettingsTabOrderSheet = false
    @State private var cacheExpanded = false
    @State private var disclaimerExpanded = false
    @State private var runtimeExpanded = false
    @State private var cacheSizeBytes: Int64 = 0
    @State private var cacheSizeLoading = false
    @State private var cacheSizeGeneration = 0
    @State private var cacheClearing = false
    @State private var cacheClearMessage: String?
    /// 逐类缓存大小（网络 / 详情数据 / 日志 / 临时文件）
    @State private var cacheCategorySizes: [AppCacheManager.Category: AppCacheManager.CategorySize] = [:]
    @State private var cacheClearingCategory: AppCacheManager.Category?

    /// 后台统计总缓存与分类大小
    private func refreshCacheSizes() {
        cacheSizeGeneration += 1
        let generation = cacheSizeGeneration
        cacheSizeLoading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let size = AppCacheManager.totalSize()
            let sizes = AppCacheManager.sizes()
            DispatchQueue.main.async {
                guard generation == cacheSizeGeneration else { return }
                cacheSizeBytes = size
                cacheCategorySizes = sizes
                cacheSizeLoading = false
            }
        }
    }

    /// 清理某一类缓存
    private func clearCacheCategory(_ category: AppCacheManager.Category) {
        guard cacheClearingCategory == nil, !cacheClearing else { return }
        GlassHaptics.medium()
        cacheClearingCategory = category
        cacheClearMessage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let remaining = AppCacheManager.clear(category)
            DispatchQueue.main.async {
                cacheSizeBytes = remaining
                cacheClearingCategory = nil
                cacheClearMessage = "已清理「\(category.rawValue)」，当前缓存 \(AppCacheManager.formatted(remaining))"
                refreshCacheSizes()
                // URLCache 的磁盘统计在 removeAllCachedResponses 后可能短暂滞后，0.6s 后再量一次
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    refreshCacheSizes()
                }
            }
        }
    }
    @State private var checkingUpdate = false
    @State private var showUpdateAlert = false
    @State private var updateAlertTitle = ""
    @State private var updateAlertMessage = ""
    @State private var updateAlertURL: URL?
    @State private var pendingUpdateInfo: UpdateChecker.ReleaseInfo?
    @ObservedObject private var updateCenter = UpdatePromptCenter.shared

    private var themeMode: GlassThemeMode {
        GlassThemeMode(rawValue: themeModeRaw) ?? .system
    }

    private var customSourceCount: Int {
        sourceStore.managementVisibleSources.count
    }

    private var thirdPartyAudioQualityOptions: [ThirdPartyAudioQuality] {
        let options = sourceStore.availableThirdPartyQualities()
        return options.isEmpty ? ThirdPartyAudioQuality.allCases : options
    }

    private var thirdPartyAudioQualitySelection: Binding<ThirdPartyAudioQuality> {
        Binding(
            get: {
                let stored = ThirdPartyAudioQuality(sourceValue: thirdPartyAudioQualityRaw) ?? .kb320
                return thirdPartyAudioQualityOptions.first(where: { $0 == stored }) ?? thirdPartyAudioQualityOptions.first ?? .kb320
            },
            set: { newValue in
                thirdPartyAudioQualityRaw = newValue.rawValue
            }
        )
    }

    private var thirdPartyAudioQualityTitle: String {
        glassLocalized("第三方音源音质", "Third-party source quality")
    }

    private var thirdPartyAudioQualityHint: String {
        glassLocalized("会优先按所选音质解析第三方音源，不可用时会自动降级。", "Third-party sources will try the selected quality first and downgrade automatically when unavailable.")
    }

    private var thirdPartyAudioQualityOptionsSignature: String {
        thirdPartyAudioQualityOptions.map(\.rawValue).joined(separator: ",")
    }

    private func normalizeThirdPartyAudioQualitySelection() {
        let valid = thirdPartyAudioQualityOptions.first(where: { $0.rawValue == thirdPartyAudioQualityRaw }) ?? thirdPartyAudioQualityOptions.first ?? .kb320
        if valid.rawValue != thirdPartyAudioQualityRaw {
            thirdPartyAudioQualityRaw = valid.rawValue
        }
    }

    private var playbackAudioQualitySelection: Binding<GlassAudioQuality> {
        Binding(
            get: { GlassAudioQuality(rawValue: playbackAudioQualityRaw) ?? .hires },
            set: { playbackAudioQualityRaw = $0.rawValue }
        )
    }

    private var playbackQualitySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                Image(systemName: "waveform")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(settingsAccent)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(glassLocalized("播放音质", "Playback quality"))
                        .font(GlassFont.appFont(14, .semibold))
                        .foregroundStyle(Color.glassLabel)
                    Text(glassLocalized("按列表选择，无法使用时会由平台自动降级。", "Choose a quality below; the platform will downgrade automatically when unavailable."))
                        .font(GlassFont.appFont(10))
                        .foregroundStyle(Color.glassComment)
                        .lineLimit(1)
                }
                Spacer()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(GlassAudioQuality.allCases) { quality in
                        let selected = playbackAudioQualitySelection.wrappedValue == quality
                        Button {
                            playbackAudioQualitySelection.wrappedValue = quality
                            GlassHaptics.select()
                        } label: {
                            HStack(spacing: 5) {
                                Text(quality.displayName)
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 9, weight: .bold))
                                }
                            }
                            .font(GlassFont.appFont(12, selected ? .semibold : .medium))
                            .foregroundStyle(selected ? settingsAccent : Color.glassLabel)
                            .padding(.horizontal, 12)
                            .frame(height: 31)
                            .background {
                                Capsule()
                                    .fill(selected ? settingsAccent.opacity(0.14) : Color.glassLabel.opacity(0.055))
                            }
                            .overlay {
                                Capsule()
                                    .strokeBorder(selected ? settingsAccent.opacity(0.42) : Color.glassLabel.opacity(0.08), lineWidth: 0.8)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 1)
            }
        }
    }

    private var homeGreetingLines: [String] {
        let custom = homeGreetingText.trimmingCharacters(in: .whitespacesAndNewlines)
        if custom.isEmpty { return ["自动问候"] }
        return custom.components(separatedBy: .newlines)
    }

    private func greetingLineSizeBinding(_ index: Int) -> Binding<Double> {
        Binding(
            get: {
                switch index {
                case 0: return homeGreetingLine1Size > 0 ? homeGreetingLine1Size : homeGreetingSize
                case 1: return homeGreetingLine2Size > 0 ? homeGreetingLine2Size : homeGreetingSize
                default: return homeGreetingLine3Size > 0 ? homeGreetingLine3Size : homeGreetingSize
                }
            },
            set: { value in
                switch index {
                case 0: homeGreetingLine1Size = value
                case 1: homeGreetingLine2Size = value
                default: homeGreetingLine3Size = value
                }
            }
        )
    }

    private func greetingLineColorBinding(_ index: Int) -> Binding<Color> {
        Binding(
            get: {
                let raw: String
                switch index {
                case 0: raw = homeGreetingLine1ColorHex
                case 1: raw = homeGreetingLine2ColorHex
                default: raw = homeGreetingLine3ColorHex
                }
                return Color(hex: raw) ?? (Color(hex: homeGreetingColorHex) ?? Color.glassLabel)
            },
            set: { color in
                let hex = color.hexString
                switch index {
                case 0: homeGreetingLine1ColorHex = hex
                case 1: homeGreetingLine2ColorHex = hex
                default: homeGreetingLine3ColorHex = hex
                }
            }
        )
    }

    private func greetingLineOffsetBinding(_ index: Int) -> Binding<Double> {
        Binding(
            get: {
                switch index {
                case 0: return homeGreetingLine1OffsetY
                case 1: return homeGreetingLine2OffsetY
                default: return homeGreetingLine3OffsetY
                }
            },
            set: { value in
                switch index {
                case 0: homeGreetingLine1OffsetY = value
                case 1: homeGreetingLine2OffsetY = value
                default: homeGreetingLine3OffsetY = value
                }
            }
        )
    }

    private func greetingLineGradientStartBinding(_ index: Int) -> Binding<Color> {
        Binding(
            get: {
                let raw: String
                switch index {
                case 0: raw = homeGreetingLine1GradientStartHex
                case 1: raw = homeGreetingLine2GradientStartHex
                default: raw = homeGreetingLine3GradientStartHex
                }
                return Color(hex: raw) ?? (Color(hex: homeGreetingGradientStartHex) ?? Color.glassLabel)
            },
            set: { color in
                switch index {
                case 0: homeGreetingLine1GradientStartHex = color.hexString
                case 1: homeGreetingLine2GradientStartHex = color.hexString
                default: homeGreetingLine3GradientStartHex = color.hexString
                }
            }
        )
    }

    private func greetingLineGradientEndBinding(_ index: Int) -> Binding<Color> {
        Binding(
            get: {
                let raw: String
                switch index {
                case 0: raw = homeGreetingLine1GradientEndHex
                case 1: raw = homeGreetingLine2GradientEndHex
                default: raw = homeGreetingLine3GradientEndHex
                }
                return Color(hex: raw) ?? (Color(hex: homeGreetingGradientEndHex) ?? Color.glassLabel)
            },
            set: { color in
                switch index {
                case 0: homeGreetingLine1GradientEndHex = color.hexString
                case 1: homeGreetingLine2GradientEndHex = color.hexString
                default: homeGreetingLine3GradientEndHex = color.hexString
                }
            }
        )
    }

    private func resetGreetingLineStyle(_ index: Int) {
        switch index {
        case 0:
            homeGreetingLine1Size = 0
            homeGreetingLine1ColorHex = ""
            homeGreetingLine1OffsetY = 0
            homeGreetingLine1GradientStartHex = ""
            homeGreetingLine1GradientEndHex = ""
        case 1:
            homeGreetingLine2Size = 0
            homeGreetingLine2ColorHex = ""
            homeGreetingLine2OffsetY = 0
            homeGreetingLine2GradientStartHex = ""
            homeGreetingLine2GradientEndHex = ""
        default:
            homeGreetingLine3Size = 0
            homeGreetingLine3ColorHex = ""
            homeGreetingLine3OffsetY = 0
            homeGreetingLine3GradientStartHex = ""
            homeGreetingLine3GradientEndHex = ""
        }
    }

    private func openFeedbackQQ() {
        let uin = "1293606314"
        let candidates = [
            "mqqwpa://im/chat?chat_type=wpa&uin=\(uin)&version=1&src_type=web",
            "mqq://im/chat?chat_type=wpa&uin=\(uin)"
        ].compactMap(URL.init(string:))
        openFeedbackURL(candidates, index: 0)
    }

    private func openFeedbackURL(_ urls: [URL], index: Int) {
        guard index < urls.count else {
            UIPasteboard.general.string = "1293606314"
            ToastCenter.shared.show("未检测到 QQ，已复制 QQ 号 1293606314，请打开 QQ 搜索添加", duration: 4)
            return
        }
        UIApplication.shared.open(urls[index], options: [:]) { ok in
            DispatchQueue.main.async {
                if !ok { self.openFeedbackURL(urls, index: index + 1) }
            }
        }
    }

    private func runUpdateCheck() {
        guard !checkingUpdate, !updateCenter.isDownloading else { return }
        checkingUpdate = true
        Task {
            let result = await UpdateChecker.checkNow()
            await MainActor.run {
                checkingUpdate = false
                switch result {
                case .update(let info):
                    updateAlertTitle = "发现新版本"
                    updateAlertMessage = "v\(info.version) 已发布，可在 App 内直接下载安装包到本地，再用签名工具安装。"
                    updateAlertURL = nil
                    pendingUpdateInfo = info
                case .upToDate:
                    updateAlertTitle = "已是最新版本"
                    updateAlertMessage = "当前版本 v\(UpdateChecker.currentVersion) 已是最新。"
                    updateAlertURL = nil
                    pendingUpdateInfo = nil
                case .failed(let reason):
                    updateAlertTitle = "检查更新失败"
                    updateAlertMessage = (reason ?? "未知错误") + "\n请检查网络连接后重试。"
                    updateAlertURL = UpdateChecker.releasePageURL
                    pendingUpdateInfo = nil
                }
                showUpdateAlert = true
            }
        }
    }

    /// 下载流程与启动弹窗共用（UpdatePromptCenter）
    private func startUpdateDownload(_ info: UpdateChecker.ReleaseInfo) {
        updateCenter.startDownload(info)
    }

    private var appVersionString: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.1.7"
    }

    private var settingsQueryTrimmed: String {
        settingsQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// 设置页的强调色：默认用中性主文字色（不用琥珀）；设置了自定义强调色时跟随自定义色
    private var settingsAccent: Color {
        theme.customAccent ?? Color.glassLabel
    }

    private var isSearchingSettings: Bool { !settingsQueryTrimmed.isEmpty }

    private func settingsMatches(_ keywords: String...) -> Bool {
        let q = settingsQueryTrimmed
        guard !q.isEmpty else { return true }
        return keywords.contains { $0.lowercased().contains(q) }
    }

    var body: some View {
        let showAccountRow = settingsMatches("账号登录", "账号", "登录", "网易云", "QQ", "酷狗")
        let showPlatformRow = settingsMatches("平台显示", "平台", "显示")
        let showThemeRow = settingsMatches("主题模式", "主题", "界面", "语言", "UI 样式", "样式", "强调色", "主题色", "底栏", "VIP 图标", "飘雪", "圣诞", "下雪", "雪花")
        let showWallpaperRow = settingsMatches("动态壁纸", "壁纸", "背景", "字体", "问候", "文字颜色", "主文字", "注释", "字号", "模糊", "渐变", "逐行", "上传字体")
        let showRefreshRow = settingsMatches("封面高刷新率", "旋转", "刷新率", "自适应", "120", "60", "30", "Hz", "帧率")
        let showTabOrderRow = settingsMatches("标签栏", "tab", "底部", "导航", "排序", "顺序")
        let showSourceRow = settingsMatches("音源与音质", "音源", "音质", "播放来源", "网络", "第三方", "导入音源", "统一音质", "播放失败", "切换平台", "官方", "播放音质", "管理")
        let showPlaybackRow = settingsMatches("播放设置", "触感", "同时播放", "自动播放", "会员歌", "提醒", "恢复上次")
        let showEqualizerRow = settingsMatches("均衡器", "EQ", "音效")
        let showBackupRow = settingsMatches("备份与恢复", "备份", "恢复", "导出", "导入")
        let showChangelogRow = settingsMatches("更新日志", "更新", "日志", "版本")
        let showUpdateRow = settingsMatches("检查更新", "更新")
        let showFeedbackRow = settingsMatches("问题反馈", "反馈", "问题")
        let showDonateRow = settingsMatches("投喂", "赞助", "捐赠", "请作者", "支持")
        let showDiagnosticsRow = settingsMatches("诊断与日志", "诊断", "日志")
        let showCacheRow = settingsMatches("缓存清理", "缓存", "清理", "空间")
        let showDisclaimerRow = settingsMatches("免责声明", "免责", "声明", "版权")
        let showRuntimeRow = settingsMatches("运行环境", "运行", "环境", "设备", "系统", "版本")
        let showFPSRow = settingsMatches("显示帧率浮层", "帧率浮层", "FPS", "调试")
        let showVersionRow = settingsMatches("版本", "关于", "版本号")
        let hasAnyMatch = showAccountRow || showPlatformRow || showThemeRow || showWallpaperRow
            || showRefreshRow || showTabOrderRow || showSourceRow || showPlaybackRow || showEqualizerRow
            || showBackupRow || showChangelogRow || showUpdateRow || showFeedbackRow
            || showDonateRow || showDiagnosticsRow || showCacheRow || showDisclaimerRow || showRuntimeRow
            || showFPSRow || showVersionRow

        ZStack {
            GlassBackdrop(frosted: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {

                    if showAccountRow || showPlatformRow {
                        SettingsGroupCard(title: "账号与平台", icon: "person.2.fill") {
                            if showAccountRow {
                                SettingsActionRow(icon: "person.crop.circle.badge.checkmark", title: "账号登录") {
                                    showAccountHubSheet = true
                                }
                            }
                            if showAccountRow && showPlatformRow {
                                SettingsRowDivider()
                            }
                            if showPlatformRow {
                                SettingsActionRow(icon: "checklist", title: "平台显示", chevron: (platformExpanded || isSearchingSettings) ? .up : .down) {
                                    GlassHaptics.select()
                                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                        platformExpanded.toggle()
                                    }
                                }
                                if platformExpanded || isSearchingSettings {
                                    SettingsRowDivider()
                                    PlatformPreferencePicker()
                                        .padding(.horizontal, 14)
                                        .padding(.bottom, 14)
                                        .transition(.opacity)
                                }
                            }
                        }
                    }

                    if showThemeRow || showWallpaperRow || showRefreshRow || showTabOrderRow {
                        SettingsGroupCard(title: "外观与界面", icon: "paintbrush.fill") {
                            if showThemeRow {
                                SettingsActionRow(icon: "paintpalette.fill", title: "主题模式", chevron: (appearanceExpanded || isSearchingSettings) ? .up : .down) {
                                    GlassHaptics.select()
                                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                        appearanceExpanded.toggle()
                                    }
                                }
                                if appearanceExpanded || isSearchingSettings {
                                    SettingsRowDivider()
                                    themeModePanelContent
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 14)
                                        .transition(.opacity)
                                }
                            }
                            if showThemeRow && (showWallpaperRow || showRefreshRow) {
                                SettingsRowDivider()
                            }
                            if showWallpaperRow {
                                SettingsActionRow(icon: "wand.and.stars", title: "动态壁纸", chevron: (wallpaperExpanded || isSearchingSettings) ? .up : .down) {
                                    GlassHaptics.select()
                                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                        wallpaperExpanded.toggle()
                                    }
                                }
                                if wallpaperExpanded || isSearchingSettings {
                                    SettingsRowDivider()
                                    wallpaperPanelContent
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 14)
                                        .transition(.opacity)
                                }
                            }
                            if showWallpaperRow && showRefreshRow {
                                SettingsRowDivider()
                            }
                            if showRefreshRow {
                                SettingsToggleRow(icon: "speedometer", title: "封面高刷新率", subtitle: "自适应最高 120 帧，关闭后最高 30 帧", isOn: $enableHighRefresh)
                            }
                            if showRefreshRow && showTabOrderRow {
                                SettingsRowDivider()
                            }
                            if showTabOrderRow {
                                SettingsActionRow(icon: "arrow.up.arrow.down", title: "底部标签栏排序", chevron: .right) {
                                    GlassHaptics.tap()
                                    showSettingsTabOrderSheet = true
                                }
                            }
                        }
                    }

                    if showSourceRow || showPlaybackRow || showEqualizerRow {
                        SettingsGroupCard(title: "播放与音效", icon: "waveform") {
                            if showSourceRow {
                                SettingsActionRow(icon: "waveform", title: "音源与音质", subtitle: "统一音质", chevron: (sourceQualityExpanded || isSearchingSettings) ? .up : .down) {
                                    GlassHaptics.select()
                                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                        sourceQualityExpanded.toggle()
                                    }
                                }
                                if sourceQualityExpanded || isSearchingSettings {
                                    SettingsRowDivider()
                                    sourceQualityPanel
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 14)
                                        .transition(.opacity)
                                }
                            }
                            if showSourceRow && (showPlaybackRow || showEqualizerRow) {
                                SettingsRowDivider()
                            }
                            if showPlaybackRow {
                                SettingsActionRow(icon: "play.circle.fill", title: "播放设置", chevron: (playbackExpanded || isSearchingSettings) ? .up : .down) {
                                    GlassHaptics.select()
                                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                        playbackExpanded.toggle()
                                    }
                                }
                                if playbackExpanded || isSearchingSettings {
                                    SettingsRowDivider()
                                    playbackSettingsPanel
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 14)
                                        .transition(.opacity)
                                }
                            }
                            if showPlaybackRow && showEqualizerRow {
                                SettingsRowDivider()
                            }
                            if showEqualizerRow {
                                SettingsActionRow(icon: "slider.horizontal.3", title: "均衡器", trailingText: equalizer.isEnabled ? "已开启" : "已关闭") {
                                    showEqualizer = true
                                }
                            }
                        }
                    }

                    if showBackupRow {
                        SettingsGroupCard(title: "数据管理", icon: "externaldrive.fill") {
                            SettingsActionRow(icon: "externaldrive.fill", title: "备份与恢复", chevron: (backupExpanded || isSearchingSettings) ? .up : .down) {
                                GlassHaptics.select()
                                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                    backupExpanded.toggle()
                                }
                            }
                            if backupExpanded || isSearchingSettings {
                                SettingsRowDivider()
                                backupSettingsPanel
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 14)
                                    .transition(.opacity)
                            }
                        }
                    }

                    if showChangelogRow || showUpdateRow || showFeedbackRow || showDonateRow || showDiagnosticsRow || showCacheRow || showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow {
                        SettingsGroupCard(title: "关于与支持", icon: "info.circle.fill") {
                            if showChangelogRow {
                                SettingsActionRow(icon: "clock.arrow.circlepath", title: "更新日志", trailingText: "v\(appVersionString)") {
                                    showChangelog = true
                                }
                            }
                            if showChangelogRow && (showUpdateRow || showFeedbackRow || showDiagnosticsRow || showCacheRow || showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow) {
                                SettingsRowDivider()
                            }
                            if showUpdateRow {
                                SettingsActionRow(icon: "checkmark.circle.fill", title: updateCenter.isDownloading ? "正在下载更新…" : (checkingUpdate ? "正在检查…" : "检查更新")) {
                                    runUpdateCheck()
                                }
                            }
                            if showUpdateRow && (showFeedbackRow || showDiagnosticsRow || showCacheRow || showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow) {
                                SettingsRowDivider()
                            }
                            if showFeedbackRow {
                                SettingsActionRow(icon: "text.bubble.fill", title: "问题反馈") {
                                    openFeedbackQQ()
                                }
                            }
                            if showFeedbackRow && (showDonateRow || showDiagnosticsRow || showCacheRow || showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow) {
                                SettingsRowDivider()
                            }
                            if showDonateRow {
                                SettingsActionRow(icon: "heart.circle.fill", title: "投喂") {
                                    showDonationSheet = true
                                }
                            }
                            if showDonateRow && (showDiagnosticsRow || showCacheRow || showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow) {
                                SettingsRowDivider()
                            }
                            if showDiagnosticsRow {
                                SettingsActionRow(icon: "stethoscope", title: "诊断与日志") {
                                    showLogViewer = true
                                }
                            }
                            if showDiagnosticsRow && (showCacheRow || showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow) {
                                SettingsRowDivider()
                            }
                            if showCacheRow {
                                SettingsActionRow(icon: "archivebox.fill", title: "缓存清理", trailingText: cacheSizeLoading ? "计算中…" : AppCacheManager.formatted(cacheSizeBytes), chevron: cacheExpanded ? .up : .down) {
                                    GlassHaptics.select()
                                    if !cacheExpanded {
                                        refreshCacheSizes()
                                    }
                                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                        cacheExpanded.toggle()
                                    }
                                }
                                if cacheExpanded || isSearchingSettings {
                                    SettingsRowDivider()
                                    // 分类缓存：每一行显示名称、内存/磁盘占用和单独的清理按钮，底部是「清理全部」+ 刷新
                                    VStack(alignment: .leading, spacing: 0) {
                                        ForEach(Array(AppCacheManager.Category.allCases.enumerated()), id: \.element.id) { index, category in
                                            if index > 0 {
                                                Divider().overlay(Color.glassComment.opacity(0.12))
                                            }
                                            HStack(spacing: 12) {
                                                Image(systemName: category.icon)
                                                    .font(.system(size: 14))
                                                    .foregroundStyle(settingsAccent)
                                                    .frame(width: 24)
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(category.rawValue)
                                                        .font(GlassFont.appFont(13.5, .medium))
                                                        .foregroundStyle(Color.glassLabel)
                                                    Text(category.subtitle)
                                                        .font(GlassFont.appFont(11))
                                                        .foregroundStyle(Color.glassComment)
                                                        .lineLimit(1)
                                                }
                                                Spacer(minLength: 8)
                                                Text(cacheSizeLoading && cacheCategorySizes[category] == nil
                                                     ? "计算中…"
                                                     : (cacheCategorySizes[category]?.text ?? "—"))
                                                    .font(GlassFont.appFont(12, .medium))
                                                    .foregroundStyle(Color.glassComment)
                                                    .lineLimit(1)
                                                Button {
                                                    clearCacheCategory(category)
                                                } label: {
                                                    Image(systemName: "trash")
                                                        .font(.system(size: 14, weight: .semibold))
                                                        .foregroundStyle((cacheCategorySizes[category]?.total ?? 0) > 0 ? settingsAccent : Color.glassComment.opacity(0.4))
                                                        .frame(width: 34, height: 34)
                                                        .contentShape(Rectangle())
                                                }
                                                .buttonStyle(GlassPressButtonStyle(scale: 0.9))
                                                .disabled(cacheClearingCategory != nil || cacheClearing || (cacheCategorySizes[category]?.total ?? 0) == 0)
                                                .opacity(cacheClearingCategory == category ? 0.4 : 1)
                                                .accessibilityIdentifier("cache-clear-\(category.id)")
                                            }
                                            .padding(.vertical, 8)
                                        }
                                        Divider().overlay(Color.glassComment.opacity(0.12))
                                        HStack(spacing: 12) {
                                            Button {
                                                guard !cacheClearing, cacheClearingCategory == nil else { return }
                                                GlassHaptics.medium()
                                                cacheClearing = true
                                                cacheClearMessage = nil
                                                cacheSizeGeneration += 1
                                                DispatchQueue.global(qos: .userInitiated).async {
                                                    let remaining = AppCacheManager.clear()
                                                    DispatchQueue.main.async {
                                                        cacheSizeBytes = remaining
                                                        cacheClearing = false
                                                        cacheClearMessage = "已清理全部缓存，当前缓存 \(AppCacheManager.formatted(remaining))"
                                                        ToastCenter.shared.show("缓存已清理")
                                                        refreshCacheSizes()
                                                    }
                                                }
                                            } label: {
                                                Label(cacheClearing ? "正在清理…" : "清理全部缓存", systemImage: "trash")
                                                    .font(GlassFont.appFont(14, .semibold))
                                                    .foregroundStyle(Color.glassLabel)
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 11)
                                                    .background { GlassPane(shape: RoundedRectangle(cornerRadius: 14, style: .continuous)) }
                                                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            }
                                            .buttonStyle(GlassPressButtonStyle(scale: 0.96))
                                            .disabled(cacheClearing || cacheClearingCategory != nil)
                                            Button {
                                                GlassHaptics.tap()
                                                refreshCacheSizes()
                                            } label: {
                                                Image(systemName: "arrow.clockwise")
                                                    .font(.system(size: 15, weight: .semibold))
                                                    .foregroundStyle(settingsAccent)
                                                    .frame(width: 44, height: 44)
                                                    .background { GlassPane(shape: RoundedRectangle(cornerRadius: 14, style: .continuous)) }
                                                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            }
                                            .buttonStyle(GlassPressButtonStyle(scale: 0.94))
                                            .disabled(cacheSizeLoading)
                                            .accessibilityIdentifier("cache-refresh")
                                        }
                                        .padding(.top, 4)
                                        Text("清理不会删除账号、歌单、本地音乐与自定义壁纸。")
                                            .font(GlassFont.appFont(11.5))
                                            .foregroundStyle(Color.glassComment)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .padding(.top, 2)
                                        if let cacheClearMessage {
                                            Text(cacheClearMessage)
                                                .font(GlassFont.appFont(11.5, .medium))
                                                .foregroundStyle(settingsAccent)
                                        }
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.bottom, 14)
                                    .transition(.opacity)
                                }
                            }
                            if showCacheRow && (showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow) {
                                SettingsRowDivider()
                            }
                            if showDisclaimerRow {
                                SettingsActionRow(icon: "exclamationmark.triangle.fill", title: "免责声明", chevron: disclaimerExpanded ? .up : .down) {
                                    GlassHaptics.select()
                                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                        disclaimerExpanded.toggle()
                                    }
                                }
                                if disclaimerExpanded || isSearchingSettings {
                                    SettingsRowDivider()
                                    DisclaimerText()
                                        .padding(.horizontal, 14)
                                        .padding(.bottom, 14)
                                        .transition(.opacity)
                                }
                            }
                            if showDisclaimerRow && (showRuntimeRow || showFPSRow || showVersionRow) {
                                SettingsRowDivider()
                            }
                            if showRuntimeRow {
                                SettingsActionRow(icon: "iphone", title: "运行环境", chevron: runtimeExpanded ? .up : .down) {
                                    GlassHaptics.select()
                                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                        runtimeExpanded.toggle()
                                    }
                                }
                                if runtimeExpanded || isSearchingSettings {
                                    SettingsRowDivider()
                                    RuntimeEnvironmentRows()
                                        .padding(.horizontal, 14)
                                        .padding(.bottom, 14)
                                        .transition(.opacity)
                                }
                            }
                            #if DEBUG
                            if showFPSRow {
                                if showRuntimeRow || showDisclaimerRow || showCacheRow || showDiagnosticsRow || showDonateRow || showFeedbackRow || showUpdateRow || showChangelogRow || showVersionRow {
                                    SettingsRowDivider()
                                }
                                SettingsToggleRow(icon: "speedometer", title: "显示帧率浮层", subtitle: "右上角显示实时帧率", isOn: $debugFPSOverlay)
                            }
                            #endif
                        }
                    }

                    if isSearchingSettings && !hasAnyMatch {
                        EmptyStateView(icon: "magnifyingglass", text: "没有找到相关设置")
                            .padding(.top, 24)
                    }

                    footerNote
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity)
            }
            .glassScrollIndicatorsHidden()
            .safeAreaInset(edge: .top, spacing: 0) {
                SettingsPinnedHeader(title: "设置", query: $settingsQuery) {
                    dismiss()
                }
            }
        }
        .glassEdgeSwipeDismiss()
        .preferredColorScheme(themeMode.colorScheme)
        .onAppear {
            wallpaperAppearanceTarget = colorScheme == .dark ? .dark : .light
        }
        .sheet(isPresented: $showWallpaperPicker) {
            WallpaperPhotoPicker { data in
                theme.addWallpaper(data, for: wallpaperAppearanceTarget.colorScheme)
                GlassHaptics.success()
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $showFontImporter) {
            FontDocumentPicker { url in
                installFont(from: url)
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $showGreetingFontImporter) {
            FontDocumentPicker { url in
                installGreetingFont(from: url)
            }
            .ignoresSafeArea()
        }
        .fileExporter(
            isPresented: $showExportBackup,
            document: backupDoc,
            contentType: .json,
            defaultFilename: "GlassMusic设置备份-\(Self.backupDateString())"
        ) { result in
            switch result {
            case .success:
                backupMessage = "配置备份已导出"
                ToastCenter.shared.show("配置备份已导出")
            case .failure(let error):
                backupMessage = "导出失败：\(error.localizedDescription)"
                ToastCenter.shared.show("导出失败")
            }
        }
        .sheet(isPresented: $showLogViewer) {
            LogViewerSheet(importedText: nil)
                .environmentObject(theme)
        }
        .sheet(isPresented: $showSourceManager) {
            ThirdPartySourceManagerSheet()
                .environmentObject(theme)
        }
        .sheet(isPresented: $showEqualizer) {
            EqualizerSettingsView()
                .environmentObject(theme)
        }
        .sheet(isPresented: $showAccountHubSheet) {
            AccountHubSheet()
                .environmentObject(auth)
                .environmentObject(theme)
        }
        .sheet(isPresented: $showChangelog) {
            ChangelogSheet()
                .environmentObject(theme)
        }
        .sheet(isPresented: $showDonationSheet) {
            DonationSheet()
                .environmentObject(theme)
        }
        .sheet(isPresented: $showSettingsTabOrderSheet) {
            TabOrderSheet()
                .environmentObject(theme)
        }
        .alert(updateAlertTitle, isPresented: $showUpdateAlert) {
            if let info = pendingUpdateInfo {
                Button("本地下载") { startUpdateDownload(info) }
            }
            if let url = updateAlertURL {
                Button("前往 GitHub") { UIApplication.shared.open(url) }
            }
            Button("好的", role: .cancel) {}
        } message: {
            Text(updateAlertMessage)
        }
        // 下载完成后在设置页内直接弹分享面板（与启动更新弹窗共用下载状态）
        .sheet(item: $updateCenter.downloadedFile, onDismiss: {
            // 分享 / 保存到文件结束后，安装包已无用，自动清掉
            updateCenter.cleanDownloadedFiles()
        }) { item in
            ShareSheet(items: [item.url])
        }
        .fullScreenCover(isPresented: $showRestorePicker) {
            BackupDocumentPicker { url in
                handleBackupImport(url)
            }
            .ignoresSafeArea()
        }
        .confirmationDialog("导入备份将覆盖当前部分设置，是否继续？", isPresented: $showRestoreConfirm, titleVisibility: .visible) {
            Button("恢复", role: .destructive) {
                applyRestore(pendingRestore)
            }
            Button("取消", role: .cancel) {}
        }
        .onAppear {
            // 等弹出动画结束后再暂停主页渲染，避免过渡期间触发大范围重绘
            settingsVisible = true
            cacheSizeGeneration += 1
            let generation = cacheSizeGeneration
            cacheSizeLoading = true
            DispatchQueue.global(qos: .utility).async {
                let size = AppCacheManager.totalSize()
                DispatchQueue.main.async {
                    guard settingsVisible, generation == cacheSizeGeneration else { return }
                    cacheSizeBytes = size
                    cacheSizeLoading = false
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                guard settingsVisible else { return }
                homeRenderingPaused = true
            }
        }
        .onDisappear {
            settingsVisible = false
            homeRenderingPaused = false
        }
    }

    /// 校验扩展名并安装字体（asCopy 返回的 URL 已在沙盒内，可直接读取）
    private func installFont(from url: URL) {
        let ext = url.pathExtension.lowercased()
        guard ["ttf", "otf", "ttc"].contains(ext) else {
            ToastCenter.shared.show("请选择 ttf / otf 字体文件")
            return
        }
        if let name = FontManager.install(from: url) {
            GlassHaptics.success()
            ToastCenter.shared.show("字体已应用：\(name)")
        } else {
            ToastCenter.shared.show("字体安装失败，请使用 ttf / otf 文件")
        }
    }

    private func installGreetingFont(from url: URL) {
        let ext = url.pathExtension.lowercased()
        guard ["ttf", "otf", "ttc"].contains(ext) else {
            ToastCenter.shared.show("请选择 ttf / otf 字体文件")
            return
        }
        if let name = FontManager.installGreeting(from: url) {
            homeGreetingFontName = name
            GlassHaptics.success()
            ToastCenter.shared.show("主页问候字体已应用：\(name)")
        } else {
            ToastCenter.shared.show("主页问候字体安装失败，请使用 ttf / otf 文件")
        }
    }

    private var platformSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                GlassHaptics.select()
                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                    platformExpanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "checklist")
                        .font(.system(size: 14))
                        .foregroundStyle(settingsAccent)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("平台显示")
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                    }
                    Spacer()
                    Image(systemName: platformExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.glassComment.opacity(0.6))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background {
                    GlassPane(shape: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.98))

            if platformExpanded {
                PlatformPreferencePicker()
                    .padding(14)
                    .background {
                        GlassPane(shape: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                    .transition(.opacity)
            }
        }
    }

    /// 外观设置（原「我的」页外观折叠内容）
    private var themeModePanelContent: some View {
        VStack(alignment: .leading, spacing: 14) {

                Picker("主题模式", selection: $themeModeRaw) {
                    ForEach(GlassThemeMode.allCases) { mode in
                        Text(LocalizedStringKey(mode.title)).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                Picker("语言", selection: $languageRaw) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title).tag(language.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .tint(settingsAccent)

                Toggle(isOn: $tabLabelsVisible) {
                    HStack(spacing: 12) {
                        Image(systemName: "rectangle.3.group")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("底栏显示文字")
                                .font(GlassFont.appFont(15))
                                .foregroundStyle(Color.glassLabel)
                        }
                    }
                }
                .toggleStyle(.glassSwitch)
                .tint(settingsAccent)

                Toggle(isOn: $showSongVIPBadge) {
                    HStack(spacing: 12) {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("显示歌曲 VIP 图标")
                                .font(GlassFont.appFont(15))
                                .foregroundStyle(Color.glassLabel)
                        }
                    }
                }
                .toggleStyle(.glassSwitch)
                .tint(settingsAccent)

                // 图标风格：系统符号 / 各套贴纸图标，点一下立即生效
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        Text("图标风格")
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                        Spacer()
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(AppIconStyle.allCases) { style in
                                Button {
                                    GlassHaptics.select()
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        iconStyleRaw = style.rawValue
                                    }
                                } label: {
                                    VStack(spacing: 5) {
                                        IconStylePreview(style: style, size: 46)
                                            .padding(3)
                                            .overlay {
                                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                                    .strokeBorder(
                                                        iconStyleRaw == style.rawValue ? settingsAccent : Color.clear,
                                                        lineWidth: 2
                                                    )
                                            }
                                        Text(style.title)
                                            .font(GlassFont.appFont(10.5, iconStyleRaw == style.rawValue ? .semibold : .regular))
                                            .foregroundStyle(iconStyleRaw == style.rawValue ? settingsAccent : Color.glassComment)
                                            .lineLimit(1)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("icon-style-\(style.rawValue)")
                            }
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 2)
                    }
                }

                Divider().overlay(Color.glassComment.opacity(0.15))

                Divider().overlay(Color.glassComment.opacity(0.15))

                if #unavailable(iOS 26) {
                    legacyTabBarSettings

                    Divider().overlay(Color.glassComment.opacity(0.15))
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "square.stack.3d.up.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        Text("全局 UI 样式")
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                        Spacer()
                    }
                    Picker("全局 UI 样式", selection: Binding(
                        get: { theme.uiStyle },
                        set: { theme.setUIStyle($0) }
                    )) {
                        ForEach(GlassUIStyle.allCases, id: \.self) { style in
                            Text(LocalizedStringKey(style.title)).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if #available(iOS 26, *) {
                    Divider().overlay(Color.glassComment.opacity(0.15))

                    Toggle(isOn: $liquidGlassEffects) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("液态玻璃实时折射")
                                .font(GlassFont.appFont(15))
                                .foregroundStyle(Color.glassLabel)
                            Text("开启：「默认液态 / Apple 简洁」下的卡片、列表与面板使用 Liquid Glass 折射效果；关闭：改用轻量磨砂材质，滑动更流畅")
                                .font(GlassFont.appFont(12))
                                .foregroundStyle(Color.glassComment)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(settingsAccent)
                }

                Divider().overlay(Color.glassComment.opacity(0.15))

                // 预设主题色（9 套 + 圣诞）：之前枚举里有但设置页选不到，只能用取色器自定义
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "paintpalette.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        Text("主题色")
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                        Spacer()
                        Text(theme.customAccentHex == nil ? (theme.accent.isSeasonal ? "圣诞 · 限时" : "预设") : "已自定义")
                            .font(GlassFont.appFont(11.5, .medium))
                            .foregroundStyle(Color.glassComment)
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Color.glassLabel.opacity(0.06), in: Capsule())
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(GlassAccent.allCases) { accent in
                                // 选中态：没设自定义色、且当前就是这个预设
                                let selected = theme.customAccentHex == nil && theme.accent == accent
                                Button {
                                    GlassHaptics.select()
                                    theme.clearCustomAccent()
                                    AccentTheme.set(accent)
                                } label: {
                                    VStack(spacing: 6) {
                                        Circle()
                                            .fill(LinearGradient(colors: accent.gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                            .frame(width: 30, height: 30)
                                            .overlay {
                                                Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1)
                                            }
                                            .overlay {
                                                if selected {
                                                    Circle().strokeBorder(settingsAccent, lineWidth: 2.5).padding(-4)
                                                }
                                            }
                                            .overlay(alignment: .topTrailing) {
                                                if accent.isSeasonal {
                                                    Image(systemName: "sparkle")
                                                        .font(.system(size: 9, weight: .bold))
                                                        .foregroundStyle(accent.highlight)
                                                        .offset(x: 4, y: -4)
                                                }
                                            }
                                        Text(accent.rawValue)
                                                .font(GlassFont.appFont(10.5, selected ? .semibold : .regular))
                                                .foregroundStyle(selected ? Color.glassLabel : Color.glassComment)
                                                .lineLimit(1)
                                    }
                                    .frame(width: 52)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("主题色 \(accent.rawValue)")
                                .accessibilityAddTraits(selected ? [.isSelected] : [])
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Divider().overlay(Color.glassComment.opacity(0.15))

                Toggle(isOn: $snowfallEnabled) {
                    HStack(spacing: 8) {
                        Image(systemName: "snowflake")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("圣诞飘雪")
                                .font(GlassFont.appFont(15))
                                .foregroundStyle(Color.glassLabel)
                            Text("主页、搜索、音乐库、我的 四个页面飘雪；「减弱动态效果」开启时只显示静态薄雪")
                                .font(GlassFont.appFont(11))
                                .foregroundStyle(Color.glassComment)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .toggleStyle(.glassSwitch)
                .tint(settingsAccent)

                Divider().overlay(Color.glassComment.opacity(0.15))

                HStack {
                    Image(systemName: "eyedropper.halffull")
                        .font(.system(size: 14))
                        .foregroundStyle(settingsAccent)
                        .frame(width: 28)
                    Text("自定义强调色")
                        .font(GlassFont.appFont(15))
                        .foregroundStyle(Color.glassLabel)
                    Spacer()
                    ColorPicker("", selection: Binding(
                        get: { theme.customAccent ?? settingsAccent },
                        set: { theme.setCustomAccent($0.hexString) }
                    ))
                    .labelsHidden()
                }
                HStack(spacing: 12) {
                    Button {
                        theme.clearCustomAccent()
                        GlassHaptics.select()
                    } label: {
                        Text("恢复预设")
                            .font(GlassFont.appFont(13, .medium))
                            .foregroundStyle(settingsAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background { GlassSurface(shape: Capsule()) }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                            Text(LocalizedStringKey(theme.customAccentHex == nil ? "使用预设主题" : "已自定义"))
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                }

                    Divider().overlay(Color.glassComment.opacity(0.15))
        }
    }

    private var wallpaperPanelContent: some View {
        VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Image(systemName: "photo.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        Text(glassLocalized("主页背景色", "Home Background Color"))
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                        Spacer()
                    }
                    Picker(glassLocalized("背景模式", "Background Mode"), selection: $wallpaperAppearanceTarget) {
                        ForEach(GlassWallpaperAppearance.allCases) { appearance in
                            Text(appearance.title).tag(appearance)
                        }
                    }
                    .pickerStyle(.segmented)
                    .tint(settingsAccent)
                    HStack {
                        Image(systemName: "circle.lefthalf.filled")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        Text(glassLocalized("背景颜色", "Background Color"))
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                        Spacer()
                        ColorPicker("", selection: Binding(
                            get: { theme.customBackground(for: wallpaperAppearanceTarget.colorScheme) ?? Color.glassBackground },
                            set: { theme.setBackground($0.hexString, for: wallpaperAppearanceTarget.colorScheme) }
                        ))
                        .labelsHidden()
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        Button {
                            showWallpaperPicker = true
                        } label: {
                            HStack(spacing: 8) {
                                Text("上传壁纸（可多张）")
                                    .font(GlassFont.appFont(15))
                                    .foregroundStyle(Color.glassLabel)
                                Spacer()
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 22))
                                    .foregroundStyle(settingsAccent)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    // 壁纸库：所有已上传壁纸，点击即应用为当前背景
                    if !theme.wallpaperPaths.isEmpty {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                            ForEach(theme.wallpaperPaths, id: \.self) { path in
                                wallpaperCell(path: path, appearance: wallpaperAppearanceTarget)
                            }
                        }
                    } else {
                        HStack(spacing: 12) {
                            Image(systemName: "photo.stack")
                                .font(.system(size: 13))
                                .foregroundStyle(Color.glassComment)
                            Text("还没有壁纸，上传后会显示在这里")
                                .font(GlassFont.appFont(12))
                                .foregroundStyle(Color.glassComment)
                            Spacer()
                        }
                    }
                    HStack(spacing: 12) {
                        if theme.customBackgroundImage(for: wallpaperAppearanceTarget.colorScheme) != nil {
                            Button {
                                theme.clearBackgroundImage(for: wallpaperAppearanceTarget.colorScheme)
                                GlassHaptics.select()
                            } label: {
                                Text("清除当前背景")
                                    .font(GlassFont.appFont(13, .medium))
                                    .foregroundStyle(.red)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background { GlassSurface(shape: Capsule()) }
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                            Text(LocalizedStringKey(theme.customBackgroundImage(for: wallpaperAppearanceTarget.colorScheme) == nil ? "当前：默认背景" : "当前：已应用壁纸"))
                            .font(GlassFont.appFont(12))
                            .foregroundStyle(Color.glassComment)
                    }
                Toggle(isOn: Binding(
                    get: { theme.backgroundSyncAll },
                    set: { theme.setBackgroundSyncAll($0) }
                )) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(settingsAccent)
                        Text(LocalizedStringKey("同步到搜索 / 音乐库 / 我的"))
                            .font(GlassFont.appFont(13))
                            .foregroundStyle(Color.glassLabel)
                    }
                }
                .toggleStyle(.glassSwitch)
                .tint(settingsAccent)

                Divider().overlay(Color.glassComment.opacity(0.15))

                HStack {
                    Button {
                        theme.setBackground("")
                        GlassHaptics.select()
                    } label: {
                        Text("恢复默认背景")
                            .font(GlassFont.appFont(13, .medium))
                            .foregroundStyle(settingsAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                        .background { GlassSurface(shape: Capsule()) }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }

                Divider().overlay(Color.glassComment.opacity(0.15))

                HStack {
                    Image(systemName: "text.quote")
                        .font(.system(size: 14))
                        .foregroundStyle(settingsAccent)
                        .frame(width: 28)
                    Text("注释文字颜色")
                        .font(GlassFont.appFont(15))
                        .foregroundStyle(Color.glassLabel)
                    Spacer()
                    ColorPicker("", selection: Binding(
                        get: {
                            if let raw = UserDefaults.standard.string(forKey: "glass.commentColorHex"),
                               let c = Color(hex: raw) { return c }
                            return Color.glassComment
                        },
                        set: { UserDefaults.standard.set($0.hexString, forKey: "glass.commentColorHex") }
                    ))
                    .labelsHidden()
                }
                HStack(spacing: 12) {
                    Button {
                        UserDefaults.standard.removeObject(forKey: "glass.commentColorHex")
                        GlassHaptics.select()
                    } label: {
                        Text("恢复默认")
                            .font(GlassFont.appFont(13, .medium))
                            .foregroundStyle(settingsAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                        .background { GlassSurface(shape: Capsule()) }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text(LocalizedStringKey("全 App 说明文字颜色"))
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                }

                Divider().overlay(Color.glassComment.opacity(0.15))

                HStack {
                    Image(systemName: "house.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(settingsAccent)
                        .frame(width: 28)
                    Text("主文字颜色")
                        .font(GlassFont.appFont(15))
                        .foregroundStyle(Color.glassLabel)
                    Spacer()
                    ColorPicker("", selection: Binding(
                        get: {
                            if let c = Color(hex: labelColorHex) { return c }
                            return Color.glassLabel
                        },
                        set: {
                            labelColorHex = $0.hexString
                            theme.objectWillChange.send()
                        }
                    ), supportsOpacity: false)
                    .labelsHidden()
                }
                HStack(spacing: 12) {
                    Button {
                        labelColorHex = ""
                        theme.objectWillChange.send()
                        GlassHaptics.select()
                    } label: {
                        Text("恢复默认")
                            .font(GlassFont.appFont(13, .medium))
                            .foregroundStyle(settingsAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                        .background { GlassSurface(shape: Capsule()) }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text(LocalizedStringKey("全 App 主文字颜色"))
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                }

                Divider().overlay(Color.glassComment.opacity(0.15))

                // Greeting customization was removed; retain only wallpaper controls below.
                if false {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "text.badge.star")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        Text("主页问候文字")
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                        Spacer()
                        ColorPicker("", selection: Binding(
                            get: { Color(hex: homeGreetingColorHex) ?? Color.glassLabel },
                            set: { homeGreetingColorHex = $0.hexString }
                        ), supportsOpacity: false)
                        .labelsHidden()
                    }

                    HStack {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        Text("主页壁纸模糊度")
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                        Spacer()
                        Text("\(Int(homeWallpaperBlur))")
                            .font(GlassFont.appFont(12))
                            .foregroundStyle(Color.glassComment)
                    }
                    Slider(value: $homeWallpaperBlur, in: 0...30, step: 1)
                        .tint(settingsAccent)
                    TextEditor(text: $homeGreetingText)
                        .font(GlassFont.appFont(15))
                        .frame(minHeight: 88, maxHeight: 180)
                        .padding(6)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay {
                            if homeGreetingText.isEmpty {
                                Text(LocalizedStringKey("留空自动显示早上好/下午好/晚上好"))
                                    .font(GlassFont.appFont(13))
                                    .foregroundStyle(Color.glassComment.opacity(0.8))
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 14)
                                    .allowsHitTesting(false)
                            }
                        }
                    VStack(spacing: 8) {
                        HStack {
                            Text("文字大小")
                            Spacer()
                            Text("\(Int(homeGreetingSize))")
                                .foregroundStyle(Color.glassComment)
                        }
                        Slider(value: $homeGreetingSize, in: 20...64, step: 1)
                        HStack {
                            Text("标题区高度")
                            Spacer()
                            Text(homeGreetingHeight <= 0 ? "自动" : "\(Int(homeGreetingHeight))")
                                .foregroundStyle(Color.glassComment)
                        }
                        Slider(value: $homeGreetingHeight, in: 0...260, step: 1)
                    }
                    .font(GlassFont.appFont(12))
                    .foregroundStyle(Color.glassLabel)
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("开启文字背景发光", isOn: $homeGreetingGlowEnabled)
                        HStack {
                            Text("发光强度")
                            Spacer()
                            Text("\(Int(homeGreetingGlowIntensity * 100))%")
                                .foregroundStyle(Color.glassComment)
                        }
                        Slider(value: $homeGreetingGlowIntensity, in: 0...2, step: 0.01)
                            .tint(settingsAccent)
                            .disabled(!homeGreetingGlowEnabled)
                    }
                    .font(GlassFont.appFont(12))
                    .foregroundStyle(Color.glassLabel)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: "textformat")
                                .foregroundStyle(settingsAccent)
                            Text("问候语专属字体")
                            Spacer()
                            Text(LocalizedStringKey(homeGreetingFontName.isEmpty ? "跟随全局" : "已设置"))
                                .foregroundStyle(Color.glassComment)
                        }
                        HStack(spacing: 10) {
                            Button {
                                showGreetingFontImporter = true
                            } label: {
                                Label("选择字体", systemImage: "text.badge.plus")
                            }
                            .buttonStyle(.bordered)
                            .tint(settingsAccent)
                            if !homeGreetingFontName.isEmpty {
                                Button("清除专属字体") {
                                    FontManager.clearGreeting()
                                    homeGreetingFontName = ""
                                    GlassHaptics.select()
                                }
                                .buttonStyle(.bordered)
                                .tint(Color.glassComment)
                            }
                        }
                        Text("仅主页问候语使用该字体；清除后跟随全局字体，没有全局字体时使用系统字体。")
                            .font(GlassFont.appFont(11))
                            .foregroundStyle(Color.glassComment)
                    }
                    .font(GlassFont.appFont(12))
                    .foregroundStyle(Color.glassLabel)
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("显示底部横线", isOn: $homeGreetingUnderline)
                        Toggle("开启上下渐变字", isOn: $homeGreetingGradient)
                        if homeGreetingGradient {
                            ColorPicker("渐变起始颜色", selection: Binding(
                                get: { Color(hex: homeGreetingGradientStartHex) ?? (Color(hex: homeGreetingColorHex) ?? Color.glassLabel) },
                                set: { homeGreetingGradientStartHex = $0.hexString }
                            ), supportsOpacity: false)
                            ColorPicker("渐变结束颜色", selection: Binding(
                                get: { Color(hex: homeGreetingGradientEndHex) ?? (Color(hex: homeGreetingColorHex) ?? Color.glassLabel) },
                                set: { homeGreetingGradientEndHex = $0.hexString }
                            ), supportsOpacity: false)
                        }
                    }
                    .font(GlassFont.appFont(12))
                    .foregroundStyle(Color.glassLabel)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("逐行调节")
                            .font(GlassFont.appFont(13, .semibold))
                            .foregroundStyle(Color.glassLabel)
                        ForEach(Array(homeGreetingLines.prefix(3).enumerated()), id: \.offset) { index, line in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack {
                                    Text(String(format: NSLocalizedString("第%d行", comment: ""), index + 1))
                                        .font(GlassFont.appFont(12, .semibold))
                                    Text(line.isEmpty ? "空行" : line)
                                        .font(GlassFont.appFont(11))
                                        .foregroundStyle(Color.glassComment)
                                        .lineLimit(1)
                                    Spacer()
                                    Button("跟随全局") {
                                        resetGreetingLineStyle(index)
                                    }
                                    .font(GlassFont.appFont(11, .medium))
                                    .foregroundStyle(settingsAccent)
                                    .buttonStyle(.plain)
                                }
                                HStack {
                                    Text("字号")
                                    Spacer()
                                    Text("\(Int(greetingLineSizeBinding(index).wrappedValue))")
                                        .foregroundStyle(Color.glassComment)
                                }
                                Slider(value: greetingLineSizeBinding(index), in: 12...80, step: 1)
                                    .tint(settingsAccent)
                                HStack(spacing: 12) {
                                    ColorPicker("颜色", selection: greetingLineColorBinding(index), supportsOpacity: false)
                                    Spacer()
                                    Text("上下偏移 \(Int(greetingLineOffsetBinding(index).wrappedValue))")
                                        .foregroundStyle(Color.glassComment)
                                }
                                Slider(value: greetingLineOffsetBinding(index), in: -80...80, step: 1)
                                    .tint(settingsAccent)
                                if homeGreetingGradient {
                                    HStack(spacing: 12) {
                                        ColorPicker("渐变起始", selection: greetingLineGradientStartBinding(index), supportsOpacity: false)
                                        Spacer()
                                        ColorPicker("渐变结束", selection: greetingLineGradientEndBinding(index), supportsOpacity: false)
                                    }
                                }
                            }
                            .padding(10)
                            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .font(GlassFont.appFont(12))
                    .foregroundStyle(Color.glassLabel)
                }

                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("主页壁纸模糊度")
                        Spacer()
                        Text("\(Int(homeWallpaperBlur))")
                            .foregroundStyle(Color.glassComment)
                    }
                    .font(GlassFont.appFont(12))
                    Slider(value: $homeWallpaperBlur, in: 0...30, step: 1)
                        .tint(settingsAccent)
                }

                Divider().overlay(Color.glassComment.opacity(0.15))

                Toggle("隐藏主页用户名", isOn: $homeHideUsername)
                    .font(GlassFont.appFont(13))
                Toggle("隐藏所有界面排序按钮", isOn: $homeHeaderHideSort)
                    .font(GlassFont.appFont(13))
                Toggle("隐藏顶部平台列表", isOn: $hidePlatformPicker)
                    .font(GlassFont.appFont(13))
                Toggle("隐藏主页刷新按钮", isOn: $homeHeaderHideRefresh)
                    .font(GlassFont.appFont(13))

                HStack {
                    Image(systemName: "textformat")
                        .font(.system(size: 14))
                        .foregroundStyle(settingsAccent)
                        .frame(width: 28)
                    Text("全局字体")
                        .font(GlassFont.appFont(15))
                        .foregroundStyle(Color.glassLabel)
                    Spacer()
                    Text(FontManager.installedFontName ?? "系统默认")
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                }
                HStack(spacing: 12) {
                    Button {
                        showFontImporter = true
                    } label: {
                        Text("上传字体")
                            .font(GlassFont.appFont(13, .medium))
                            .foregroundStyle(settingsAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                    .background { GlassSurface(shape: Capsule()) }
                    }
                    .buttonStyle(.plain)
                    Button {
                        FontManager.clear()
                        GlassHaptics.select()
                        ToastCenter.shared.show("已恢复系统默认字体")
                    } label: {
                        Text("恢复默认字体")
                            .font(GlassFont.appFont(13, .medium))
                            .foregroundStyle(settingsAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                    .background { GlassSurface(shape: Capsule()) }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }

                // 全局字号缩放
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "textformat.size")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        Text("字号")
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                        Spacer()
                        Text(String(format: "%.0f%%", GlassFont.scale * 100))
                            .font(GlassFont.appFont(12))
                            .monospacedDigit()
                            .foregroundStyle(Color.glassComment)
                    }
                    Slider(value: $fontScale, in: 0.85...1.3, step: 0.05)
                        .tint(settingsAccent)
                        .accessibilityIdentifier("font-scale-slider")
                    Text("示例：液态玻璃里的音乐 Glass Music 123")
                        .font(GlassFont.appFont(13))
                        .foregroundStyle(Color.glassComment)
                }
                    }
    }

    /// 播放与歌词设置。
    private var equalizerSection: some View {
        Button {
            GlassHaptics.select()
            showEqualizer = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(settingsAccent)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(glassLocalized("均衡器", "Equalizer"))
                        .font(GlassFont.appFont(15))
                        .foregroundStyle(Color.glassLabel)
                    Text(glassLocalized("调节低音、人声与高音", "Adjust bass, vocals, and treble"))
                        .font(GlassFont.appFont(11))
                        .foregroundStyle(Color.glassComment)
                }
                Spacer()
                Text(equalizer.isEnabled ? glassLocalized("已开启", "On") : glassLocalized("已关闭", "Off"))
                    .font(GlassFont.appFont(12, .medium))
                    .foregroundStyle(equalizer.isEnabled ? settingsAccent : Color.glassComment)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.glassComment.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background {
                GlassPane(shape: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassPressButtonStyle(scale: 0.98))
    }

    private var playbackSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                GlassHaptics.select()
                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                    playbackExpanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(settingsAccent)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("播放设置")
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                    }
                    Spacer()
                    Image(systemName: playbackExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.glassComment.opacity(0.6))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background {
                    GlassPane(shape: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.98))

            if playbackExpanded {
            VStack(spacing: 14) {
                Toggle(isOn: $mixesWithOthers) {
                    HStack(spacing: 12) {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("与其他音频同时播放")
                                .font(GlassFont.appFont(15))
                                .foregroundStyle(Color.glassLabel)
                            Text("开启后不抢占其他 App 的声音；若对方也在出声，灵动岛 / 锁屏会显示对方，点它跳到对方")
                                .font(GlassFont.appFont(11))
                                .foregroundStyle(Color.glassComment)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .toggleStyle(.glassSwitch)
                .tint(settingsAccent)
                .onChange(of: mixesWithOthers) { value in
                    PlayerManager.applyAudioMixPreference(value)
                }

                Divider().overlay(Color.glassComment.opacity(0.15))

                SettingsToggleRow(icon: "speedometer", title: "封面高刷新率", subtitle: "自适应最高 120 帧，关闭后最高 30 帧", isOn: $enableHighRefresh)

                Divider().overlay(Color.glassComment.opacity(0.15))

                Toggle(isOn: $autoResumeLastPlayback) {
                    HStack(spacing: 12) {
                        Image(systemName: "play.square.stack.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(glassLocalized("启动时自动播放上次歌曲", "Auto-play the last song on launch"))
                                .font(GlassFont.appFont(15))
                                .foregroundStyle(Color.glassLabel)
                            Text(glassLocalized("打开软件后自动恢复上次未播放完的歌曲", "Automatically resume the last unfinished song when the app starts."))
                                .font(GlassFont.appFont(11))
                                .foregroundStyle(Color.glassComment)
                        }
                    }
                }
                .toggleStyle(.glassSwitch)
                .tint(settingsAccent)

                Divider().overlay(Color.glassComment.opacity(0.15))

                playbackQualitySection

                Divider().overlay(Color.glassComment.opacity(0.15))

                Toggle(isOn: $hapticsEnabled) {
                    HStack(spacing: 12) {
                        Image(systemName: "iphone.radiowaves.left.and.right")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        Text(glassLocalized("触感反馈", "Haptic Feedback"))
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                    }
                }
                .toggleStyle(.glassSwitch)
                .tint(settingsAccent)

                Divider().overlay(Color.glassComment.opacity(0.15))

                Toggle(isOn: $showThirdPartyVIPNotice) {
                    HStack(spacing: 12) {
                        Image(systemName: "bell.badge.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(glassLocalized("第三方播放会员歌提醒", "VIP song notice for third-party playback"))
                                .font(GlassFont.appFont(15))
                                .foregroundStyle(Color.glassLabel)
                        }
                    }
                }
                .toggleStyle(.glassSwitch)
                .tint(settingsAccent)

                HStack(spacing: 10) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(settingsAccent)
                    Text(glassLocalized("第三方音源", "Third-party Sources"))
                        .font(GlassFont.appFont(13, .semibold))
                        .foregroundStyle(Color.glassLabel)
                    Spacer()
                    Text(glassLocalized("\(customSourceCount) 个", "\(customSourceCount) sources"))
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                }

                Button {
                    showSourceManager = true
                    GlassHaptics.tap()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.pencil")
                        Text(glassLocalized("管理 / 导入音源", "Manage / Import Sources"))
                    }
                    .font(GlassFont.appFont(13, .semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.black, in: Capsule())
                }
                .buttonStyle(GlassPressButtonStyle(scale: 0.97))

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(settingsAccent)
                            .frame(width: 28)
                        Text(thirdPartyAudioQualityTitle)
                            .font(GlassFont.appFont(13, .semibold))
                            .foregroundStyle(Color.glassLabel)
                        Spacer()
                        Text(thirdPartyAudioQualitySelection.wrappedValue.displayName)
                            .font(GlassFont.appFont(12))
                            .foregroundStyle(Color.glassComment)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(thirdPartyAudioQualityOptions) { quality in
                                let selected = thirdPartyAudioQualitySelection.wrappedValue == quality
                                Button {
                                    thirdPartyAudioQualitySelection.wrappedValue = quality
                                    GlassHaptics.select()
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(quality.displayName)
                                        if selected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 9, weight: .bold))
                                        }
                                    }
                                    .font(GlassFont.appFont(12, selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? settingsAccent : Color.glassLabel)
                                    .padding(.horizontal, 12)
                                    .frame(height: 31)
                                    .background {
                                        Capsule()
                                            .fill(selected ? settingsAccent.opacity(0.14) : Color.glassLabel.opacity(0.055))
                                    }
                                    .overlay {
                                        Capsule()
                                            .strokeBorder(selected ? settingsAccent.opacity(0.42) : Color.glassLabel.opacity(0.08), lineWidth: 0.8)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 1)
                    }
                    Text(thirdPartyAudioQualityHint)
                        .font(GlassFont.appFont(11))
                        .foregroundStyle(Color.glassComment)
                }

            }
            .padding(16)
            .background {
                                GlassPane(shape: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .glassCardShadow(radius: 9, y: 3)
            .transition(.opacity)
            .task(id: thirdPartyAudioQualityOptionsSignature) {
                normalizeThirdPartyAudioQualitySelection()
            }
            }
        }
    }

    private var backupSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                GlassHaptics.select()
                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                    backupExpanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "externaldrive.fill")
                        .foregroundStyle(settingsAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("备份与恢复")
                            .font(GlassFont.appFont(15))
                            .foregroundStyle(Color.glassLabel)
                    }
                    Spacer()
                    Image(systemName: backupExpanded ? "chevron.up" : "chevron.down")
                        .foregroundStyle(Color.glassComment)
                }
                .padding(14)
                .background {
                    GlassPane(shape: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
            .buttonStyle(.plain)

            if backupExpanded {
            VStack(spacing: 10) {
                Toggle("备份登录信息", isOn: $backupIncludeAccounts)
                    .tint(settingsAccent)
                    .font(GlassFont.appFont(13))
                Divider().opacity(0.35)
                Toggle("备份壁纸图片", isOn: $backupIncludeWallpapers)
                    .tint(settingsAccent)
                    .font(GlassFont.appFont(13))
                Divider().opacity(0.35)
                Text("默认不带账号登录信息；关闭壁纸后只备份普通设置，不写入壁纸图片数据")
                    .font(GlassFont.appFont(11))
                    .foregroundStyle(Color.glassComment)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .background {
                GlassPane(shape: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            HStack(spacing: 10) {
                backupActionButton(icon: "square.and.arrow.up", title: "导出备份") {
                    GlassHaptics.tap()
                    exportBackup(includeAccounts: backupIncludeAccounts, includeWallpapers: backupIncludeWallpapers)
                }
                backupActionButton(icon: "square.and.arrow.down", title: "导入恢复") {
                    GlassHaptics.tap()
                    showRestorePicker = true
                }
            }
            if let backupMessage {
                Text(backupMessage)
                    .font(GlassFont.appFont(11))
                    .foregroundStyle(Color.glassComment)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            }
        }
    }

    private func backupActionButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(LocalizedStringKey(title))
            }
            .font(GlassFont.appFont(14, .semibold))
            .foregroundStyle(Color.glassLabel)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background {
                GlassPane(shape: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .buttonStyle(GlassPressButtonStyle(scale: 0.95))
    }

    private static func isAccountBackupKey(_ key: String) -> Bool {
        key == "glass.user"
            || key.hasPrefix("glass.netease.")
            || key.hasPrefix("glass.qqmusic.")
            || key.hasPrefix("glass.kugou.")
    }

    private static func isPrivacyBackupKey(_ key: String) -> Bool {
        key.hasPrefix("glass.search.")
            || key.hasPrefix("glass.log")
            || key.hasPrefix("glass.crash")
            || key == "glass.thirdPartyAPIKeys"
            || key == "glass.launchInProgress"
            || key == "glass.wallpapers.deleted"
    }

    private static func isWallpaperBackupKey(_ key: String) -> Bool {
        key == "glass.background.image"
            || key == "glass.background.image.light"
            || key == "glass.background.image.dark"
            || key == "glass.background.custom"
            || key == "glass.background.custom.light"
            || key == "glass.background.custom.dark"
            || key == "glass.wallpapers.list"
            || key == "glass.wallpapers.data"
            || key == "glass.lyricBackground.image"
            || key == "glass.lyricBackground.data"
    }

    private static func isSystemBackupKey(_ key: String) -> Bool {
        key.hasPrefix("Apple")
            || key.hasPrefix("NS")
            || key.hasPrefix("com.apple.")
            || key == "AddingEmojiKeybordHandled"
    }

    private static func isBackupCandidateKey(_ key: String) -> Bool {
        key.hasPrefix("glass.") && !isSystemBackupKey(key)
    }

    private static func isExcludedBackupKey(_ key: String, includeAccounts: Bool = false, includeWallpapers: Bool = true) -> Bool {
        (!includeAccounts && isAccountBackupKey(key))
            || (!includeWallpapers && isWallpaperBackupKey(key))
            || isPrivacyBackupKey(key)
            || key == "glass.backup.meta"
            || key == "glass.font.restore"
    }

    /// 导出：收集本 App 设置，排除账号、搜索记录和日志，交给系统原生导出面板
    private func exportBackup(includeAccounts: Bool, includeWallpapers: Bool) {
        let defaults = UserDefaults.standard
        var payload: [String: Any] = [:]
        if includeWallpapers {
            theme.refreshWallpaperBackupForExport()
            LyricBackgroundStore.refreshForExport()
        }
        for (key, value) in defaults.dictionaryRepresentation() {
            guard Self.isBackupCandidateKey(key) else { continue }
            guard !Self.isExcludedBackupKey(key, includeAccounts: includeAccounts, includeWallpapers: includeWallpapers) else { continue }
            // 超大原始 Data 直接跳过（壁纸 base64 已以字符串形式存于 glass.wallpapers.data，不受影响）
            if let data = value as? Data, data.count > 2 * 1024 * 1024 { continue }
            let safe = backupJSONSafe(value)
            // 逐个校验可序列化，异常类型直接跳过，避免整份备份生成失败
            guard JSONSerialization.isValidJSONObject([key: safe]) else { continue }
            payload[key] = safe
        }
        // 字体文件（Documents/Fonts）随备份一起导出
        if let font = FontManager.exportFontData() {
            payload["glass.font.restore"] = [
                "name": font.name,
                "data": font.data.base64EncodedString(),
            ] as [String: Any]
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        payload["glass.backup.meta"] = [
            "app": "Glass Music",
            "created": ISO8601DateFormatter().string(from: Date()),
            "version": version,
            "includedAccounts": includeAccounts,
            "includedWallpapers": includeWallpapers,
            "excluded": [
                includeAccounts ? nil : "account",
                includeWallpapers ? nil : "wallpapers",
                "search history",
                "logs",
            ].compactMap { $0 }.joined(separator: ", "),
        ] as [String: Any]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) else {
            backupMessage = "备份生成失败：存在无法序列化的设置项"
            ToastCenter.shared.show("备份生成失败")
            return
        }
        backupDoc = BackupDocument(data: data)
        backupMessage = nil
        GlassLogger.shared.log("导出配置备份（\(payload.count) 项，账号=\(includeAccounts ? "包含" : "排除") 壁纸=\(includeWallpapers ? "包含" : "排除")）", level: .info)
        showExportBackup = true
    }

    private static func backupDateString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    /// 读取用户选择的备份文件并解析，弹确认后恢复
    private func handleBackupImport(_ url: URL) {
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            ToastCenter.shared.show("备份文件解析失败")
            return
        }
        pendingRestore = json
        showRestoreConfirm = true
    }

    /// 恢复：把 JSON 备份中除账号、搜索记录和日志外的本 App 设置写回 UserDefaults
    private func applyRestore(_ json: [String: Any]?) {
        guard let json else { return }
        let defaults = UserDefaults.standard
        var count = 0
        for (key, value) in json {
            guard Self.isBackupCandidateKey(key) else { continue }
            guard !Self.isExcludedBackupKey(key, includeAccounts: true, includeWallpapers: true) else { continue }
            guard let restored = backupPlistSafe(value) else { continue }
            defaults.set(restored, forKey: key)
            count += 1
        }
        // 兼容旧备份：旧版本只有一套背景，恢复后让浅色和深色都继承它。
        if json["glass.background.custom.light"] == nil,
           json["glass.background.custom.dark"] == nil,
           let legacy = json["glass.background.custom"] as? String {
            defaults.set(legacy, forKey: "glass.background.custom.light")
            defaults.set(legacy, forKey: "glass.background.custom.dark")
        }
        if json["glass.background.image.light"] == nil,
           json["glass.background.image.dark"] == nil,
           let legacy = json["glass.background.image"] as? String {
            defaults.set(legacy, forKey: "glass.background.image.light")
            defaults.set(legacy, forKey: "glass.background.image.dark")
        }
        theme.reloadBackgroundSettings()
        defaults.removeObject(forKey: "glass.wallpapers.deleted")
        // 恢复壁纸：写回 glass.wallpapers.* 后重建文件（沙盒路径变化也能恢复）
        theme.reloadWallpapersFromBackup()
        // 恢复歌词背景图片：路径变化时按备份的 base64 重建文件
        LyricBackgroundStore.restoreFromBackup()
        // 恢复字体文件
        if let fontPayload = json["glass.font.restore"] as? [String: Any],
           let name = fontPayload["name"] as? String,
           let b64 = fontPayload["data"] as? String,
           let fontData = Data(base64Encoded: b64) {
            if FontManager.restoreFont(name: name, data: fontData) {
                count += 1
            }
        }
        GlassLogger.shared.log("恢复配置备份：\(count) 项设置", level: .info)
        if count > 0 {
            GlassHaptics.success()
            backupMessage = "已恢复 \(count) 项设置，部分设置需重启应用后完全生效"
            ToastCenter.shared.show("已恢复 \(count) 项设置")
        } else {
            backupMessage = "备份中未找到可恢复的设置"
        }
    }

    private var legacyTabBarSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "iphone.gen3")
                    .font(.system(size: 14))
                    .foregroundStyle(settingsAccent)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("低系统悬浮底栏")
                        .font(GlassFont.appFont(15))
                        .foregroundStyle(Color.glassLabel)
                    Text("仅 iOS 26 以下生效，用来模拟高系统悬浮底栏")
                        .font(GlassFont.appFont(11))
                        .foregroundStyle(Color.glassComment)
                }
                Spacer()
                Button("默认") {
                    resetLegacyTabBar()
                    GlassHaptics.select()
                }
                .font(GlassFont.appFont(12, .semibold))
                .foregroundStyle(settingsAccent)
                .buttonStyle(.plain)
            }
            settingsSlider("圆润度", valueText: "\(Int(legacyTabCornerRadius))") {
                Slider(value: $legacyTabCornerRadius, in: 18...42, step: 1)
                    .tint(settingsAccent)
            }
            settingsSlider("长度", valueText: "\(Int(legacyTabWidth))") {
                Slider(value: $legacyTabWidth, in: 300...420, step: 1)
                    .tint(settingsAccent)
            }
            settingsSlider("X 位置", valueText: signedIntText(legacyTabOffsetX)) {
                Slider(value: $legacyTabOffsetX, in: -40...40, step: 1)
                    .tint(settingsAccent)
            }
            settingsSlider("Y 位置", valueText: signedIntText(legacyTabOffsetY)) {
                Slider(value: $legacyTabOffsetY, in: -36...36, step: 1)
                    .tint(settingsAccent)
            }
        }
        .padding(14)
        .background {
            GlassPane(shape: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func resetLegacyTabBar() {
        legacyTabCornerRadius = 32
        legacyTabWidth = 356
        legacyTabOffsetX = 0
        legacyTabOffsetY = 0
    }

    private func signedIntText(_ value: Double) -> String {
        let intValue = Int(value.rounded())
        if intValue == 0 { return "0" }
        return intValue > 0 ? "+\(intValue)" : "\(intValue)"
    }

    private func settingsSlider<Content: View>(_ title: String, valueText: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 5) {
            HStack {
                Text(LocalizedStringKey(title))
                    .font(GlassFont.appFont(13))
                    .foregroundStyle(Color.glassLabel)
                Spacer()
                Text(valueText)
                    .font(GlassFont.appFont(12, .semibold))
                    .foregroundStyle(settingsAccent)
            }
            content()
                .transaction { transaction in transaction.animation = nil }
        }
    }

    /// 任意 UserDefaults 值 → JSON 可序列化（Data 转 base64、Date 转时间戳）
    private func backupJSONSafe(_ value: Any) -> Any {
        if let data = value as? Data {
            return ["__glassData__": data.base64EncodedString()]
        }
        if let date = value as? Date { return date.timeIntervalSince1970 }
        if let dict = value as? [String: Any] { return dict.mapValues { backupJSONSafe($0) } }
        if let array = value as? [Any] { return array.map { backupJSONSafe($0) } }
        if let dict = value as? [String: String] { return dict }
        if let array = value as? [String] { return array }
        return value
    }

    /// JSON 值 → UserDefaults 可存类型（只保留 plist 兼容类型）
    private func backupPlistSafe(_ value: Any) -> Any? {
        if let dict = value as? [String: Any], dict.count == 1,
           let b64 = dict["__glassData__"] as? String,
           let data = Data(base64Encoded: b64) {
            return data
        }
        if value is String || value is NSNumber { return value }
        if let array = value as? [Any] {
            let mapped = array.compactMap { backupPlistSafe($0) }
            return mapped.count == array.count ? mapped : nil
        }
        if let dict = value as? [String: Any] {
            var result: [String: Any] = [:]
            for (k, v) in dict {
                guard let mv = backupPlistSafe(v) else { return nil }
                result[k] = mv
            }
            return result
        }
        return nil
    }

    /// 日志：查看 / 清空（导出入口放在日志查看器右上角）
    private var logSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "日志")
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    logActionButton(icon: "doc.text.magnifyingglass", title: "查看日志") {
                        showLogViewer = true
                    }
                    logActionButton(icon: "trash", title: "清空日志") {
                        GlassLogger.shared.clear()
                        ToastCenter.shared.show("日志已清空")
                    }
                }
            }
            .padding(14)
            .background {
                GlassPane(shape: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
    }

    private func logActionButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(LocalizedStringKey(title))
            }
            .font(GlassFont.appFont(13, .semibold))
            .foregroundStyle(Color.glassLabel)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background {
                GlassPane(shape: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
        }
        .buttonStyle(GlassPressButtonStyle(scale: 0.95))
    }

    /// DEBUG 构建：帧率浮层开关（验证 120Hz 用）
    @ViewBuilder
    private var debugSection: some View {
        #if DEBUG
        VStack(alignment: .leading, spacing: 10) {
            Text("调试")
                .font(GlassFont.appFont(15, .semibold))
                .foregroundStyle(Color.glassLabel)
            Toggle("显示帧率浮层（右上角）", isOn: $debugFPSOverlay)
                .font(GlassFont.appFont(13))
            Text("动画进行中显示 110 以上即表示已跑到 120Hz；设备上限见浮层第二行。")
                .font(GlassFont.appFont(11))
                .foregroundStyle(Color.glassComment)
        }
        .padding(16)
        .background {
            GlassPane(shape: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .glassCardShadow(radius: 8, y: 3)
        #else
        EmptyView()
        #endif
    }

    private var playbackSourceModeHint: String {
        switch playbackSourceModeRaw {
        case "official": return "仅使用平台官方地址。"
        case "thirdParty": return "优先使用已启用的第三方音源，失败后回退官方。"
        default: return "优先官方、失败后尝试已启用音源"
        }
    }

    private var sourceQualityPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("播放来源")
                    .font(GlassFont.appFont(14, .semibold))
                    .foregroundStyle(Color.glassLabel)
                Picker("播放来源", selection: $playbackSourceModeRaw) {
                    Text("自动").tag("auto")
                    Text("官方").tag("official")
                    Text("第三方").tag("thirdParty")
                }
                .pickerStyle(.segmented)
                Text(playbackSourceModeHint)
                    .font(GlassFont.appFont(11))
                    .foregroundStyle(Color.glassComment)
            }

            Toggle(isOn: $playbackQualityByNetwork) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("按网络类型选择音质")
                        .font(GlassFont.appFont(14, .medium))
                        .foregroundStyle(Color.glassLabel)
                    Text("Wi-Fi 使用所选音质，移动网络自动降低音质。")
                        .font(GlassFont.appFont(11))
                        .foregroundStyle(Color.glassComment)
                }
            }
            .tint(settingsAccent)

            playbackQualitySection

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 9) {
                    Image(systemName: "waveform")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(settingsAccent)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(thirdPartyAudioQualityTitle)
                            .font(GlassFont.appFont(14, .semibold))
                            .foregroundStyle(Color.glassLabel)
                        Text(thirdPartyAudioQualityHint)
                            .font(GlassFont.appFont(10))
                            .foregroundStyle(Color.glassComment)
                    }
                    Spacer()
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(thirdPartyAudioQualityOptions) { quality in
                            let selected = thirdPartyAudioQualitySelection.wrappedValue == quality
                            Button {
                                thirdPartyAudioQualitySelection.wrappedValue = quality
                                GlassHaptics.select()
                            } label: {
                                HStack(spacing: 5) {
                                    Text(quality.displayName)
                                    if selected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 9, weight: .bold))
                                    }
                                }
                                .font(GlassFont.appFont(12, selected ? .semibold : .medium))
                                .foregroundStyle(selected ? settingsAccent : Color.glassLabel)
                                .padding(.horizontal, 12)
                                .frame(height: 31)
                                .background {
                                    Capsule()
                                        .fill(selected ? settingsAccent.opacity(0.14) : Color.glassLabel.opacity(0.055))
                                }
                                .overlay {
                                    Capsule()
                                        .strokeBorder(selected ? settingsAccent.opacity(0.42) : Color.glassLabel.opacity(0.08), lineWidth: 0.8)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 1)
                }
            }
            .task(id: thirdPartyAudioQualityOptionsSignature) {
                normalizeThirdPartyAudioQualitySelection()
            }

            Toggle(isOn: $crossPlatformFallback) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("播放失败时切换平台")
                        .font(GlassFont.appFont(14, .medium))
                        .foregroundStyle(Color.glassLabel)
                    Text("当前平台及其音源失败后，会匹配其它平台的同一歌曲并交给已启用音源解析。")
                        .font(GlassFont.appFont(11))
                        .foregroundStyle(Color.glassComment)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(settingsAccent)

            Button {
                GlassHaptics.tap()
                showSourceManager = true
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(settingsAccent)
                        .frame(width: 30)
                    Text("管理 / 导入音源")
                        .font(GlassFont.appFont(15, .semibold))
                        .foregroundStyle(Color.glassLabel)
                    Spacer()
                    Text("\(customSourceCount) 个")
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.glassComment.opacity(0.7))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var playbackSettingsPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: $mixesWithOthers) {
                Text("与其他音频同时播放")
                    .font(GlassFont.appFont(14, .medium))
                    .foregroundStyle(Color.glassLabel)
            }
            .tint(settingsAccent)
            .onChange(of: mixesWithOthers) { value in
                PlayerManager.applyAudioMixPreference(value)
            }

            Divider().overlay(Color.glassComment.opacity(0.15))

            Toggle(isOn: $autoResumeLastPlayback) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("启动时自动播放上次歌曲")
                        .font(GlassFont.appFont(14, .medium))
                        .foregroundStyle(Color.glassLabel)
                    Text("打开软件后自动恢复上次未播放完的歌曲")
                        .font(GlassFont.appFont(11))
                        .foregroundStyle(Color.glassComment)
                }
            }
            .tint(settingsAccent)

            Divider().overlay(Color.glassComment.opacity(0.15))

            Toggle(isOn: $hapticsEnabled) {
                Text("触感反馈")
                    .font(GlassFont.appFont(14, .medium))
                    .foregroundStyle(Color.glassLabel)
            }
            .tint(settingsAccent)

            Divider().overlay(Color.glassComment.opacity(0.15))

            Toggle(isOn: $showThirdPartyVIPNotice) {
                Text("第三方播放会员歌提醒")
                    .font(GlassFont.appFont(14, .medium))
                    .foregroundStyle(Color.glassLabel)
            }
            .tint(settingsAccent)
        }
    }

    private var backupSettingsPanel: some View {
        VStack(spacing: 12) {
            Toggle("备份登录信息", isOn: $backupIncludeAccounts)
                .tint(settingsAccent)
                .font(GlassFont.appFont(13))
            Divider().opacity(0.35)
            Toggle("备份壁纸图片", isOn: $backupIncludeWallpapers)
                .tint(settingsAccent)
                .font(GlassFont.appFont(13))
            Divider().opacity(0.35)
            Text("默认不带账号登录信息；关闭壁纸后只备份普通设置，不写入壁纸图片数据")
                .font(GlassFont.appFont(11))
                .foregroundStyle(Color.glassComment)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                backupActionButton(icon: "square.and.arrow.up", title: "导出备份") {
                    GlassHaptics.tap()
                    exportBackup(includeAccounts: backupIncludeAccounts, includeWallpapers: backupIncludeWallpapers)
                }
                backupActionButton(icon: "square.and.arrow.down", title: "导入恢复") {
                    GlassHaptics.tap()
                    showRestorePicker = true
                }
            }
            if let backupMessage {
                Text(backupMessage)
                    .font(GlassFont.appFont(11))
                    .foregroundStyle(Color.glassComment)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var footerNote: some View {
        VStack(spacing: 6) {
            Text("Glass Music · 仅供学习交流")
                .font(GlassFont.appFont(11))
                .foregroundStyle(Color.glassComment.opacity(0.7))
            Text("接入网易云音乐、QQ 音乐等公开接口")
                .font(GlassFont.appFont(11))
                .foregroundStyle(Color.glassComment.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    /// 壁纸格子：点击应用到所选外观；使用中的壁纸显示主题色边框+勾选；右上角删除
    private func wallpaperCell(path: String, appearance: GlassWallpaperAppearance) -> some View {
        let isActive = path == theme.backgroundImagePath(for: appearance.colorScheme)
        return ZStack(alignment: .topTrailing) {
            Button {
                GlassHaptics.tap()
                theme.applyWallpaper(at: path, for: appearance.colorScheme)
            } label: {
                Group {
                    if let img = GlassImageFileCache.image(at: path) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Color.glassGlassFill
                    }
                }
                .frame(height: 108)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    if isActive {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(settingsAccent)
                            .background { GlassSurface(shape: Circle()) }
                            .padding(5)
                    }
                }
            }
            .buttonStyle(.plain)

            Button {
                GlassHaptics.medium()
                theme.deleteWallpaper(at: path)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.glassComment)
                    .frame(width: 28, height: 28)
                    .background { GlassSurface(shape: Circle()) }
                    .clipShape(Circle())
                    .contentShape(Circle())
                    .padding(6)
            }
            .buttonStyle(.plain)
            .zIndex(2)
        }
    }
}

// MARK: - 均衡器

struct EqualizerSettingsView: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var equalizer = GlassEqualizer.shared
    @State private var newPresetName = ""
    @State private var showPresetNamePrompt = false

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { equalizer.isEnabled },
            set: { equalizer.setEnabled($0) }
        )
    }

    private func gainBinding(_ index: Int) -> Binding<Double> {
        Binding(
            get: { equalizer.bandGains.indices.contains(index) ? equalizer.bandGains[index] : 0 },
            set: { equalizer.setBandGain(at: index, to: $0) }
        )
    }

    private var preampBinding: Binding<Double> {
        Binding(
            get: { equalizer.preampGain },
            set: { equalizer.setPreampGain($0) }
        )
    }

    var body: some View {
        GlassNavigationStack {
            ZStack {
                GlassBackdrop(frosted: true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        EqualizerResponseView(
                            gains: equalizer.bandGains,
                            preampGain: equalizer.preampGain
                        )
                        controlCard
                        presetCard
                        bandsCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
                .glassScrollIndicatorsHidden()
            }
            .navigationTitle(glassLocalized("均衡器", "Equalizer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(glassLocalized("完成", "Done")) { dismiss() }
                }
            }
            .alert(
                glassLocalized("保存自定义预设", "Save custom preset"),
                isPresented: $showPresetNamePrompt
            ) {
                TextField(
                    glassLocalized("预设名称", "Preset name"),
                    text: $newPresetName
                )
                Button(glassLocalized("保存", "Save")) {
                    if equalizer.saveCustomPreset(name: newPresetName) {
                        GlassHaptics.select()
                    }
                    newPresetName = ""
                }
                Button(glassLocalized("取消", "Cancel"), role: .cancel) {
                    newPresetName = ""
                }
            } message: {
                Text(glassLocalized("保存当前频段和前级增益，之后可以一键恢复。", "Save the current bands and preamp for one-tap recall later."))
            }
        }
    }

    private var controlCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: enabledBinding) {
                HStack(spacing: 11) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.glassAmber)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(glassLocalized("启用均衡器", "Enable Equalizer"))
                            .font(GlassFont.appFont(15, .semibold))
                            .foregroundStyle(Color.glassLabel)
                        Text(glassLocalized("播放时实时应用当前调节", "Apply the current tuning while playing"))
                            .font(GlassFont.appFont(11))
                            .foregroundStyle(Color.glassComment)
                    }
                }
            }
            .toggleStyle(.glassSwitch)
            .tint(Color.glassAmber)

            Text(glassLocalized("均衡器仅处理 Glass Music 当前播放的音乐，不影响其他 App。", "The equalizer only processes music playing in Glass Music."))
                .font(GlassFont.appFont(11))
                .foregroundStyle(Color.glassComment)
                .frame(maxWidth: .infinity, alignment: .leading)

            Divider().overlay(Color.glassComment.opacity(0.14))

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(glassLocalized("前级增益", "Preamp"))
                        .font(GlassFont.appFont(13, .medium))
                        .foregroundStyle(Color.glassLabel)
                    Spacer()
                    Text(String(format: "%+.1f dB", equalizer.preampGain))
                        .font(GlassFont.appFont(12, .semibold))
                        .foregroundStyle(abs(equalizer.preampGain) > 0.01 ? Color.glassAmber : Color.glassComment)
                        .monospacedDigit()
                }
                Slider(value: preampBinding, in: -GlassEqualizer.maximumGain...GlassEqualizer.maximumGain, step: 0.5)
                    .tint(Color.glassAmber)
                    .transaction { transaction in transaction.animation = nil }
                HStack {
                    Text("-12")
                    Spacer()
                    Text(glassLocalized("不增益", "Unity"))
                    Spacer()
                    Text("+12")
                }
                .font(GlassFont.appFont(10))
                .foregroundStyle(Color.glassComment.opacity(0.75))
            }
        }
        .padding(14)
        .background { GlassPane(shape: RoundedRectangle(cornerRadius: 18, style: .continuous)) }
    }

    private var presetCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(glassLocalized("预设", "Preset"))
                    .font(GlassFont.appFont(14, .semibold))
                    .foregroundStyle(Color.glassLabel)
                Spacer()
                Menu {
                    ForEach(GlassEqualizerPreset.allCases.filter { $0 != .custom }) { preset in
                        Button(preset.displayName) {
                            equalizer.applyPreset(preset)
                            GlassHaptics.select()
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(equalizer.selectedCustomPresetName ?? equalizer.selectedPreset.displayName)
                            .font(GlassFont.appFont(13, .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Color.glassAmber)
                    .padding(.horizontal, 11)
                    .frame(height: 31)
                    .background { GlassSurface(shape: Capsule()) }
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(GlassEqualizerPreset.allCases.filter { $0 != .custom }) { preset in
                    let selected = equalizer.selectedPreset == preset
                    Button {
                        equalizer.applyPreset(preset)
                        GlassHaptics.select()
                    } label: {
                        Text(preset.displayName)
                            .font(GlassFont.appFont(11.5, selected ? .semibold : .regular))
                            .foregroundStyle(selected ? Color.glassAmber : Color.glassLabel)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .background {
                                Capsule().fill(selected ? Color.glassAmber.opacity(0.14) : Color.primary.opacity(0.035))
                            }
                            .overlay {
                                Capsule().strokeBorder(selected ? Color.glassAmber.opacity(0.42) : Color.primary.opacity(0.06), lineWidth: 0.8)
                            }
                    }
                    .buttonStyle(.plain)
                }
            }

            if !equalizer.customPresets.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    Text(glassLocalized("我的预设", "My presets"))
                        .font(GlassFont.appFont(12, .semibold))
                        .foregroundStyle(Color.glassComment)
                    ForEach(equalizer.customPresets) { preset in
                        HStack(spacing: 8) {
                            Button {
                                equalizer.applyCustomPreset(preset)
                                GlassHaptics.select()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: equalizer.selectedCustomPresetName == preset.name ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(equalizer.selectedCustomPresetName == preset.name ? Color.glassAmber : Color.glassComment)
                                    Text(preset.name)
                                        .font(GlassFont.appFont(12.5, .medium))
                                        .foregroundStyle(Color.glassLabel)
                                        .lineLimit(1)
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)
                            Button {
                                equalizer.deleteCustomPreset(preset)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.glassComment)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    newPresetName = equalizer.selectedCustomPresetName ?? ""
                    showPresetNamePrompt = true
                } label: {
                    Label(glassLocalized("保存当前预设", "Save current preset"), systemImage: "square.and.arrow.down")
                        .font(GlassFont.appFont(12.5, .medium))
                        .foregroundStyle(Color.glassAmber)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background { GlassSurface(shape: RoundedRectangle(cornerRadius: 10, style: .continuous)) }
                }
                .buttonStyle(.plain)

                Button {
                    equalizer.reset()
                    GlassHaptics.select()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.glassComment)
                        .frame(width: 42, height: 34)
                        .background { GlassSurface(shape: RoundedRectangle(cornerRadius: 10, style: .continuous)) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(glassLocalized("重置调节", "Reset adjustments"))
            }
        }
        .padding(14)
        .background { GlassPane(shape: RoundedRectangle(cornerRadius: 18, style: .continuous)) }
    }

    private var bandsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(glassLocalized("自定义调节", "Custom tuning"))
                        .font(GlassFont.appFont(14, .semibold))
                        .foregroundStyle(Color.glassLabel)
                    Text(glassLocalized("范围 -12 dB 至 +12 dB", "Range: -12 dB to +12 dB"))
                        .font(GlassFont.appFont(11))
                        .foregroundStyle(Color.glassComment)
                }
                Spacer()
            }

            ForEach(Array(GlassEqualizer.bandFrequencies.enumerated()), id: \.offset) { index, frequency in
                equalizerBandRow(index: index, frequency: frequency)
                if index < GlassEqualizer.bandFrequencies.count - 1 {
                    Divider().overlay(Color.glassComment.opacity(0.14))
                }
            }
        }
        .padding(14)
        .background { GlassPane(shape: RoundedRectangle(cornerRadius: 18, style: .continuous)) }
    }

    private func equalizerBandRow(index: Int, frequency: Double) -> some View {
        let gain = equalizer.bandGains.indices.contains(index) ? equalizer.bandGains[index] : 0
        return VStack(spacing: 6) {
            HStack {
                Text(frequencyLabel(frequency))
                    .font(GlassFont.appFont(13, .medium))
                    .foregroundStyle(Color.glassLabel)
                Spacer()
                Text(String(format: "%+.1f dB", gain))
                    .font(GlassFont.appFont(12, .semibold))
                    .foregroundStyle(abs(gain) > 0.01 ? Color.glassAmber : Color.glassComment)
                    .monospacedDigit()
            }
            Slider(value: gainBinding(index), in: -GlassEqualizer.maximumGain...GlassEqualizer.maximumGain, step: 0.5)
                .tint(Color.glassAmber)
                .transaction { transaction in transaction.animation = nil }
            HStack {
                Text("-12")
                Spacer()
                Text("0")
                Spacer()
                Text("+12")
            }
            .font(GlassFont.appFont(10))
            .foregroundStyle(Color.glassComment.opacity(0.75))
        }
    }

    private func frequencyLabel(_ frequency: Double) -> String {
        if frequency >= 1_000 {
            let value = frequency / 1_000
            return value.rounded() == value ? "\(Int(value)) kHz" : String(format: "%.1f kHz", value)
        }
        return "\(Int(frequency)) Hz"
    }
}

private struct EqualizerResponseView: View {
    let gains: [Double]
    let preampGain: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(glassLocalized("频响预览", "Response preview"))
                        .font(GlassFont.appFont(14, .semibold))
                        .foregroundStyle(Color.glassLabel)
                    Text(glassLocalized("拖动下方频段，实时塑造声音", "Shape the sound in real time by tuning each band below"))
                        .font(GlassFont.appFont(11))
                        .foregroundStyle(Color.glassComment)
                }
                Spacer()
                Image(systemName: "waveform.path")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.glassAmber)
            }

            GeometryReader { geometry in
                let width = geometry.size.width
                let height = geometry.size.height
                let values = responseValues
                ZStack {
                    VStack(spacing: 0) {
                        ForEach(0..<5, id: \.self) { _ in
                            Divider().overlay(Color.glassComment.opacity(0.12))
                            Spacer()
                        }
                    }
                    Path { path in
                        guard let first = values.first else { return }
                        path.move(to: CGPoint(x: 0, y: yPosition(first, height: height)))
                        for index in values.indices.dropFirst() {
                            let x = width * CGFloat(index) / CGFloat(max(values.count - 1, 1))
                            path.addLine(to: CGPoint(x: x, y: yPosition(values[index], height: height)))
                        }
                    }
                    .stroke(
                        LinearGradient(
                            colors: [Color.glassAmber.opacity(0.65), Color.glassAmber, Color.glassHighlight],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
                    )
                    Path { path in
                        guard let first = values.first else { return }
                        path.move(to: CGPoint(x: 0, y: height))
                        path.addLine(to: CGPoint(x: 0, y: yPosition(first, height: height)))
                        for index in values.indices.dropFirst() {
                            let x = width * CGFloat(index) / CGFloat(max(values.count - 1, 1))
                            path.addLine(to: CGPoint(x: x, y: yPosition(values[index], height: height)))
                        }
                        path.addLine(to: CGPoint(x: width, y: height))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [Color.glassAmber.opacity(0.22), Color.glassAmber.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            }
            .frame(height: 108)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.7)
            }

            HStack {
                Text("31 Hz")
                Spacer()
                Text("1 kHz")
                Spacer()
                Text("16 kHz")
            }
            .font(GlassFont.appFont(10))
            .foregroundStyle(Color.glassComment)
        }
        .padding(14)
        .background { GlassPane(shape: RoundedRectangle(cornerRadius: 18, style: .continuous)) }
    }

    private var responseValues: [Double] {
        guard !gains.isEmpty else { return [preampGain] }
        return gains.map { min(max($0 + preampGain * 0.35, -12), 12) }
    }

    private func yPosition(_ value: Double, height: CGFloat) -> CGFloat {
        let normalized = (value + 12) / 24
        return height * CGFloat(1 - normalized)
    }
}

// MARK: - 壁纸照片选择器（PHPicker 封装：iOS 14+ 兼容，支持多选图片）

struct WallpaperPhotoPicker: UIViewControllerRepresentable {
    let onPicked: (Data) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 0 // 0 = 多选
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: WallpaperPhotoPicker
        init(_ parent: WallpaperPhotoPicker) { self.parent = parent }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            for result in results {
                let provider = result.itemProvider
                if provider.canLoadObject(ofClass: UIImage.self) {
                    provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                        guard let data, !data.isEmpty else { return }
                        DispatchQueue.main.async {
                            self.parent.onPicked(data)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 字体文件选择器（UIDocumentPicker 包装，比 SwiftUI fileImporter 稳定：所有文件可选，系统 asCopy 复制到沙盒）

struct FontDocumentPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: FontDocumentPicker
        init(_ parent: FontDocumentPicker) { self.parent = parent }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            parent.onPick(url)
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {}
    }
}
// MARK: - 配置备份文档（SwiftUI 原生 fileExporter 导出，稳定可靠）

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
// MARK: - 配置备份文件选择器（UIDocumentPicker 封装：比 SwiftUI fileImporter 稳定，所有文件可选）

struct BackupDocumentPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json, .plainText, .item], asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: BackupDocumentPicker
        init(_ parent: BackupDocumentPicker) { self.parent = parent }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            parent.onPick(url)
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {}
    }
}
