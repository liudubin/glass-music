import AVFoundation
import UIKit

/// 后台保活：切到后台且没在播放时，循环播放一段无声音频，让系统不挂起 App（回到前台 / 开始播放时停止）。
/// 代价是耗电略增；用 mixWithOthers 与别的 App 共存，不打断对方的声音。
/// 所有方法都只在主线程调用（App 生命周期回调 / 播放器 setup）。
final class BackgroundKeepAlive {
    static let shared = BackgroundKeepAlive()
    static let key = "beans.keepAlive"

    private var player: AVAudioPlayer?

    private init() {}

    var isEnabled: Bool {
        UserDefaults.standard.object(forKey: Self.key) as? Bool ?? false
    }

    var isActive: Bool { player?.isPlaying == true }

    /// - Parameter isPlaying: 正在播放时不需要保活（后台音频本身就会让 App 保持运行）
    func startIfEnabled(isPlaying: Bool) {
        guard isEnabled, player == nil else { return }
        guard !isPlaying else { return }
        guard let url = Self.silentFileURL() else {
            BeansLogger.shared.log("后台保活：无声音频文件生成失败", level: .error)
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let silent = try AVAudioPlayer(contentsOf: url)
            silent.numberOfLoops = -1
            silent.volume = 0
            silent.play()
            player = silent
            BeansLogger.shared.log("后台保活：已启动无声音频循环（mixWithOthers）", level: .info)
        } catch {
            BeansLogger.shared.log("后台保活：启动失败 \(error.localizedDescription)", level: .error)
        }
    }

    func stop() {
        guard let current = player else { return }
        current.stop()
        player = nil
        // 恢复用户原本的会话配置（是否与其他音频混音，键与 PlayerManager.mixesWithOthers 一致）
        let mixes = UserDefaults.standard.object(forKey: "beans.audio.mixothers.v1") as? Bool ?? false
        PlayerManager.applyAudioMixPreference(mixes)
        BeansLogger.shared.log("后台保活：已停止", level: .info)
    }

    /// 1 秒 16-bit 单声道 44.1kHz 静音 WAV，首次生成后复用
    private static func silentFileURL() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("glassmusic-silence.wav")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let sampleRate: UInt32 = 44_100
        let samples: UInt32 = sampleRate
        let dataSize: UInt32 = samples * 2
        var data = Data()
        func le32(_ value: UInt32) {
            data.append(contentsOf: [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8((value >> 24) & 0xFF)])
        }
        func le16(_ value: UInt16) {
            data.append(contentsOf: [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF)])
        }
        data.append("RIFF".data(using: .ascii)!)
        le32(36 + dataSize)
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!)
        le32(16)
        le16(1)
        le16(1)
        le32(sampleRate)
        le32(sampleRate * 2)
        le16(2)
        le16(16)
        data.append("data".data(using: .ascii)!)
        le32(dataSize)
        data.append(Data(count: Int(dataSize)))
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }
}
