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
    case ktClay, cuteClay, clay3D, glass, line, duotone, system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ktClay: return "KT猫·黏土"
        case .cuteClay: return "可爱黏土"
        case .clay3D: return "软糖3D"
        case .glass: return "液态玻璃"
        case .line: return "极简线条"
        case .duotone: return "圆润双色"
        case .system: return "系统符号"
        }
    }

    /// 图标总表资源名；nil 表示用 SF Symbols
    var sheet: String? {
        switch self {
        case .ktClay: return "IconSheetKTClay"
        case .cuteClay: return "IconSheetCuteClay"
        case .clay3D: return "IconSheetClay3D"
        case .glass: return "IconSheetGlass"
        case .line: return "IconSheetLine"
        case .duotone: return "IconSheetDuotone"
        case .system: return nil
        }
    }

    /// 10 个图标在总表里的归一化方形裁剪区（与 BeansIconSlot.allCases 顺序一致）
    var rects: [CGRect] {
        switch self {
        case .ktClay:
            return Self.makeRects([
                [0.0, 0.18867, 0.33359], [0.23896, 0.19843, 0.32287], [0.47013, 0.19083, 0.32049], [0.66879, 0.1967, 0.33121],
                [0.0, 0.55617, 0.20016], [0.15262, 0.53006, 0.24066], [0.32524, 0.53374, 0.23232], [0.48644, 0.52843, 0.23709],
                [0.65754, 0.54133, 0.22398], [0.75814, 0.52702, 0.24186],
            ])
        case .cuteClay:
            return Self.makeRects([
                [0.0, 0.17912, 0.33121], [0.22583, 0.17944, 0.32764], [0.47999, 0.17042, 0.30857], [0.66283, 0.17956, 0.33717],
                [0.0, 0.53547, 0.22398], [0.14589, 0.52821, 0.23947], [0.30263, 0.52333, 0.23947], [0.45352, 0.52041, 0.2502],
                [0.63817, 0.54003, 0.22756], [0.75338, 0.51976, 0.24662],
            ])
        case .clay3D:
            return Self.makeRects([
                [0.0, 0.22271, 0.29189], [0.23897, 0.22433, 0.28475], [0.48452, 0.2189, 0.27998], [0.70811, 0.22173, 0.29189],
                [0.00775, 0.56244, 0.17395], [0.15264, 0.54424, 0.20254], [0.32021, 0.55215, 0.19062], [0.47637, 0.54424, 0.20254],
                [0.64785, 0.55312, 0.19062], [0.79984, 0.55031, 0.20016],
            ])
        case .glass:
            return Self.makeRects([
                [0.00897, 0.21845, 0.2633], [0.25344, 0.22072, 0.25973], [0.49361, 0.21627, 0.25496], [0.72598, 0.2165, 0.27402],
                [0.01317, 0.56103, 0.16799], [0.17264, 0.55105, 0.18109], [0.33023, 0.55973, 0.17156], [0.4808, 0.55063, 0.18586],
                [0.65364, 0.55647, 0.17514], [0.81018, 0.55041, 0.18824],
            ])
        case .line:
            return Self.makeRects([
                [0.03026, 0.24267, 0.22756], [0.27937, 0.25691, 0.20492], [0.50456, 0.2404, 0.24186], [0.76494, 0.25762, 0.20254],
                [0.03084, 0.56111, 0.14535], [0.1949, 0.56014, 0.14535], [0.36133, 0.57324, 0.11914], [0.50252, 0.56063, 0.14535],
                [0.66766, 0.5617, 0.13344], [0.83146, 0.56241, 0.14178],
            ])
        case .duotone:
            return Self.makeRects([
                [0.00479, 0.19229, 0.26092], [0.25879, 0.20508, 0.23828], [0.48614, 0.18292, 0.27283], [0.75076, 0.20145, 0.24066],
                [0.00981, 0.54253, 0.17275], [0.17148, 0.54502, 0.1668], [0.33987, 0.55472, 0.15131], [0.48996, 0.53977, 0.17633],
                [0.66355, 0.54979, 0.15727], [0.82264, 0.54627, 0.16918],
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
                .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
        } else {
            Image(systemName: slot.systemFallback)
                .font(.system(size: size * 0.7, weight: .semibold))
                .foregroundStyle(Color.beansAmber)
                .frame(width: size, height: size)
        }
    }
}

/// 把某个风格的图标渲染成 UIImage（系统底栏的 tabItem 只认 Image，所以先渲染再给）
@MainActor
final class AppIconArtCache {
    static let shared = AppIconArtCache()
    private var cache: [String: UIImage] = [:]

    func image(slot: BeansIconSlot, size: CGFloat, style: AppIconStyle) -> UIImage? {
        guard let sheet = style.sheet else { return nil }
        guard #available(iOS 16.0, *) else { return nil }
        let key = "\(style.rawValue)-\(slot.rawValue)-\(Int(size))"
        if let cached = cache[key] { return cached }
        let content = IconSheetCrop(sheet: sheet, rect: style.rects[slot.rawValue])
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        renderer.isOpaque = false
        guard let ui = renderer.uiImage else { return nil }
        cache[key] = ui
        return ui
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
                .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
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
