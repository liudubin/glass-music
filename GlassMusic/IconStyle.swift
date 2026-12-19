import SwiftUI
import UIKit

/// 逻辑图标位（10 个）：底部 Tab 4 个 + 「我的」页/设置里的 6 个功能图标
enum BeansIconSlot: Int, CaseIterable {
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

    /// 10 个图标在总表里的归一化方形裁剪区（与 BeansIconSlot.allCases 顺序一致）
    var rects: [CGRect] {
        switch self {
        case .ktClay:
            return Self.makeRects([
                [0.0, 0.18262, 0.33002], [0.24609, 0.19922, 0.31811], [0.48926, 0.19922, 0.2907], [0.72002, 0.21973, 0.27998],
                [0.0, 0.55371, 0.19182], [0.14453, 0.5293, 0.22875], [0.31934, 0.54004, 0.20969], [0.47949, 0.54102, 0.21326],
                [0.64551, 0.5459, 0.20254], [0.76291, 0.52637, 0.23709],
            ])
        case .cuteClay:
            return Self.makeRects([
                [0.0, 0.21191, 0.29428], [0.24316, 0.22168, 0.28355], [0.49121, 0.22754, 0.27402], [0.69977, 0.21484, 0.30023],
                [0.00879, 0.58691, 0.18824], [0.16406, 0.57812, 0.20254], [0.34277, 0.60645, 0.17037], [0.48438, 0.57812, 0.20373],
                [0.66016, 0.59961, 0.1799], [0.79865, 0.58398, 0.20135],
            ])
        case .clay3D:
            return Self.makeRects([
                [0.00391, 0.2207, 0.28594], [0.2627, 0.23926, 0.25734], [0.4834, 0.22168, 0.28117], [0.7367, 0.23633, 0.2633],
                [0.00098, 0.56152, 0.19182], [0.16992, 0.55762, 0.1942], [0.34766, 0.5752, 0.16322], [0.4873, 0.55762, 0.20016],
                [0.66504, 0.56738, 0.17395], [0.81176, 0.55859, 0.18824],
            ])
        case .doraemon:
            return Self.makeRects([
                [0.0, 0.1543, 0.31811], [0.21777, 0.14453, 0.35504], [0.47852, 0.17383, 0.29666], [0.68547, 0.16699, 0.31453],
                [0.0, 0.56055, 0.18824], [0.13477, 0.52539, 0.24066], [0.32324, 0.55078, 0.2085], [0.48242, 0.54004, 0.21922],
                [0.6582, 0.56152, 0.18943], [0.76648, 0.52832, 0.23352],
            ])
        case .system:
            return []
        }
    }

    private static func makeRects(_ values: [[CGFloat]]) -> [CGRect] {
        values.map { CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[2]) }
    }
}

/// 从图标总表里裁出单个图标（方形归一化区域）
struct IconSheetCrop: View {
    let sheet: String
    let rect: CGRect

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width
            let k = s / max(rect.width, 0.01)
            Image(sheet)
                .resizable()
                .interpolation(.high)
                .frame(width: k, height: k)
                .offset(x: -rect.minX * k, y: -rect.minY * k)
        }
        .clipped()
    }
}

/// 按当前设置（beans.iconStyle）显示的图标。贴纸风格的圆角奶油底直接裁在图标上。
struct BeansIcon: View {
    let slot: BeansIconSlot
    var size: CGFloat = 28
    @AppStorage("beans.iconStyle") private var styleRaw = AppIconStyle.ktClay.rawValue

    var body: some View {
        let style = AppIconStyle(rawValue: styleRaw) ?? .ktClay
        if let sheet = style.sheet {
            IconSheetCrop(sheet: sheet, rect: style.rects[slot.rawValue])
                .frame(width: size, height: size)
        } else {
            Image(systemName: slot.systemFallback)
                .font(.system(size: size * 0.7, weight: .semibold))
                .foregroundStyle(Color.beansAmber)
                .frame(width: size, height: size)
        }
    }
}

/// 系统底栏（iOS 26 TabView 的 tabItem）用的原色 Tab 图标资源名。
/// tabItem 里的 Image 默认会按模板渲染成纯色块，所以每套风格 × 4 个 Tab 各备一个
/// template-rendering-intent = original 的 imageset。
extension AppIconStyle {
    func tabAsset(for slot: BeansIconSlot) -> String? {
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
            IconSheetCrop(sheet: sheet, rect: style.rects[BeansIconSlot.home.rawValue])
                .frame(width: size, height: size)
                .background(
                    Color.beansLabel.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                )
        } else {
            Image(systemName: BeansIconSlot.home.systemFallback)
                .font(.system(size: size * 0.56, weight: .semibold))
                .foregroundStyle(Color.beansAmber)
                .frame(width: size, height: size)
                .background(Color.beansAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
        }
    }
}

extension RootTab {
    /// 对应的图标位
    var iconSlot: BeansIconSlot {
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
    @AppStorage("beans.iconStyle") private var styleRaw = AppIconStyle.ktClay.rawValue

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
                .foregroundStyle(Color.beansAmber)
        }
    }
}
