import AVKit
import AVFoundation
import UIKit
import CoreMedia

/// 画中画「悬浮歌词」——和 QQ 音乐同一种做法：
/// iOS 没有跨 App 的悬浮窗权限，但可以用系统画中画（PiP）。这里用 AVSampleBufferDisplayLayer 作为
/// 画中画内容源（iOS 15+），把歌词画面（当前行 / 下一行 / 进度）逐帧画成 CVPixelBuffer 送进系统 PiP 窗口，
/// 这样它就能浮在桌面和其他 App 之上；不依赖视频文件，也不需要特殊权限。
@MainActor
final class PiPLyricsController: NSObject, ObservableObject {
    static let shared = PiPLyricsController()
    static let enabledKey = "glass.pipLyrics.enabled"

    @Published private(set) var isActive = false

    private var pipController: AVPictureInPictureController?
    private let displayLayer = AVSampleBufferDisplayLayer()
    private var hostView: UIView?
    private var player: PlayerManager?
    private var clock: PlaybackClock?
    private var renderTimer: Timer?
    private var didConfigure = false
    /// 用户手动关掉画中画后，暂停自动重启；下次暂停 / 切歌再恢复
    private var autoStartSuppressed = false
    /// 给非隔离的画中画代理读：当前是否暂停
    nonisolated(unsafe) private var playbackPaused = true

    private override init() { super.init() }

    private var isEnabled: Bool {
        UserDefaults.standard.object(forKey: Self.enabledKey) == nil
            ? true
            : UserDefaults.standard.bool(forKey: Self.enabledKey)
    }

    // MARK: - 配置

    func configure(player: PlayerManager, clock: PlaybackClock) {
        guard !didConfigure else { return }
        didConfigure = true
        self.player = player
        self.clock = clock
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }

        // 系统要求 sampleBufferDisplayLayer 挂在一个处于窗口层级的视图上：放一个 1x1 的透明视图
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        host.backgroundColor = .clear
        host.isUserInteractionEnabled = false
        displayLayer.frame = host.bounds
        displayLayer.videoGravity = .resizeAspect
        host.layer.addSublayer(displayLayer)
        if let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap({ $0.windows })
            .first(where: { $0.isKeyWindow }) ?? UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap({ $0.windows })
            .first {
            window.addSubview(host)
        }
        hostView = host

        let source = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: displayLayer,
            playbackDelegate: self
        )
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = false
        pipController = controller
    }

    // MARK: - 自动启停

    /// 播放状态 / 切歌 / 设置开关变化时调用
    func refreshAutoStart() {
        guard let pipController, let player else { return }
        if !isEnabled {
            autoStartSuppressed = false
            stop()
            return
        }
        if !player.isPlaying {
            // 暂停后允许下次播放重新自动启动
            autoStartSuppressed = false
            playbackPaused = true
            return
        }
        guard player.currentSong != nil else { return }
        guard !pipController.isPictureInPictureActive, !autoStartSuppressed else { return }
        playbackPaused = false
        // 先送一帧，避免画中画窗口出现黑屏
        enqueueFrame()
        pipController.startPictureInPicture()
    }

    func stop() {
        if let pipController, pipController.isPictureInPictureActive {
            pipController.stopPictureInPicture()
        }
    }

    // MARK: - 画中画启停回调

    private func handleDidStart() {
        isActive = true
        startRenderTimer()
    }

    private func handleDidStop() {
        isActive = false
        stopRenderTimer()
        // 用户手动关掉了画中画：本次播放内不再自动弹
        if isEnabled { autoStartSuppressed = true }
    }

    private func startRenderTimer() {
        stopRenderTimer()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.enqueueFrame() }
        }
        RunLoop.main.add(timer, forMode: .common)
        renderTimer = timer
    }

    private func stopRenderTimer() {
        renderTimer?.invalidate()
        renderTimer = nil
    }

    // MARK: - 歌词画面 → 画中画帧

    private struct FrameState {
        let title: String
        let artist: String
        let current: String
        let next: String
        let progress: Double
    }

    private func currentState() -> FrameState {
        let song = player?.currentSong
        let lines = LyricsCenter.shared.lines
        let progress = clock?.progress ?? 0
        let offset = UserDefaults.standard.double(forKey: "glass.lyricOffset")
        let index: Int? = lines.isEmpty ? nil : LyricTiming.lineIndex(in: lines, progress: progress, offset: offset)
        var current = ""
        var next = ""
        if let index, lines.indices.contains(index) {
            current = lines[index].text
            if lines.indices.contains(index + 1) { next = lines[index + 1].text }
        } else if !lines.isEmpty {
            current = "♪"
        } else if let song {
            current = song.name
        }
        return FrameState(
            title: song?.name ?? "未在播放",
            artist: song?.artists ?? "",
            current: current.isEmpty ? "♪" : current,
            next: next,
            progress: clock.flatMap { c in c.duration > 0 ? min(max(c.progress / c.duration, 0), 1) : 0 } ?? 0
        )
    }

    private func enqueueFrame() {
        guard let sample = makeSampleBuffer() else { return }
        if displayLayer.status == .failed { displayLayer.flush() }
        displayLayer.enqueue(sample)
    }

    private func makeSampleBuffer() -> CMSampleBuffer? {
        let state = currentState()
        let size = CGSize(width: 480, height: 200)
        // 跟随「自定义字体」与歌词字号设置：全局字体（FontManager.appUIFont 已带字号缩放）优先，否则系统字体
        let lyricFontSize = UserDefaults.standard.double(forKey: "glass.lyricFontSize")
        let factor = min(1.5, max(0.8, (lyricFontSize <= 0 ? 17 : lyricFontSize) / 17))
        let currentFont = FontManager.appUIFont(30 * factor, .semibold)
        let nextFont = FontManager.appUIFont(17 * factor, .regular)
        let topFont = FontManager.appUIFont(13, .medium)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let colors = [
                UIColor(red: 0.10, green: 0.10, blue: 0.12, alpha: 1).cgColor,
                UIColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 1).cgColor
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            // 顶部：歌名 · 歌手
            let top = "♪ \(state.title)\(state.artist.isEmpty ? "" : " — \(state.artist)")" as NSString
            let topAttrs: [NSAttributedString.Key: Any] = [
                .font: topFont,
                .foregroundColor: UIColor.white.withAlphaComponent(0.55)
            ]
            top.draw(in: CGRect(x: 22, y: 14, width: size.width - 44, height: 20), withAttributes: topAttrs)
            // 当前歌词行
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingTail
            paragraph.alignment = .center
            let current = state.current as NSString
            let currentAttrs: [NSAttributedString.Key: Any] = [
                .font: currentFont,
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph
            ]
            current.draw(in: CGRect(x: 22, y: 54, width: size.width - 44, height: 62), withAttributes: currentAttrs)
            // 下一行
            if !state.next.isEmpty {
                let next = state.next as NSString
                let nextAttrs: [NSAttributedString.Key: Any] = [
                    .font: nextFont,
                    .foregroundColor: UIColor.white.withAlphaComponent(0.5),
                    .paragraphStyle: paragraph
                ]
                next.draw(in: CGRect(x: 22, y: 118, width: size.width - 44, height: 36), withAttributes: nextAttrs)
            }
            // 底部进度条
            let barRect = CGRect(x: 22, y: size.height - 22, width: size.width - 44, height: 3)
            cg.setFillColor(UIColor.white.withAlphaComponent(0.18).cgColor)
            cg.fill(barRect)
            cg.setFillColor(UIColor.white.withAlphaComponent(0.8).cgColor)
            cg.fill(CGRect(x: barRect.minX, y: barRect.minY, width: barRect.width * CGFloat(state.progress), height: barRect.height))
        }
        return Self.sampleBuffer(from: image)
    }

    // MARK: - UIImage → CMSampleBuffer

    private static func sampleBuffer(from image: UIImage) -> CMSampleBuffer? {
        guard let pixelBuffer = pixelBuffer(from: image) else { return nil }
        var formatDescription: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescriptionOut: &formatDescription
        ) == noErr, let format = formatDescription else { return nil }
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 2),
            presentationTimeStamp: CMTime(value: Int64(Date().timeIntervalSince1970 * 1000), timescale: 1000),
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescription: format,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        ) == noErr, let buffer = sampleBuffer else { return nil }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: true) {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                dict,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
            )
        }
        return buffer
    }

    private static func pixelBuffer(from image: UIImage) -> CVPixelBuffer? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else { return nil }
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary
        ]
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pixelBuffer
        )
        guard status == kCVReturnSuccess, let buffer = pixelBuffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}

// MARK: - AVPictureInPictureControllerDelegate

extension PiPLyricsController: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in self.handleDidStart() }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in self.handleDidStop() }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        Task { @MainActor in
            self.autoStartSuppressed = false
            GlassLogger.shared.log("画中画悬浮歌词启动失败：\(error.localizedDescription)", level: .warn)
        }
    }

    nonisolated func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        DispatchQueue.main.async { completionHandler(true) }
    }
}

// MARK: - AVPictureInPictureSampleBufferPlaybackDelegate

extension PiPLyricsController: AVPictureInPictureSampleBufferPlaybackDelegate {
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {
        Task { @MainActor in
            self.playbackPaused = !playing
            if let player = self.player, player.isPlaying != playing {
                player.togglePlayPause()
            }
        }
    }

    nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        playbackPaused
    }

    nonisolated func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        didTransitionToRenderSize newRenderSize: CMVideoDimensions
    ) {}

    nonisolated func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        skipByInterval skipInterval: CMTime,
        completion completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }
}
