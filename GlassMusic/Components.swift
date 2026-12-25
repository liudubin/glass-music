import SwiftUI
import UIKit
import ObjectiveC
import CoreImage.CIFilterBuiltins

// MARK: - 工具

func glassSongCountText(_ count: Int) -> String {
    glassLocalized("\(count) 首", "\(count) songs")
}

func glassLocalSongCountText(_ count: Int) -> String {
    glassLocalized("\(count) 首 · 本机", "\(count) songs · On device")
}

func glassTimeString(_ seconds: Double) -> String {
    let total = max(0, Int(seconds))
    return String(format: "%d:%02d", total / 60, total % 60)
}

// MARK: - 触感反馈（复用生成器实例，避免每次点击创建新对象造成额外开销/发热）

/// 列表行的统一间距。所有歌曲 / 榜单 / 搜索结果行都从这里取值，不要再在行组件里写死数字。
///
/// 两类列表各用一档：
/// - `row`：行内部的水平间距（封面 ↔ 文字 ↔ 按钮）与行的垂直留白，所有行一致；
/// - `cardGap`：每行是独立玻璃卡片时（搜索结果、歌单弹层、设置页）行与行之间的间隙；
/// - `tightGap`：行紧贴、靠分隔线区分的列表（榜单详情、最近播放）的行间隙。
enum GlassListSpacing {
    /// 行内水平间距
    static let row: CGFloat = 12
    /// 行的垂直留白
    static let rowVertical: CGFloat = 6
    /// 玻璃卡片行之间的间隙
    static let cardGap: CGFloat = 8
    /// 紧贴行之间的间隙
    static let tightGap: CGFloat = 0
    /// List 里的行内边距（上下 = cardGap / 2，左右 = 16）
    static let listRowInsets = EdgeInsets(top: cardGap / 2, leading: 16, bottom: cardGap / 2, trailing: 16)
}

enum GlassHaptics {
    static let enabledKey = "glass.haptics.enabled"

    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let notification = UINotificationFeedbackGenerator()
    private static let selection = UISelectionFeedbackGenerator()

    private static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    static func prepare() {
        guard isEnabled else { return }
        lightImpact.prepare()
        mediumImpact.prepare()
        selection.prepare()
    }

    static func tap() {
        guard isEnabled else { return }
        lightImpact.impactOccurred()
    }

    static func medium() {
        guard isEnabled else { return }
        mediumImpact.impactOccurred()
    }

    static func success() {
        guard isEnabled else { return }
        notification.notificationOccurred(.success)
    }

    static func select() {
        guard isEnabled else { return }
        selection.selectionChanged()
    }
}

// MARK: - 按压动效

struct GlassPressButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.94

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .brightness(configuration.isPressed ? 0.025 : 0)
            .animation(.spring(response: 0.24, dampingFraction: 0.82), value: configuration.isPressed)
    }
}

// MARK: - 背景氛围（液态玻璃需要有可采样的动态内容）

struct GlassBackdrop: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("glass.uiStyle") private var uiStyleRaw = GlassUIStyle.liquid.rawValue
    /// 自定义背景色（nil 使用默认氛围渐变）
    var customColor: Color? = nil
    /// 主页模式：即使“同步到全部页面”关闭，也始终显示壁纸/背景色（仅发现页传 true）
    var homeMode: Bool = false
    /// 详情页使用原生氛围背景，不跟随全局壁纸同步
    var ignoreCustomBackground: Bool = false
    /// 主页壁纸额外模糊半径
    var wallpaperBlur: CGFloat = 0
    /// 二级菜单 / 弹窗使用磨砂背景（不使用自定义壁纸）
    var frosted: Bool = false
    /// 主页面：在这个背景上显示圣诞飘雪（仅四个主 Tab 传 true）
    var snowfall: Bool = false

    /// 当前页面是否启用自定义背景：同步开启时全部页面生效，关闭时仅主页生效
    private var showCustomBackground: Bool {
        !frosted && !ignoreCustomBackground && (theme.backgroundSyncAll || homeMode)
    }

    /// 背景图上叠加的可读性遮罩：浅色模式几乎不压暗，深色模式适度压暗
    private var wallpaperOverlay: [Color] {
        colorScheme == .dark
            ? [.black.opacity(0.35), .black.opacity(0.55)]
            : [.black.opacity(0.08), .black.opacity(0.18)]
    }

    private var uiStyle: GlassUIStyle {
        uiStyleRaw == "outline" ? .clear : (GlassUIStyle(rawValue: uiStyleRaw) ?? .liquid)
    }

    var body: some View {
        let _ = theme.accent
        let activeBackgroundColor = theme.customBackground(for: colorScheme) ?? customColor
        let activeBackgroundImage = theme.customBackgroundImage(for: colorScheme)
        ZStack {
            if frosted {
                if uiStyle == .nativeClean {
                    Color(UIColor.systemBackground)
                } else {
                    LinearGradient.glassBackdrop
                }
            } else if uiStyle == .nativeClean, !showCustomBackground || (activeBackgroundImage == nil && activeBackgroundColor == nil) {
                Color(UIColor.systemBackground)
            } else if let image = activeBackgroundImage, showCustomBackground {
                WallpaperImage(image: image, blurRadius: wallpaperBlur)
                LinearGradient(colors: wallpaperOverlay, startPoint: .top, endPoint: .bottom)
            } else if showCustomBackground, let activeBackgroundColor {
                LinearGradient(
                    colors: [activeBackgroundColor.opacity(0.9), activeBackgroundColor.opacity(0.55)],
                    startPoint: .top, endPoint: .bottom
                )
            } else {
                LinearGradient.glassBackdrop
            }
            if uiStyle != .nativeClean {
                // 原来是对 340pt 圆做 blur(100)，每帧都要离屏高斯模糊；改用径向渐变得到同样的柔光，渲染开销小很多
                Circle()
                    .fill(RadialGradient(
                        colors: [Color.glassAmber.opacity(0.14), Color.glassAmber.opacity(0.06), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 170
                    ))
                    .frame(width: 340, height: 340)
                    .offset(x: 150, y: -300)
                Circle()
                    .fill(RadialGradient(
                        colors: [Color.glassSage.opacity(0.12), Color.glassSage.opacity(0.05), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 150
                    ))
                    .frame(width: 300, height: 300)
                    .offset(x: -160, y: 340)
            }
            if frosted {
                Rectangle()
                    .fill(.ultraThinMaterial)
            }
        }
        .ignoresSafeArea()
        // 圣诞氛围：全屏飘雪（设置里可关；不拦截点击）。
        // 只在「主页面背景」上挂：frosted（弹层 / 二级页）和 ignoreCustomBackground 的不挂，
        // 否则弹个设置页就有两层雪叠在一起。四个主 Tab 同时只显示一个，不会叠加。
        .overlay {
            if snowfall, SnowfallPreference.isEnabled {
                SnowfallView()
                    .ignoresSafeArea()
            }
        }
    }
}


// MARK: - 背景墙纸（上传图片：固定全屏布局，不影响其他 UI 尺寸；小图轻度柔化避免像素感）

struct WallpaperImage: View {
    let image: UIImage
    var blurRadius: CGFloat = 0

    /// 小于约 700x700 视为小图：放大时轻度模糊柔化，避免满屏马赛克
    private static func isSmall(_ image: UIImage) -> Bool {
        image.size.width * image.size.height < 480_000
    }

    var body: some View {
        // 用 GeometryReader 明确采用父容器尺寸渲染，图片尺寸/比例与 UI 布局完全隔离
        GeometryReader { geo in
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
                .blur(radius: max(Self.isSmall(image) ? 5 : 0, blurRadius))
        }
        .ignoresSafeArea()
    }
}

// MARK: - 全局容器（跟随全局 UI 样式）

/// 「液态玻璃实时折射效果」用户开关（我的 → 设置 → 全局 UI 样式）。
/// 2.1.5 曾为了滚动帧率把它全局硬关、卡片一律改磨砂材质，导致选了「默认液态」
/// 的用户看到的全是磨砂面板；现恢复为用户可选，默认开启，掉帧时可手动关闭。
/// （泛型类型里不能放 static 存储属性，所以单独定义一个枚举）
enum GlassLiquidGlassPreference {
    static let key = "glass.liquidGlassEffects"
    static let defaultValue = true

    /// 未写过该键时返回默认值；@AppStorage 的声明默认值与这里保持一致。
    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) == nil ? defaultValue : defaults.bool(forKey: key)
    }
}

struct GlassPane<S: Shape>: View {
    @AppStorage("glass.uiStyle") private var uiStyleRaw = GlassUIStyle.liquid.rawValue
    @AppStorage(GlassLiquidGlassPreference.key) private var liquidEffects = GlassLiquidGlassPreference.defaultValue
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let shape: S
    var forceLiquid = false

    private var uiStyle: GlassUIStyle {
        uiStyleRaw == "outline" ? .clear : (GlassUIStyle(rawValue: uiStyleRaw) ?? .liquid)
    }

    private var isLiquid: Bool {
        forceLiquid || uiStyle == .liquid || uiStyle == .nativeClean
    }

    var body: some View {
        if isLiquid {
            if reduceTransparency {
                // 系统「降低透明度」：玻璃退化为不透明底色，保证文字对比度
                shape
                    .fill(Color.glassGlassFill.opacity(0.96))
            } else if #available(iOS 26, *), liquidEffects {
                // 每个玻璃元素独立容器：放在同一个 GlassEffectContainer 里的行会互相采样彼此的渲染内容
                // （列表里会看到行内容被折射放大/重复的残影），所以列表行不能共用一个容器
                GlassEffectContainer {
                    shape
                        .fill(.clear)
                        .glassEffect(.clear, in: shape)
                }
            } else {
                // 用户关闭了折射效果（或系统版本不支持）：用更轻的系统磨砂材质
                shape
                    .fill(.ultraThinMaterial)
            }
        } else {
            switch uiStyle {
            case .clear, .liquid:
                shape
                    .fill(.ultraThinMaterial)
            case .compact:
                shape
                    .fill(Color.glassGlassFill.opacity(0.74))
            case .nativeClean:
                shape
                    .fill(Color.glassGlassFill.opacity(0.62))
            }
        }
    }
}

/// 统一表面容器：Apple 简洁样式使用低存在感的平面底色，
/// 其他样式继续沿用原有的玻璃材质，避免页面局部出现不同质感。
struct GlassSurface<S: Shape>: View {
    @AppStorage("glass.uiStyle") private var uiStyleRaw = GlassUIStyle.liquid.rawValue

    let shape: S

    private var uiStyle: GlassUIStyle {
        uiStyleRaw == "outline" ? .clear : (GlassUIStyle(rawValue: uiStyleRaw) ?? .liquid)
    }

    var body: some View {
        GlassPane(shape: shape)
    }
}

// MARK: - 通用卡片（跟随全局 UI 样式）

struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 24
    @AppStorage("glass.uiStyle") private var uiStyleRaw = GlassUIStyle.liquid.rawValue
    @AppStorage(GlassLiquidGlassPreference.key) private var liquidEffects = GlassLiquidGlassPreference.defaultValue
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ViewBuilder var content: () -> Content

    private var uiStyle: GlassUIStyle {
        uiStyleRaw == "outline" ? .clear : (GlassUIStyle(rawValue: uiStyleRaw) ?? .liquid)
    }

    private var isLiquid: Bool {
        uiStyle == .liquid || uiStyle == .nativeClean
    }

    private var resolvedCornerRadius: CGFloat {
        if uiStyle == .compact { return min(cornerRadius, 16) }
        if uiStyle == .nativeClean { return min(cornerRadius, 18) }
        return cornerRadius
    }

    private var resolvedPadding: CGFloat {
        if uiStyle == .compact { return 12 }
        if uiStyle == .nativeClean { return 13 }
        return 16
    }

    var body: some View {
        if isLiquid, reduceTransparency {
            content()
                .padding(resolvedPadding)
                .background(RoundedRectangle(cornerRadius: resolvedCornerRadius, style: .continuous).fill(Color.glassGlassFill.opacity(0.96)))
                .clipShape(RoundedRectangle(cornerRadius: resolvedCornerRadius, style: .continuous))
                .glassCardShadow(radius: 9, y: 3)
        } else if isLiquid {
            if #available(iOS 26, *), liquidEffects {
                // 液态样式：卡片使用 Liquid Glass 实时折射（与 GlassPane 共用同一个开关）
                let cardShape = RoundedRectangle(cornerRadius: resolvedCornerRadius, style: .continuous)
                GlassEffectContainer {
                    content()
                        .padding(resolvedPadding)
                        .glassEffect(.clear, in: cardShape)
                }
            } else {
                // 用户关闭了折射效果（或系统版本不支持）：统一用轻量磨砂材质
                content()
                    .padding(resolvedPadding)
                    .background(RoundedRectangle(cornerRadius: resolvedCornerRadius, style: .continuous).fill(.ultraThinMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: resolvedCornerRadius, style: .continuous))
                    .glassCardShadow(radius: 9, y: 3)
            }
        } else {
            content()
                .padding(resolvedPadding)
                .background {
                    RoundedRectangle(cornerRadius: resolvedCornerRadius, style: .continuous)
                        .fill(uiStyle == .compact ? Color.glassGlassFill.opacity(0.72) : Color.clear)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: resolvedCornerRadius, style: .continuous))
                }
                .clipShape(RoundedRectangle(cornerRadius: resolvedCornerRadius, style: .continuous))
                .glassCardShadow(radius: 9, y: 3)
        }
    }
}

/// 播放/暂停图标切换过渡：iOS 17+ 使用符号替换动画，低版本回退透明度过渡
struct GlassSymbolReplace: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 17, *) {
            content.contentTransition(.symbolEffect(.replace))
        } else if #available(iOS 16, *) {
            content.contentTransition(.opacity)
        } else {
            content
        }
    }
}

/// 播放/暂停 morph 图标：三角播放态与双竖线暂停态共享一个固定画布，避免按钮尺寸跳动。
struct PlayPauseMorphIcon: View {
    let isPlaying: Bool
    var size: CGFloat = 22

    private var progress: CGFloat { isPlaying ? 1 : 0 }

    var body: some View {
        ZStack {
            Image(systemName: "play.fill")
                .font(.system(size: size, weight: .semibold))
                .opacity(1 - progress)
                .scaleEffect(1 - progress * 0.18)
                .offset(x: progress * 5)
            HStack(spacing: max(3, size * 0.18)) {
                RoundedRectangle(cornerRadius: max(1.5, size * 0.08), style: .continuous)
                    .frame(width: max(4, size * 0.24), height: size * 0.86)
                RoundedRectangle(cornerRadius: max(1.5, size * 0.08), style: .continuous)
                    .frame(width: max(4, size * 0.24), height: size * 0.86)
            }
            .opacity(progress)
            .scaleEffect(0.82 + progress * 0.18)
            .offset(x: (1 - progress) * -5)
        }
        .frame(width: size + 6, height: size + 6)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isPlaying)
    }
}


// MARK: - iOS 15 兼容包装（低版本自动降级）

/// iOS 16+ 使用 NavigationStack，iOS 15 回退 NavigationView（堆栈样式）
struct GlassNavigationStack<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 16, *) {
            NavigationStack { content() }
        } else {
            NavigationView { content() }.navigationViewStyle(.stack)
        }
    }
}

/// 带可编程路径的导航堆栈，用于从卡片点击进入统一的详情页。
struct GlassNavigationStackWithPath<Route: Hashable, Content: View>: View {
    @Binding var path: [Route]
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 16, *) {
            NavigationStack(path: $path) { content() }
        } else {
            NavigationView { content() }.navigationViewStyle(.stack)
        }
    }
}

extension View {
    /// iOS 16+ 的类型化导航目的地，低版本保持原有页面结构。
    @ViewBuilder
    func glassNavigationDestination<Route: Hashable, Destination: View>(
        for route: Route.Type,
        @ViewBuilder destination: @escaping (Route) -> Destination
    ) -> some View {
        if #available(iOS 16, *) {
            navigationDestination(for: route, destination: destination)
        } else {
            self
        }
    }
}

/// 弹窗尺寸（自定义枚举，避免在低版本引用 iOS 16 类型）
enum GlassDetent {
    case medium
    case large
    case fraction(CGFloat)
    case height(CGFloat)
}

/// 弹窗尺寸与拖拽指示条：iOS 16+ 生效，低版本全屏展示
struct GlassSheetModifier: ViewModifier {
    let detents: [GlassDetent]
    var dragIndicator: Bool?

    @available(iOS 16, *)
    private static func makeDetents(_ detents: [GlassDetent]) -> Set<PresentationDetent> {
        var result: Set<PresentationDetent> = []
        for detent in detents {
            switch detent {
            case .medium: result.insert(.medium)
            case .large: result.insert(.large)
            case .fraction(let f): result.insert(.fraction(f))
            case .height(let h): result.insert(.height(h))
            }
        }
        return result
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 16, *) {
            if let dragIndicator {
                content
                    .presentationDetents(Self.makeDetents(detents))
                    .presentationDragIndicator(dragIndicator ? .visible : .hidden)
            } else {
                content
                    .presentationDetents(Self.makeDetents(detents))
            }
        } else {
            content
        }
    }
}

extension View {
    /// iOS 16+ 隐藏滚动条，低版本保持默认
    @ViewBuilder
    func glassScrollIndicatorsHidden() -> some View {
        if #available(iOS 16, *) { self.scrollIndicators(.hidden) } else { self }
    }

    /// iOS 16+ 滚动时收起键盘，低版本保持默认
    @ViewBuilder
    func glassScrollDismissesKeyboard() -> some View {
        if #available(iOS 16, *) { self.scrollDismissesKeyboard(.interactively) } else { self }
    }

    /// iOS 16+ 隐藏滚动内容默认背景，低版本保持默认
    @ViewBuilder
    func glassScrollContentBackgroundHidden() -> some View {
        if #available(iOS 16, *) { self.scrollContentBackground(.hidden) } else { self }
    }

    /// 在歌单、排行榜等详情页底部保留可用的迷你播放器。
    func glassDetailMiniPlayer() -> some View {
        modifier(GlassDetailMiniPlayerModifier())
    }
}

private struct GlassDetailMiniPlayerModifier: ViewModifier {
    @EnvironmentObject private var auth: AuthStore
    @EnvironmentObject private var player: PlayerManager
    @EnvironmentObject private var theme: ThemeStore
    @ObservedObject private var favorites = FavoritesStore.shared
    @State private var showPlayer = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if player.currentSong != nil {
                    MiniPlayerView(
                        showPlayer: $showPlayer,
                        presentation: .dock
                    )
                    .environmentObject(player.clock)
                    .environmentObject(theme)
                    .environmentObject(favorites)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .fullScreenCover(isPresented: $showPlayer) {
                // 详情页使用与主页相同的播放页容器，确保顶部下拉手势可以关闭播放器。
                GlassNowPlayingPresentation(
                    isPresented: $showPlayer,
                    usesSystemInteractiveDismissal: false
                ) {
                    PlayerView(isPresented: $showPlayer)
                        .environmentObject(auth)
                        .environmentObject(player)
                        .environmentObject(player.clock)
                        .environmentObject(theme)
                        .environmentObject(favorites)
                }
            }
    }
}

// MARK: - 封面图

struct CoverImage: View {
    let url: URL?
    var size: CGFloat
    var cornerRadius: CGFloat = 12
    /// 封面未加载时的提示文字（播放器大封面用：等待开始播放）；nil 显示中性图标
    var emptyHint: String? = nil

    @Environment(\.displayScale) private var displayScale
    @State private var loadedImage: UIImage?
    @State private var loadFailed = false

    private var pixelSize: Int { CoverImageLoader.pixelBucket(for: size, scale: displayScale) }
    private var requestKey: String { "\(url?.absoluteString ?? "")#\(pixelSize)" }

    // 布局尺寸完全由外层固定容器决定；图片只放在 overlay 中渲染，
    // 加载完成与否都不会改变任何布局尺寸。封面走 CoverImageLoader（内存缓存 + 下采样 + 并发合并），
    // 不再用 AsyncImage，避免列表滚动时反复下载、整图解码。
    var body: some View {
        let image = loadedImage ?? CoverImageLoader.shared.cached(url: url, pixelSize: pixelSize)
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color.glassGlassFill)
            .frame(width: size, height: size)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size, height: size)
                        .clipped()
                } else if url == nil || loadFailed {
                    placeholderIcon
                } else {
                    // 封面加载中：动态声波（大小随封面尺寸），不用系统转圈
                    ZStack {
                        placeholderIcon
                        GlassLoader(size: .compact, color: Color.glassAmber)
                    }
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .task(id: requestKey) {
                guard let url else {
                    loadedImage = nil
                    loadFailed = false
                    return
                }
                if let hit = CoverImageLoader.shared.cached(url: url, pixelSize: pixelSize) {
                    loadedImage = hit
                    loadFailed = false
                    return
                }
                loadedImage = nil
                loadFailed = false
                let image: UIImage? = await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
                    CoverImageLoader.shared.image(url: url, pixelSize: pixelSize) { image in
                        continuation.resume(returning: image)
                    }
                }
                guard !Task.isCancelled else { return }
                loadedImage = image
                loadFailed = (image == nil)
            }
    }

    private var placeholderIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.glassGlassFill)
            if let emptyHint {
                Text(emptyHint)
                    .font(GlassFont.appFont(max(11, min(size * 0.09, 15)), .medium))
                    .foregroundStyle(Color.glassComment)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 8)
            } else {
                // 无封面地址时不再显示占位波形图标，只保留底部的玻璃底色
                EmptyView()
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 会员标识小标（SVIP 金色 / VIP 红色）

struct VIPBadgeView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(GlassFont.appFont(9, .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(text == "SVIP" ? Color(red: 0.85, green: 0.62, blue: 0.18) : Color(red: 0.93, green: 0.25, blue: 0.22)))
    }
}

// MARK: - 玻璃图标按钮（清透 + 按压动效）

struct GlassIconButton: View {
    @EnvironmentObject private var theme: ThemeStore
    @AppStorage("glass.uiStyle") private var uiStyleRaw = GlassUIStyle.liquid.rawValue
    let systemName: String
    var size: CGFloat = 44
    var active = false
    var forceLiquid = false
    let action: () -> Void

    private var isNativeClean: Bool {
        GlassUIStyle(rawValue: uiStyleRaw) == .nativeClean
    }

    var body: some View {
        let _ = theme.accent
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * (isNativeClean ? 0.42 : 0.38), weight: .semibold))
                .foregroundStyle(active ? Color.glassAmber : (isNativeClean ? Color.primary : Color.glassLabel))
                .frame(width: size, height: size)
                .background {
                    if isNativeClean && !forceLiquid {
                        Circle().fill(active ? Color.glassAmber.opacity(0.12) : .clear)
                    } else {
                        GlassPane(shape: Circle())
                    }
                }
                .clipShape(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassPressButtonStyle())
    }
}

// MARK: - 玻璃按钮（清透 + 按压动效）

struct GlassButton: View {
    @EnvironmentObject private var theme: ThemeStore
    @AppStorage("glass.uiStyle") private var uiStyleRaw = GlassUIStyle.liquid.rawValue
    let title: String
    var systemName: String?
    var prominent = false
    let action: () -> Void

    private var isNativeClean: Bool {
        GlassUIStyle(rawValue: uiStyleRaw) == .nativeClean
    }

    var body: some View {
        let _ = theme.accent
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemName {
                    Image(systemName: systemName)
                }
                Text(LocalizedStringKey(title))
            }
            .font(GlassFont.appFont(15, .semibold))
            .foregroundStyle(prominent ? Color.white : Color.glassLabel)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background {
                if prominent {
                    ZStack {
                        GlassPane(shape: Capsule(), forceLiquid: true)
                        Capsule().fill(Color.glassAmber.opacity(0.78))
                    }
                } else if isNativeClean {
                    Capsule().fill(Color.primary.opacity(0.055))
                } else {
                    Capsule().fill(.thinMaterial)
                }
            }
            .overlay {
                if isNativeClean && !prominent {
                    Capsule().strokeBorder(Color.primary.opacity(0.075), lineWidth: 0.7)
                }
            }
            .clipShape(Capsule())
        }
        .buttonStyle(GlassPressButtonStyle())
    }
}

// MARK: - 区块标题

struct SectionHeader: View {
    @AppStorage("glass.uiStyle") private var uiStyleRaw = GlassUIStyle.liquid.rawValue
    let title: String
    var trailing: String?
    var titleColor: Color = Color.glassLabel
    var trailingColor: Color = Color.glassComment
    var onTrailingTap: (() -> Void)?

    private var isNativeClean: Bool {
        GlassUIStyle(rawValue: uiStyleRaw) == .nativeClean
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(LocalizedStringKey(title))
                .font(GlassFont.appFont(isNativeClean ? 26 : 21, .bold))
                .foregroundStyle(titleColor)
            Spacer()
            if let trailing {
                Button {
                    onTrailingTap?()
                } label: {
                    HStack(spacing: 3) {
                        Text(LocalizedStringKey(trailing))
                            .font(GlassFont.appFont(13, .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(trailingColor)
                }
                .buttonStyle(GlassPressButtonStyle(scale: 0.9))
            }
        }
    }
}

// MARK: - 空态 / 错误 / 加载

struct EmptyStateView: View {
    let icon: String
    let text: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Color.glassComment)
            Text(LocalizedStringKey(text))
                .font(GlassFont.appFont(14))
                .foregroundStyle(Color.glassComment)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}

struct ErrorStateView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Color.glassComment)
            Text(message)
                .font(GlassFont.appFont(14))
                .foregroundStyle(Color.glassComment)
                .multilineTextAlignment(.center)
            GlassButton(title: "重试", systemName: "arrow.clockwise", action: retry)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - 加载动画

/// 加载指示：五根胶囊组成的「声波」（与「我的」页声波头像、播放页声波按钮同一母题），
/// 柱子以错开的相位在两种波形间往复起伏；「减弱动态效果」开启时保持静态剪影。
struct GlassLoader: View {
    enum Size {
        case regular   // 整页 / 区块加载
        case compact   // 列表尾、搜索框内的等待
        case mini      // 行内、标题旁
    }

    var size: Size = .regular
    var color: Color = Color.glassAmber
    /// 声波是否起伏：所有加载态（区块 / 搜索框内 / 下拉刷新）都动态显示
    var animating = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = false
    private var shouldAnimate: Bool { animating && !reduceMotion }

    private var barWidth: CGFloat { size == .regular ? 4 : (size == .compact ? 3 : 2) }
    private var spacing: CGFloat { size == .regular ? 5 : (size == .compact ? 3 : 2) }
    private var minHeight: CGFloat { size == .regular ? 8 : (size == .compact ? 6 : 4) }
    private var maxHeight: CGFloat { size == .regular ? 28 : (size == .compact ? 18 : 12) }
    /// 静态剪影：中间高、两侧低
    private let restWave: [Double] = [0.35, 0.7, 1.0, 0.6, 0.3]
    /// 动画时的反相：两侧高、中间低
    private let peakWave: [Double] = [1.0, 0.45, 0.7, 1.0, 0.5]

    var body: some View {
        HStack(alignment: .center, spacing: spacing) {
            ForEach(0..<5, id: \.self) { index in
                let amount = shouldAnimate && phase ? peakWave[index] : restWave[index]
                Capsule()
                    .fill(color.opacity(0.6 + 0.2 * Double(2 - abs(index - 2))))
                    .frame(width: barWidth, height: minHeight + (maxHeight - minHeight) * amount)
                    .animation(
                        shouldAnimate && phase
                            ? .easeInOut(duration: 0.42).repeatForever(autoreverses: true).delay(Double(index) * 0.08)
                            : .easeInOut(duration: 0.2),
                        value: phase
                    )
            }
        }
        .frame(height: maxHeight)
        .onAppear { if shouldAnimate { phase = true } }
        .onDisappear { phase = false }   // 移出视图树即停止 repeatForever 动画，避免后台常驻渲染
        .onChange(of: animating) { _ in phase = shouldAnimate && animating }
        .onChange(of: reduceMotion) { _ in phase = shouldAnimate }
        .accessibilityLabel(Text(glassLocalized("加载中", "Loading")))
    }
}

// MARK: - 下拉刷新（声波指示器，替代系统转圈）

private struct WaveRefreshOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// 下拉刷新状态：用内容在滚动区里的纵向偏移推算拉动距离，松手超过阈值就触发刷新
final class WaveRefreshState: ObservableObject {
    let threshold: CGFloat = 68
    @Published private(set) var pull: CGFloat = 0
    @Published private(set) var refreshing = false
    private var baseline: CGFloat?
    private var baselineSettleUntil = Date.distantPast
    private var baselineTask: DispatchWorkItem?

    /// 顶部声波区域的高度（刷新中固定为阈值，平时跟随拉动距离）
    var headerHeight: CGFloat { refreshing ? threshold : max(0, min(pull, threshold * 1.25)) }
    /// 声波透明度：拉动过程中渐显
    var progress: CGFloat { refreshing ? 1 : min(1, max(0, pull / threshold)) }

    func update(offset: CGFloat) {
        // 第一次拿到偏移时先记为基线（内容顶部在滚动区里的静止位置），之后按差值算拉动距离
        let rest: CGFloat
        if let current = baseline, Date() >= baselineSettleUntil {
            rest = current
        } else {
            // 首次拿到偏移后的 0.5 秒内布局 / 安全区还可能变化，这段时间持续把最新值当基线
            if baseline == nil { baselineSettleUntil = Date().addingTimeInterval(0.5) }
            baseline = offset
            rest = offset
        }
        if !refreshing {
            let delta = offset - rest
            pull = delta > 0 ? delta : 0
        }
    }

    func contentOffset() -> CGFloat { -headerHeight }

    func release(_ action: () async -> Void) async {
        let started: Bool = await MainActor.run {
            guard !refreshing, pull >= threshold else { return false }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { refreshing = true }
            return true
        }
        guard started else { return }
        await action()
        await MainActor.run {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                refreshing = false
                pull = 0
            }
            // 停稳后重置基线
            baselineTask?.cancel()
            let task = DispatchWorkItem { [weak self] in self?.baseline = nil }
            baselineTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: task)
        }
    }
}

/// 放在滚动内容最顶部：高度 = 拉动距离 / 阈值，里面是会动的声波；同时上报自身在滚动区里的偏移
struct WaveRefreshHeader: View {
    @ObservedObject var state: WaveRefreshState

    var body: some View {
        GeometryReader { geo in
            Color.clear.preference(key: WaveRefreshOffsetKey.self, value: geo.frame(in: .named("glassWaveRefresh")).minY)
        }
        .frame(height: state.headerHeight)
        .overlay {
            if state.headerHeight > 4 {
                GlassLoader(size: .compact, animating: true)
                    .opacity(state.progress)
                    .frame(maxWidth: .infinity)
            }
        }
        .clipped()
        .onPreferenceChange(WaveRefreshOffsetKey.self) { offset in
            state.update(offset: offset)
        }
    }
}

struct WaveRefreshModifier: ViewModifier {
    let state: WaveRefreshState
    let action: () async -> Void

    func body(content: Content) -> some View {
        content
            .coordinateSpace(name: "glassWaveRefresh")
            .simultaneousGesture(
                DragGesture(minimumDistance: 14, coordinateSpace: .local)
                    .onEnded { _ in
                        Task { @MainActor in
                            guard state.pull >= state.threshold, !state.refreshing else { return }
                            await state.release(action)
                        }
                    }
            )
    }
}

extension View {
    /// 声波下拉刷新：滚动区顶部放 WaveRefreshHeader，内容用 state.contentOffset() 反向偏移
    func waveRefresh(_ state: WaveRefreshState, action: @escaping () async -> Void) -> some View {
        modifier(WaveRefreshModifier(state: state, action: action))
    }
}

/// 区块加载态：声波加载符号 + 「加载中…」；compact 用于列表尾部 / 搜索框内的小尺寸等待
struct LoadingStateView: View {
    @EnvironmentObject private var theme: ThemeStore
    var compact = false

    var body: some View {
        let _ = theme.accent
        VStack(spacing: compact ? 0 : 10) {
            GlassLoader(size: compact ? .compact : .regular)
            if !compact {
                Text(glassLocalized("加载中…", "Loading…"))
                    .font(GlassFont.appFont(12))
                    .foregroundStyle(Color.glassComment)
            }
        }
        .frame(maxWidth: compact ? nil : .infinity)
        .padding(.vertical, compact ? 10 : 40)
    }
}

// MARK: - 下载进度横幅

/// 顶部悬浮的下载进度胶囊：有下载（歌曲 / 更新包）时出现。单行「图标 + 进度 + 大小」，
/// 进度直接铺在胶囊底色里（已下载部分为强调色淡层），批量时显示「第几首 / 共几首」。
struct DownloadProgressBanner: View {
    @ObservedObject private var center = DownloadProgressCenter.shared

    var body: some View {
        if center.isActive, let first = center.items.first {
            let fraction = first.fraction ?? 0
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.glassAmber)
                Text(progressText(first))
                    .font(GlassFont.appFont(11, .semibold))
                    .foregroundStyle(Color.glassLabel)
                    .lineLimit(1)
                    .fixedSize()
                Text(sizeText(first))
                    .font(GlassFont.appFont(10))
                    .foregroundStyle(Color.glassComment)
                    .lineLimit(1)
                    .fixedSize()
                if center.items.count > 1 {
                    Text("+\(center.items.count - 1)")
                        .font(GlassFont.appFont(10, .semibold))
                        .foregroundStyle(Color.glassComment)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background {
                ZStack(alignment: .leading) {
                    GlassPane(shape: Capsule())
                    // 已下载部分：强调色淡层从左往右铺满
                    GeometryReader { geo in
                        Capsule()
                            .fill(Color.glassAmber.opacity(0.24))
                            .frame(width: max(0, geo.size.width * CGFloat(fraction)))
                    }
                }
            }
            .clipShape(Capsule())
            .glassCardShadow(radius: 9, y: 5)
            .padding(.top, -6)
            .transition(.opacity.combined(with: .move(edge: .top)))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(first.title) \(progressText(first))")
        }
    }

    private func progressText(_ item: DownloadProgressItem) -> String {
        if center.batchTotal > 0 {
            return "\(min(center.batchDone + 1, center.batchTotal))/\(center.batchTotal) · \(percentText(item))"
        }
        return percentText(item)
    }

    private func percentText(_ item: DownloadProgressItem) -> String {
        if let fraction = item.fraction {
            return "\(Int((fraction * 100).rounded()))%"
        }
        return item.receivedText
    }

    private func sizeText(_ item: DownloadProgressItem) -> String {
        guard let total = item.totalText else { return "" }
        return "\(item.receivedText)/\(total)"
    }
}

// MARK: - 二维码

struct QRCodeView: View {
    let text: String
    var size: CGFloat = 220

    var body: some View {
        if let image = Self.generateQR(from: text) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            EmptyView()
        }
    }

    private static func generateQR(from text: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

// MARK: - 当前播放指示（均衡器动效）

struct NowPlayingIndicator: View {
    @EnvironmentObject private var theme: ThemeStore
    @State private var animating = false

    var body: some View {
        let _ = theme.accent
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(Color.glassAmber)
                    .frame(width: 3, height: animating ? 14 : 5)
                    .animation(
                        .easeInOut(duration: 0.35)
                            .repeatForever(autoreverses: true)
                            .delay(Double(index) * 0.12),
                        value: animating
                    )
            }
        }
        .frame(height: 16)
        .onAppear { animating = true }
        .onDisappear { animating = false }
    }
}

// MARK: - 播放进度线（迷你播放器用）

struct ProgressLine: View {
    @EnvironmentObject private var theme: ThemeStore
    let progress: Double
    let duration: Double

    private var ratio: Double {
        guard duration > 0.001 else { return 0 }
        return min(max(progress / duration, 0), 1)
    }

    var body: some View {
        let _ = theme.accent
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.glassComment.opacity(0.25))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color.glassAmber, Color.glassAmber.opacity(0.5)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(geo.size.width * ratio, 6))
                    .shadow(color: Color.glassAmber.opacity(0.5), radius: 3, y: 1)
                    .overlay(alignment: .trailing) {
                        ZStack {
                            // 柔圆光晕（替代生硬方边阴影）
                            Circle()
                                .fill(Color.glassAmber.opacity(0.45))
                                .blur(radius: 4)
                                .frame(width: 14, height: 14)
                            Circle()
                                .fill(Color.glassAmber)
                                .frame(width: 5, height: 5)
                                .shadow(color: Color.glassAmber.opacity(0.8), radius: 2)
                        }
                    }
            }
        }
    }
}
// MARK: - 板块进入动画（首页错落渐入，纯视觉不影响布局）

struct SectionEntrance: ViewModifier {
    @State private var appeared = false
    var delay: Double = 0

    func body(content: Content) -> some View {
        content
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 14)
            .onAppear {
                withAnimation(.easeOut(duration: 0.5).delay(delay)) {
                    appeared = true
                }
            }
    }
}

extension View {
    /// 页面内板块错落渐入：opacity + 轻微上移，不影响布局
    func sectionEntrance(delay: Double = 0) -> some View {
        modifier(SectionEntrance(delay: delay))
    }
}

// MARK: - 全局轻提示（Toast，收藏/歌单等操作反馈用）

@MainActor
final class ToastCenter: ObservableObject {
    static let shared = ToastCenter()

    @Published var message: String?
    private var dismissTask: Task<Void, Never>?
    private var lastShownText: String?
    private var lastShownAt = Date.distantPast

    private init() {}

    func show(_ text: String, duration: Double = 2.2) {
        // 相同内容 1.5 秒内重复触发时合并为一条（避免第三方音源提醒等被弹两次）
        if lastShownText == text, Date().timeIntervalSince(lastShownAt) < 1.5 { return }
        lastShownText = text
        lastShownAt = Date()
        dismissTask?.cancel()
        message = text
        ToastPresenter.shared.show(text, duration: duration)
        dismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }
}

struct ToastView: View {
    @ObservedObject var center: ToastCenter
    @EnvironmentObject private var theme: ThemeStore

    var body: some View {
        let _ = theme.accent
        Text(center.message ?? "")
            .font(GlassFont.appFont(14, .medium))
            .foregroundStyle(Color.glassLabel)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background {
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay {
                        Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.8)
                    }
            }
            .clipShape(Capsule())
            .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
            .padding(.horizontal, 30)
            .padding(.bottom, 92)
            .opacity(center.message == nil ? 0 : 1)
            .offset(y: center.message == nil ? 16 : 0)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: center.message)
            .allowsHitTesting(false)
    }
}


// MARK: - 滑动返回（隐藏系统导航栏的页面也能从左/右边缘滑回）

/// 启用系统的左边缘交互式返回手势（SwiftUI 隐藏导航栏后该手势默认失效）
private struct GlassSwipeBackEnabler: UIViewControllerRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIViewController(context: Context) -> Probe { Probe(coordinator: context.coordinator) }
    func updateUIViewController(_ uiViewController: Probe, context: Context) { uiViewController.configure() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private static var associationKey: UInt8 = 0
        weak var navigationController: UINavigationController?

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let navigationController else { return false }
            // 转场进行中不再开启第二次交互返回，避免手势卡住 / 栈状态异常
            guard navigationController.transitionCoordinator == nil else { return false }
            return navigationController.viewControllers.count > 1
        }

        func attach(to nav: UINavigationController) {
            guard let recognizer = nav.interactivePopGestureRecognizer else { return }
            recognizer.isEnabled = true
            recognizer.delegate = self
            // 保持 coordinator 存活到导航控制器释放：否则页面弹出后 delegate 变 nil，
            // 回到根页面再从左边缘滑动可能触发无效的交互返回导致界面卡住。
            objc_setAssociatedObject(nav, &Self.associationKey, self, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    final class Probe: UIViewController {
        let coordinator: Coordinator

        init(coordinator: Coordinator) {
            self.coordinator = coordinator
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            configure()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            configure()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            configure()
        }

        func configure() {
            var current: UIViewController? = self
            while let vc = current {
                if let nav = vc as? UINavigationController {
                    attach(to: nav)
                    return
                }
                if let nav = vc.navigationController {
                    attach(to: nav)
                    return
                }
                current = vc.parent
            }
        }

        private func attach(to nav: UINavigationController) {
            coordinator.navigationController = nav
            coordinator.attach(to: nav)
        }
    }
}

struct GlassInteractivePopModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            GlassSwipeBackEnabler()
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
        }
    }
}

/// 从屏幕右边缘向左滑动返回（用于隐藏导航栏的推入页面，与系统左边缘返回互补）
struct GlassRightEdgeSwipeBackModifier: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 30, coordinateSpace: .global)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let width = UIScreen.main.bounds.width
                    guard value.startLocation.x > width - 48,
                          dx < -80,
                          abs(dy) < 90,
                          abs(dx) > abs(dy) * 1.4 else { return }
                    dismiss()
                }
        )
    }
}

/// 全屏页面（全屏覆盖 / 自定义顶栏页面）：左边缘右滑或右边缘左滑均可返回
struct GlassEdgeSwipeDismissModifier: ViewModifier {
    var action: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 30, coordinateSpace: .global)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let width = UIScreen.main.bounds.width
                    let startX = value.startLocation.x
                    let fromLeft = startX < 48 && dx > 80
                    let fromRight = startX > width - 48 && dx < -80
                    guard fromLeft || fromRight,
                          abs(dy) < 90,
                          abs(dx) > abs(dy) * 1.4 else { return }
                    if let action {
                        action()
                    } else {
                        GlassSlideBackTransition.perform { dismiss() }
                    }
                }
        )
    }
}

extension View {
    /// 启用系统的左边缘滑动返回（导航推入页面）
    func glassEnableInteractivePop() -> some View {
        modifier(GlassInteractivePopModifier())
    }

    /// 允许从右边缘向左滑返回（导航推入页面）
    func glassRightEdgeSwipeBack() -> some View {
        modifier(GlassRightEdgeSwipeBackModifier())
    }

    /// 全屏页面支持左右边缘滑动返回
    func glassEdgeSwipeDismiss(_ action: (() -> Void)? = nil) -> some View {
        modifier(GlassEdgeSwipeDismissModifier(action: action))
    }
}


// MARK: - 返回转场减速

/// 把当前所有可见窗口的动画速度临时调慢，用于“返回 / 关闭”系统转场动画，结束后平滑恢复
enum GlassSlowTransition {
    private static var pendingSlowCount = 0

    /// 只减速窗口动画，不执行动作（用于已经开始的系统交互返回手势）
    static func slowWindows(speed: Float = 0.62, expectedDuration: TimeInterval = 0.42) {
        guard speed < 1 else { return }
        let windows = activeWindows()
        guard !windows.isEmpty else { return }
        pendingSlowCount += 1
        for window in windows {
            window.layer.speed = speed
        }
        let realDelay = expectedDuration / Double(speed) + 0.08
        DispatchQueue.main.asyncAfter(deadline: .now() + realDelay) {
            pendingSlowCount = max(0, pendingSlowCount - 1)
            guard pendingSlowCount == 0 else { return }
            let now = CACurrentMediaTime()
            for window in windows where abs(window.layer.speed - speed) < 0.0001 {
                let s = Double(speed)
                // 保持本地时间连续，避免恢复时动画跳帧
                window.layer.timeOffset = window.layer.timeOffset * s + now * (1 - s)
                window.layer.speed = 1
            }
        }
    }

    /// 减速窗口动画后执行动作（dismiss / 关闭页面等）
    @discardableResult
    static func perform<Result>(speed: Float = 0.62, expectedDuration: TimeInterval = 0.42, _ action: () -> Result) -> Result {
        slowWindows(speed: speed, expectedDuration: expectedDuration)
        return action()
    }

    private static func activeWindows() -> [UIWindow] {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .filter { !$0.isHidden && $0.alpha > 0 }
    }
}


// MARK: - 景深返回过渡（缩小 + 模糊 + 淡出）

/// 返回 / 关闭页面时的“景深”效果：先给当前页面拍一张快照，真实返回在快照下面完成，
/// 再把快照缩小、虚化并淡出，露出下层页面。
enum GlassDepthTransition {
    private static var activeOverlays: [UIWindow] = []

    static func perform(_ action: @escaping () -> Void) {
        guard let scene = activeWindowScene(),
              let sourceWindow = scene.windows.first(where: { $0.isKeyWindow })
                ?? scene.windows.first(where: { !$0.isHidden && $0.alpha > 0 }),
              !sourceWindow.bounds.isEmpty else {
            action()
            return
        }
        let bounds = sourceWindow.bounds
        let format = UIGraphicsImageRendererFormat()
        format.scale = sourceWindow.screen.scale
        format.opaque = false
        let snapshot = UIGraphicsImageRenderer(bounds: bounds, format: format).image { _ in
            sourceWindow.drawHierarchy(in: bounds, afterScreenUpdates: false)
        }

        let overlay = UIWindow(windowScene: scene)
        overlay.windowLevel = UIWindow.Level.alert + 2
        overlay.backgroundColor = .clear
        overlay.isUserInteractionEnabled = false
        let root = UIViewController()
        root.view.backgroundColor = .clear
        overlay.rootViewController = root
        overlay.isHidden = false

        let container = UIView(frame: bounds)
        container.backgroundColor = .clear
        container.clipsToBounds = true
        let imageView = UIImageView(image: snapshot)
        imageView.frame = container.bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(imageView)

        let blurView = UIVisualEffectView(effect: nil)
        blurView.frame = container.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        blurView.isUserInteractionEnabled = false
        container.addSubview(blurView)
        root.view.addSubview(container)

        activeOverlays.append(overlay)

        // 真实返回（被快照遮住，系统自带的转场观众看不到）
        action()

        let blurAnimator = UIViewPropertyAnimator(duration: 0.42, curve: .easeInOut) {
            blurView.effect = UIBlurEffect(style: .systemUltraThinMaterial)
        }
        blurAnimator.startAnimation()

        UIView.animate(
            withDuration: 0.42,
            delay: 0,
            options: [.curveEaseInOut, .allowUserInteraction],
            animations: {
                container.transform = CGAffineTransform(scaleX: 0.86, y: 0.86)
                container.alpha = 0
                container.layer.cornerRadius = 48
            },
            completion: { _ in
                blurAnimator.stopAnimation(true)
                container.removeFromSuperview()
                overlay.isHidden = true
                overlay.windowScene = nil
                activeOverlays.removeAll { $0 === overlay }
            }
        )
    }

    private static func activeWindowScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
    }
}

/// 导航推入页面：左右边缘滑动返回，使用景深过渡
struct GlassDepthSwipeBackModifier: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 28, coordinateSpace: .global)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let width = UIScreen.main.bounds.width
                    let fromLeft = value.startLocation.x < 48 && dx > 70
                    let fromRight = value.startLocation.x > width - 48 && dx < -70
                    guard fromLeft || fromRight,
                          abs(dy) < 90,
                          abs(dx) > abs(dy) * 1.3 else { return }
                    GlassDepthTransition.perform { dismiss() }
                }
        )
    }
}

/// 临时关闭系统的左边缘交互返回，改用自绘的滑动返回（以统一使用景深过渡）
private struct GlassDisableSystemPopEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Probe { Probe() }
    func updateUIViewController(_ uiViewController: Probe, context: Context) {}

    final class Probe: UIViewController {
        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            disable()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            disable()
        }

        private func disable() {
            var current: UIViewController? = self
            while let vc = current {
                if let nav = vc as? UINavigationController {
                    nav.interactivePopGestureRecognizer?.isEnabled = false
                    return
                }
                if let nav = vc.navigationController {
                    nav.interactivePopGestureRecognizer?.isEnabled = false
                    return
                }
                current = vc.parent
            }
        }
    }
}

extension View {
    func glassDepthSwipeBack() -> some View {
        modifier(GlassDepthSwipeBackModifier())
    }

    func glassDisableSystemPopGesture() -> some View {
        background {
            GlassDisableSystemPopEnabler()
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
        }
    }
}


// MARK: - 侧滑返回（视差）过渡

/// 返回 / 关闭全屏页面时的侧滑+视差过渡：
/// 当前页面整页向右滑出，下层页面从左侧 30% 处滑入并逐渐恢复亮度（原生返回的视差节奏）。
enum GlassSlideBackTransition {
    private static var activeOverlays: [UIWindow] = []
    private static let duration: TimeInterval = 0.42

    static func perform(_ action: @escaping () -> Void) {
        guard let scene = activeWindowScene(),
              let sourceWindow = scene.windows.first(where: { $0.isKeyWindow })
                ?? scene.windows.first(where: { !$0.isHidden && $0.alpha > 0 }),
              !sourceWindow.bounds.isEmpty else {
            action()
            return
        }
        let bounds = sourceWindow.bounds
        let format = UIGraphicsImageRendererFormat()
        format.scale = sourceWindow.screen.scale
        format.opaque = false
        let outgoing = UIGraphicsImageRenderer(bounds: bounds, format: format).image { _ in
            sourceWindow.drawHierarchy(in: bounds, afterScreenUpdates: false)
        }

        let overlay = UIWindow(windowScene: scene)
        overlay.windowLevel = UIWindow.Level.statusBar - 1
        overlay.backgroundColor = .clear
        overlay.isUserInteractionEnabled = false
        let root = UIViewController()
        root.view.backgroundColor = .clear
        overlay.rootViewController = root
        overlay.isHidden = false

        let outgoingView = UIImageView(image: outgoing)
        outgoingView.frame = bounds
        root.view.addSubview(outgoingView)
        activeOverlays.append(overlay)

        // 关闭系统转场（它被快照完全盖住），并让下层页面立即到位，便于截图做视差
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { action() }

        // 等 SwiftUI 把页面真正退掉、并等待系统转场（如播放页 zoom）彻底结束后再截图
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            waitForDismissal(of: sourceWindow, attempts: 25) {
                DispatchQueue.main.async {
            let incoming = UIGraphicsImageRenderer(bounds: bounds, format: format).image { _ in
                sourceWindow.drawHierarchy(in: bounds, afterScreenUpdates: true)
            }
            let incomingView = UIImageView(image: incoming)
            incomingView.frame = bounds.offsetBy(dx: -bounds.width * 0.3, dy: 0)
            let dim = UIView(frame: bounds)
            dim.backgroundColor = UIColor.black.withAlphaComponent(0.16)
            root.view.insertSubview(incomingView, belowSubview: outgoingView)
            root.view.insertSubview(dim, belowSubview: outgoingView)

            UIView.animate(
                withDuration: duration,
                delay: 0,
                options: [.curveEaseInOut, .allowUserInteraction],
                animations: {
                    outgoingView.frame = bounds.offsetBy(dx: bounds.width, dy: 0)
                    incomingView.frame = bounds
                    dim.alpha = 0
                },
                completion: { _ in
                    // 末尾做一次很短的淡出，避免状态栏 / 实时内容差异造成“闪一下”
                    UIView.animate(withDuration: 0.06, animations: {
                        overlay.alpha = 0
                    }, completion: { _ in
                        overlay.isHidden = true
                        overlay.alpha = 1
                        overlay.windowScene = nil
                        activeOverlays.removeAll { $0 === overlay }
                    })
                }
            )
                }
            }
        }
    }

    /// 等系统模态 / 导航转场彻底结束（presentedViewController 变回 nil）再取下层页面快照
    private static func waitForDismissal(of window: UIWindow, attempts: Int, completion: @escaping () -> Void) {
        if attempts <= 0 || !hasPresentedViewController(in: window) {
            DispatchQueue.main.async(execute: completion)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            waitForDismissal(of: window, attempts: attempts - 1, completion: completion)
        }
    }

    private static func hasPresentedViewController(in window: UIWindow) -> Bool {
        guard let root = window.rootViewController else { return false }
        var queue: [UIViewController] = [root]
        var visited = 0
        while !queue.isEmpty, visited < 300 {
            let vc = queue.removeFirst()
            visited += 1
            if vc.presentedViewController != nil { return true }
            queue.append(contentsOf: vc.children)
        }
        return false
    }

    private static func activeWindowScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
    }
}
