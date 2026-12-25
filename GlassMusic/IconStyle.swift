import SwiftUI
import UIKit

/// 逻辑图标位（10 个）：底部 Tab 4 个 + 「我的」页/设置里的 6 个功能图标
enum GlassIconSlot: Int, CaseIterable {
    case home, search, library, profile, fav, history, font, settings, download, playlist

    /// 「圣诞」风格：SF Symbols 自带的节日符号（只选 iOS 15 就有的，避免低版本崩）
    var christmasSymbol: String {
        switch self {
        case .home: return "house.fill"                 // 房子（屋顶像雪）
        case .search: return "sparkle.magnifyingglass"  // 带闪星的放大镜（iOS 15+）
        case .library: return "books.vertical.fill"
        case .profile: return "person.crop.circle.fill"
        case .fav: return "heart.fill"                  // 爱心 = 礼物上的
        case .history: return "clock.arrow.circlepath"
        case .font: return "textformat"
        case .settings: return "gearshape.fill"
        case .download: return "arrow.down.circle.fill"
        case .playlist: return "music.note.list"
        }
    }

    /// 某个图标位在符号类风格（system / christmas）下该用的 SF Symbol
    func symbol(for style: AppIconStyle) -> String {
        style == .christmas ? christmasSymbol : systemFallback
    }

    /// 「系统符号」风格时使用的 SF Symbol
    var systemFallback: String {
        switch self {
        case .home: return "house.fill"
        case .search: return "magnifyingglass"
        case .library: return "music.note.list"
        case .profile: return "person.crop.circle"
        case .fav: return "square.stack.3d.up.fill"
        case .history: return "clock.arrow.circlepath"
        case .font: return "textformat"
        case .settings: return "gearshape.fill"
        case .download: return "arrow.down.circle.fill"
        case .playlist: return "music.note.list"
        }
    }
}

/// 应用内可选的图标风格。除「系统符号」外，每套都是 1024×1024 的 4+6 图标总表（sheet），
/// 按归一化矩形裁剪出单个图标 —— 一套风格只占 1 张资源图。
enum AppIconStyle: String, CaseIterable, Identifiable {
    case christmas, ktClay, cuteClay, clay3D, doraemon, system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .christmas: return "圣诞"
        case .ktClay: return "KT猫·黏土"
        case .cuteClay: return "可爱黏土"
        case .clay3D: return "软糖3D"
        case .doraemon: return "哆啦A梦"
        case .system: return "系统符号"
        }
    }

    /// 图标总表资源名；nil 表示用 SF Symbols
    var sheet: String? {
        switch self {
        case .christmas: return nil   // 用 SF Symbols 的节日符号，不需要图标总表
        case .ktClay: return "IconSheetKTClay"
        case .cuteClay: return "IconSheetCuteClay"
        case .clay3D: return "IconSheetClay3D"
        case .doraemon: return "IconSheetDoraemon"
        case .system: return nil
        }
    }

    /// 「我的」页右上角主题按钮（月亮）用的图标资源
    var themeAsset: String? {
        (self == .system || self == .christmas) ? nil : "ThemeIcon_\(rawValue)"
    }

    /// 10 个图标在总表里的归一化裁剪区（每个图标自己的包围盒 + 6px 余量，互不相邻）
    var rects: [CGRect] {
        switch self {
        case .ktClay:
            return Self.makeRects([
                [0.01465, 0.21777, 0.27246, 0.25878], [0.29883, 0.22656, 0.21191, 0.26269], [0.51953, 0.22461, 0.23046, 0.24023], [0.75781, 0.25097, 0.23144, 0.21777],
                [0.01367, 0.57910, 0.15918, 0.14160], [0.17871, 0.54883, 0.16015, 0.18945], [0.34961, 0.55761, 0.14941, 0.17382], [0.49902, 0.55957, 0.17382, 0.17675],
                [0.67676, 0.56347, 0.14062, 0.16796], [0.83496, 0.54687, 0.15332, 0.19628],
            ])
        case .cuteClay:
            return Self.makeRects([
                [0.02246, 0.23730, 0.23046, 0.24316], [0.27929, 0.24609, 0.21093, 0.23437], [0.51465, 0.25781, 0.22656, 0.21289], [0.77929, 0.24121, 0.19238, 0.24804],
                [0.02539, 0.60254, 0.15429, 0.15625], [0.19043, 0.59570, 0.15039, 0.16796], [0.36035, 0.62109, 0.13574, 0.14160], [0.51172, 0.59570, 0.14843, 0.16894],
                [0.68066, 0.61523, 0.13867, 0.14941], [0.84082, 0.60156, 0.13476, 0.16699],
            ])
        case .clay3D:
            return Self.makeRects([
                [0.02832, 0.25293, 0.23632, 0.22070], [0.29101, 0.26172, 0.20117, 0.21289], [0.50781, 0.28320, 0.23242, 0.15820], [0.75976, 0.25976, 0.21777, 0.21582],
                [0.01758, 0.58886, 0.15918, 0.13671], [0.18652, 0.57812, 0.16113, 0.15332], [0.36523, 0.58886, 0.12890, 0.13574], [0.50390, 0.57519, 0.16601, 0.16503],
                [0.68261, 0.58203, 0.13867, 0.14453], [0.83886, 0.57422, 0.14453, 0.15625],
            ])
        case .doraemon:
            return Self.makeRects([
                [0.01367, 0.19531, 0.26269, 0.23632], [0.29199, 0.17578, 0.20605, 0.29296], [0.51172, 0.19922, 0.22949, 0.24511], [0.75097, 0.19433, 0.24218, 0.25976],
                [0.01172, 0.58300, 0.15625, 0.14257], [0.17578, 0.54590, 0.15918, 0.19921], [0.35351, 0.56836, 0.14843, 0.17285], [0.50390, 0.55859, 0.17578, 0.18164],
                [0.68652, 0.57715, 0.13183, 0.15722], [0.82910, 0.54883, 0.15820, 0.19335],
            ])
        case .system, .christmas:
            return []
        }
    }

    private static func makeRects(_ values: [[CGFloat]]) -> [CGRect] {
        values.map { CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) }
    }
}

/// 从图标总表里裁出单个图标：按矩形的长边缩放，并在方形 frame 里居中（不改变宽高比）
struct IconSheetCrop: View {
    let sheet: String
    let rect: CGRect

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width
            let k = s / max(max(rect.width, rect.height), 0.0001)   // 归一化 1 单位 = k pt
            let w = rect.width * k
            let h = rect.height * k
            Image(sheet)
                .resizable()
                .interpolation(.high)
                .frame(width: k, height: k)
                .offset(x: -rect.minX * k, y: -rect.minY * k)
                // 先严格裁到 rect 区域（避免非正方形 rect 居中时把相邻图标露出来），再居中放进方形框
                .frame(width: w, height: h, alignment: .topLeading)
                .clipped()
                .frame(width: s, height: s)
        }
    }
}

/// 按当前设置（glass.iconStyle）显示的图标。贴纸风格的圆角奶油底直接裁在图标上。
struct GlassIcon: View {
    let slot: GlassIconSlot
    var size: CGFloat = 28
    @AppStorage("glass.iconStyle") private var styleRaw = AppIconStyle.ktClay.rawValue

    var body: some View {
        let style = AppIconStyle(rawValue: styleRaw) ?? .ktClay
        if let sheet = style.sheet {
            IconSheetCrop(sheet: sheet, rect: style.rects[slot.rawValue])
                .frame(width: size, height: size)
        } else {
            Image(systemName: slot.symbol(for: style))
                .font(.system(size: size * 0.7, weight: .semibold))
                .foregroundStyle(Color.glassAmber)
                .frame(width: size, height: size)
        }
    }
}

/// 系统底栏（iOS 26 TabView 的 tabItem）用的原色 Tab 图标资源名。
/// tabItem 里的 Image 默认会按模板渲染成纯色块，所以每套风格 × 4 个 Tab 各备一个
/// template-rendering-intent = original 的 imageset。
extension AppIconStyle {
    func tabAsset(for slot: GlassIconSlot) -> String? {
        let name: String
        switch slot {
        case .home: name = "home"
        case .search: name = "search"
        case .library: name = "library"
        case .profile: name = "profile"
        default: return nil
        }
        guard self != .system, self != .christmas else { return nil }
        return "TabIcon_\(rawValue)_\(name)"
    }
}

/// 设置页里的图标风格预览（显示该风格的「主页」图标；系统符号则显示房子符号）
struct IconStylePreview: View {
    let style: AppIconStyle
    var size: CGFloat = 44

    var body: some View {
        if let sheet = style.sheet {
            IconSheetCrop(sheet: sheet, rect: style.rects[GlassIconSlot.home.rawValue])
                .frame(width: size, height: size)
                .background(
                    Color.glassLabel.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                )
        } else {
            Image(systemName: GlassIconSlot.home.symbol(for: style))
                .font(.system(size: size * 0.56, weight: .semibold))
                .foregroundStyle(Color.glassAmber)
                .frame(width: size, height: size)
                .background(Color.glassAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
        }
    }
}

extension RootTab {
    /// 对应的图标位
    var iconSlot: GlassIconSlot {
        switch self {
        case .discover: return .home
        case .search: return .search
        case .library: return .library
        case .profile: return .profile
        }
    }
}

/// 「我的」页右上角的主题切换（月亮）图标：跟随当前图标风格；系统符号风格用 SF Symbol
struct ThemeModeIcon: View {
    @AppStorage("glass.iconStyle") private var styleRaw = AppIconStyle.ktClay.rawValue

    var body: some View {
        let style = AppIconStyle(rawValue: styleRaw) ?? .ktClay
        if let asset = style.themeAsset {
            Image(asset)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 27, height: 27)
        } else {
            Image(systemName: "moon.stars.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.glassAmber)
        }
    }
}


// MARK: - 设置页图标（每套风格一张 3 行 × 6 列共 18 个图标的总表）

/// 设置页里的图标位（顺序与 SettingsSheet 总表一致：3 行 × 6 列）
enum SettingsIconSlot: Int, CaseIterable {
    case account, platform, theme, wallpaper, refresh, tabOrder, audio, play, equalizer
    case backup, changelog, update, feedback, donate, diagnostics, cache, disclaimer, runtime

    /// 从设置行传入的 SF Symbol 名映射到图标位
    init?(symbol: String) {
        switch symbol {
        case "person.crop.circle.badge.checkmark": self = .account
        case "checklist": self = .platform
        case "paintpalette.fill": self = .theme
        case "wand.and.stars": self = .wallpaper
        case "speedometer": self = .refresh
        case "arrow.up.arrow.down": self = .tabOrder
        case "waveform": self = .audio
        case "play.circle.fill": self = .play
        case "slider.horizontal.3": self = .equalizer
        case "externaldrive.fill": self = .backup
        case "clock.arrow.circlepath": self = .changelog
        case "checkmark.circle.fill": self = .update
        case "text.bubble.fill": self = .feedback
        case "heart.circle.fill": self = .donate
        case "stethoscope": self = .diagnostics
        case "archivebox.fill": self = .cache
        case "exclamationmark.triangle.fill": self = .disclaimer
        case "iphone": self = .runtime
        default: return nil
        }
    }
}

extension AppIconStyle {
    /// 设置页图标总表资源名；nil 表示用 SF Symbols
    var settingsSheet: String? {
        switch self {
        case .ktClay: return "SettingsSheetKTClay"
        case .cuteClay: return "SettingsSheetCuteClay"
        case .clay3D: return "SettingsSheetClay3D"
        case .doraemon: return "SettingsSheetDoraemon"
        case .system, .christmas: return nil   // 圣诞用 SF Symbols，没有总表
        }
    }

    /// 18 个设置图标在总表里的归一化裁剪区（与 SettingsIconSlot.allCases 顺序一致）
    var settingsRects: [CGRect] {
        switch self {
        case .ktClay:
            return Self.makeRects([
                [0.03320, 0.19531, 0.12890, 0.14843], [0.19824, 0.19043, 0.13183, 0.15234], [0.35644, 0.20117, 0.13183, 0.13769], [0.51953, 0.20410, 0.12695, 0.13671],
                [0.67578, 0.20215, 0.14355, 0.12500], [0.85254, 0.21484, 0.12890, 0.11425], [0.03125, 0.42578, 0.13476, 0.13671], [0.19043, 0.41992, 0.13378, 0.14941],
                [0.35644, 0.42480, 0.13574, 0.13769], [0.51758, 0.43066, 0.12890, 0.13574], [0.67871, 0.41992, 0.14648, 0.15136], [0.84570, 0.41992, 0.13378, 0.14941],
                [0.01660, 0.64648, 0.15234, 0.14355], [0.19336, 0.64843, 0.12988, 0.14257], [0.35937, 0.64746, 0.12988, 0.14355], [0.51367, 0.65039, 0.13574, 0.13378],
                [0.67480, 0.65332, 0.15039, 0.13183], [0.86816, 0.64160, 0.10839, 0.15332],
            ])
        case .cuteClay:
            return Self.makeRects([
                [0.03320, 0.22265, 0.13964, 0.14257], [0.20215, 0.22461, 0.12402, 0.14160], [0.35449, 0.23047, 0.14062, 0.13476], [0.52734, 0.22265, 0.11621, 0.14257],
                [0.67676, 0.23242, 0.13867, 0.13671], [0.84179, 0.23144, 0.14257, 0.13281], [0.02539, 0.43750, 0.14648, 0.13574], [0.19336, 0.43554, 0.14160, 0.13964],
                [0.36621, 0.43750, 0.12500, 0.12890], [0.52148, 0.43457, 0.12988, 0.14160], [0.67480, 0.43066, 0.14843, 0.14746], [0.84375, 0.43554, 0.13867, 0.13769],
                [0.02539, 0.64453, 0.14746, 0.13574], [0.19336, 0.64160, 0.14160, 0.13867], [0.36230, 0.64258, 0.13574, 0.14453], [0.51660, 0.65625, 0.14160, 0.11914],
                [0.67676, 0.64746, 0.14746, 0.13281], [0.86426, 0.64160, 0.10156, 0.14257],
            ])
        case .clay3D:
            return Self.makeRects([
                [0.03320, 0.21093, 0.13867, 0.13476], [0.20215, 0.21484, 0.12597, 0.12988], [0.35937, 0.21777, 0.13476, 0.12695], [0.52734, 0.21191, 0.11718, 0.13378],
                [0.67578, 0.21972, 0.13964, 0.12109], [0.84082, 0.21679, 0.14355, 0.13183], [0.02832, 0.43261, 0.14062, 0.13183], [0.19629, 0.42968, 0.13867, 0.13964],
                [0.36718, 0.43652, 0.11914, 0.12304], [0.52636, 0.42871, 0.11914, 0.14160], [0.67968, 0.42773, 0.13867, 0.14257], [0.84765, 0.42871, 0.13769, 0.14062],
                [0.02832, 0.65039, 0.14355, 0.12500], [0.19336, 0.64355, 0.14160, 0.14160], [0.36621, 0.64258, 0.13085, 0.14648], [0.51465, 0.65136, 0.14160, 0.13281],
                [0.67871, 0.64843, 0.14550, 0.13281], [0.86426, 0.64062, 0.09668, 0.14355],
            ])
        case .doraemon:
            return Self.makeRects([
                [0.01855, 0.17968, 0.15527, 0.15820], [0.19824, 0.16992, 0.12597, 0.16894], [0.35058, 0.18847, 0.14746, 0.14550], [0.51660, 0.18164, 0.12500, 0.15039],
                [0.66699, 0.18847, 0.15722, 0.14257], [0.83984, 0.19043, 0.14648, 0.13574], [0.01562, 0.40722, 0.15722, 0.13964], [0.19238, 0.40820, 0.13867, 0.13867],
                [0.35840, 0.41504, 0.13085, 0.12500], [0.52050, 0.40234, 0.12890, 0.15234], [0.66992, 0.40136, 0.16406, 0.15332], [0.84961, 0.41113, 0.13476, 0.13574],
                [0.01660, 0.64258, 0.15625, 0.13476], [0.19140, 0.62695, 0.14453, 0.14453], [0.36035, 0.62011, 0.14062, 0.16406], [0.51660, 0.63965, 0.14453, 0.13183],
                [0.67578, 0.62793, 0.15918, 0.14941], [0.85937, 0.61523, 0.12011, 0.17871],
            ])
        case .system, .christmas:
            return []
        }
    }
}

/// 设置行左侧的图标：跟随图标风格显示对应的可爱图标；「系统符号」风格或没有对应图标位时退回 SF Symbol
struct GlassSettingsIcon: View {
    let icon: String
    var size: CGFloat = 28
    @AppStorage("glass.iconStyle") private var styleRaw = AppIconStyle.ktClay.rawValue

    var body: some View {
        let style = AppIconStyle(rawValue: styleRaw) ?? .ktClay
        if let sheet = style.settingsSheet,
           let slot = SettingsIconSlot(symbol: icon),
           slot.rawValue < style.settingsRects.count {
            IconSheetCrop(sheet: sheet, rect: style.settingsRects[slot.rawValue])
                .frame(width: size, height: size)
        } else {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.glassAmber)
                .frame(width: 30)
        }
    }
}
