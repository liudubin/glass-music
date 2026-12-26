import Foundation
import Combine

// MARK: - 下载音质

/// 下载复用第三方音源音质枚举，但与播放音质使用不同的 UserDefaults key。
typealias DownloadQuality = ThirdPartyAudioQuality

extension ThirdPartyAudioQuality {
    static var low: Self { .kb128 }
    static var high: Self { .kb320 }
    static var lossless: Self { .flac }

    var label: String { displayName }

    /// 网易云 player/url 的 level 参数。
    var neteaseLevel: String {
        switch self {
        case .kb128: return "standard"
        case .kb320: return "exhigh"
        case .flac: return "lossless"
        case .flac24bit, .hires, .atmos, .atmosPlus, .master: return "hires"
        }
    }

    /// QQ vkey 的 br 参数。高于 FLAC 的档位使用无损请求，第三方接口仍会
    /// 收到原始质量名称并负责按能力降级。
    var qqBR: String {
        switch self {
        case .kb128: return "M500"
        case .kb320: return "M800"
        case .flac, .flac24bit, .hires, .atmos, .atmosPlus, .master: return "F000"
        }
    }

    /// 酷狗官方接口所能理解的质量档位。
    var glassQuality: GlassAudioQuality {
        switch self {
        case .kb128: return .standard
        case .kb320: return .exhigh
        case .flac: return .lossless
        case .flac24bit, .hires, .atmos, .atmosPlus, .master: return .hires
        }
    }

    var defaultFileExtension: String {
        switch self {
        case .kb128, .kb320: return "mp3"
        case .flac, .flac24bit, .hires, .atmos, .atmosPlus, .master: return "flac"
        }
    }
}

/// 下载结果（downgraded 表示目标音质不可用，已自动降级）
struct DownloadResult {
    let url: URL
    let requestedQuality: DownloadQuality
    let actualQuality: DownloadQuality
    let downgraded: Bool
    let sourceName: String?
}

struct ResolvedDownloadURL {
    let url: URL
    let actualQuality: DownloadQuality
    let sourceName: String?
    var headers: [String: String] = [:]

    static func pluginSource(_ raw: [String: Any], quality: DownloadQuality) -> Self? {
        guard let value = raw["url"] as? String,
              let url = URL(string: value),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host, !host.isEmpty else { return nil }
        var headers = raw["headers"] as? [String: String] ?? [:]
        if let userAgent = raw["userAgent"] as? String, !userAgent.isEmpty {
            headers = headers.filter { $0.key.lowercased() != "user-agent" }
            headers["User-Agent"] = userAgent
        }
        return Self(url: url, actualQuality: quality, sourceName: nil, headers: headers)
    }
}

// MARK: - 歌曲下载

/// 下载歌曲到临时目录（不自动保存到本地）：下载完成后交给播放页弹原生分享，由用户自行选择保存或转发
@MainActor
final class DownloadManager {
    static let shared = DownloadManager()

    private init() {}

    @discardableResult
    func download(song: Song, quality: DownloadQuality) async -> Result<DownloadResult, Error> {
        let chain = quality.fallbackChain
        var lastError: Error = NetEaseError.unknown("下载失败")
        GlassLogger.shared.log(
            "下载开始：\(song.name) 平台=\(song.source.rawValue) 请求音质=\(quality.rawValue)",
            level: .info
        )

        for (index, current) in chain.enumerated() {
            guard !Task.isCancelled else { return .failure(CancellationError()) }
            // 1) 解析播放地址（与播放共用同一套接口，仅指定当前下载音质）
            guard let resolved = await resolveURL(song: song, quality: current) else {
                lastError = NetEaseError.unknown("无法解析播放地址（可能为 VIP 歌曲或音源不可用）")
                continue
            }

            // 2) 下载到临时文件
            let tempURL: URL
            let response: URLResponse
            do {
                var request = downloadRequest(for: resolved.url, song: song)
                for (name, value) in resolved.headers {
                    request.setValue(value, forHTTPHeaderField: name)
                }
                // 带进度：字节数实时进 DownloadProgressCenter，首页顶部横幅显示
                let (downloaded, downloadResponse) = try await ProgressiveDownload.download(
                    request,
                    title: "\(song.name) - \(song.artists)"
                )
                response = downloadResponse ?? URLResponse(url: resolved.url, mimeType: nil, expectedContentLength: -1, textEncodingName: nil)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    lastError = NetEaseError.unknown("下载失败（HTTP \(http.statusCode)）")
                    continue
                }
                guard isUsableAudioFile(at: downloaded, response: response) else {
                    lastError = NetEaseError.unknown("返回内容不是有效音频")
                    GlassLogger.shared.log(
                        "下载音频校验失败，继续尝试降级：\(song.name) 平台=\(song.source.rawValue) 音质=\(current.rawValue) MIME=\(response.mimeType ?? "未知")",
                        level: .debug
                    )
                    try? FileManager.default.removeItem(at: downloaded)
                    continue
                }
                tempURL = downloaded
            } catch is CancellationError {
                return .failure(CancellationError())
            } catch {
                lastError = NetEaseError.unknown("下载失败：\(error.localizedDescription)")
                continue
            }

            // 3) 保存到临时目录（不占用户存储；分享面板自带「存储到文件 / 转发」选项）
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("GlassShare", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let safeName = "\(song.name) - \(song.artists)"
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            let actualQuality = resolved.actualQuality
            let ext = fileExtension(for: resolved.url, response: response, quality: actualQuality)
            let dest = dir.appendingPathComponent("\(safeName).\(ext)")
            try? FileManager.default.removeItem(at: dest)
            do {
                try FileManager.default.moveItem(at: tempURL, to: dest)
            } catch {
                lastError = NetEaseError.unknown("保存失败：\(error.localizedDescription)")
                continue
            }
            let downgraded = index > 0 || actualQuality != quality
            GlassLogger.shared.log(
                "下载成功：\(song.name) 平台=\(song.source.rawValue) 请求音质=\(quality.rawValue) 实际音质=\(actualQuality.rawValue) 降级=\(downgraded ? "是" : "否") 地址=\(safeURLSummary(resolved.url))",
                level: .info
            )
            return .success(
                DownloadResult(
                    url: dest,
                    requestedQuality: quality,
                    actualQuality: actualQuality,
                    downgraded: downgraded,
                    sourceName: resolved.sourceName
                )
            )
        }
        GlassLogger.shared.log(
            "下载失败：\(song.name) 平台=\(song.source.rawValue) 请求音质=\(quality.rawValue) 所有候选质量均失败",
            level: .error
        )
        return .failure(lastError)
    }

    private func resolveURL(song: Song, quality: DownloadQuality) async -> ResolvedDownloadURL? {
        if song.source == .plugin {
            guard let source = await MusicFreePluginManager.shared.mediaSource(for: song, quality: quality.glassQuality) else {
                return nil
            }
            return ResolvedDownloadURL.pluginSource(source, quality: quality)
        }
        // 下载优先复用已配置的第三方音源，避免播放能用第三方而下载仍走官方地址。
        let thirdPartyID = song.source == .netease ? song.id : 0
        let thirdPartyKugouID = song.kugouHash ?? song.kugouAlbumAudioId
        if let resolved = await UnblockService.resolve(
            name: song.name,
            artists: song.artists,
            neteaseID: thirdPartyID,
            songSource: song.source,
            qqMid: song.qqMid,
            qqMediaMid: song.qqMediaMid,
            kugouID: thirdPartyKugouID,
            quality: quality
        ) {
            GlassLogger.shared.log(
                "下载使用第三方音源：\(song.name) 来源=\(resolved.source) 请求音质=\(quality.rawValue) 实际音质=\(resolved.quality.rawValue)",
                level: .info
            )
            return ResolvedDownloadURL(
                url: resolved.url,
                actualQuality: resolved.quality,
                sourceName: resolved.source
            )
        }

        if song.source == .qq, let mid = song.qqMid {
            guard let result = try? await QQMusicAPI.shared.songURLResult(
                songmid: mid,
                mediaMid: song.qqMediaMid,
                quality: quality.glassQuality
            ),
            let url = URL(string: result.url) else { return nil }
            return ResolvedDownloadURL(
                url: url,
                actualQuality: Self.downloadQuality(forQQBR: result.br),
                sourceName: nil
            )
        } else if song.source == .kugou {
            guard let urlString = try? await KugouMusicAPI.shared.songURL(song: song, quality: quality.glassQuality),
                  let url = URL(string: urlString) else { return nil }
            return ResolvedDownloadURL(url: url, actualQuality: quality, sourceName: nil)
        } else {
            let urls = try? await NetEaseAPI.shared.songURLs(ids: [song.id], level: quality.neteaseLevel)
            guard let urlString = urls?[song.id], let url = URL(string: urlString) else { return nil }
            return ResolvedDownloadURL(url: url, actualQuality: quality, sourceName: nil)
        }
    }

    private func downloadRequest(for url: URL, song: Song) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:80.0) Gecko/20100101 Firefox/80.0", forHTTPHeaderField: "User-Agent")
        // Plugin requests carry their own headers, never an unrelated platform's login cookie.
        if song.source == .plugin { return request }

        if isQQHost(url.host) {
            request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
            let cookie = QQMusicAuth.shared.cookieHeader
            if !cookie.isEmpty {
                request.setValue(cookie, forHTTPHeaderField: "Cookie")
            }
        } else if url.host?.lowercased().contains("kugou") == true
                    || url.host?.lowercased().contains("kgimg.com") == true {
            request.setValue("https://www.kugou.com/", forHTTPHeaderField: "Referer")
            let cookie = KugouMusicAuth.shared.cookieHeader
            if !cookie.isEmpty {
                request.setValue(cookie, forHTTPHeaderField: "Cookie")
            }
        }
        return request
    }

    private func isQQHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased() else { return false }
        return host.contains("qq.com")
            || host.contains("qqmusic")
            || host.contains("ptqqmusic")
            || host.contains("gitv.tv")
    }

    private static func downloadQuality(forQQBR br: String) -> DownloadQuality {
        switch br.uppercased() {
        case "M500": return .kb128
        case "M800": return .kb320
        case "C400": return .kb320
        case "F000": return .flac
        default: return .kb128
        }
    }

    private func fileExtension(for url: URL, response: URLResponse, quality: DownloadQuality) -> String {
        if let mimeType = response.mimeType?.lowercased() {
            if mimeType.contains("flac") { return "flac" }
            if mimeType.contains("mpeg") || mimeType.contains("mp3") { return "mp3" }
            if mimeType.contains("mp4") || mimeType.contains("m4a") { return "m4a" }
            if mimeType.contains("aac") { return "aac" }
            if mimeType.contains("ogg") { return "ogg" }
            if mimeType.contains("wav") { return "wav" }
        }

        let knownExtensions = Set(["mp3", "m4a", "flac", "aac", "ogg", "wav"])
        let urlExtension = url.pathExtension.lowercased()
        if knownExtensions.contains(urlExtension) {
            return urlExtension
        }
        if let suggestedFilename = response.suggestedFilename,
           let responseExtension = suggestedFilename.split(separator: ".").last.map({ String($0).lowercased() }),
           knownExtensions.contains(responseExtension) {
            return responseExtension
        }
        return quality.defaultFileExtension
    }

    /// 防止接口返回 HTTP 200 的 JSON/HTML 错误页被保存为歌曲，并阻断音质降级。
    private func isUsableAudioFile(at url: URL, response: URLResponse) -> Bool {
        if let mimeType = response.mimeType?.lowercased(),
           mimeType.contains("text/") || mimeType.contains("json") || mimeType.contains("html") {
            return false
        }

        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileSize = attributes[.size] as? NSNumber,
              fileSize.int64Value > 1024 else {
            return false
        }

        guard let handle = try? FileHandle(forReadingFrom: url) else { return true }
        defer { try? handle.close() }
        let prefix = (try? handle.read(upToCount: 64)) ?? Data()
        guard !prefix.isEmpty else { return false }
        let text = String(data: prefix, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""
        return !text.hasPrefix("{")
            && !text.hasPrefix("[")
            && !text.hasPrefix("<html")
            && !text.hasPrefix("<!doctype")
    }

    private func safeURLSummary(_ url: URL) -> String {
        let host = url.host ?? "?"
        let path = url.path.isEmpty ? "/" : url.path
        let shortPath = path.count > 64 ? String(path.prefix(64)) + "..." : path
        return "\(host)\(shortPath)"
    }
}


// MARK: - 下载进度

/// 一个进行中的下载项（歌曲下载 / 更新包下载共用）
struct DownloadProgressItem: Identifiable, Equatable {
    let id: UUID
    let title: String
    var received: Int64
    /// <= 0 表示服务器没给总长度
    var total: Int64

    var fraction: Double? {
        guard total > 0 else { return nil }
        return min(1, max(0, Double(received) / Double(total)))
    }

    var receivedText: String {
        ByteCountFormatter.string(fromByteCount: received, countStyle: .file)
    }

    var totalText: String? {
        guard total > 0 else { return nil }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }
}

/// 下载进度中心：进行中的下载列表 + 批量下载计数，供顶部横幅观察
@MainActor
final class DownloadProgressCenter: ObservableObject {
    static let shared = DownloadProgressCenter()

    @Published private(set) var items: [DownloadProgressItem] = []
    /// 批量下载（如榜单「下载全部」）的总数 / 已完成数；单首下载时都是 0
    @Published private(set) var batchTotal = 0
    @Published private(set) var batchDone = 0

    private init() {}

    var isActive: Bool { !items.isEmpty }

    func add(_ item: DownloadProgressItem) {
        items.removeAll { $0.id == item.id }
        items.append(item)
    }

    func update(id: UUID, received: Int64, total: Int64) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].received = received
        items[index].total = total
    }

    func remove(id: UUID) {
        items.removeAll { $0.id == id }
        if batchTotal > 0 { batchDone = min(batchTotal, batchDone + 1) }
    }

    func beginBatch(total: Int) {
        batchTotal = max(total, 0)
        batchDone = 0
    }

    /// 批量结束后保留几秒「已完成」再清零，让横幅显示一下收尾
    func endBatch() {
        let done = batchDone, total = batchTotal
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if batchTotal == total && batchDone == done {
                batchTotal = 0
                batchDone = 0
            }
        }
    }
}

/// 带进度的 URLSession 下载（download(for:) 拿不到字节数，需要 delegate）
enum ProgressiveDownload {
    static func download(_ request: URLRequest, title: String) async throws -> (url: URL, response: URLResponse?) {
        let id = UUID()
        await DownloadProgressCenter.shared.add(DownloadProgressItem(id: id, title: title, received: 0, total: 0))
        let delegate = ProgressDownloadDelegate { received, total in
            Task { @MainActor in
                DownloadProgressCenter.shared.update(id: id, received: received, total: total)
            }
        }
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        do {
            let result = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<(URL, URLResponse?), Error>) in
                delegate.continuation = continuation
                let task = session.downloadTask(with: request)
                task.resume()
            }
            await DownloadProgressCenter.shared.remove(id: id)
            return result
        } catch {
            await DownloadProgressCenter.shared.remove(id: id)
            throw error
        }
    }
}

private final class ProgressDownloadDelegate: NSObject, URLSessionDownloadDelegate {
    let onProgress: (Int64, Int64) -> Void
    var continuation: CheckedContinuation<(URL, URLResponse?), Error>?

    init(onProgress: @escaping (Int64, Int64) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // 回调返回后系统会删掉临时文件，先搬到自己的临时路径
        let moved = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassDownload-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: moved, withIntermediateDirectories: true)
        let dest = moved.appendingPathComponent(location.lastPathComponent.isEmpty ? "file" : location.lastPathComponent)
        do {
            try FileManager.default.moveItem(at: location, to: dest)
            continuation?.resume(returning: (dest, downloadTask.response))
        } catch {
            continuation?.resume(throwing: error)
        }
        continuation = nil
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            continuation?.resume(throwing: error)
            continuation = nil
        }
    }
}
