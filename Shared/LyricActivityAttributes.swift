import Foundation
import ActivityKit

/// 锁屏 / 灵动岛「桌面歌词」实时活动的数据契约（App 与小组件扩展共用，两端字段必须完全一致）
@available(iOS 16.2, *)
struct LyricActivityAttributes: ActivityAttributes {
    /// 随播放进度变化的状态
    struct ContentState: Codable, Hashable {
        /// 当前歌词行（空 = 还没有歌词）
        var currentLine: String
        /// 下一行歌词
        var nextLine: String
        var isPlaying: Bool
    }

    /// 歌曲名（整个活动周期内不变）
    var songTitle: String
    /// 歌手
    var artist: String
}
