import Foundation

/// 队列变动时写完整快照。普通播放和切歌只更新固定大小的位置记录。
final class PlaybackStateStore {
    struct Snapshot: Codable {
        let queue: [Song]
        var currentIndex: Int
        var progress: Double
        var duration: Double
        let savedAt: Date
        // 旧版快照没有 ID，首次保存时自动升级。
        let id: UUID?
    }

    private struct Position: Codable {
        let snapshotID: UUID
        let currentIndex: Int
        let progress: Double
        let duration: Double
    }

    private let defaults: UserDefaults
    private let snapshotKey = "beans.player.playbackState.v1"
    private let positionKey = "beans.player.playbackPosition.v1"
    private var snapshotID: UUID?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func invalidateQueue() {
        snapshotID = nil
    }

    func save(queue: [Song], currentIndex: Int, progress: Double, duration: Double) {
        guard queue.indices.contains(currentIndex) else {
            invalidateQueue()
            defaults.removeObject(forKey: snapshotKey)
            defaults.removeObject(forKey: positionKey)
            return
        }

        if let snapshotID {
            let position = Position(snapshotID: snapshotID, currentIndex: currentIndex,
                                    progress: progress, duration: duration)
            if let data = try? JSONEncoder().encode(position) {
                defaults.set(data, forKey: positionKey)
            }
        } else {
            let id = UUID()
            let snapshot = Snapshot(queue: queue, currentIndex: currentIndex, progress: progress,
                                    duration: duration, savedAt: Date(), id: id)
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            defaults.set(data, forKey: snapshotKey)
            snapshotID = id
            defaults.removeObject(forKey: positionKey)
        }
    }

    func restore() -> Snapshot? {
        guard let data = defaults.data(forKey: snapshotKey),
              var snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
              !snapshot.queue.isEmpty else { return nil }

        // 两个键可能在不同时间落盘，不能把上个队列的进度套到新队列。
        if let id = snapshot.id,
           let data = defaults.data(forKey: positionKey),
           let position = try? JSONDecoder().decode(Position.self, from: data),
           position.snapshotID == id, snapshot.queue.indices.contains(position.currentIndex) {
            snapshot.currentIndex = position.currentIndex
            snapshot.progress = position.progress
            snapshot.duration = position.duration
        }
        return snapshot
    }
}
