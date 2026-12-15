import SwiftUI
import UIKit

/// 用户自定义头像：保存在 Documents/ProfileAvatar/avatar.png，优先于账号头像展示
enum ProfileAvatarStore {
    static let fileName = "avatar.png"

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
