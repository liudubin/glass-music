import Foundation

/// 搜索中转（可选）：开启后搜索请求先交给自建服务器转发到各平台，再按平台原样响应交给原有解析。
/// - 默认关闭（opt-in）：「设置」里没有开关，如确需启用把 glass.search.relay 置为 true；
/// - 域名 DNS / 证书就绪前，relayURL 仍指向已有的 IP HTTP 入口（8.163.69.242），域名上线后再切 HTTPS；
/// - 加密 / 签名仍在 App 端完成（NetEaseCrypto / QQ payload / 酷狗参数），服务器不保存任何密钥；
/// - 发送前剥离 Cookie，服务器接触不到登录态；
/// - 服务器只放行三个平台的接口域名，并按「方法 + 地址 + 请求体」做 10 分钟缓存；
/// - 中转失败 / 超时自动直连，搜索不受影响。
enum SearchGateway {
    static let relayURL = URL(string: "http://8.163.69.242/glassmusic/api/relay")!
    static let apiKey = "4020acff468d99e8eaf8dfabdf8d1474"
    private static let enabledKey = "glass.search.relay"

    /// 默认关闭（未设置时全部直连）；只有明确写入 true 才走中转
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? false
    }

    /// 经服务器转发一个已经构造好的请求；返回与直连等价的 (body, HTTPURLResponse)。
    /// 只有网络 / 网关层面的错误才会抛出（调用方据此直连重试）；平台返回的非 200 原样返回。
    static func relay(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let url = request.url else { throw URLError(.badURL) }
        var headers: [String: String] = [:]
        for (name, value) in request.allHTTPHeaderFields ?? [:] where name.lowercased() != "cookie" {
            headers[name] = value
        }
        let payload: [String: Any] = [
            "method": request.httpMethod ?? "GET",
            "url": url.absoluteString,
            "headers": headers,
            "body": request.httpBody?.base64EncodedString() ?? "",
        ]
        var relayRequest = URLRequest(url: relayURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        relayRequest.httpMethod = "POST"
        relayRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        relayRequest.setValue(apiKey, forHTTPHeaderField: "X-GlassMusic-Key")
        relayRequest.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: relayRequest)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let body = Data(base64Encoded: json["body"] as? String ?? "", options: .ignoreUnknownCharacters) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "搜索中转失败（\(status)）"])
        }
        let status = json["status"] as? Int ?? 502
        var headerFields: [String: String] = [:]
        if let contentType = json["contentType"] as? String, !contentType.isEmpty {
            headerFields["Content-Type"] = contentType
        }
        let synthetic = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headerFields)
            ?? HTTPURLResponse(url: url, statusCode: 502, httpVersion: nil, headerFields: nil)!
        return (body, synthetic)
    }

    /// 统一入口：开启中转时先走服务器，失败再直连
    static func perform(_ request: URLRequest, session: URLSession, relay: Bool) async throws -> (Data, URLResponse) {
        if relay, isEnabled, let relayed = try? await SearchGateway.relay(request) {
            return relayed
        }
        return try await session.data(for: request)
    }
}
