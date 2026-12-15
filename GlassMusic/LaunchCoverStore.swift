import SwiftUI
import UIKit

/// 自定义启动封面（开屏图）：保存在 Documents/LaunchCover，应用启动时覆盖默认启动图
enum LaunchCoverStore {
    static let enabledKey = "beans.launchCover.enabled"
    static let fileName = "launch-cover.png"

    private static var directory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("LaunchCover", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var fileURL: URL { directory.appendingPathComponent(fileName) }

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static var hasCustomImage: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    static func loadImage() -> UIImage? {
        guard hasCustomImage, let data = try? Data(contentsOf: fileURL) else { return nil }
        return UIImage(data: data)
    }

    @discardableResult
    static func save(data: Data) -> Bool {
        guard let image = UIImage(data: data) else { return false }
        // 统一转 PNG 存储，避免原始格式/方向问题
        let png = image.pngData() ?? data
        do {
            try png.write(to: fileURL, options: .atomic)
            isEnabled = true
            return true
        } catch {
            return false
        }
    }

    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
        isEnabled = false
    }
}

/// 启动时展示的自定义/默认开屏封面
struct LaunchCoverView: View {
    var body: some View {
        GeometryReader { geo in
            Group {
                if let image = LaunchCoverStore.loadImage() {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image("LaunchBackground")
                        .resizable()
                        .scaledToFill()
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
    }
}
