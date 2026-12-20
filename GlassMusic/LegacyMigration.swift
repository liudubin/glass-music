import Foundation

/// 一次性把旧版「Beans」命名时期的本机数据迁到新的「Glass」命名下，
/// 这样老用户升级后设置、账号、收藏、歌单、播放状态等不会读不到。
enum LegacyMigration {
    /// UserDefaults 键前缀：beans.* → glass.*
    private static let oldDefaultsPrefix = "beans."
    private static let newDefaultsPrefix = "glass."
    /// Documents 下的目录改名对应关系（旧 → 新）
    private static let directoryPairs: [(old: String, new: String)] = [
        ("BeansLogs", "GlassLogs"),
        ("BeansShare", "GlassShare"),
        ("BeansLyricBackground", "GlassLyricBackground"),
        ("BeansWallpapers", "GlassWallpapers"),
    ]

    /// 在 App 启动最早时机调用（GlassApp.init 里，任何 @AppStorage / UserDefaults 读取之前）
    static func runIfNeeded(defaults: UserDefaults = .standard, fileManager: FileManager = .default) {
        migrateDefaults(defaults)
        migrateDirectories(fileManager)
    }

    /// 把 beans.* 的键值复制到 glass.*（新键已存在则保留新值），然后删除旧键
    private static func migrateDefaults(_ defaults: UserDefaults) {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(oldDefaultsPrefix) {
            let newKey = newDefaultsPrefix + key.dropFirst(oldDefaultsPrefix.count)
            if defaults.object(forKey: newKey) == nil, let value = defaults.object(forKey: key) {
                defaults.set(value, forKey: newKey)
            }
            defaults.removeObject(forKey: key)
        }
    }

    /// 把 Documents 下旧命名的目录移动到新命名（新目录已存在则不动）
    private static func migrateDirectories(_ fm: FileManager) {
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        for pair in directoryPairs {
            let from = docs.appendingPathComponent(pair.old, isDirectory: true)
            let to = docs.appendingPathComponent(pair.new, isDirectory: true)
            guard fm.fileExists(atPath: from.path), !fm.fileExists(atPath: to.path) else { continue }
            try? fm.moveItem(at: from, to: to)
        }
    }
}
