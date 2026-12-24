import UIKit
import ImageIO

/// 封面图加载：内存缓存 + 按目标像素下采样 + 同一 URL 的并发请求合并。
/// SwiftUI 的 AsyncImage 不做内存缓存、也不下采样：列表快速滚动或同一封面在多处出现时，
/// 会反复走网络并整图解码（46pt 的小封面解码 1000px+ 的原图），是滚动掉帧的常见来源。
final class CoverImageLoader {
    static let shared = CoverImageLoader()

    private let cache = NSCache<NSString, UIImage>()
    private let lock = NSLock()
    private var inFlight: [String: [(UIImage?) -> Void]] = [:]
    private let decodeQueue = DispatchQueue(label: "Glass.CoverImageLoader.decode", qos: .userInitiated, attributes: .concurrent)
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.urlCache = URLCache(memoryCapacity: 24 * 1024 * 1024, diskCapacity: 200 * 1024 * 1024, directory: nil)
        config.httpMaximumConnectionsPerHost = 6
        session = URLSession(configuration: config)
        cache.countLimit = 600
        cache.totalCostLimit = 64 * 1024 * 1024
    }

    /// 把显示尺寸量化成 16px 的档位，避免同一张图因 1~2px 的尺寸差异被重复缓存/解码
    static func pixelBucket(for size: CGFloat, scale: CGFloat) -> Int {
        let px = Int((max(size, 1) * max(scale, 1)).rounded(.up))
        let bucket = ((px + 15) / 16) * 16
        return min(max(bucket, 48), 1024)
    }

    private static func storageKey(_ url: URL, _ pixelSize: Int) -> String {
        "\(url.absoluteString)#\(pixelSize)"
    }

    /// 同步读缓存（body 里可直接用于首帧，避免已缓存的封面先闪一下占位）
    func cached(url: URL?, pixelSize: Int) -> UIImage? {
        guard let url else { return nil }
        return cache.object(forKey: Self.storageKey(url, pixelSize) as NSString)
    }

    /// 异步取图：下载（或读本地文件）→ 后台下采样 → 回调在主线程
    func image(url: URL?, pixelSize: Int, completion: @escaping (UIImage?) -> Void) {
        guard let url else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        let key = Self.storageKey(url, pixelSize)
        lock.lock()
        // 缓存命中判断与 inFlight 注册使用同一把锁，避免完成时再次发起下载。
        if let hit = cache.object(forKey: key as NSString) {
            lock.unlock()
            DispatchQueue.main.async { completion(hit) }
            return
        }
        if inFlight[key] != nil {
            inFlight[key]?.append(completion)
            lock.unlock()
            return
        }
        inFlight[key] = [completion]
        lock.unlock()

        if url.isFileURL {
            decodeQueue.async { [weak self] in
                let image = Self.downsample(url: url, pixelSize: pixelSize)
                self?.finish(key: key, image: image)
            }
        } else {
            var request = URLRequest(url: url)
            request.cachePolicy = .returnCacheDataElseLoad
            session.dataTask(with: request) { [weak self] data, _, _ in
                self?.decodeQueue.async {
                    let image = data.flatMap { Self.downsample(data: $0, pixelSize: pixelSize) }
                    self?.finish(key: key, image: image)
                }
            }.resume()
        }
    }

    private func finish(key: String, image: UIImage?) {
        lock.lock()
        if let image {
            let bytes = (image.cgImage?.bytesPerRow ?? 0) * (image.cgImage?.height ?? 0)
            cache.setObject(image, forKey: key as NSString, cost: max(bytes, 0))
        }
        let callbacks = inFlight.removeValue(forKey: key) ?? []
        lock.unlock()
        DispatchQueue.main.async {
            callbacks.forEach { $0(image) }
        }
    }

    private static func downsample(data: Data, pixelSize: Int) -> UIImage? {
        let options: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, options as CFDictionary) else { return nil }
        return thumbnail(from: source, pixelSize: pixelSize)
    }

    private static func downsample(url: URL, pixelSize: Int) -> UIImage? {
        let options: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary) else { return nil }
        return thumbnail(from: source, pixelSize: pixelSize)
    }

    private static func thumbnail(from source: CGImageSource, pixelSize: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: pixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
