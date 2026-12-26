import SwiftUI
import UIKit

/// 从封面图取主色（用于榜单行「封面颜色渐变 + 液态玻璃」背景），带内存缓存
@MainActor
final class CoverColorCache {
    static let shared = CoverColorCache()

    private let cache = NSCache<NSString, UIColor>()
    private var tasks: [String: Task<UIColor?, Never>] = [:]

    func cachedColor(for url: URL?) -> UIColor? {
        guard let url else { return nil }
        return cache.object(forKey: url.absoluteString as NSString)
    }

    /// 取封面主色（取不到时返回 nil，调用方用默认暗色）
    func color(for url: URL?) async -> UIColor? {
        guard let url else { return nil }
        let key = url.absoluteString
        if let hit = cache.object(forKey: key as NSString) { return hit }
        if let running = tasks[key] { return await running.value }
        let task = Task<UIColor?, Never> {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: data) else { return nil }
            return Self.dominantColor(of: image)
        }
        tasks[key] = task
        let color = await task.value
        tasks[key] = nil
        if let color { cache.setObject(color, forKey: key as NSString) }
        return color
    }

    /// 把图缩成 1×1 取平均色，再提一点饱和度和亮度，避免做背景时发灰
    nonisolated static func dominantColor(of image: UIImage) -> UIColor? {
        let size = CGSize(width: 1, height: 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let cg = rendered.cgImage,
              let data = cg.dataProvider?.data,
              let bytes = CFDataGetBytePtr(data) else { return nil }
        let bitmapInfo = cg.bitmapInfo.rawValue
        let isBGRA = (bitmapInfo & CGBitmapInfo.byteOrder32Little.rawValue) == CGBitmapInfo.byteOrder32Little.rawValue
        let r = CGFloat(isBGRA ? bytes[2] : bytes[0]) / 255
        let g = CGFloat(isBGRA ? bytes[1] : bytes[1]) / 255
        let b = CGFloat(isBGRA ? bytes[0] : bytes[2]) / 255
        let color = UIColor(red: r, green: g, blue: b, alpha: 1)
        return boost(color)
    }

    private nonisolated static func boost(_ color: UIColor) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
        if color.getHue(&h, saturation: &s, brightness: &v, alpha: &a) {
            return UIColor(hue: h, saturation: min(1, max(s, 0.42)), brightness: min(1, max(v, 0.55)), alpha: 1)
        }
        return color
    }
}

/// 榜单详情页的歌曲行：名次 + 歌曲，液态玻璃背景（透出整页的封面主色渐变）
struct RankSongRow: View {
    let index: Int
    let song: Song
    let onTap: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var corner: CGFloat { 18 }

    var body: some View {
        HStack(spacing: GlassListSpacing.row) {
            Text("\(index + 1)")
                .font(GlassFont.appFont(13, .bold, .rounded))
                .foregroundStyle(index < 3 ? Color(red: 1.0, green: 0.78, blue: 0.35) : Color.white.opacity(0.52))
                .frame(width: 22, alignment: .trailing)
            SongCell(song: song, suppressNativeCleanRowGlass: true, forceLightText: true, onTap: onTap)
        }
        // 内部的 SongCell 已经带了 rowVertical 的垂直留白，这一层只补水平方向，避免留白叠两份
        .padding(.horizontal, GlassListSpacing.row)
        .background {
            // 不用 GlassPane（iOS 26 glassEffect）：液态玻璃会把行内容再采样折射一遍，
            // 首行会多出一层内嵌的圆角框残影，滚动时也费 —— 背景是纯深色渐变，静态填充即可
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(Color.white.opacity(reduceTransparency ? 0.06 : 0.10))
        }
        .overlay {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 0.6)
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .padding(.vertical, GlassListSpacing.cardGap / 2)
    }
}
