import Foundation

/// UI 测试 / 截图模式：以 `-UITestMode` 启动时注入本地演示歌曲（不联网、不登录）。
///
/// 演示歌曲使用网易云来源 + 负数 id（-1、-2、-3），不会与真实歌曲冲突；
/// 播放地址、歌词、封面全部来自包内资源（`tools/make_demo.py` 生成）。
enum DemoMode {
    static let argument = "-UITestMode"

    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains(argument)
    }

    static let playlistName = "演示歌单"

    static let songs: [Song] = [
        Song(id: -1, name: "晨光", artists: "Glass Demo", album: "液态玻璃演示",
             coverURL: coverURL("demo-cover-1"), duration: 15, source: .netease),
        Song(id: -2, name: "海雾", artists: "Glass Demo", album: "液态玻璃演示",
             coverURL: coverURL("demo-cover-2"), duration: 15, source: .netease),
        Song(id: -3, name: "夜航", artists: "Glass Demo", album: "液态玻璃演示",
             coverURL: coverURL("demo-cover-3"), duration: 15, source: .netease),
    ]

    /// 搜索页「热门歌单」演示数据（离线，用内置封面）
    static let hotPlaylists: [Playlist] = [
        Playlist(id: -101, name: "液态玻璃 · 晨光合集", coverURL: coverURL("demo-cover-1"), trackCount: 12, source: .netease),
        Playlist(id: -102, name: "海雾 | 深夜电台", coverURL: coverURL("demo-cover-2"), trackCount: 8, source: .netease),
        Playlist(id: -103, name: "夜航 · 环节精选", coverURL: coverURL("demo-cover-3"), trackCount: 15, source: .netease),
    ]

    static func isDemoSong(_ song: Song) -> Bool {
        song.id < 0
    }

    static func playbackURL(for song: Song) -> URL? {
        guard isDemoSong(song) else { return nil }
        return Bundle.main.url(forResource: "demo-\(-song.id)", withExtension: "wav")
    }

    private static func coverURL(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "png")
    }

    // 原创示例歌词（仅用于演示与截图）
    private static let lyricsByID: [Int: String] = [
        -1: """
        [00:00.00]晨光落在窗台上
        [00:01.80]玻璃折射出微光
        [00:03.60]昨夜的雾慢慢散开
        [00:05.40]城市在呼吸
        [00:07.20]我把耳机戴上
        [00:09.00]让旋律替我说早安
        [00:10.80]一切都刚刚醒来
        [00:12.60]像液态的光
        [00:14.40]缓缓流淌
        """,
        -2: """
        [00:00.00]海雾漫过防波堤
        [00:01.80]灯塔在远处明灭
        [00:03.60]浪花把 coastline 抹平
        [00:05.40]又重新画一遍
        [00:07.20]我沿着海岸线走
        [00:09.00]脚印被潮水带走
        [00:10.80]雾里的世界很安静
        [00:12.60]只剩心跳和风
        [00:14.40]陪我到天亮
        """,
        -3: """
        [00:00.00]夜航的飞机划过
        [00:01.80]云层下面是灯火
        [00:03.60]每一扇窗都有故事
        [00:05.40]没有人会告诉我
        [00:07.20]我把音量调低
        [00:09.00]让低音贴着耳朵
        [00:10.80]夜色像一块黑玻璃
        [00:12.60]映着我
        [00:14.40]和这首歌
        """,
    ]

    static func lyrics(for song: Song) -> [LyricLine] {
        guard let raw = lyricsByID[song.id] else { return [] }
        return LyricParser.parse(raw)
    }

    /// 首次进入演示模式时写入本地歌单等种子数据（只写本地，不触发平台接口）。
    static func install() {
        guard isEnabled else { return }
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: "beans.disclaimerAccepted")
        defaults.set(false, forKey: "beans.playback.autoResumeLast")
        let store = LocalLibraryStore.shared
        if let existing = store.playlists.first(where: { $0.name == playlistName }) {
            if existing.songs.count != songs.count {
                store.addSongs(songs, to: existing.id)
            }
        } else {
            let playlist = store.createPlaylist(name: playlistName)
            store.addSongs(songs, to: playlist.id)
        }
    }
}
