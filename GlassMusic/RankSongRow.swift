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

/// 榜单详情页的歌曲行：名次 + 歌曲，背景是「封面主色渐变 + 液态玻璃」
struct RankSongRow: View {
    let index: Int
    let song: Song
    let onTap: () -> Void

    @State private var tint = Color(red: 0.32, green: 0.28, blue: 0.26)
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var corner: CGFloat { 18 }

    var body: some View {
        HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(BeansFont.appFont(13, .bold, .rounded))
                .foregroundStyle(index < 3 ? Color(red: 1.0, green: 0.78, blue: 0.35) : Color.white.opacity(0.52))
                .frame(width: 22, alignment: .trailing)
            SongCell(song: song, forceLightText: true, onTap: onTap)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.66), tint.opacity(0.24)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                if !reduceTransparency {
                    BeansGlass(shape: RoundedRectangle(cornerRadius: corner, style: .continuous))
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 0.6)
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .padding(.vertical, 3)
        .task(id: song.coverURL) {
            if let ui = await CoverColorCache.shared.color(for: song.coverURL) {
                withAnimation(.easeInOut(duration: 0.35)) {
                    tint = Color(uiColor: ui)
                }
            }
        }
    }
}
