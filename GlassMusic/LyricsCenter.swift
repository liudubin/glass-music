import Foundation

/// 歌词中心缓存：播放页 / 悬浮歌词窗 / 锁屏灵动岛歌词共用，同一首歌只请求一次。
@MainActor
final class LyricsCenter: ObservableObject {
    static let shared = LyricsCenter()

    /// 当前歌曲的歌词（悬浮歌词窗直接观察）
    @Published private(set) var lines: [LyricLine] = []

    private var currentKey: String?
    private var cache: [String: [LyricLine]] = [:]
    private var inFlight: [String: Task<[LyricLine], Never>] = [:]

    private init() {}

    /// 悬浮窗 / 播放页用：切歌后调用，发布当前歌曲歌词
    func load(_ song: Song?) async {
        guard let song else {
            currentKey = nil
            lines = []
            return
        }
        let key = song.identityKey
        if currentKey == key { return }
        currentKey = key
        lines = cache[key] ?? []
        let parsed = await lyrics(for: song)
        guard currentKey == key else { return }
        lines = parsed
    }

    /// 取某首歌的歌词（内存缓存 + 同一首并发合并）
    func lyrics(for song: Song) async -> [LyricLine] {
        let key = song.identityKey
        if let hit = cache[key] { return hit }
        if let running = inFlight[key] { return await running.value }
        let task = Task { await Self.fetch(song) }
        inFlight[key] = task
        let parsed = await task.value
        inFlight[key] = nil
        cache[key] = parsed
        if cache.count > 24 { cache.removeAll() }
        if currentKey == key { lines = parsed }
        return parsed
    }

    /// 歌词来源（与播放页原来的 loadLyrics 一致）
    static func fetch(_ song: Song) async -> [LyricLine] {
        if DemoMode.isEnabled, DemoMode.isDemoSong(song) {
            return DemoMode.lyrics(for: song)
        }
        if song.source == .plugin {
            if let raw = await MusicFreePluginManager.shared.lyric(for: song) {
                return LyricParser.parse((raw["rawLrc"] as? String) ?? "", translationRaw: raw["translation"] as? String)
            }
            return []
        }
        if song.source == .kugou, let hash = song.kugouHash {
            let raw = await KugouMusicAPI.shared.lyric(hash: hash, duration: song.duration)
            return LyricParser.parse(raw)
        } else if song.source == .qq, let mid = song.qqMid {
            if let raw = try? await QQMusicAPI.shared.lyric(songmid: mid) {
                return LyricParser.parse(raw)
            }
        } else {
            if let (lrc, tlyric) = try? await NetEaseAPI.shared.lyricWithTranslation(id: song.id) {
                return LyricParser.parse(lrc ?? "", translationRaw: tlyric)
            }
        }
        return []
    }
}
