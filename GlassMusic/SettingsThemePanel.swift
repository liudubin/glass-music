import SwiftUI

/// 「主题模式」面板 —— 从 SettingsView 拆出来的独立 View struct。
///
/// 为什么不放在 SettingsView 里：同文件里的 `some View` 计算属性会被编译器看穿（内联进类型名），
/// 整个设置页的类型名会长到 4~9KB（嵌套 30+ 层）；真机主线程栈只有 1MB，
/// 运行时 swift_getTypeByMangledName 解这个类型名时递归爆栈（EXC_BAD_ACCESS / SIGSEGV）。
/// 独立的 View struct 有自己独立的 body 类型，才能真正把类型名的嵌套截断（这里每个 body 都很浅）。
struct ThemeModePanel: View {
    @EnvironmentObject private var theme: ThemeStore
    var isSearchingSettings: Bool = false

    @AppStorage("glass.themeMode") private var themeModeRaw = GlassThemeMode.system.rawValue
    @AppStorage("glass.language") private var languageRaw = AppLanguage.chinese.rawValue
    @AppStorage("glass.tabLabelsVisible") private var tabLabelsVisible = true
    @AppStorage("glass.showSongVIPBadge") private var showSongVIPBadge = true
    @AppStorage("glass.iconStyle") private var iconStyleRaw = AppIconStyle.ktClay.rawValue
    @AppStorage(SnowfallPreference.key) private var snowfallEnabled = true
    @AppStorage(GlassLiquidGlassPreference.key) private var liquidGlassEffects = GlassLiquidGlassPreference.defaultValue
    @AppStorage("glass.debugFPS") private var debugFPSOverlay = false
    @AppStorage("glass.legacyTabCornerRadius") private var legacyTabCornerRadius = 32.0
    @AppStorage("glass.legacyTabWidth") private var legacyTabWidth = 356.0
    @AppStorage("glass.legacyTabOffsetX") private var legacyTabOffsetX = 0.0
    @AppStorage("glass.legacyTabOffsetY") private var legacyTabOffsetY = 0.0

    private var settingsAccent: Color { theme.customAccent ?? Color.glassLabel }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            themeModeRowsTop
            themeModeRowsMiddle
            themeModeRowsBottom
        }
    }

    @ViewBuilder
    private var themeModeRowsTop: some View {
        themeModeRowsTop_p1
        themeModeRowsTop_p2
    }

    @ViewBuilder
    private var themeModeRowsMiddle: some View {
        themeModeRowsMiddle_p1
        themeModeRowsMiddle_p2
        themeModeRowsMiddle_p3
        themeModeRowsMiddle_p4
    }

    @ViewBuilder
    private var themeModeRowsBottom: some View {
        themeModeRowsBottom_p1
        themeModeRowsBottom_p2
        themeModeRowsBottom_p3
    }

    @ViewBuilder
    private var aboutRowsTop_p1: some View {
        if showChangelogRow {
            SettingsActionRow(icon: "clock.arrow.circlepath", title: "更新日志", trailingText: "v\(appVersionString)") {
                showChangelog = true
            }
        }
        if showChangelogRow && (showUpdateRow || showFeedbackRow || showDiagnosticsRow || showCacheRow || showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow) {
            SettingsRowDivider()
        }
    }

    @ViewBuilder
    private var aboutRowsTop_p2: some View {
        if showUpdateRow {
            SettingsActionRow(icon: "checkmark.circle.fill", title: updateCenter.isDownloading ? "正在下载更新…" : (checkingUpdate ? "正在检查…" : "检查更新")) {
                runUpdateCheck()
            }
        }
        if showUpdateRow && (showFeedbackRow || showDiagnosticsRow || showCacheRow || showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow) {
            SettingsRowDivider()
        }
    }

    @ViewBuilder
    private var aboutRowsTop_p3: some View {
        if showFeedbackRow {
            SettingsActionRow(icon: "text.bubble.fill", title: "问题反馈") {
                openFeedbackQQ()
            }
        }
        if showFeedbackRow && (showDonateRow || showDiagnosticsRow || showCacheRow || showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow) {
            SettingsRowDivider()
        }
    }

    @ViewBuilder
    private var aboutRowsTop_p4: some View {
        if showDonateRow {
            SettingsActionRow(icon: "heart.circle.fill", title: "投喂") {
                showDonationSheet = true
            }
        }
        if showDonateRow && (showDiagnosticsRow || showCacheRow || showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow) {
            SettingsRowDivider()
        }
    }

    @ViewBuilder
    private var aboutRowsMiddle_p1: some View {
        if showDiagnosticsRow {
            SettingsActionRow(icon: "stethoscope", title: "诊断与日志") {
                showLogViewer = true
            }
        }
        if showDiagnosticsRow && (showCacheRow || showDisclaimerRow || showRuntimeRow || showFPSRow || showVersionRow) {
            SettingsRowDivider()
        }
    }

    @ViewBuilder
    private var aboutRowsMiddle_p2: some View {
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
    }

    @ViewBuilder
    private var aboutRowsBottom_p1: some View {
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
    }

    @ViewBuilder
    private var aboutRowsBottom_p2: some View {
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
    }

    @ViewBuilder
    private var aboutRowsBottom_p3: some View {
        #if DEBUG
        if showFPSRow {
            if showRuntimeRow || showDisclaimerRow || showCacheRow || showDiagnosticsRow || showDonateRow || showFeedbackRow || showUpdateRow || showChangelogRow || showVersionRow {
                SettingsRowDivider()
            }
            SettingsToggleRow(icon: "speedometer", title: "显示帧率浮层", subtitle: "右上角显示实时帧率", isOn: $debugFPSOverlay)
        }
        #endif
    }

    @ViewBuilder
    private var themeModeRowsTop_p1: some View {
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

    }

    @ViewBuilder
    private var themeModeRowsTop_p2: some View {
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
    }

    @ViewBuilder
    private var themeModeRowsMiddle_p1: some View {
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

    }

    @ViewBuilder
    private var themeModeRowsMiddle_p2: some View {
        Divider().overlay(Color.glassComment.opacity(0.15))

        if #unavailable(iOS 26) {
            legacyTabBarSettings

            Divider().overlay(Color.glassComment.opacity(0.15))
        }

    }

    @ViewBuilder
    private var themeModeRowsMiddle_p3: some View {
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

    }

    @ViewBuilder
    private var themeModeRowsMiddle_p4: some View {
        Divider().overlay(Color.glassComment.opacity(0.15))
    }

    @ViewBuilder
    private var themeModeRowsBottom_p1: some View {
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

    }

    @ViewBuilder
    private var themeModeRowsBottom_p2: some View {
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

    }

    @ViewBuilder
    private var themeModeRowsBottom_p3: some View {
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

}
