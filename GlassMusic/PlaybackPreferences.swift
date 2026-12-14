import Foundation
import Network

/// 新版设置页：播放来源（自动 / 官方 / 第三方）
enum PlaybackSourceMode: String {
    case auto
    case official
    case thirdParty
}

enum PlaybackPreferences {
    static var sourceMode: PlaybackSourceMode {
        let raw = UserDefaults.standard.string(forKey: "beans.playback.sourceMode") ?? ""
        return PlaybackSourceMode(rawValue: raw) ?? .auto
    }

    /// 按网络类型选择音质：移动网络（按流量计费）自动降级
    static var qualityByNetwork: Bool {
        UserDefaults.standard.bool(forKey: "beans.playback.qualityByNetwork")
    }

    /// 播放失败时切换平台（跨平台匹配同名歌曲），默认开启
    static var crossPlatformFallback: Bool {
        if UserDefaults.standard.object(forKey: "beans.playback.crossPlatformFallback") == nil { return true }
        return UserDefaults.standard.bool(forKey: "beans.playback.crossPlatformFallback")
    }
}

/// 轻量网络状态监听（判断当前网络是否按流量计费，例如蜂窝网络）
final class NetworkMonitor {
    static let shared = NetworkMonitor()
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.liudubin.glassmusic.network")
    private let lock = NSLock()
    private var _isExpensive = false

    var isExpensive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isExpensive
    }

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.lock.lock()
            self._isExpensive = path.isExpensive
            self.lock.unlock()
        }
        monitor.start(queue: queue)
    }
}
