import Foundation
import ActivityKit

/// 锁屏 / 灵动岛「桌面歌词」：用 ActivityKit 实时活动显示当前歌词行与下一行。
/// 由 PlayerManager 在切歌 / 播放状态变化 / 进度更新时调用，歌词按当前歌曲异步加载。
@available(iOS 16.2, *)
@MainActor
final class DesktopLyricsCenter {
    static let shared = DesktopLyricsCenter()
    /// 设置开关（默认开启）
    static let enabledKey = "glass.liveLyrics.enabled"

    private var activity: Activity<LyricActivityAttributes>?
    private var activitySongKey: String?
    private var song: Song?
    private var lines: [LyricLine] = []
    private var lyricTask: Task<Void, Never>?
    private var lastLineIndex: Int = -2
    private var lastProgress: Double = 0
    private var isPlaying = false

    private var isEnabled: Bool {
        UserDefaults.standard.object(forKey: Self.enabledKey) == nil
            ? true
            : UserDefaults.standard.bool(forKey: Self.enabledKey)
    }

    private var lyricOffset: Double {
        UserDefaults.standard.double(forKey: "glass.lyricOffset")
    }

    private init() {
        // 清掉上次运行残留的实时活动（App 被系统回收后活动可能还挂在锁屏上）
        for stale in Activity<LyricActivityAttributes>.activities {
            Task { await stale.end(nil, dismissalPolicy: .immediate) }
        }
    }

    // MARK: - 播放器回调

    /// 切歌（或清空队列传入 nil）
    func songChanged(_ newSong: Song?) {
        if song?.identityKey == newSong?.identityKey { return }
        song = newSong
        lines = []
        lastLineIndex = -2
        lyricTask?.cancel()
        guard let newSong else {
            endActivity()
            return
        }
        guard isEnabled else { return }
        // 先用歌名 / 歌手起活动，歌词拿到后再更新
        refresh(force: true)
        lyricTask = Task { [weak self] in
            let parsed = await Self.fetchLyrics(for: newSong)
            guard !Task.isCancelled, let self, self.song?.identityKey == newSong.identityKey else { return }
            self.lines = parsed
            self.lastLineIndex = -2
            self.refresh(force: true)
        }
    }

    /// 播放进度更新（PlayerManager 的 0.2s 时间观察者调用）
    func progressChanged(_ progress: Double) {
        lastProgress = progress
        guard isEnabled, song != nil else { return }
        refresh()
    }

    /// 播放 / 暂停状态变化
    func playingChanged(_ playing: Bool) {
        guard isPlaying != playing else { return }
        isPlaying = playing
        guard isEnabled, song != nil else { return }
        refresh(force: true)
    }

    /// 设置里开关切换：关掉时立刻结束活动；打开时用当前歌曲重建
    func enabledChanged(_ enabled: Bool) {
        if enabled {
            lastLineIndex = -2
            refresh(force: true)
        } else {
            endActivity()
        }
    }

    /// 结束当前实时活动
    func endActivity() {
        let current = activity
        activity = nil
        activitySongKey = nil
        lastLineIndex = -2
        if let current {
            Task { await current.end(nil, dismissalPolicy: .immediate) }
        }
    }

    // MARK: - 更新活动内容

    private func refresh(force: Bool = false) {
        guard isEnabled, let song else { return }
        let index: Int? = lines.isEmpty ? nil : LyricTiming.lineIndex(in: lines, progress: lastProgress, offset: lyricOffset)
        let idx = index ?? -1
        if !force && idx == lastLineIndex { return }
        lastLineIndex = idx
        let current = index.flatMap { lines.indices.contains($0) ? lines[$0].text : nil } ?? ""
        let next: String = {
            guard let index, lines.indices.contains(index + 1) else { return "" }
            return lines[index + 1].text
        }()
        let state = LyricActivityAttributes.ContentState(currentLine: current, nextLine: next, isPlaying: isPlaying)
        let content = ActivityContent(state: state, staleDate: nil)

        // 同一首歌：更新现有活动
        if let activity, activity.activityState == .active, activitySongKey == song.identityKey {
            Task { await activity.update(content) }
            return
        }
        // 歌曲变了 / 没有活动：结束旧的，按新歌重建
        if let old = activity {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
            activity = nil
            activitySongKey = nil
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            let attributes = LyricActivityAttributes(songTitle: song.name, artist: song.artists)
            activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
            activitySongKey = song.identityKey
        } catch {
            GlassLogger.shared.log("桌面歌词实时活动创建失败：\(error.localizedDescription)", level: .debug)
        }
    }

    // MARK: - 歌词来源（与播放页 loadLyrics 一致）

    private static func fetchLyrics(for song: Song) async -> [LyricLine] {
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
