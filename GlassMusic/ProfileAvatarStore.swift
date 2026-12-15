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

    static func loadImage() -> UIImage? {
        guard hasCustomAvatar, let data = try? Data(contentsOf: fileURL) else { return nil }
        return UIImage(data: data)
    }

    @discardableResult
    static func save(data: Data) -> Bool {
        guard let image = UIImage(data: data) else { return false }
        let png = image.pngData() ?? data
        do {
            try png.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
