import Foundation

/// 识别「能连通但只是试听片段」的音频地址。
///
/// 背景：QQ / 酷狗对 VIP 歌曲在未登录或非会员时，会返回一个 purl / play_url 非空、CDN 也能访问的地址，
/// 但文件只有几十秒（QQ 的 C400 档，或未登录时的部分低码率档）。只看「地址能不能打开」会把它当成
/// 完整版交给 AVPlayer，于是整首播的是片段，而且第三方音源兜底永远不触发。
///
/// 判据：用 Range 请求读响应头里的文件总大小。完整歌曲哪怕 128kbps 也在 1.5MB 以上，
/// 试听片段通常几百 KB。只在「明确很小」时判定为片段；拿不到总大小就不下结论。
enum AudioPreviewClipDetector {
    /// 试听片段的文件大小上限（留足余量）
    static let previewClipMaxBytes: Int = 1_200_000

    enum Verdict: Equatable {
        /// 是完整文件（或至少不小）
        case full
        /// 明确是试听片段
        case previewClip
        /// 拿不到总大小 / 网络失败：不下结论
        case unknown
    }

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 3
        cfg.timeoutIntervalForResource = 4
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: cfg)
    }()

    /// 探测一个音频地址的文件大小。`cookie` / `referer` 按平台需要传，缺失会导致 403 → .unknown。
    static func verdict(
        for url: URL,
        cookie: String = "",
        referer: String? = nil,
        userAgent: String = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:80.0) Gecko/20100101 Firefox/80.0"
    ) async -> Verdict {
        var request = URLRequest(url: url)
        request.timeoutInterval = 3
        request.setValue("bytes=0-2047", forHTTPHeaderField: "Range")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
        if !cookie.isEmpty { request.setValue(cookie, forHTTPHeaderField: "Cookie") }

        guard let (_, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else {
            return .unknown
        }
        guard http.statusCode == 200 || http.statusCode == 206 else { return .unknown }
        guard let total = totalBytes(http), total > 0 else { return .unknown }
        return total < previewClipMaxBytes ? .previewClip : .full
    }

    /// 206 响应：Content-Range 末尾 "bytes a-b/total"；200 响应：Content-Length
    static func totalBytes(_ http: HTTPURLResponse) -> Int? {
        if let range = http.value(forHTTPHeaderField: "Content-Range"),
           let slash = range.lastIndex(of: "/") {
            let total = range[range.index(after: slash)...].trimmingCharacters(in: .whitespaces)
            if total != "*", let n = Int(total) { return n }
        }
        if http.statusCode == 200,
           let length = http.value(forHTTPHeaderField: "Content-Length"),
           let n = Int(length) {
            return n
        }
        return nil
    }
}
