import SwiftUI
import UIKit

/// 用户自定义头像：保存在 Documents/ProfileAvatar/avatar.png，优先于账号头像展示。
/// 单例 ObservableObject：save / clear 后 revision 变化，所有展示头像的位置会自动实时刷新。
final class ProfileAvatarStore: ObservableObject {
    static let shared = ProfileAvatarStore()
    static let fileName = "avatar.png"

    /// 每次头像保存 / 清除递增；观察 ProfileAvatarStore.shared 的视图会自动重绘
    @Published private(set) var revision = 0

    private init() {}

    private static var directory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("ProfileAvatar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var fileURL: URL { directory.appendingPathComponent(fileName) }

    static var hasCustomAvatar: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    private static let cacheLock = NSLock()
    private static var cachedImage: UIImage?
    private static var didLoadCache = false

    private static func bumpRevision() {
        if Thread.isMainThread {
            shared.revision += 1
        } else {
            DispatchQueue.main.async { shared.revision += 1 }
        }
    }

    /// 读出并缓存自定义头像（超过 512px 自动缩小，避免大图反复解码卡顿）
    static func loadImage() -> UIImage? {
        cacheLock.lock()
        if didLoadCache {
            let image = cachedImage
            cacheLock.unlock()
            return image
        }
        cacheLock.unlock()
        guard hasCustomAvatar, let data = try? Data(contentsOf: fileURL), let image = UIImage(data: data) else {
            cacheLock.lock()
            cachedImage = nil
            didLoadCache = true
            cacheLock.unlock()
            return nil
        }
        let resized = downscale(image, maxSide: 512)
        cacheLock.lock()
        cachedImage = resized
        didLoadCache = true
        cacheLock.unlock()
        return resized
    }

    @discardableResult
    static func save(data: Data) -> Bool {
        guard let image = UIImage(data: data) else { return false }
        let resized = downscale(image, maxSide: 512)
        let png = resized.pngData() ?? data
        do {
            try png.write(to: fileURL, options: .atomic)
            cacheLock.lock()
            cachedImage = resized
            didLoadCache = true
            cacheLock.unlock()
            bumpRevision()
            return true
        } catch {
            return false
        }
    }

    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
        cacheLock.lock()
        cachedImage = nil
        didLoadCache = true
        cacheLock.unlock()
        bumpRevision()
    }

    private static func downscale(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxSide, longest > 0 else { return image }
        let scale = maxSide / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
