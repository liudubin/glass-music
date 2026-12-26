import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

enum PlayMode: String, CaseIterable, Identifiable {
    case sequential
    case repeatOne
    case shuffle

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .sequential: return "repeat"
        case .repeatOne: return "repeat.1"
        case .shuffle: return "shuffle"
        }
    }

    var title: String {
        switch self {
        case .sequential: return "顺序播放"
        case .repeatOne: return "单曲循环"
        case .shuffle: return "随机播放"
        }
    }
}

final class PlaybackClock: ObservableObject {
    /// 播放进度（由 PlaybackClock 发布，只驱动播放器 / 迷你播放器 / 歌词刷新）
    @Published private(set) var progress: Double = 0
    @Published private(set) var duration: Double = 0

    func update(progress: Double? = nil, duration: Double? = nil) {
        let apply = {
            if let progress, abs(progress - self.progress) > 0.01 {
                self.progress = progress
            }
            if let duration, abs(duration - self.duration) > 0.01 {
                self.duration = duration
            }
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }
}

final class PlayerManager: NSObject, ObservableObject {
    @Published var queue: [Song] = [] {
        didSet {
            playbackStore.invalidateQueue()
            // 队列变了：之前算出来的「下一首」可能已经不是下一首，作废预解析结果
            invalidatePrefetchedPlayback()
        }
    }
    @Published var currentIndex = 0
    @Published var isPlaying = false
    @Published var isBuffering = false
    @Published var loadFailed = false
    /// 切歌代次：防止旧歌的 URL 解析任务覆盖新歌（快速切歌时）
    private var loadGeneration = 0

    /// 下一首播放地址的预解析结果：歌曲真正轮到播放时直接建播放器，省掉「播完 → 联网解析 → 起播」这段空白。
    /// private：里面的 ThirdPartyVIPNotice 是 private 类型，Swift 要求包含它的类型不能比它更开放。
    private struct PrefetchedPlayback {
        let urlString: String?
        let resolvedThirdParty: UnblockService.Resolved?
        let qqOfficialBR: String?
        let attemptedQQOfficialBRs: [String]
        let pluginHeaders: [String: String]
        let thirdPartyVIPNotice: ThirdPartyVIPNotice?
        /// 解析时的音质设置；用户中途改了音质就作废
        let quality: GlassAudioQuality
        let thirdPartyQuality: ThirdPartyAudioQuality
        let createdAt: Date
    }
    private var prefetchedPlayback: [String: PrefetchedPlayback] = [:]
    private var prefetchTask: Task<Void, Never>?
    /// 预解析结果有效期：平台返回的播放地址通常几十分钟过期，这里保守取 10 分钟
    private static let prefetchTTL: TimeInterval = 10 * 60
    /// 第三方插件歌曲播放地址所需的请求头（每次解析时重置）
    private var pluginPlaybackHeaders: [String: String] = [:]
    let clock = PlaybackClock()
    /// 播放进度不直接发布，避免所有观察 PlayerManager 的页面 5Hz 重绘；统一通过 clock 发布
    var progress: Double = 0 {
        didSet { clock.update(progress: progress) }
    }
    var duration: Double = 0 {
        didSet { clock.update(duration: duration) }
    }
    @Published var playMode: PlayMode = .sequential {
        didSet {
            guard oldValue != playMode else { return }
            defaults.set(playMode.rawValue, forKey: playModeKey)
        }
    }
    @Published var rate: Double = 1.0
    @Published var sleepTimerEndsAt: Date?
    @Published var sleepTimerRemaining: Int = 0
    @Published var history: [Song] = []
    @Published var playCounts: [String: Int] = [:]
    /// 累计听歌时长（秒），用于「我的」页展示
    @Published var totalListeningSeconds: Double = 0
    private var listeningAccumulator: Double = 0

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failureObserver: NSObjectProtocol?
    private var itemStatusObserver: NSKeyValueObservation?
    private var timeControlStatusObserver: NSKeyValueObservation?
    private var equalizerSettingsObserver: NSObjectProtocol?
    private var playbackConfirmed = false
    private var pendingThirdPartyVIPNotice: ThirdPartyVIPNotice?
    private var sessionConfigured = false
    private var systemPlaybackPrepared = false
    /// 播放器设置面板打开时暂停进度发布：面板下面还在实时渲染播放页做预览，
    /// 5Hz 的进度刷新会让整个播放页跟着重建、面板滑动掉帧（面板不需要看进度）。
    var suppressProgressPublishing = false
    private var routeObserverInstalled = false
    private var interruptionObserverInstalled = false
    private var remoteCommandsInstalled = false
    private var playOrder: [Int] = []
    private var orderPosition = 0
    private var sleepTimer: Timer?
    private var lastCountedSongID: String?
    private var wasPlayingBeforeInterruption = false
    private var lastPublishedProgress: Double = -1
    private var lastPersistedProgress: Double = -1
    private var lastNowPlayingArtworkKey: String?
    /// 酷狗高音质地址在部分账号/系统上会返回但无法由 AVPlayer 打开；每首歌只自动降级一次。
    private var kugouStandardFallbackSongKey: String?
    /// 第三方地址偶发过期或节点不可用时，按失败域名重试，避免同一节点反复进入播放器。
    private var thirdPartyRetryExcludedHostsBySong: [String: Set<String>] = [:]
    /// 记录已经交给 AVPlayer 的第三方音质，失败后选择下一个更低档位。
    private var attemptedThirdPartyQualitiesBySong: [String: Set<String>] = [:]
    private var activeThirdPartyQuality: ThirdPartyAudioQuality?
    /// 记录 QQ 官方 vkey 已经尝试过的 BR，官方地址实际打不开时继续换档位。
    private var attemptedQQOfficialBRsBySong: [String: Set<String>] = [:]
    private var activeQQOfficialBR: String?
    /// KVO 与 AVPlayerItemFailedToPlayToEndTime 可能同时报告同一次失败。
    private var playbackRecoveryInFlightSongKey: String?
    /// 同一首歌的多个 AVFoundation 失败回调只允许弹一次提示并自动切歌一次。
    private var finalizedFailureSongKey: String?
    /// 播放失败后延迟自动切歌，避免失败回调刚到就立刻跳过歌曲。
    private var failureAutoSkipWorkItem: DispatchWorkItem?
    /// 连续「解析不到完整播放地址」的次数；连续太多说明当前音源对这批歌都给的是片段，停止自动跳过
    private var consecutiveResolveFailures = 0
    private static let maxConsecutiveResolveFailures = 3
    /// QQ 官方地址返回成功但实际不可播放时，只切换到第三方一次，避免官方/第三方之间循环。
    private var qqThirdPartyFallbackSongKey: String?
    private var playbackConfirmationWorkItem: DispatchWorkItem?
    private var playbackStallWorkItem: DispatchWorkItem?
    private var listeningSegmentStart: Date?
    private var lastListeningPersist: Date = .distantPast
    private var mediaServicesResetObserverInstalled = false
    private var backgroundPlaybackTask: UIBackgroundTaskIdentifier = .invalid
    static func clearNowPlayingArtworkCache() {
        nowPlayingArtworkCache.removeAllObjects()
    }

    private static let nowPlayingArtworkCache = NSCache<NSURL, UIImage>()

    private let historyKey = "glass.history"
    private let countsKey = "glass.playcounts"
    private let listeningSecondsKey = "glass.player.listeningSeconds.v1"
    private let playbackStore = PlaybackStateStore()
    private let audioMixKey = "glass.audio.mixothers.v1"
    static let backgroundPlaybackKey = "glass.player.backgroundPlayback"
    private let playModeKey = "glass.player.playMode"
    private let autoSkipOnFailureKey = "glass.playback.autoSkipOnFailure"
    private let autoResumeLastPlaybackKey = "glass.playback.autoResumeLast"
    private let thirdPartyVIPNoticeKey = "glass.showThirdPartyVIPNotice"
    private let defaults = UserDefaults.standard
    private var didAttemptAutoResume = false

    /// 只要存在启用的自定义音源，就允许官方地址失败后进行兜底解析。
    private var externalSourcesEnabled: Bool {
        UnblockSourceStore.shared.sources.contains(where: \.enabled)
    }

    private struct ThirdPartyVIPNotice {
        let songKey: String
        let message: String
    }

    var currentSong: Song? {
        queue.indices.contains(currentIndex) ? queue[currentIndex] : nil
    }

    override init() {
        super.init()
        if let raw = defaults.string(forKey: playModeKey),
           let saved = PlayMode(rawValue: raw) {
            playMode = saved
        }
        loadHistory()
        loadPlayCounts()
        totalListeningSeconds = defaults.double(forKey: listeningSecondsKey)
        listeningAccumulator = totalListeningSeconds
        restorePersistedPlaybackState()
        // 提前注册锁屏 / 灵动岛远程控制，确保没有开始播放时也能响应系统播放控件
        DispatchQueue.main.async { [weak self] in
            self?.setupRemoteCommands()
        }
        equalizerSettingsObserver = NotificationCenter.default.addObserver(
            forName: GlassEqualizer.settingsDidChange,
            object: GlassEqualizer.shared,
            queue: .main
        ) { [weak self] _ in
            self?.applyEqualizerToCurrentItem()
        }
    }

    deinit {
        if let equalizerSettingsObserver {
            NotificationCenter.default.removeObserver(equalizerSettingsObserver)
        }
    }

    /// 在首帧之后恢复轻量播放偏好，避免安装后启动阶段触碰系统媒体服务。
    func restorePersistedPlayMode() {
        guard let raw = defaults.string(forKey: playModeKey),
              let saved = PlayMode(rawValue: raw) else { return }
        guard playMode != saved else { return }
        playMode = saved
        if !queue.isEmpty {
            buildPlayOrder()
        }
    }

    // MARK: - 播放控制

    func play(songs: [Song], startAt index: Int = 0) {
        guard !songs.isEmpty else { return }
        guard ensurePlaybackAllowed() else { return }
        let targetIndex = min(max(index, 0), songs.count - 1)
        queue = songs
        currentIndex = targetIndex
        buildPlayOrder()
        jumpToOrderPosition(targetIndex)
    }

    func playSong(_ song: Song, in context: [Song]) {
        play(songs: context, startAt: context.firstIndex(of: song) ?? 0)
    }

    /// 插队播放：把歌曲放到当前歌曲之后，不打断当前播放
    func playNext(_ song: Song) {
        guard !queue.isEmpty else {
            play(songs: [song], startAt: 0)
            return
        }
        let insertAt = currentIndex + 1
        queue.insert(song, at: min(insertAt, queue.count))
        switch playMode {
        case .shuffle:
            playOrder = playOrder.map { $0 >= insertAt ? $0 + 1 : $0 }
            let nextOrderPosition = min(orderPosition + 1, playOrder.count)
            playOrder.insert(min(insertAt, queue.count - 1), at: nextOrderPosition)
        default:
            buildPlayOrder()
        }
        savePersistedPlaybackState()
        Task { @MainActor in
            ToastCenter.shared.show("已加入下一首播放")
        }
    }

    /// 可选地恢复上次退出时的歌曲并立即播放，只在每次应用启动时执行一次。
    func resumePersistedPlaybackIfEnabled() {
        guard !didAttemptAutoResume else { return }
        didAttemptAutoResume = true
        guard defaults.object(forKey: autoResumeLastPlaybackKey) as? Bool ?? false,
              currentSong != nil else { return }
        loadCurrent(resumeAt: progress)
    }

    func togglePlayPause() {
        guard ensurePlaybackAllowed() else { return }
        guard let player else {
            guard currentSong != nil else { return }
            loadCurrent(resumeAt: progress)
            return
        }
        if player.timeControlStatus == .playing {
            player.pause()
            isPlaying = false
        } else {
            applyRateToPlayer(startPlayback: true)
            isPlaying = true
        }
        savePersistedPlaybackState()
        persistListeningSeconds()
        updateNowPlaying()
    }

    func next() {
        guard ensurePlaybackAllowed() else { return }
        guard !queue.isEmpty else { return }
        // Manual next always advances, including repeat-one; natural track end
        // handles repeat-one by restarting the current song in the end observer.
        advance()
        loadCurrent()
    }

    func previous() {
        guard ensurePlaybackAllowed() else { return }
        guard !queue.isEmpty else { return }
        // 直接切换到上一首（不再做“播放超过 3 秒先重头播放”的判断）
        if playMode == .shuffle {
            if playOrder.isEmpty { buildPlayOrder() }
            guard let position = PlaybackOrder.previousPosition(before: orderPosition, count: playOrder.count) else { return }
            let index = playOrder[position]
            guard queue.indices.contains(index) else { return }
            orderPosition = position
            currentIndex = index
        } else {
            currentIndex = (currentIndex - 1 + queue.count) % queue.count
        }
        loadCurrent()
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, max(duration, 0)))
        progress = clamped
        // 用 seek 完成回调同步真实进度：避免暂停状态下拖动进度后，歌词定位与实际播放位置不一致
        player?.seek(
            to: CMTime(seconds: clamped, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        ) { [weak self] finished in
            guard let self, finished else { return }
            self.performOnMain { [weak self] in
                guard let self else { return }
                let actual = self.player?.currentTime().seconds ?? clamped
                if abs(actual - self.progress) > 0.25 {
                    self.progress = actual
                }
            }
        }
        updateNowPlaying()
        savePersistedPlaybackState()
    }

    func seekBy(_ delta: Double) {
        seek(to: progress + delta)
    }

    func togglePlayMode() {
        switch playMode {
        case .sequential: playMode = .repeatOne
        case .repeatOne: playMode = .shuffle
        case .shuffle: playMode = .sequential
        }
        buildPlayOrder()
    }

    func setRate(_ newRate: Double) {
        guard newRate > 0 else { return }
        rate = newRate
        applyRateToPlayer()
        // item 刚 ready / seek 刚完成时，系统可能丢弃这次 rate 赋值；稍后补一次
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, abs(self.rate - newRate) < 0.0001 else { return }
            self.applyRateToPlayer()
        }
        updateNowPlaying()
        GlassLogger.shared.log(
            "倍速切换：\(String(format: "%.2f", newRate))x｜播放器=\(player != nil ? "有" : "无")｜isPlaying=\(isPlaying)｜status=\(player?.timeControlStatus.rawValue ?? -1)",
            level: .info
        )
    }

    /// 把当前 rate 应用到 AVPlayer（iOS 16+ 同时写入 defaultRate）。
    /// 关键点：AVPlayer.play() / playImmediately(atRate:) 之后的恢复（缓冲结束、来电结束、后台回来）
    /// 都会回到 defaultRate 而不是 rate，所以必须把 defaultRate 一起设置，否则倍速会一直被重置回 1.0。
    private func applyRateToPlayer(startPlayback: Bool = false) {
        let target = Float(rate)
        if #available(iOS 16.0, *) {
            player?.defaultRate = target
        }
        guard let player else { return }
        if startPlayback || isPlaying || player.timeControlStatus == .playing {
            // 从锁屏恢复已有播放器不会经过 setupPlayer。
            BackgroundKeepAlive.shared.stop()
            if player.timeControlStatus == .playing {
                player.rate = target
            } else {
                player.playImmediately(atRate: target)
            }
        }
    }

    func playQueueIndex(_ index: Int) {
        guard ensurePlaybackAllowed() else { return }
        guard queue.indices.contains(index) else { return }
        jumpToOrderPosition(index)
    }

    func removeFromQueue(at index: Int) {
        guard queue.indices.contains(index), queue.count > 1 else { return }
        let wasCurrent = index == currentIndex
        queue.remove(at: index)
        if let adjustedIndex = PlaybackOrder.currentIndexAfterRemoving(
            index: index,
            currentIndex: currentIndex,
            remainingCount: queue.count
        ) {
            currentIndex = adjustedIndex
        }
        buildPlayOrder()
        if wasCurrent {
            loadCurrent()
        }
        savePersistedPlaybackState()
    }

    func retryCurrent() {
        guard ensurePlaybackAllowed() else { return }
        loadFailed = false
        loadCurrent()
    }

    /// 删除单条播放历史（含持久化）
    func removeHistory(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) {
            guard history.indices.contains(index) else { continue }
            history.remove(at: index)
        }
        if let data = try? JSONEncoder().encode(history) {
            defaults.set(data, forKey: historyKey)
        }
    }

    /// 清空播放历史（含持久化）
    func clearHistory() {
        history.removeAll()
        defaults.removeObject(forKey: historyKey)
    }

    /// 清空队列，仅保留当前歌曲
    func clearQueue() {
        guard !queue.isEmpty else { return }
        if let current = currentSong {
            queue = [current]
            currentIndex = 0
        } else {
            queue = []
            currentIndex = 0
        }
        buildPlayOrder()
        savePersistedPlaybackState()
    }

    // MARK: - 睡眠定时

    func startSleepTimer(minutes: Int) {
        stopSleepTimer()
        sleepTimerEndsAt = Date().addingTimeInterval(TimeInterval(minutes * 60))
        sleepTimerRemaining = minutes * 60
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, let end = self.sleepTimerEndsAt else { return }
            let remain = Int(end.timeIntervalSinceNow)
            self.sleepTimerRemaining = max(0, remain)
            if remain <= 0 {
                self.stopSleepTimer()
                self.pausePlayback()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        sleepTimer = timer
    }

    func stopSleepTimer() {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepTimerEndsAt = nil
        sleepTimerRemaining = 0
    }

    var sleepTimerFormatted: String? {
        guard sleepTimerRemaining > 0 else { return nil }
        return String(format: "%d:%02d", sleepTimerRemaining / 60, sleepTimerRemaining % 60)
    }

    private func pausePlayback() {
        player?.pause()
        isPlaying = false
        persistListeningSeconds()
        updateNowPlaying()
    }

    // MARK: - 播放顺序

    private func buildPlayOrder() {
        switch playMode {
        case .shuffle:
            playOrder = PlaybackOrder.shuffled(count: queue.count, currentIndex: currentIndex)
            orderPosition = 0
        default:
            playOrder = Array(queue.indices)
            orderPosition = currentIndex
        }
    }

    private func advance() {
        if playMode == .shuffle, playOrder.isEmpty {
            buildPlayOrder()
        }
        guard let step = PlaybackOrder.nextStep(
            currentIndex: currentIndex,
            count: queue.count,
            playMode: playMode,
            playOrder: playOrder,
            orderPosition: orderPosition
        ) else { return }
        currentIndex = step.index
        orderPosition = step.orderPosition
    }

    private func jumpToOrderPosition(_ index: Int) {
        currentIndex = index
        if playMode == .shuffle {
            if playOrder.isEmpty { buildPlayOrder() }
            orderPosition = playOrder.firstIndex(of: index) ?? 0
        } else {
            orderPosition = index
        }
        loadCurrent()
    }

    // MARK: - 播放

    private func restartCurrent() {
        guard ensurePlaybackAllowed() else { return }
        seek(to: 0)
        applyRateToPlayer(startPlayback: true)
        isPlaying = true
        updateNowPlaying()
    }

    private func loadCurrent(resumeAt: Double? = nil, forceKugouStandard: Bool = false) {
        guard ensurePlaybackAllowed() else { return }
        guard let song = currentSong else { return }
        loadGeneration += 1
        let generation = loadGeneration

        // 这首歌之前已经预解析过（上一首播放时顺手做的）：直接用缓存结果建播放器，不再联网等待。
        // 只在「自然切到它」时用；手动重切 / 带进度恢复 / 强制酷狗标准音质 都走完整的重新解析。
        let prefetched: PrefetchedPlayback? = (forceKugouStandard || resumeAt != nil)
            ? nil
            : takePrefetchedPlayback(for: song)
        prefetchedPlayback.removeValue(forKey: song.identityKey)

        // —— 以下重置对「命中预解析」和「完整解析」两条路一视同仁 ——
        thirdPartyRetryExcludedHostsBySong.removeValue(forKey: song.identityKey)
        attemptedThirdPartyQualitiesBySong.removeValue(forKey: song.identityKey)
        attemptedQQOfficialBRsBySong.removeValue(forKey: song.identityKey)
        activeThirdPartyQuality = nil
        activeQQOfficialBR = nil
        pluginPlaybackHeaders = [:]
        playbackRecoveryInFlightSongKey = nil
        finalizedFailureSongKey = nil
        failureAutoSkipWorkItem?.cancel()
        failureAutoSkipWorkItem = nil
        playbackStallWorkItem?.cancel()
        playbackStallWorkItem = nil
        qqThirdPartyFallbackSongKey = nil
        let initialProgress = max(0, min(resumeAt ?? 0, max(song.duration, 0)))
        // 切歌立即暂停旧音频，避免新歌加载期间旧歌继续播放造成“切歌卡住”感
        removeCurrentObservers()
        player?.pause()
        player = nil
        duration = song.duration
        progress = initialProgress
        isPlaying = false
        persistListeningSeconds()
        isBuffering = true
        loadFailed = false
        pushHistory(song)
        savePersistedPlaybackState()
        prefetchNowPlayingArtwork(for: song)

        if let prefetched {
            GlassLogger.shared.log("⚡ 使用预解析地址起播：\(song.name)（省去联网解析）", level: .info)
            startPlaybackOnMain(
                song: song,
                urlString: prefetched.urlString,
                resolvedThirdParty: prefetched.resolvedThirdParty,
                qqOfficialBR: prefetched.qqOfficialBR,
                attemptedQQOfficialBRs: prefetched.attemptedQQOfficialBRs,
                pluginHeaders: prefetched.pluginHeaders,
                initialProgress: 0,
                generation: generation,
                quality: prefetched.quality
            )
            return
        }

        let sourceMode = PlaybackPreferences.sourceMode
        let sourcesEnabled = externalSourcesEnabled
        Task {
            var urlString: String?
            var resolvedThirdParty: UnblockService.Resolved?
            var qqOfficialBR: String?
            var attemptedQQOfficialBRs: [String] = []
            var pluginHeaders: [String: String] = [:]
            // 官方地址失败后，使用已启用的自定义音源兜底。
            let enableUnblock = sourcesEnabled && sourceMode != .official
            let preferThirdParty = sourceMode == .thirdParty && sourcesEnabled
            let strictUnlock = shouldLockOfficialOnly(song)
            let quality: GlassAudioQuality
            if forceKugouStandard && song.source == .kugou {
                quality = .standard
            } else if PlaybackPreferences.qualityByNetwork && NetworkMonitor.shared.isExpensive {
                // 按网络类型选择音质：移动网络（按流量计费）自动降级
                quality = .higher
            } else {
                quality = GlassAudioQuality.current
            }
            let thirdPartyQuality = ThirdPartyAudioQuality.current
            GlassLogger.shared.log("▶ 开始播放：\(song.name) - \(song.artists)｜平台=\(song.source.rawValue) id=\(song.id) 音质=\(quality.level) 第三方音质=\(thirdPartyQuality.rawValue) 自定义音源=\(enableUnblock ? "开" : "关") 播放来源=\(sourceMode.rawValue) 官方受限=\(strictUnlock ? "是" : "否")", level: .info)
            if DemoMode.isEnabled, let demoURL = DemoMode.playbackURL(for: song) {
                // UI 测试 / 截图模式：演示歌曲直接播放包内音频，不请求平台接口
                urlString = demoURL.absoluteString
            } else if song.source == .plugin {
                // MusicFree 插件歌曲：向插件要播放地址（含可选 headers / UA）
                pluginHeaders = [:]
                if let source = await MusicFreePluginManager.shared.mediaSource(for: song, quality: quality) {
                    urlString = source["url"] as? String
                    pluginHeaders = source["headers"] as? [String: String] ?? [:]
                    if let ua = source["userAgent"] as? String, !ua.isEmpty {
                        pluginHeaders["User-Agent"] = ua
                    }
                }
            } else if song.source == .kugou {
                if preferThirdParty {
                    resolvedThirdParty = await kugouFallback(
                        song: song,
                        thirdPartyQuality: thirdPartyQuality,
                        enableUnblock: enableUnblock
                    )
                }
                if resolvedThirdParty == nil {
                    urlString = try? await KugouMusicAPI.shared.songURL(song: song, quality: quality)
                    if urlString == nil {
                        resolvedThirdParty = await kugouFallback(
                            song: song,
                            thirdPartyQuality: thirdPartyQuality,
                            enableUnblock: enableUnblock
                        )
                    }
                }
            } else if song.source == .qq, let mid = song.qqMid {
                // QQ 官方地址失败后只走 QQ 第三方音源，不跨平台匹配同名歌曲。
                if preferThirdParty {
                    (urlString, resolvedThirdParty) = await qqFallback(
                        song: song,
                        quality: quality,
                        thirdPartyQuality: thirdPartyQuality,
                        enableUnblock: enableUnblock,
                        strict: strictUnlock
                    )
                }
                if urlString == nil && resolvedThirdParty == nil {
                    let officialResult = try? await QQMusicAPI.shared.songURLResult(
                        songmid: mid,
                        mediaMid: song.qqMediaMid,
                        quality: quality
                    )
                    urlString = officialResult?.url
                    qqOfficialBR = officialResult?.br
                    attemptedQQOfficialBRs = officialResult?.attemptedBRs ?? []
                    if urlString == nil {
                        (urlString, resolvedThirdParty) = await qqFallback(
                            song: song,
                            quality: quality,
                            thirdPartyQuality: thirdPartyQuality,
                            enableUnblock: enableUnblock,
                            strict: strictUnlock
                        )
                    }
                }
            } else {
                (urlString, resolvedThirdParty) = await neteaseResolve(
                    song: song,
                    quality: quality,
                    thirdPartyQuality: thirdPartyQuality,
                    enableUnblock: enableUnblock,
                    strict: strictUnlock,
                    preferThirdParty: preferThirdParty
                )
            }
            // 记下解析结果（含失败）：这首歌下次轮到时不用再等一遍网络
            // flatMap：thirdPartyVIPNotice 本身返回 Optional，map 会得到 ?? 
            let resolvedNotice = resolvedThirdParty.flatMap {
                self.thirdPartyVIPNotice(for: song, sourceTitle: $0.sourceTitle)
            }
            await MainActor.run {
                guard generation == self.loadGeneration else { return }
                if urlString != nil || resolvedThirdParty != nil {
                    self.storePrefetchedPlayback(
                        for: song,
                        urlString: urlString,
                        resolvedThirdParty: resolvedThirdParty,
                        qqOfficialBR: qqOfficialBR,
                        attemptedQQOfficialBRs: attemptedQQOfficialBRs,
                        pluginHeaders: pluginHeaders,
                        notice: resolvedNotice,
                        quality: quality,
                        thirdPartyQuality: thirdPartyQuality
                    )
                }
            }
            await MainActor.run {
                guard generation == self.loadGeneration else { return }
                self.startPlaybackWithResolved(
                    song: song,
                    urlString: urlString,
                    resolvedThirdParty: resolvedThirdParty,
                    qqOfficialBR: qqOfficialBR,
                    attemptedQQOfficialBRs: attemptedQQOfficialBRs,
                    pluginHeaders: pluginHeaders,
                    initialProgress: initialProgress,
                    generation: generation,
                    quality: quality
                )
            }
        }
    }

    /// 解析完成后的公共起播路径：loadCurrent 自己和「命中预解析」两条路都走这里。
    /// 封面预取不再阻塞起播——它和播放没有依赖，放到后台等。
    /// 必须在主线程调用（里面直接建 AVPlayer / 改 @Published 状态）；从 Task 里调要先 hop 回 MainActor。
    @MainActor
    private func startPlaybackWithResolved(
        song: Song,
        urlString: String?,
        resolvedThirdParty: UnblockService.Resolved?,
        qqOfficialBR: String?,
        attemptedQQOfficialBRs: [String],
        pluginHeaders: [String: String],
        initialProgress: Double,
        generation: Int,
        quality: GlassAudioQuality
    ) {
        guard generation == loadGeneration else { return }
        // 灵动岛 / 锁屏封面：后台等预取完成再刷新，不挡播放
        Task { [weak self] in
            await self?.ensureNowPlayingArtwork(song: song)
            await MainActor.run { self?.refreshNowPlayingInfoIfCurrent(song) }
        }
        if song.source == .plugin {
            pluginPlaybackHeaders = pluginHeaders
        } else {
            pluginPlaybackHeaders = [:]
        }
        if let resolved = resolvedThirdParty {
            let notice = thirdPartyVIPNotice(for: song, sourceTitle: resolved.sourceTitle)
            setupPlayer(
                url: resolved.url,
                thirdPartyVIPNotice: notice,
                resumeAt: initialProgress,
                isThirdParty: true,
                thirdPartyQuality: resolved.quality
            )
            return
        }
        guard let urlString, let url = URL(string: urlString) else {
            isBuffering = false
            loadFailed = true
            let failureMessage: String
            if song.isVIP {
                failureMessage = glassLocalized(
                    "播放失败：这是 VIP / 版权歌曲。请到「我的 → 设置 → 第三方音源」导入一个音源，或使用会员账号",
                    "Playback failed: this is a VIP/copyright track. Import a third-party source (Settings → Sources) or use a premium account."
                )
            } else {
                failureMessage = glassLocalized(
                    "播放失败，当前音源暂时无法响应，请稍后重试或切换其他歌曲",
                    "Playback failed. The current source did not respond. Please try again or switch songs."
                )
            }
            GlassLogger.shared.log("播放失败：\(song.name) - \(failureMessage)｜音质=\(quality.level)", level: .error)
            finishUnrecoverablePlaybackFailure(
                song: song,
                reason: "解析播放地址失败",
                message: failureMessage
            )
            return
        }
        setupPlayer(
            url: url,
            resumeAt: initialProgress,
            qqOfficialBR: qqOfficialBR,
            attemptedQQOfficialBRs: attemptedQQOfficialBRs
        )
    }

    /// 从非隔离上下文调起播路径：hop 到 MainActor 再调（编译器需要这个标注才允许调 @MainActor 方法）
    private func startPlaybackOnMain(
        song: Song,
        urlString: String?,
        resolvedThirdParty: UnblockService.Resolved?,
        qqOfficialBR: String?,
        attemptedQQOfficialBRs: [String],
        pluginHeaders: [String: String],
        initialProgress: Double,
        generation: Int,
        quality: GlassAudioQuality
    ) {
        Task { @MainActor [weak self] in
            guard let self, generation == self.loadGeneration else { return }
            self.startPlaybackWithResolved(
                song: song,
                urlString: urlString,
                resolvedThirdParty: resolvedThirdParty,
                qqOfficialBR: qqOfficialBR,
                attemptedQQOfficialBRs: attemptedQQOfficialBRs,
                pluginHeaders: pluginHeaders,
                initialProgress: initialProgress,
                generation: generation,
                quality: quality
            )
        }
    }

    // MARK: - 下一首地址预解析

    private func storePrefetchedPlayback(
        for song: Song,
        urlString: String?,
        resolvedThirdParty: UnblockService.Resolved?,
        qqOfficialBR: String?,
        attemptedQQOfficialBRs: [String],
        pluginHeaders: [String: String],
        notice: ThirdPartyVIPNotice?,
        quality: GlassAudioQuality,
        thirdPartyQuality: ThirdPartyAudioQuality
    ) {
        prefetchedPlayback[song.identityKey] = PrefetchedPlayback(
            urlString: urlString,
            resolvedThirdParty: resolvedThirdParty,
            qqOfficialBR: qqOfficialBR,
            attemptedQQOfficialBRs: attemptedQQOfficialBRs,
            pluginHeaders: pluginHeaders,
            thirdPartyVIPNotice: notice,
            quality: quality,
            thirdPartyQuality: thirdPartyQuality,
            createdAt: Date()
        )
        // 只保留当前这首 + 下一首，避免队列很长时无限增长
        if prefetchedPlayback.count > 3 { prefetchedPlayback.removeAll(keepingCapacity: true) }
    }

    /// 作废全部预解析结果并取消进行中的预解析请求
    private func invalidatePrefetchedPlayback() {
        prefetchTask?.cancel()
        prefetchTask = nil
        prefetchedPlayback.removeAll()
    }

    /// 取出某首歌的预解析结果；过期或音质设置已变则作废
    private func takePrefetchedPlayback(for song: Song) -> PrefetchedPlayback? {
        guard let prefetched = prefetchedPlayback.removeValue(forKey: song.identityKey) else { return nil }
        guard Date().timeIntervalSince(prefetched.createdAt) < Self.prefetchTTL else { return nil }
        guard prefetched.quality == GlassAudioQuality.current,
              prefetched.thirdPartyQuality == ThirdPartyAudioQuality.current else { return nil }
        guard !DemoMode.isEnabled else { return nil }
        return prefetched
    }

    /// 队列里的下一首是哪首（按当前播放模式算）
    private var upcomingSong: Song? {
        guard !queue.isEmpty else { return nil }
        switch playMode {
        case .shuffle:
            guard !playOrder.isEmpty else { return nil }
            let nextPos = (orderPosition + 1) % playOrder.count
            let idx = playOrder[nextPos]
            return queue.indices.contains(idx) ? queue[idx] : nil
        default:
            let idx = (currentIndex + 1) % queue.count
            return queue.indices.contains(idx) ? queue[idx] : nil
        }
    }

    /// 当前歌已经稳定起播后调用：静默解析下一首的地址，结果留给下一次切歌直接用
    private func schedulePrefetchUpcoming() {
        guard !DemoMode.isEnabled else { return }
        guard let next = upcomingSong, prefetchedPlayback[next.identityKey] == nil else { return }
        let sourceMode = PlaybackPreferences.sourceMode
        let sourcesEnabled = externalSourcesEnabled
        let quality = GlassAudioQuality.current
        let thirdPartyQuality = ThirdPartyAudioQuality.current
        prefetchTask?.cancel()
        prefetchTask = Task { [weak self] in
            guard let self else { return }
            let resolved = await self.resolvePlaybackOnly(
                song: next,
                quality: quality,
                thirdPartyQuality: thirdPartyQuality,
                enableUnblock: sourcesEnabled && sourceMode != .official,
                preferThirdParty: sourceMode == .thirdParty && sourcesEnabled
            )
            guard !Task.isCancelled else { return }
            guard resolved.urlString != nil || resolved.resolvedThirdParty != nil else { return }
            // Optional.map 的闭包返回 Optional 时会得到 ??，用 flatMap 压平
            let notice = resolved.resolvedThirdParty.flatMap { self.thirdPartyVIPNotice(for: next, sourceTitle: $0.sourceTitle) }
            self.storePrefetchedPlayback(
                for: next,
                urlString: resolved.urlString,
                resolvedThirdParty: resolved.resolvedThirdParty,
                qqOfficialBR: resolved.qqOfficialBR,
                attemptedQQOfficialBRs: resolved.attemptedQQOfficialBRs,
                pluginHeaders: resolved.pluginHeaders,
                notice: notice,
                quality: quality,
                thirdPartyQuality: thirdPartyQuality
            )
            GlassLogger.shared.log("⏭ 已预解析下一首：\(next.name)", level: .debug)
        }
    }

    /// 只解析地址、不建播放器（预解析用）。和 loadCurrent 里的分支逻辑一致。
    private func resolvePlaybackOnly(
        song: Song,
        quality: GlassAudioQuality,
        thirdPartyQuality: ThirdPartyAudioQuality,
        enableUnblock: Bool,
        preferThirdParty: Bool
    ) async -> (urlString: String?, resolvedThirdParty: UnblockService.Resolved?, qqOfficialBR: String?, attemptedQQOfficialBRs: [String], pluginHeaders: [String: String]) {
        let strictUnlock = shouldLockOfficialOnly(song)
        var urlString: String?
        var resolvedThirdParty: UnblockService.Resolved?
        var qqOfficialBR: String?
        var attemptedQQOfficialBRs: [String] = []
        var pluginHeaders: [String: String] = [:]
        if song.source == .plugin {
            if let source = await MusicFreePluginManager.shared.mediaSource(for: song, quality: quality) {
                urlString = source["url"] as? String
                pluginHeaders = source["headers"] as? [String: String] ?? [:]
                if let ua = source["userAgent"] as? String, !ua.isEmpty {
                    pluginHeaders["User-Agent"] = ua
                }
            }
        } else if song.source == .kugou {
            if preferThirdParty {
                resolvedThirdParty = await kugouFallback(song: song, thirdPartyQuality: thirdPartyQuality, enableUnblock: enableUnblock)
            }
            if resolvedThirdParty == nil {
                urlString = try? await KugouMusicAPI.shared.songURL(song: song, quality: quality)
                if urlString == nil {
                    resolvedThirdParty = await kugouFallback(song: song, thirdPartyQuality: thirdPartyQuality, enableUnblock: enableUnblock)
                }
            }
        } else if song.source == .qq, let mid = song.qqMid {
            if preferThirdParty {
                (urlString, resolvedThirdParty) = await qqFallback(song: song, quality: quality, thirdPartyQuality: thirdPartyQuality, enableUnblock: enableUnblock, strict: strictUnlock)
            }
            if urlString == nil && resolvedThirdParty == nil {
                let officialResult = try? await QQMusicAPI.shared.songURLResult(songmid: mid, mediaMid: song.qqMediaMid, quality: quality)
                urlString = officialResult?.url
                qqOfficialBR = officialResult?.br
                attemptedQQOfficialBRs = officialResult?.attemptedBRs ?? []
                if urlString == nil {
                    (urlString, resolvedThirdParty) = await qqFallback(song: song, quality: quality, thirdPartyQuality: thirdPartyQuality, enableUnblock: enableUnblock, strict: strictUnlock)
                }
            }
        } else {
            (urlString, resolvedThirdParty) = await neteaseResolve(
                song: song, quality: quality, thirdPartyQuality: thirdPartyQuality,
                enableUnblock: enableUnblock, strict: strictUnlock, preferThirdParty: preferThirdParty
            )
        }
        return (urlString, resolvedThirdParty, qqOfficialBR, attemptedQQOfficialBRs, pluginHeaders)
    }

    /// 网易云播放地址解析：按设置音质取 URL，VIP/灰色歌曲交给第三方解锁。
    private func neteaseResolve(
        song: Song,
        quality: GlassAudioQuality,
        thirdPartyQuality: ThirdPartyAudioQuality = .current,
        enableUnblock: Bool,
        strict: Bool = false,
        preferThirdParty: Bool = false
    ) async -> (String?, UnblockService.Resolved?) {
        var urlString: String?
        var resolved: UnblockService.Resolved?
        // 播放来源 = 第三方：先尝试已启用音源
        if preferThirdParty, enableUnblock {
            resolved = await UnblockService.resolve(
                name: song.name,
                artists: song.artists,
                neteaseID: song.id,
                songSource: .netease,
                quality: thirdPartyQuality,
                strict: strict
            )
            if resolved != nil {
                GlassLogger.shared.log("网易云解析：\(song.name) 第三方优先=命中", level: .debug)
                return (nil, resolved)
            }
        }
        let infos = try? await NetEaseAPI.shared.songURLInfo(ids: [song.id], level: quality.level)
        var info = infos?[song.id]
        if (info?.url == nil || info?.freeTrial == true), quality != .standard {
            // 高音质拿不到时自动回落到标准音质
            let fallback = try? await NetEaseAPI.shared.songURLInfo(ids: [song.id], level: "standard")
            info = fallback?[song.id]
        }
        GlassLogger.shared.log("网易云解析：\(song.name) 音质=\(quality.level) 登录=\(NetEaseAPI.shared.isLoggedIn ? "是" : "否") 官方URL=\(info?.url == nil ? "无" : "有") 试听=\(info?.freeTrial == true ? "是" : "否")", level: .debug)
        // 试听片段 / 无 URL 一律不直接播放，交给第三方解锁，避免"只能试听"
        if let u = info?.url, info?.freeTrial != true {
            urlString = u
        }
        if urlString == nil, enableUnblock {
            resolved = await UnblockService.resolve(
                name: song.name,
                artists: song.artists,
                neteaseID: song.id,
                songSource: .netease,
                quality: thirdPartyQuality,
                strict: strict
            )
        }
        GlassLogger.shared.log("网易云结果：\(song.name) 官方=\(urlString != nil ? "是" : "否") 第三方=\(resolved != nil ? "命中" : "未用/未命中")", level: .debug)
        return (urlString, resolved)
    }

    /// QQ 歌曲兜底：官方失败后只走 QQ 第三方接口，不跨平台匹配同名歌曲。
    private func qqFallback(
        song: Song,
        quality _: GlassAudioQuality,
        thirdPartyQuality: ThirdPartyAudioQuality = .current,
        enableUnblock: Bool,
        strict: Bool = false,
        excludedHosts: Set<String> = []
    ) async -> (String?, UnblockService.Resolved?) {
        guard enableUnblock else {
            GlassLogger.shared.log("QQ兜底：\(song.name) 第三方=未启用", level: .debug)
            return (nil, nil)
        }
        let resolved = await UnblockService.resolve(
            name: song.name,
            artists: song.artists,
            // QQ 专属音源要求传数字 songId；mid 仅作为兼容接口的后备参数。
            neteaseID: song.id,
            songSource: .qq,
            qqMid: song.qqMid,
            qqMediaMid: song.qqMediaMid,
            quality: thirdPartyQuality,
            strict: strict,
            excludedHosts: excludedHosts
        )
        GlassLogger.shared.log("QQ兜底：\(song.name) QQ第三方=\(resolved != nil ? "命中" : "未命中")", level: .debug)
        return (nil, resolved)
    }

    /// 酷狗兜底：官方播放失败后使用内置音源作为备选。
    private func kugouFallback(
        song: Song,
        thirdPartyQuality: ThirdPartyAudioQuality = .current,
        enableUnblock: Bool
    ) async -> UnblockService.Resolved? {
        guard enableUnblock else { return nil }
        let kugouID = song.kugouHash ?? song.kugouAlbumAudioId ?? ""
        if kugouID.isEmpty {
            GlassLogger.shared.log("酷狗兜底跳过：缺少 album_audio_id/hash", level: .debug)
        } else {
            let resolved = await UnblockService.resolve(
                name: song.name,
                artists: song.artists,
                neteaseID: 0,
                songSource: .kugou,
                kugouID: kugouID,
                quality: thirdPartyQuality
            )
            if let resolved {
                GlassLogger.shared.log("酷狗兜底：\(song.name) 酷狗音源=命中", level: .debug)
                return resolved
            }
        }

        let strict = shouldLockOfficialOnly(song)
        if PlaybackPreferences.crossPlatformFallback,
           let matched = await matchNetEaseSong(
            name: song.name,
            artists: song.artists,
            durationMS: Int(song.duration * 1000),
            strict: strict
        ) {
            let resolved = await UnblockService.resolve(
                name: matched.name,
                artists: matched.artists,
                neteaseID: matched.id,
                songSource: .netease,
                quality: thirdPartyQuality,
                strict: strict
            )
            GlassLogger.shared.log("酷狗兜底转网易云音源：\(song.name) -> \(matched.name) 第三方=\(resolved != nil ? "命中" : "未命中")", level: .debug)
            return resolved
        }

        GlassLogger.shared.log("酷狗兜底：\(song.name) 第三方=未命中", level: .debug)
        return nil
    }

    /// 不再按歌手硬拦截跨平台兜底，避免 QQ 官方失败后把可播的网易云链路一并阻断。
    private func shouldLockOfficialOnly(_ song: Song) -> Bool {
        false
    }

    /// 在网易云按 歌名+歌手 匹配同名歌曲（QQ vkey 失败时的免费播放兜底）
    private func matchNetEaseSong(name: String, artists: String, durationMS: Int, strict: Bool = false) async -> Song? {
        let keyword = ([name, artists].filter { !$0.isEmpty }).joined(separator: " ")
        guard !keyword.isEmpty,
              let results = try? await NetEaseAPI.shared.search(keyword: keyword, limit: 8),
              !results.isEmpty else { return nil }
        let target = Double(durationMS) / 1000.0
        let artistTokens = artists.lowercased().split(whereSeparator: { $0 == " " || $0 == "/" || $0 == "&" }).map(String.init)
        // 优先：歌手匹配 + 时长接近（兼容 Jay Chou 别名）
        if let hit = results.first(where: { song in
            let durOK = abs(song.duration - target) < 12
            let songArtists = song.artists.lowercased()
            let artistOK = artistTokens.contains { !$0.isEmpty && songArtists.contains($0) }
                || (songArtists.contains("周杰伦") && artists.lowercased().contains("jay chou"))
            return durOK && artistOK
        }) { return hit }
        // 严格模式（周杰伦等版权歌手）：找不到原唱直接放弃，绝不返回翻唱
        if strict { return nil }
        // 其次：仅时长接近（必须足够接近才用，避免张冠李戴）
        if let hit = results.min(by: { abs($0.duration - target) < abs($1.duration - target) }),
           abs(hit.duration - target) < 20 {
            return hit
        }
        // 找不到可靠匹配：宁可播放失败，也不播放错误歌曲
        return nil
    }

    /// 仅在高音质地址已经交给 AVPlayer 但实际无法打开时回退标准音质。
    /// 这样正常账号仍优先使用高音质，兼容部分旧系统或账号返回的不可解码资源。
    @discardableResult
    private func retryKugouAtStandardIfNeeded(error: Error?) -> Bool {
        guard let song = currentSong,
              song.source == .kugou,
              GlassAudioQuality.current != .standard,
              kugouStandardFallbackSongKey != song.identityKey else { return false }
        kugouStandardFallbackSongKey = song.identityKey
        let resume = progress
        GlassLogger.shared.log("酷狗高音质地址无法打开，自动回退标准音质：歌曲=\(song.name) 系统=\(UIDevice.current.systemVersion) 错误=\(error?.localizedDescription ?? "未知错误")", level: .debug)
        loadCurrent(resumeAt: resume, forceKugouStandard: true)
        return true
    }

    @discardableResult
    private func retryThirdPartyIfNeeded(excludingHost: String? = nil) -> Bool {
        guard let song = currentSong,
              externalSourcesEnabled else { return false }
        if playbackRecoveryInFlightSongKey == song.identityKey {
            return true
        }

        let generation = loadGeneration
        let resume = progress
        let strict = shouldLockOfficialOnly(song)
        let currentQuality = activeThirdPartyQuality ?? ThirdPartyAudioQuality.current
        let attempted = attemptedThirdPartyQualitiesBySong[song.identityKey] ?? []
        guard let thirdPartyQuality = currentQuality.fallbackChain.first(where: {
            !attempted.contains($0.rawValue)
        }) else {
            GlassLogger.shared.log(
                "第三方播放地址重试停止：歌曲=\(song.name)｜已无更低可用音质｜当前=\(currentQuality.rawValue)",
                level: .debug
            )
            return false
        }
        attemptedThirdPartyQualitiesBySong[song.identityKey, default: []].insert(thirdPartyQuality.rawValue)
        var excludedHosts = thirdPartyRetryExcludedHostsBySong[song.identityKey] ?? []
        if let excludingHost, !excludingHost.isEmpty {
            excludedHosts.insert(excludingHost.lowercased())
        }
        guard excludedHosts.count <= 6 else {
            GlassLogger.shared.log(
                "第三方播放地址重试停止：歌曲=\(song.name)｜已排除域名=\(excludedHosts.sorted().joined(separator: ","))",
                level: .debug
            )
            return false
        }
        thirdPartyRetryExcludedHostsBySong[song.identityKey] = excludedHosts
        playbackRecoveryInFlightSongKey = song.identityKey
        GlassLogger.shared.log(
            "第三方播放地址失效，自动降级重试：歌曲=\(song.name)｜音质=\(thirdPartyQuality.rawValue)｜系统=\(UIDevice.current.systemVersion)｜排除域名=\(excludedHosts.sorted().joined(separator: ","))",
            level: .debug
        )
        Task {
            let resolved = await self.resolveThirdParty(
                song: song,
                quality: thirdPartyQuality,
                strict: strict,
                excludedHosts: excludedHosts
            )
            await MainActor.run {
                guard generation == self.loadGeneration,
                      self.currentSong?.identityKey == song.identityKey else {
                    if self.playbackRecoveryInFlightSongKey == song.identityKey {
                        self.playbackRecoveryInFlightSongKey = nil
                    }
                    return
                }
                self.playbackRecoveryInFlightSongKey = nil
                if let resolved {
                    let notice = self.thirdPartyVIPNotice(for: song, sourceTitle: resolved.sourceTitle)
                    self.setupPlayer(
                        url: resolved.url,
                        thirdPartyVIPNotice: notice,
                        resumeAt: resume,
                        isThirdParty: true,
                        thirdPartyQuality: resolved.quality
                    )
                    GlassLogger.shared.log(
                        "第三方播放地址重试成功：\(song.name)｜音质=\(resolved.quality.rawValue)｜域名=\(resolved.url.host ?? "?")",
                        level: .info
                    )
                } else {
                    GlassLogger.shared.log(
                        "第三方播放地址重试未命中：歌曲=\(song.name)｜已排除域名=\(excludedHosts.sorted().joined(separator: ","))",
                        level: .debug
                    )
                    if self.retryThirdPartyIfNeeded() { return }
                    self.finishUnrecoverablePlaybackFailure(song: song, reason: "第三方播放地址重试失败")
                }
            }
        }
        return true
    }

    @discardableResult
    private func retryQQOfficialIfNeeded() -> Bool {
        guard let song = currentSong,
              song.source == .qq,
              let qqMid = song.qqMid,
              !qqMid.isEmpty else { return false }
        if playbackRecoveryInFlightSongKey == song.identityKey {
            return true
        }

        let officialBRs = ["F000", "M800", "M500", "C400"]
        let attempted = attemptedQQOfficialBRsBySong[song.identityKey] ?? []
        guard let nextBR = officialBRs.first(where: { !attempted.contains($0) }) else {
            return false
        }
        attemptedQQOfficialBRsBySong[song.identityKey, default: []].insert(nextBR)
        playbackRecoveryInFlightSongKey = song.identityKey
        let generation = loadGeneration
        let resume = progress
        GlassLogger.shared.log(
            "QQ 官方地址实际不可播放，继续切换官方音质：歌曲=\(song.name)｜BR=\(nextBR)",
            level: .debug
        )
        Task {
            let urlString = try? await QQMusicAPI.shared.songURL(
                songmid: qqMid,
                mediaMid: song.qqMediaMid,
                br: nextBR
            )
            await MainActor.run {
                guard generation == self.loadGeneration,
                      self.currentSong?.identityKey == song.identityKey else {
                    if self.playbackRecoveryInFlightSongKey == song.identityKey {
                        self.playbackRecoveryInFlightSongKey = nil
                    }
                    return
                }
                self.playbackRecoveryInFlightSongKey = nil
                if let urlString, let url = URL(string: urlString) {
                    self.setupPlayer(
                        url: url,
                        resumeAt: resume,
                        qqOfficialBR: nextBR
                    )
                    return
                }
                if self.retryQQOfficialIfNeeded() { return }
                if self.fallbackQQToThirdPartyIfNeeded() { return }
                self.finishUnrecoverablePlaybackFailure(song: song, reason: "QQ 官方音质均不可播放")
            }
        }
        return true
    }

    @discardableResult
    private func fallbackQQToThirdPartyIfNeeded() -> Bool {
        guard let song = currentSong,
              song.source == .qq,
              let qqMid = song.qqMid,
              !qqMid.isEmpty,
              qqThirdPartyFallbackSongKey != song.identityKey,
              externalSourcesEnabled else { return false }
        if playbackRecoveryInFlightSongKey == song.identityKey {
            return true
        }

        qqThirdPartyFallbackSongKey = song.identityKey
        playbackRecoveryInFlightSongKey = song.identityKey
        let generation = loadGeneration
        let resume = progress
        let strict = shouldLockOfficialOnly(song)
        let thirdPartyQuality = ThirdPartyAudioQuality.current
        GlassLogger.shared.log(
            "QQ 官方地址实际不可播放，切换第三方解析：歌曲=\(song.name)｜系统=\(UIDevice.current.systemVersion)",
            level: .debug
        )
        Task {
            let (_, resolved) = await self.qqFallback(
                song: song,
                quality: GlassAudioQuality.current,
                thirdPartyQuality: thirdPartyQuality,
                enableUnblock: true,
                strict: strict
            )
            await MainActor.run {
                guard generation == self.loadGeneration,
                      self.currentSong?.identityKey == song.identityKey else {
                    if self.playbackRecoveryInFlightSongKey == song.identityKey {
                        self.playbackRecoveryInFlightSongKey = nil
                    }
                    return
                }
                self.playbackRecoveryInFlightSongKey = nil
                if let resolved {
                    let notice = self.thirdPartyVIPNotice(for: song, sourceTitle: resolved.sourceTitle)
                    self.setupPlayer(
                        url: resolved.url,
                        thirdPartyVIPNotice: notice,
                        resumeAt: resume,
                        isThirdParty: true,
                        thirdPartyQuality: resolved.quality
                    )
                    GlassLogger.shared.log(
                        "QQ 官方失败后第三方切换成功：\(song.name)｜域名=\(resolved.url.host ?? "?")",
                        level: .info
                    )
                } else {
                    GlassLogger.shared.log("QQ 官方失败后 QQ 第三方仍未命中：\(song.name)", level: .debug)
                    self.finishUnrecoverablePlaybackFailure(song: song, reason: "QQ 第三方解析失败")
                }
            }
        }
        return true
    }

    private func setupPlayer(
        url: URL,
        thirdPartyVIPNotice: ThirdPartyVIPNotice? = nil,
        resumeAt: Double = 0,
        isThirdParty: Bool = false,
        thirdPartyQuality: ThirdPartyAudioQuality? = nil,
        qqOfficialBR: String? = nil,
        attemptedQQOfficialBRs: [String] = []
    ) {
        guard ensurePlaybackAllowed(), let loadedSong = currentSong else { return }
        if isThirdParty {
            let quality = thirdPartyQuality ?? ThirdPartyAudioQuality.current
            activeThirdPartyQuality = quality
            activeQQOfficialBR = nil
            if let songKey = currentSong?.identityKey {
                attemptedThirdPartyQualitiesBySong[songKey, default: []].insert(quality.rawValue)
            }
        } else {
            activeThirdPartyQuality = nil
            activeQQOfficialBR = qqOfficialBR
            if let songKey = currentSong?.identityKey, !attemptedQQOfficialBRs.isEmpty {
                attemptedQQOfficialBRsBySong[songKey, default: []].formUnion(attemptedQQOfficialBRs)
            }
        }
        // 开始播放前先停掉后台保活的无声音频，并按用户设置恢复会话
        BackgroundKeepAlive.shared.stop()
        prepareForSystemPlayback()
        configureAudioSession()
        GlassLogger.shared.log("音频会话（setupPlayer）：\(Self.audioSessionSummary())｜EQ=\(GlassEqualizer.shared.isEnabled ? "开" : "关")｜后台播放=\(backgroundPlaybackEnabled ? "开" : "关")", level: .info)
        UIApplication.shared.beginReceivingRemoteControlEvents()
        removeCurrentObservers()
        pendingThirdPartyVIPNotice = thirdPartyVIPNotice
        // QQ CDN 地址需要基础请求头；第三方地址也可能落在
        // ptqqmusic.gitv.tv / aqqmusic.tc.qq.com 等 QQ CDN 域名。
        // 这些地址在低系统上如果缺少 Referer/Cookie，常见表现是先进入
        // playing，随后以 AVFoundation -11849 失败。
        let item: AVPlayerItem
        var playbackHeaders: [String: String] = [:]
        if isQQAudioHost(url.host) {
            playbackHeaders = [
                "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:80.0) Gecko/20100101 Firefox/80.0",
                "Referer": "https://y.qq.com/",
            ]
            let cookie = QQMusicAuth.shared.cookieHeader
            if !cookie.isEmpty {
                playbackHeaders["Cookie"] = cookie
            }
            let asset = AVURLAsset(url: url, options: [
                "AVURLAssetHTTPHeaderFieldsKey": playbackHeaders
            ])
            item = AVPlayerItem(asset: asset)
        } else if url.host?.contains("kugou.com") == true || url.host?.contains("kgimg.com") == true {
            playbackHeaders = [
                "User-Agent": "Android15-1070-11440-46-0-DiscoveryDRADProtocol-wifi",
                "Referer": "https://www.kugou.com/",
            ]
            let cookie = KugouMusicAuth.shared.cookieHeader
            if !cookie.isEmpty { playbackHeaders["Cookie"] = cookie }
            let asset = AVURLAsset(url: url, options: [
                "AVURLAssetHTTPHeaderFieldsKey": playbackHeaders
            ])
            item = AVPlayerItem(asset: asset)
        } else if currentSong?.source == .plugin, !pluginPlaybackHeaders.isEmpty {
            // 第三方插件提供的地址可能需要 Referer / Cookie / UA
            playbackHeaders = pluginPlaybackHeaders
            let asset = AVURLAsset(url: url, options: [
                "AVURLAssetHTTPHeaderFieldsKey": playbackHeaders
            ])
            item = AVPlayerItem(asset: asset)
        } else {
            item = AVPlayerItem(url: url)
        }
        let headerKeys = playbackHeaders.keys.sorted().joined(separator: ",")
        GlassLogger.shared.log(
            "AVPlayer 准备播放：\(currentSong?.name ?? "?")｜URL=\(playbackURLSummary(url))｜第三方=\(isThirdParty ? "是" : "否")｜headers=\(playbackHeaders.isEmpty ? "未添加" : "已添加")｜headerKeys=\(headerKeys.isEmpty ? "无" : headerKeys)",
            level: .debug
        )
        let player = AVPlayer(playerItem: item)
        // QQ CDN 返回的首包较小，避免 AVPlayer 为了预缓冲过久而表现为
        // “点击后没反应”；真正不可播放时仍由 item 失败回调触发音质降级。
        player.automaticallyWaitsToMinimizeStalling = false
        if #available(iOS 16.0, *) {
            // 记住用户倍速：之后任何 play()/playImmediately 恢复都按这个速度
            player.defaultRate = Float(rate)
        }
        player.rate = Float(rate)
        self.player = player
        configureEqualizer(for: item)
        playbackConfirmed = false
        itemStatusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard let self else { return }
            self.performOnMain { [weak self] in
                guard let self,
                      self.player === player,
                      self.currentSong?.identityKey == loadedSong.identityKey,
                      item.status == .failed else { return }
                self.logPlaybackFailure(
                    reason: "AVPlayerItem.status.failed",
                    item: item,
                    url: url,
                    isThirdParty: isThirdParty,
                    playbackHeaders: playbackHeaders
                )
                if isThirdParty && self.retryThirdPartyIfNeeded(excludingHost: url.host) { return }
                if !isThirdParty && self.retryQQOfficialIfNeeded() { return }
                if !isThirdParty && self.fallbackQQToThirdPartyIfNeeded() { return }
                if self.retryKugouAtStandardIfNeeded(error: item.error) { return }
                self.finishUnrecoverablePlaybackFailure(song: loadedSong, reason: "AVPlayerItem 加载失败")
            }
        }
        timeControlStatusObserver = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            guard let self else { return }
            self.performOnMain { [weak self] in
                guard let self, self.player === player else { return }
                let controlStatus = player.timeControlStatus
                if controlStatus == .playing, !self.isPlaying {
                    self.isPlaying = true
                    self.updateNowPlaying()
                } else if controlStatus == .paused, self.isPlaying {
                    self.isPlaying = false
                    self.updateNowPlaying()
                }
                self.syncListeningSegment()
                if controlStatus != .playing {
                    self.persistListeningSeconds()
                }
                if player.timeControlStatus == .waitingToPlayAtSpecifiedRate {
                    self.isBuffering = true
                    self.playbackStallWorkItem?.cancel()
                    let stall = DispatchWorkItem { [weak self, weak player, weak item] in
                        guard let self,
                              let player,
                              let item,
                              self.player === player,
                              player.currentItem === item,
                              self.currentSong?.identityKey == loadedSong.identityKey,
                              player.timeControlStatus == .waitingToPlayAtSpecifiedRate,
                              !self.playbackConfirmed else { return }
                        GlassLogger.shared.log(
                            "播放地址长时间未开始：歌曲=\(self.currentSong?.name ?? "?")｜第三方=\(isThirdParty ? "是" : "否")｜URL=\(self.playbackURLSummary(url))",
                            level: .debug
                        )
                        if isThirdParty && self.retryThirdPartyIfNeeded(excludingHost: url.host) { return }
                        if !isThirdParty && self.retryQQOfficialIfNeeded() { return }
                        if !isThirdParty && self.fallbackQQToThirdPartyIfNeeded() { return }
                        if self.retryKugouAtStandardIfNeeded(error: item.error) { return }
                        self.finishUnrecoverablePlaybackFailure(
                            song: loadedSong,
                            reason: "播放地址长时间未响应"
                        )
                    }
                    self.playbackStallWorkItem = stall
                    DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: stall)
                    return
                }
                self.playbackStallWorkItem?.cancel()
                self.playbackStallWorkItem = nil
                guard player.timeControlStatus == .playing, !self.playbackConfirmed else { return }
                self.playbackConfirmationWorkItem?.cancel()
                let confirmation = DispatchWorkItem { [weak self, weak player, weak item] in
                    guard let self,
                          let player,
                          let item,
                          self.player === player,
                          player.currentItem === item,
                          player.timeControlStatus == .playing,
                          item.status == .readyToPlay,
                          !self.playbackConfirmed else { return }
                    self.playbackConfirmed = true
                    self.consecutiveResolveFailures = 0
                    if let song = self.currentSong {
                        GlassLogger.shared.log(
                            "▶ 播放成功确认：\(song.name)｜URL=\(self.playbackURLSummary(url))｜第三方=\(isThirdParty ? "是" : "否")｜itemStatus=\(self.playerItemStatusDescription(item.status))｜音质=\(self.activeThirdPartyQuality?.rawValue ?? self.activeQQOfficialBR ?? "官方默认")｜\(Self.trackAudioSummary(item: item))｜rate=\(player.rate)｜\(Self.audioSessionSummary())",
                            level: .info
                        )
                    }
                    self.showPendingThirdPartyVIPNoticeIfNeeded()
                    // 当前歌已稳定出声：顺手把下一首的地址解析好，切歌时直接起播
                    self.schedulePrefetchUpcoming()
                }
                self.playbackConfirmationWorkItem = confirmation
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: confirmation)
            }
        }
        if resumeAt > 0.5 {
            let seekTime = CMTime(seconds: resumeAt, preferredTimescale: 600)
            player.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
            progress = resumeAt
        }
        applyRateToPlayer(startPlayback: true)
        isPlaying = true
        isBuffering = false
        loadFailed = false
        // 混音模式下主动再声明一次「正在播放」：iOS 把最近声明者当作灵动岛归属，不声明就归对方（如抖音）
        if mixesWithOthers { updateNowPlaying() }
        // 修复：播放次数原先在 loadCurrent 里预计数，URL 加载失败/手动重试也会 +1，
        // 导致统计异常；改为真正开始播放时计数，且同一首歌同一会话只计一次。
        if let song = currentSong, lastCountedSongID != song.identityKey {
            bumpPlayCount(song)
            lastCountedSongID = song.identityKey
        }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.2, preferredTimescale: 600), queue: .main) { [weak self, weak player] time in
            guard let self, let player, self.player === player else { return }
            // 听歌时长：只统计真正在出声的时间（缓冲 / 暂停不计），按墙钟时间段累计，
            // 这样切后台、锁屏后继续播放也能准确计入
            self.syncListeningSegment()
            let listeningNow = Date()
            if listeningNow.timeIntervalSince(self.lastListeningPersist) >= 10 {
                self.lastListeningPersist = listeningNow
                self.persistListeningSeconds()
            }
            // 播放过程中 AVPlayer 可能因缓冲 / seek / 路由变化把 rate 重置回 1.0，这里持续校正为用户选择的倍速
            if self.isPlaying, player.timeControlStatus == .playing, abs(player.rate - Float(self.rate)) > 0.01 {
                player.rate = Float(self.rate)
                if #available(iOS 16.0, *) { player.defaultRate = Float(self.rate) }
            }
            if time.seconds.isFinite {
                if abs(time.seconds - self.lastPublishedProgress) >= 0.18 {
                    self.lastPublishedProgress = time.seconds
                    if !self.suppressProgressPublishing {
                        self.progress = time.seconds
                    }
                    if abs(time.seconds - self.lastPersistedProgress) >= 2.0 {
                        self.lastPersistedProgress = time.seconds
                        self.savePersistedPlaybackState()
                    }
                }
            }
            if let itemDuration = player.currentItem?.duration, itemDuration.isNumeric {
                let seconds = itemDuration.seconds
                if seconds.isFinite, abs(seconds - self.duration) > 0.25 {
                    self.duration = seconds
                }
            }
            let waiting = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
            if waiting != self.isBuffering {
                self.isBuffering = waiting
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self, weak player] _ in
            guard let self, let player, self.player === player else { return }
            if self.playMode == .repeatOne {
                self.restartCurrent()
            } else {
                self.advance()
                self.loadCurrent()
            }
        }
        failureObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            guard let self,
                  self.player?.currentItem === item,
                  self.currentSong?.identityKey == loadedSong.identityKey else { return }
            self.logPlaybackFailure(
                reason: "AVPlayerItemFailedToPlayToEndTime",
                item: item,
                url: url,
                isThirdParty: isThirdParty,
                playbackHeaders: playbackHeaders
            )
            if !isThirdParty && self.retryQQOfficialIfNeeded() { return }
            if !isThirdParty && self.fallbackQQToThirdPartyIfNeeded() { return }
            if isThirdParty && self.retryThirdPartyIfNeeded(excludingHost: url.host) { return }
            if self.retryKugouAtStandardIfNeeded(error: item.error) { return }
            self.finishUnrecoverablePlaybackFailure(song: loadedSong, reason: "播放中断失败")
        }
        updateNowPlaying()
    }

    /// AVFoundation KVO callbacks are not guaranteed to arrive on the main
    /// thread. Serialize callbacks that touch ObservableObject state before
    /// reading or mutating the player model.
    private func performOnMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    private func finishUnrecoverablePlaybackFailure(
        song: Song?,
        reason: String,
        message: String? = nil
    ) {
        loadFailed = true
        isBuffering = false
        isPlaying = false
        persistListeningSeconds()
        guard let failedSong = song,
              currentSong?.identityKey == failedSong.identityKey,
              finalizedFailureSongKey != failedSong.identityKey else {
            return
        }
        finalizedFailureSongKey = failedSong.identityKey
        var shouldAutoSkip = defaults.object(forKey: autoSkipOnFailureKey) as? Bool ?? true
        if reason == "解析播放地址失败" {
            consecutiveResolveFailures += 1
            if consecutiveResolveFailures >= Self.maxConsecutiveResolveFailures {
                shouldAutoSkip = false
                consecutiveResolveFailures = 0
            }
        }
        // 只在一个地方弹提示：先算文案和时长，再统一弹
        let failureMessage: String
        let toastDuration: Double
        if reason == "解析播放地址失败" && !shouldAutoSkip && queue.count > 1 {
            // 连续几首都拿不到完整版（多半是音源只给试听片段）：不再自动跳，告诉用户怎么处理
            failureMessage = glassLocalized(
                "连续几首都拿不到完整版，已停止自动切换。请到「设置 → 音源与音质」检查音源，或把播放来源改为「自动」或「官方」",
                "Several tracks in a row have no full version available; auto-skip stopped. Check your sources in Settings → Source & Quality, or switch playback source to Auto / Official."
            )
            toastDuration = 6
        } else if reason == "解析播放地址失败" {
            // 单首 / 没开自动跳过：同样告诉用户这是「拿不到完整版」，不是网络问题
            failureMessage = glassLocalized(
                "拿不到这首歌的完整版（音源只返回了试听片段或无地址）。可到「设置 → 音源与音质」换个音源，或把播放来源改为「自动」",
                "No full version available for this track (the source only returned a preview clip or no URL). Try another source in Settings → Source & Quality, or switch playback source to Auto."
            )
            toastDuration = 6
        } else if shouldAutoSkip && queue.count > 1 {
            failureMessage = glassLocalized(
                "播放失败，10秒后自动切换到下一首",
                "Playback failed. The next song will start in 10 seconds."
            )
            toastDuration = 3
        } else {
            failureMessage = message ?? glassLocalized(
                "播放失败，请稍后重试或切换其他歌曲",
                "Playback failed. Please try again later or switch songs."
            )
            toastDuration = 3
        }
        Task { @MainActor in
            ToastCenter.shared.show(failureMessage, duration: toastDuration)
        }
        guard shouldAutoSkip, queue.count > 1 else { return }
        GlassLogger.shared.log("播放失败自动下一首：\(failedSong.name)｜原因=\(reason)", level: .info)
        let failedSongKey = failedSong.identityKey
        let failedGeneration = loadGeneration
        let workItem = DispatchWorkItem { [weak self] in
            guard let self,
                  self.loadGeneration == failedGeneration,
                  self.currentSong?.identityKey == failedSongKey,
                  self.finalizedFailureSongKey == failedSongKey else {
                return
            }
            self.failureAutoSkipWorkItem = nil
            self.next()
        }
        failureAutoSkipWorkItem?.cancel()
        failureAutoSkipWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: workItem)
    }

    private func ensurePlaybackAllowed() -> Bool {
        return true
    }

    /// 统一按当前歌曲平台重新解析第三方地址，失败重试时不跨平台匹配同名歌曲。
    private func resolveThirdParty(
        song: Song,
        quality: ThirdPartyAudioQuality,
        strict: Bool,
        excludedHosts: Set<String> = []
    ) async -> UnblockService.Resolved? {
        switch song.source {
        case .plugin:
            return nil
        case .netease:
            return await UnblockService.resolve(
                name: song.name,
                artists: song.artists,
                neteaseID: song.id,
                songSource: .netease,
                quality: quality,
                strict: strict,
                excludedHosts: excludedHosts
            )
        case .qq:
            return await qqFallback(
                song: song,
                quality: GlassAudioQuality.current,
                thirdPartyQuality: quality,
                enableUnblock: true,
                strict: strict,
                excludedHosts: excludedHosts
            ).1
        case .kugou:
            let kugouID = song.kugouHash ?? song.kugouAlbumAudioId
            guard let kugouID, !kugouID.isEmpty else { return nil }
            return await UnblockService.resolve(
                name: song.name,
                artists: song.artists,
                neteaseID: 0,
                songSource: .kugou,
                kugouID: kugouID,
                quality: quality,
                excludedHosts: excludedHosts
            )
        }
    }

    private func isQQAudioHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased() else { return false }
        return host.contains("qq.com")
            || host.contains("qqmusic")
            || host.contains("ptqqmusic")
    }

    private func playbackURLSummary(_ url: URL) -> String {
        let host = url.host ?? "?"
        let path = url.path.isEmpty ? "/" : url.path
        let shortPath = path.count > 72 ? String(path.prefix(72)) + "..." : path
        return "\(host)\(shortPath)"
    }

    private func playerItemStatusDescription(_ status: AVPlayerItem.Status) -> String {
        switch status {
        case .unknown: return "unknown"
        case .readyToPlay: return "readyToPlay"
        case .failed: return "failed"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }

    private func sanitizedLogURI(_ rawURI: String?) -> String {
        guard let rawURI, !rawURI.isEmpty else { return "?" }
        if var components = URLComponents(string: rawURI) {
            components.query = nil
            components.fragment = nil
            if let host = components.host {
                let path = components.path.isEmpty ? "/" : components.path
                let shortPath = path.count > 72 ? String(path.prefix(72)) + "..." : path
                return "\(host)\(shortPath)"
            }
            return components.string.map { String($0.prefix(96)) } ?? String(rawURI.prefix(96))
        }
        return String(rawURI.prefix(96))
    }

    private func logPlaybackFailure(
        reason: String,
        item: AVPlayerItem,
        url: URL,
        isThirdParty: Bool,
        playbackHeaders: [String: String]
    ) {
        let error = item.error
        let nsError = error as NSError?
        let errorDescription = error?.localizedDescription ?? "未知错误"
        let errorCode = nsError.map { "\($0.domain):\($0.code)" } ?? "?"
        let eventDetails = item.errorLog()?.events.map { event in
            [
                "domain=\(event.errorDomain)",
                "code=\(event.errorStatusCode)",
                "uri=\(sanitizedLogURI(event.uri))",
                "comment=\(event.errorComment ?? "?")"
            ].joined(separator: " ")
        }.joined(separator: " | ") ?? ""
        let headerKeys = playbackHeaders.keys.sorted().joined(separator: ",")
        GlassLogger.shared.log(
            "播放地址加载失败：原因=\(reason)"
                + "｜错误=\(errorDescription)"
                + "｜URL=\(playbackURLSummary(url))"
                + "｜第三方=\(isThirdParty ? "是" : "否")"
                + "｜headers=\(playbackHeaders.isEmpty ? "未添加" : "已添加")"
                + "｜headerKeys=\(headerKeys.isEmpty ? "无" : headerKeys)"
                + "｜itemStatus=\(playerItemStatusDescription(item.status))"
                + "｜NSError=\(errorCode)"
                + "｜AVErrorLog=\(eventDetails.isEmpty ? "无" : eventDetails)",
            level: .error
        )
    }

    private func removeCurrentObservers() {
        if let timeObserver {
            player?.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil
        if let failureObserver {
            NotificationCenter.default.removeObserver(failureObserver)
        }
        failureObserver = nil
        itemStatusObserver = nil
        timeControlStatusObserver = nil
        playbackConfirmationWorkItem?.cancel()
        playbackConfirmationWorkItem = nil
        failureAutoSkipWorkItem?.cancel()
        failureAutoSkipWorkItem = nil
        playbackStallWorkItem?.cancel()
        playbackStallWorkItem = nil
        playbackConfirmed = false
        pendingThirdPartyVIPNotice = nil
        lastPublishedProgress = -1
        lastPersistedProgress = -1
    }

    /// 均衡器通过 AVAudioMix 的音频处理 tap 工作，不改动 URL、队列或播放器状态。
    /// 曲目切换和开关均复用这里的挂载流程，避免让网络请求跑到主线程。
    private func applyEqualizerToCurrentItem() {
        guard let item = player?.currentItem else { return }
        configureEqualizer(for: item)
    }

    private func configureEqualizer(for item: AVPlayerItem) {
        guard GlassEqualizer.shared.isEnabled else {
            item.audioMix = nil
            return
        }

        let asset = item.asset
        asset.loadValuesAsynchronously(forKeys: ["tracks"]) { [weak self, weak item, weak asset] in
            guard let self, let item, let asset else { return }
            var error: NSError?
            guard asset.statusOfValue(forKey: "tracks", error: &error) == .loaded,
                  let track = asset.tracks(withMediaType: .audio).first,
                  let mix = GlassEqualizer.shared.makeAudioMix(for: track) else {
                return
            }
            self.performOnMain { [weak self, weak item] in
                guard let self,
                      let item,
                      self.player?.currentItem === item,
                      GlassEqualizer.shared.isEnabled else { return }
                GlassLogger.shared.log("均衡器：已把音频处理 mix 应用到当前曲目（preamp=\(GlassEqualizer.shared.preampGain)dB）", level: .info)
                item.audioMix = mix
            }
        }
    }

    private func thirdPartyVIPNotice(for song: Song, sourceTitle: String) -> ThirdPartyVIPNotice? {
        guard song.isVIP else { return nil }
        guard defaults.object(forKey: thirdPartyVIPNoticeKey) as? Bool ?? true else { return nil }
        guard !hasMembership(for: song.source) else { return nil }
        let sourceName = sourceTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let suffix = sourceName.isEmpty ? "第三方音源" : "第三方音源「\(sourceName)」"
        return ThirdPartyVIPNotice(
            songKey: song.identityKey,
            message: "当前账号未识别到对应会员，《\(song.name)》已通过\(suffix)播放"
        )
    }

    private func showPendingThirdPartyVIPNoticeIfNeeded() {
        guard let notice = pendingThirdPartyVIPNotice else { return }
        guard currentSong?.identityKey == notice.songKey else {
            pendingThirdPartyVIPNotice = nil
            return
        }
        guard defaults.object(forKey: thirdPartyVIPNoticeKey) as? Bool ?? true else {
            pendingThirdPartyVIPNotice = nil
            return
        }
        Task { @MainActor in
            ToastCenter.shared.show(notice.message)
        }
        GlassLogger.shared.log("第三方音源会员歌提醒：\(notice.message)", level: .info)
        pendingThirdPartyVIPNotice = nil
    }

    private func hasMembership(for source: SongSource) -> Bool {
        switch source {
        case .plugin:
            return false
        case .qq:
            return QQMusicAuth.shared.vipBadge != nil
        case .kugou:
            return KugouMusicAuth.shared.vipBadge != nil
        case .netease:
            guard let data = defaults.data(forKey: "glass.user"),
                  let user = try? JSONDecoder().decode(NetEaseUser.self, from: data) else {
                return false
            }
            return user.vipBadge != nil
        }
    }

    private func configureAudioSession() {
        if Self.applyAudioMixPreference(mixesWithOthers) {
            sessionConfigured = true
        } else {
            sessionConfigured = false
        }
    }

    @discardableResult
    static func applyAudioMixPreference(_ mixesWithOthers: Bool) -> Bool {
        do {
            let session = AVAudioSession.sharedInstance()
            let backgroundEnabled = UserDefaults.standard.object(forKey: Self.backgroundPlaybackKey) as? Bool ?? true
            if backgroundEnabled {
                // 「与其他音频同时播放」开关：开启时 mixWithOthers，打开其他音频软件也能继续播放；关闭则自动暂停
                if mixesWithOthers {
                    // 注意：mixWithOthers 下 iOS 把「最近一个声明正在播放的 App」当作灵动岛 / 锁屏的归属。
                    // 如果对方（如抖音）后出声，灵动岛就归对方，这是系统规则，App 无法强行抢占
                    // （抢占就等于打断对方，和这个开关的本意相反）。设置页已写明这个后果。
                    try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                } else {
                    try session.setCategory(.playback, mode: .default)
                }
            } else {
                // 关闭「后台播放」：前台可正常播放，锁屏 / 切后台后由系统停止
                try session.setCategory(.soloAmbient, mode: .default)
            }
            try session.setActive(true)
            return true
        } catch {
            GlassLogger.shared.log("音频会话配置失败：\(error.localizedDescription)", level: .error)
            return false
        }
    }

    // MARK: - 音频诊断（排查「切歌后音量自己变大」「后台播放中断」这类问题）

    /// 当前音频会话一句话摘要：类别 / 选项 / 采样率 / 系统输出音量 / 输出设备
    static func audioSessionSummary() -> String {
        let session = AVAudioSession.sharedInstance()
        var options: [String] = []
        if session.categoryOptions.contains(.mixWithOthers) { options.append("mixWithOthers") }
        if session.categoryOptions.contains(.duckOthers) { options.append("duckOthers") }
        if session.categoryOptions.contains(.interruptSpokenAudioAndMixWithOthers) { options.append("interruptSpoken") }
        let routes = session.currentRoute.outputs.map { "\($0.portType.rawValue):\($0.portName)" }.joined(separator: ",")
        return "category=\(session.category.rawValue) options=[\(options.joined(separator: ","))] sampleRate=\(Int(session.sampleRate)) outputVolume=\(String(format: "%.2f", session.outputVolume)) route=\(routes) otherAudioPlaying=\(session.isOtherAudioPlaying)"
    }

    private static func fourCC(_ code: FourCharCode) -> String {
        let bytes = [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF),
        ]
        return String(bytes.map { Character(UnicodeScalar($0)) })
    }

    /// 当前曲目音频轨参数摘要：编码 / 采样率 / 位深 / 声道 / 码率，用于对比相邻两首歌的响度差异来源
    static func trackAudioSummary(item: AVPlayerItem) -> String {
        // AVPlayerItemTrack 本身没有 mediaType / 格式信息，都挂在它的 assetTrack（AVAssetTrack）上
        let assetTracks = item.tracks.compactMap { $0.assetTrack }.filter { $0.mediaType == AVMediaType.audio }
        guard let assetTrack = assetTracks.first else {
            return "audioTrack=未就绪"
        }
        var parts: [String] = ["tracks=\(assetTracks.count)"]
        if let description = assetTrack.formatDescriptions.first,
           let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(description as! CMAudioFormatDescription)?.pointee {
            // mFormatID 就是编码的 fourcc（aac / flac / mp3 …）
            parts.append("codec=\(fourCC(asbd.mFormatID)) sr=\(Int(asbd.mSampleRate)) ch=\(asbd.mChannelsPerFrame) bits=\(asbd.mBitsPerChannel)")
        }
        parts.append("dataRate=\(Int(assetTrack.estimatedDataRate / 1000))kbps")
        return parts.joined(separator: " ")
    }

    /// 延后初始化系统音频服务，降低自签安装后首次启动时的兼容性风险。
    /// 播放真正开始前由 setupPlayer 兜底调用，因此不会影响播放器功能。
    private func prepareForSystemPlayback() {
        guard !systemPlaybackPrepared else { return }
        systemPlaybackPrepared = true
        observeInterruptions()
        observeRouteChanges()
        observeMediaServicesReset()
        setupRemoteCommands()
    }

    private func observeRouteChanges() {
        guard !routeObserverInstalled else { return }
        routeObserverInstalled = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance()
        )
    }

    /// 输出设备变化（插拔耳机 / 切换扬声器 / 来电路由等）后重新激活会话，避免播放无声
    @objc private func handleRouteChange(_ notification: Notification) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.handleRouteChange(notification)
            }
            return
        }
        GlassLogger.shared.log("输出设备变化：reason=\(notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? Int ?? -1) isPlaying=\(isPlaying) status=\(player?.timeControlStatus.rawValue ?? -1)｜\(Self.audioSessionSummary())", level: .info)
        sessionConfigured = false
        configureAudioSession()
        if isPlaying, player?.timeControlStatus != .playing {
            applyRateToPlayer(startPlayback: true)
        }
    }

    // MARK: - 后台播放 / 音频服务重置

    /// 后台播放开关（默认开启）
    var backgroundPlaybackEnabled: Bool {
        defaults.object(forKey: Self.backgroundPlaybackKey) as? Bool ?? true
    }

    /// 进入后台：保存听歌时长；开启后台播放时保持音频会话激活，并申请一小段后台执行时间保证切换平滑
    func appDidEnterBackground() {
        persistListeningSeconds()
        GlassLogger.shared.log("进入后台：isPlaying=\(isPlaying) status=\(player?.timeControlStatus.rawValue ?? -1) 后台播放=\(backgroundPlaybackEnabled)｜\(Self.audioSessionSummary())", level: .info)
        guard backgroundPlaybackEnabled else {
            if isPlaying { pausePlayback() }
            return
        }
        guard isPlaying else { return }
        sessionConfigured = false
        configureAudioSession()
        beginBackgroundPlaybackTaskIfNeeded()
    }

    /// 回到前台：结束后台任务、重新激活音频会话；如果播放状态被系统打断则恢复播放
    func appDidBecomeActive() {
        GlassLogger.shared.log("回到前台：isPlaying=\(isPlaying) status=\(player?.timeControlStatus.rawValue ?? -1)｜\(Self.audioSessionSummary())", level: .info)
        endBackgroundPlaybackTask()
        sessionConfigured = false
        configureAudioSession()
        if isPlaying, let player, player.timeControlStatus != .playing {
            applyRateToPlayer(startPlayback: true)
        }
        persistListeningSeconds()
        updateNowPlaying()
    }

    private func beginBackgroundPlaybackTaskIfNeeded() {
        guard backgroundPlaybackTask == .invalid else { return }
        backgroundPlaybackTask = UIApplication.shared.beginBackgroundTask(withName: "GlassMusic.Playback") { [weak self] in
            self?.endBackgroundPlaybackTask()
        }
    }

    private func endBackgroundPlaybackTask() {
        guard backgroundPlaybackTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundPlaybackTask)
        backgroundPlaybackTask = .invalid
    }

    private func observeMediaServicesReset() {
        guard !mediaServicesResetObserverInstalled else { return }
        mediaServicesResetObserverInstalled = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMediaServicesReset(_:)),
            name: AVAudioSession.mediaServicesWereResetNotification,
            object: AVAudioSession.sharedInstance()
        )
    }

    /// 音频服务被系统重置（来电 / 其他音频设备切换等）后重新配置会话，避免后台无声
    @objc private func handleMediaServicesReset(_ notification: Notification) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.handleMediaServicesReset(notification) }
            return
        }
        sessionConfigured = false
        configureAudioSession()
        if isPlaying, let player, player.timeControlStatus != .playing {
            applyRateToPlayer(startPlayback: true)
        }
        updateNowPlaying()
    }

    // MARK: - 来电/中断处理

    private func observeInterruptions() {
        guard !interruptionObserverInstalled else { return }
        interruptionObserverInstalled = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance()
        )
    }

    @objc private func handleInterruption(_ notification: Notification) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.handleInterruption(notification)
            }
            return
        }
        guard let info = notification.userInfo,
              let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
        GlassLogger.shared.log("音频中断：\(type == .began ? "开始" : "结束") isPlaying=\(isPlaying) status=\(player?.timeControlStatus.rawValue ?? -1)", level: .info)
        switch type {
        case .began:
            wasPlayingBeforeInterruption = isPlaying
            // 开启「与其他音频同时播放」时，不被其他 App 音频中断，保持继续播放
            guard !mixesWithOthers else { return }
            player?.pause()
            isPlaying = false
            persistListeningSeconds()
            updateNowPlaying()
        case .ended:
            // 中断结束后系统可能停用了音频会话，重新激活避免无声
            sessionConfigured = false
            configureAudioSession()
            wasPlayingBeforeInterruption = false
            isPlaying = false
            updateNowPlaying()
        @unknown default:
            break
        }
    }

    // MARK: - 播放历史与统计

    private func pushHistory(_ song: Song) {
        history.removeAll { $0.identityKey == song.identityKey }
        history.insert(song, at: 0)
        if history.count > 50 {
            history = Array(history.prefix(50))
        }
        if let data = try? JSONEncoder().encode(history) {
            defaults.set(data, forKey: historyKey)
        }
    }

    private func loadHistory() {
        guard let data = defaults.data(forKey: historyKey),
              let saved = try? JSONDecoder().decode([Song].self, from: data) else { return }
        history = saved
    }

    private func bumpPlayCount(_ song: Song) {
        playCounts[song.identityKey, default: 0] += 1
        if let data = try? JSONEncoder().encode(playCounts) {
            defaults.set(data, forKey: countsKey)
        }
    }

    private func loadPlayCounts() {
        guard let data = defaults.data(forKey: countsKey),
              let saved = try? JSONDecoder().decode([String: Int].self, from: data) else { return }
        playCounts = saved
    }

    private func savePersistedPlaybackState() {
        playbackStore.save(queue: queue, currentIndex: currentIndex, progress: progress, duration: duration)
    }

    private func restorePersistedPlaybackState() {
        guard let saved = playbackStore.restore() else { return }
        queue = saved.queue
        currentIndex = min(max(saved.currentIndex, 0), saved.queue.count - 1)
        duration = max(saved.duration, currentSong?.duration ?? 0)
        progress = max(0, min(saved.progress, max(duration, currentSong?.duration ?? 0)))
        isPlaying = false
        isBuffering = false
        loadFailed = false
        buildPlayOrder()
    }

    /// 听歌排行：按播放次数排序的前几首
    var topPlayed: [(song: Song, count: Int)] {
        var result: [(song: Song, count: Int)] = []
        for (key, count) in playCounts {
            if let song = history.first(where: { $0.identityKey == key }) {
                result.append((song, count))
            }
        }
        return result.sorted { $0.count > $1.count }.prefix(8).map { $0 }
    }

    // MARK: - 系统正在播放

    private func updateNowPlaying() {
        if !Thread.isMainThread {
            DispatchQueue.main.async { [weak self] in self?.updateNowPlaying() }
            return
        }
        let center = MPNowPlayingInfoCenter.default()
        guard let song = currentSong else {
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.name,
            MPMediaItemPropertyArtist: song.artists,
            MPMediaItemPropertyAlbumTitle: song.album,
            MPMediaItemPropertyPlaybackDuration: max(duration, song.duration),
            MPNowPlayingInfoPropertyElapsedPlaybackTime: progress,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? rate : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        // 封面：已缓存直接使用；URLCache 里有（界面已加载过）也立刻取用；
        // 否则先放兜底图标（保证锁屏 / 灵动岛始终有图标），后台下载后再替换
        if let artworkURL = song.coverURL {
            if let cached = Self.nowPlayingArtworkCache.object(forKey: artworkURL as NSURL) {
                info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: cached.size) { _ in cached }
            } else if let cached = Self.cachedArtworkFromURLCache(artworkURL) {
                Self.nowPlayingArtworkCache.setObject(cached, forKey: artworkURL as NSURL)
                info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: cached.size) { _ in cached }
            } else {
                info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: Self.fallbackNowPlayingArtwork.size) { _ in Self.fallbackNowPlayingArtwork }
            }
        } else {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: Self.fallbackNowPlayingArtwork.size) { _ in Self.fallbackNowPlayingArtwork }
        }
        center.nowPlayingInfo = info
        // iOS 13+ 需要显式声明播放状态，锁屏 / 灵动岛的播放按钮才会与 App 同步
        center.playbackState = isPlaying ? .playing : .paused

        if let artworkURL = song.coverURL,
           Self.nowPlayingArtworkCache.object(forKey: artworkURL as NSURL) == nil {
            let requestKey = song.identityKey + "|" + artworkURL.absoluteString
            if lastNowPlayingArtworkKey != requestKey {
                lastNowPlayingArtworkKey = requestKey
                loadNowPlayingArtwork(url: artworkURL, requestKey: requestKey, songKey: song.identityKey)
            }
        } else if song.coverURL == nil {
            lastNowPlayingArtworkKey = nil
        }
    }

    /// 异步下载封面并在主线程刷新系统正在播放信息；失败会清空标记以便下次重试
    private func loadNowPlayingArtwork(url: URL, requestKey: String, songKey: String) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let data, let image = UIImage(data: data) else {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.lastNowPlayingArtworkKey == requestKey else { return }
                    self.lastNowPlayingArtworkKey = nil
                }
                return
            }
            Self.nowPlayingArtworkCache.setObject(image, forKey: url as NSURL)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.currentSong?.identityKey == songKey else { return }
                let center = MPNowPlayingInfoCenter.default()
                var updated = center.nowPlayingInfo ?? [:]
                updated[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                center.nowPlayingInfo = updated
                center.playbackState = self.isPlaying ? .playing : .paused
                if self.lastNowPlayingArtworkKey == requestKey {
                    self.lastNowPlayingArtworkKey = nil
                }
            }
        }.resume()
    }

    /// 切歌时立即预取封面并缓存，尽量让播放开始时 nowPlayingInfo 已带真实封面（锁屏 / 灵动岛）
    private func prefetchNowPlayingArtwork(for song: Song) {
        guard let url = song.coverURL else { return }
        if Self.nowPlayingArtworkCache.object(forKey: url as NSURL) != nil { return }
        if let cached = Self.cachedArtworkFromURLCache(url) {
            Self.nowPlayingArtworkCache.setObject(cached, forKey: url as NSURL)
            return
        }
        let requestKey = song.identityKey + "|" + url.absoluteString
        guard lastNowPlayingArtworkKey != requestKey else { return }
        lastNowPlayingArtworkKey = requestKey
        loadNowPlayingArtwork(url: url, requestKey: requestKey, songKey: song.identityKey)
    }

    /// 播放前等一小会儿（最多约 0.45 秒）让切歌时发起的封面预取完成；
    /// 超时不会阻塞开始播放，预取完成后仍会刷新锁屏 / 灵动岛封面。
    private func ensureNowPlayingArtwork(song: Song) async {
        guard let url = song.coverURL else { return }
        if Self.nowPlayingArtworkCache.object(forKey: url as NSURL) != nil { return }
        if let cached = Self.cachedArtworkFromURLCache(url) {
            Self.nowPlayingArtworkCache.setObject(cached, forKey: url as NSURL)
            return
        }
        for _ in 0..<18 {
            try? await Task.sleep(nanoseconds: 25_000_000)
            if Self.nowPlayingArtworkCache.object(forKey: url as NSURL) != nil { return }
            if Task.isCancelled { return }
        }
        // 预取未开始或已失败时补一次（相同 key 的进行中请求会自动去重）
        prefetchNowPlayingArtwork(for: song)
    }

    /// 从系统 URLCache 读取界面已经加载过的封面，避免再次网络请求
    private static func cachedArtworkFromURLCache(_ url: URL) -> UIImage? {
        let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad)
        if let cached = URLCache.shared.cachedResponse(for: request),
           let image = UIImage(data: cached.data) {
            return image
        }
        return nil
    }

    /// 兜底封面：渐变色块 + 音符，无封面或封面尚在下载时锁屏 / 灵动岛也有图标
    private static let fallbackNowPlayingArtwork: UIImage = {
        let size = CGSize(width: 512, height: 512)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let colors = [
                UIColor(red: 0.32, green: 0.36, blue: 0.68, alpha: 1).cgColor,
                UIColor(red: 0.66, green: 0.32, blue: 0.52, alpha: 1).cgColor,
            ] as CFArray
            if let space = CGColorSpace(name: CGColorSpace.sRGB),
               let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(
                    gradient,
                    start: .zero,
                    end: CGPoint(x: size.width, y: size.height),
                    options: []
                )
            }
            let note = "♪" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 260, weight: .light),
                .foregroundColor: UIColor.white.withAlphaComponent(0.85),
            ]
            let noteSize = note.size(withAttributes: attrs)
            note.draw(
                at: CGPoint(x: (size.width - noteSize.width) / 2, y: (size.height - noteSize.height) / 2),
                withAttributes: attrs
            )
        }
    }()

    /// 供 App 生命周期调用：回到前台/进入后台时刷新系统正在播放信息
    func refreshNowPlaying() {
        updateNowPlaying()
    }

    /// 封面预取完成后补刷锁屏 / 灵动岛；歌已经换了就不刷
    private func refreshNowPlayingInfoIfCurrent(_ song: Song) {
        guard currentSong?.identityKey == song.identityKey, player != nil else { return }
        updateNowPlaying()
    }

    /// 是否真正在出声：只有 AVPlayer 处于 playing 时才计入听歌时长
    private var isActivelyProducingAudio: Bool {
        isPlaying && player?.timeControlStatus == .playing
    }

    private func syncListeningSegment(now: Date = Date()) {
        if isActivelyProducingAudio {
            if listeningSegmentStart == nil { listeningSegmentStart = now }
        } else {
            flushListeningSegment(now: now)
        }
    }

    private func flushListeningSegment(now: Date = Date()) {
        guard let start = listeningSegmentStart else { return }
        listeningSegmentStart = nil
        let delta = now.timeIntervalSince(start)
        // 忽略异常时间跳跃（系统休眠 / 时钟调整），避免单次累计失真
        if delta > 0, delta < 6 * 3600 {
            listeningAccumulator += delta
        }
    }

    /// 供 App 生命周期 / 暂停 / 后台切换调用：把当前播放时间段落盘，并立即更新展示
    func persistListeningSeconds() {
        let now = Date()
        flushListeningSegment(now: now)
        if isActivelyProducingAudio { listeningSegmentStart = now }
        saveListeningSeconds()
    }

    private func saveListeningSeconds() {
        defaults.set(listeningAccumulator, forKey: listeningSecondsKey)
        if abs(totalListeningSeconds - listeningAccumulator) > 0.5 {
            totalListeningSeconds = listeningAccumulator
        }
    }

    private func setupRemoteCommands() {
        guard !remoteCommandsInstalled else { return }
        remoteCommandsInstalled = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            self.performOnMain { [weak self] in
                guard let self else { return }
                guard self.ensurePlaybackAllowed() else { return }
                self.sessionConfigured = false
                self.configureAudioSession()
                self.applyRateToPlayer(startPlayback: true)
                self.isPlaying = true
                self.updateNowPlaying()
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            self.performOnMain { [weak self] in
                guard let self else { return }
                self.player?.pause()
                self.isPlaying = false
                self.persistListeningSeconds()
                self.updateNowPlaying()
            }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.performOnMain { [weak self] in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.performOnMain { [weak self] in self?.previous() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.performOnMain { [weak self] in self?.togglePlayPause() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.performOnMain { [weak self] in self?.seek(to: event.positionTime) }
            return .success
        }
    }

    // MARK: - 与其他音频同时播放

    /// 与其他 App 音频混合播放。默认关闭，让系统把 Glass 作为主播放 App 显示到锁屏/灵动岛。
    var mixesWithOthers: Bool {
        get { defaults.object(forKey: audioMixKey) as? Bool ?? false }
        set {
            defaults.set(newValue, forKey: audioMixKey)
            sessionConfigured = false
            configureAudioSession()
        }
    }

}
