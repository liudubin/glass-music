import Foundation

/// 持久化详情页歌曲缓存。
/// 详情页优先展示上次成功加载的内容，过期后在后台静默刷新，避免每次进入都先显示转圈。
final class DetailSongsCache {
    static let shared = DetailSongsCache()

    struct Entry: Codable {
        let songs: [Song]
        let savedAt: Date
    }

    private let defaults = UserDefaults.standard
    private let storageKey = "glass.detailSongsCache.v1"
    private let lock = NSLock()
    private let persistenceQueue = DispatchQueue(
        label: "Glass.DetailSongsCache.persistence",
        qos: .utility
    )
    private var entries: [String: Entry]

    /// 详情缓存保留 30 分钟；过期后仍先展示旧内容，再静默请求最新数据。
    let ttl: TimeInterval = 30 * 60

    private init() {
        entries = defaults.data(forKey: storageKey)
            .flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
    }

    func cachedSongs(for key: String) -> Entry? {
        lock.lock()
        defer { lock.unlock() }
        return entries[key]
    }

    func save(_ songs: [Song], for key: String) {
        guard !songs.isEmpty else { return }
        lock.lock()
        entries[key] = Entry(songs: songs, savedAt: Date())
        let snapshot = entries
        lock.unlock()
        persistAsync(snapshot)
    }

    func isFresh(_ entry: Entry, now: Date = Date()) -> Bool {
        now.timeIntervalSince(entry.savedAt) < ttl
    }

    /// 清空全部详情缓存
    /// 持久化占用（字节），供设置页「缓存清理」显示
    func storageSize() -> Int64 {
        Int64(defaults.data(forKey: storageKey)?.count ?? 0)
    }

    func clear() {
        lock.lock()
        entries = [:]
        lock.unlock()
        // 同步排进同一串行队列：等之前排队的持久化落盘完成后再删，删完才返回，
        // 这样设置页紧接着读 storageSize() 时一定是 0，不会被「清理后旧快照又写回」覆盖
        persistenceQueue.sync { [defaults, storageKey] in
            defaults.removeObject(forKey: storageKey)
        }
    }

    private func persistAsync(_ value: [String: Entry]) {
        persistenceQueue.async { [defaults, storageKey] in
            guard let data = try? JSONEncoder().encode(value) else { return }
            defaults.set(data, forKey: storageKey)
        }
    }
}
