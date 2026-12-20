import SwiftUI
import UIKit

/// 逻辑图标位（10 个）：底部 Tab 4 个 + 「我的」页/设置里的 6 个功能图标
enum GlassIconSlot: Int, CaseIterable {
    case home, search, library, profile, fav, history, font, settings, download, playlist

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
    case ktClay, cuteClay, clay3D, doraemon, system

    var id: String { rawValue }

    var title: String {
        switch self {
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
        case .ktClay: return "IconSheetKTClay"
        case .cuteClay: return "IconSheetCuteClay"
        case .clay3D: return "IconSheetClay3D"
        case .doraemon: return "IconSheetDoraemon"
        case .system: return nil
        }
    }

    /// 「我的」页右上角主题按钮（月亮）用的图标资源
    var themeAsset: String? {
        self == .system ? nil : "ThemeIcon_\(rawValue)"
    }

    /// 10 个图标在总表里的归一化裁剪区（每个图标自己的包围盒 + 6px 余量，互不相邻）
    var rects: [CGRect] {
        switch self {
        case .ktClay:
            return Self.makeRects([
                [0.00977, 0.21289, 0.28223, 0.26855], [0.29395, 0.22168, 0.22168, 0.27246], [0.51465, 0.21973, 0.24023, 0.25], [0.75293, 0.24609, 0.24121, 0.22754],
                [0.00879, 0.57422, 0.16895, 0.15137], [0.17383, 0.54395, 0.16992, 0.19922], [0.34473, 0.55273, 0.15918, 0.18359], [0.49414, 0.55469, 0.18359, 0.18652],
                [0.67188, 0.55859, 0.15039, 0.17773], [0.83008, 0.54199, 0.16309, 0.20605],
            ])
        case .cuteClay:
            return Self.makeRects([
                [0.01758, 0.23242, 0.24023, 0.25293], [0.27441, 0.24121, 0.2207, 0.24414], [0.50977, 0.25293, 0.23633, 0.22266], [0.77441, 0.23633, 0.20215, 0.25781],
                [0.02051, 0.59766, 0.16406, 0.16602], [0.18555, 0.59082, 0.16016, 0.17773], [0.35547, 0.61621, 0.14551, 0.15137], [0.50684, 0.59082, 0.1582, 0.17871],
                [0.67578, 0.61035, 0.14844, 0.15918], [0.83594, 0.59668, 0.14453, 0.17676],
            ])
        case .clay3D:
            return Self.makeRects([
                [0.02344, 0.24805, 0.24609, 0.23047], [0.28613, 0.25684, 0.21094, 0.22266], [0.50293, 0.27832, 0.24219, 0.16797], [0.75488, 0.25488, 0.22754, 0.22559],
                [0.0127, 0.58398, 0.16895, 0.14648], [0.18164, 0.57324, 0.1709, 0.16309], [0.36035, 0.58398, 0.13867, 0.14551], [0.49902, 0.57031, 0.17578, 0.1748],
                [0.67773, 0.57715, 0.14844, 0.1543], [0.83398, 0.56934, 0.1543, 0.16602],
            ])
        case .doraemon:
            return Self.makeRects([
                [0.00879, 0.19043, 0.27246, 0.24609], [0.28711, 0.1709, 0.21582, 0.30273], [0.50684, 0.19434, 0.23926, 0.25488], [0.74609, 0.18945, 0.25195, 0.26953],
                [0.00684, 0.57812, 0.16602, 0.15234], [0.1709, 0.54102, 0.16895, 0.20898], [0.34863, 0.56348, 0.1582, 0.18262], [0.49902, 0.55371, 0.18555, 0.19141],
                [0.68164, 0.57227, 0.1416, 0.16699], [0.82422, 0.54395, 0.16797, 0.20312],
            ])
        case .system:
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
            let offX = (s - rect.width * k) / 2 - rect.minX * k
            let offY = (s - rect.height * k) / 2 - rect.minY * k
            Image(sheet)
                .resizable()
                .interpolation(.high)
                .frame(width: k, height: k)
                .offset(x: offX, y: offY)
        }
        .clipped()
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
            Image(systemName: slot.systemFallback)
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
        guard self != .system else { return nil }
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
            Image(systemName: GlassIconSlot.home.systemFallback)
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
        case .system: return nil
        }
    }

    /// 18 个设置图标在总表里的归一化裁剪区（与 SettingsIconSlot.allCases 顺序一致）
    var settingsRects: [CGRect] {
        switch self {
        case .ktClay:
            return Self.makeRects([
                [0.02832, 0.19043, 0.13867, 0.1582], [0.19336, 0.18555, 0.1416, 0.16211], [0.35156, 0.19629, 0.1416, 0.14746], [0.51465, 0.19922, 0.13672, 0.14648],
                [0.6709, 0.19727, 0.15332, 0.13477], [0.84766, 0.20996, 0.13867, 0.12402], [0.02637, 0.4209, 0.14453, 0.14648], [0.18555, 0.41504, 0.14355, 0.15918],
                [0.35156, 0.41992, 0.14551, 0.14746], [0.5127, 0.42578, 0.13867, 0.14551], [0.67383, 0.41504, 0.15625, 0.16113], [0.84082, 0.41504, 0.14355, 0.15918],
                [0.01172, 0.6416, 0.16211, 0.15332], [0.18848, 0.64355, 0.13965, 0.15234], [0.35449, 0.64258, 0.13965, 0.15332], [0.50879, 0.64551, 0.14551, 0.14355],
                [0.66992, 0.64844, 0.16016, 0.1416], [0.86328, 0.63672, 0.11816, 0.16309],
            ])
        case .cuteClay:
            return Self.makeRects([
                [0.02832, 0.21777, 0.14941, 0.15234], [0.19727, 0.21973, 0.13379, 0.15137], [0.34961, 0.22559, 0.15039, 0.14453], [0.52246, 0.21777, 0.12598, 0.15234],
                [0.67188, 0.22754, 0.14844, 0.14648], [0.83691, 0.22656, 0.15234, 0.14258], [0.02051, 0.43262, 0.15625, 0.14551], [0.18848, 0.43066, 0.15137, 0.14941],
                [0.36133, 0.43262, 0.13477, 0.13867], [0.5166, 0.42969, 0.13965, 0.15137], [0.66992, 0.42578, 0.1582, 0.15723], [0.83887, 0.43066, 0.14844, 0.14746],
                [0.02051, 0.63965, 0.15723, 0.14551], [0.18848, 0.63672, 0.15137, 0.14844], [0.35742, 0.6377, 0.14551, 0.1543], [0.51172, 0.65137, 0.15137, 0.12891],
                [0.67188, 0.64258, 0.15723, 0.14258], [0.85938, 0.63672, 0.11133, 0.15234],
            ])
        case .clay3D:
            return Self.makeRects([
                [0.02832, 0.20605, 0.14844, 0.14453], [0.19727, 0.20996, 0.13574, 0.13965], [0.35449, 0.21289, 0.14453, 0.13672], [0.52246, 0.20703, 0.12695, 0.14355],
                [0.6709, 0.21484, 0.14941, 0.13086], [0.83594, 0.21191, 0.15332, 0.1416], [0.02344, 0.42773, 0.15039, 0.1416], [0.19141, 0.4248, 0.14844, 0.14941],
                [0.3623, 0.43164, 0.12891, 0.13281], [0.52148, 0.42383, 0.12891, 0.15137], [0.6748, 0.42285, 0.14844, 0.15234], [0.84277, 0.42383, 0.14746, 0.15039],
                [0.02344, 0.64551, 0.15332, 0.13477], [0.18848, 0.63867, 0.15137, 0.15137], [0.36133, 0.6377, 0.14062, 0.15625], [0.50977, 0.64648, 0.15137, 0.14258],
                [0.67383, 0.64355, 0.15527, 0.14258], [0.85938, 0.63574, 0.10645, 0.15332],
            ])
        case .doraemon:
            return Self.makeRects([
                [0.01367, 0.1748, 0.16504, 0.16797], [0.19336, 0.16504, 0.13574, 0.17871], [0.3457, 0.18359, 0.15723, 0.15527], [0.51172, 0.17676, 0.13477, 0.16016],
                [0.66211, 0.18359, 0.16699, 0.15234], [0.83496, 0.18555, 0.15625, 0.14551], [0.01074, 0.40234, 0.16699, 0.14941], [0.1875, 0.40332, 0.14844, 0.14844],
                [0.35352, 0.41016, 0.14062, 0.13477], [0.51562, 0.39746, 0.13867, 0.16211], [0.66504, 0.39648, 0.17383, 0.16309], [0.84473, 0.40625, 0.14453, 0.14551],
                [0.01172, 0.6377, 0.16602, 0.14453], [0.18652, 0.62207, 0.1543, 0.1543], [0.35547, 0.61523, 0.15039, 0.17383], [0.51172, 0.63477, 0.1543, 0.1416],
                [0.6709, 0.62305, 0.16895, 0.15918], [0.85449, 0.61035, 0.12988, 0.18848],
            ])
        case .system:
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
