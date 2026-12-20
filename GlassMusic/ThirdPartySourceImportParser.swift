import Foundation

enum ThirdPartySourceImportError: LocalizedError {
    case empty
    case unsupported
    case invalidURL
    case network(String)
    case noValidSource

    var errorDescription: String? {
        switch self {
        case .empty: return glassLocalized("内容为空", "Content is empty")
        case .unsupported: return glassLocalized("无法识别该音源格式", "Unsupported source format")
        case .invalidURL: return glassLocalized("链接无效", "Invalid URL")
        case .network(let message): return message
        case .noValidSource: return glassLocalized("没有可导入的音源", "No importable sources found")
        }
    }
}

enum ThirdPartySourceImportParser {
    static func parse(text: String, fallbackName: String? = nil) throws -> [ThirdPartySource] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ThirdPartySourceImportError.empty }

        if let jsonSources = parseJSON(trimmed, fallbackName: fallbackName), !jsonSources.isEmpty {
            return unique(jsonSources)
        }
        // MusicFree 插件：导出 getMediaSource / search 等方法（先于 LX 判断，二者特征不同）
        if let plugin = parseMusicFreePlugin(trimmed, fallbackName: fallbackName) {
            return [plugin]
        }
        // A full LX script can contain SERVER_SCRIPT_CONFIG or module.exports.
        // Keep the executable script instead of importing only its embedded API config.
        if isLXScript(trimmed),
           let scriptSources = parseLooseScript(trimmed, fallbackName: fallbackName),
           !scriptSources.isEmpty {
            return unique(scriptSources)
        }
        if let scriptSources = parseScript(trimmed, fallbackName: fallbackName), !scriptSources.isEmpty {
            return unique(scriptSources)
        }
        if let headerSources = parseHeaderStyle(trimmed, fallbackName: fallbackName), !headerSources.isEmpty {
            return unique(headerSources)
        }
        if let scriptSources = parseLooseScript(trimmed, fallbackName: fallbackName), !scriptSources.isEmpty {
            return unique(scriptSources)
        }
        throw ThirdPartySourceImportError.unsupported
    }

    static func parse(fileURL: URL) throws -> [ThirdPartySource] {
        let data = try Data(contentsOf: fileURL)
        let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .unicode)
        guard let text else { throw ThirdPartySourceImportError.unsupported }
        let fallbackName = fileURL.deletingPathExtension().lastPathComponent
        return try parse(text: text, fallbackName: fallbackName)
    }

    static func fetch(url: URL) async throws -> [ThirdPartySource] {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw ThirdPartySourceImportError.invalidURL
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw ThirdPartySourceImportError.network("HTTP \(http.statusCode)")
        }
        let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .unicode)
        guard let text else { throw ThirdPartySourceImportError.unsupported }
        let fallbackName = url.deletingPathExtension().lastPathComponent
        // MusicFree 插件订阅清单（{"plugins":[{name,url,version}]}，例如元力音源订阅）：逐条下载插件脚本再解析
        if let entries = parsePluginSubscription(text) {
            return try await fetchPluginSubscription(entries, baseURL: url)
        }
        return try parse(text: text, fallbackName: fallbackName)
    }

    // MARK: - MusicFree 插件订阅（{"plugins":[{name,url,version}]}）

    struct PluginSubscriptionEntry {
        let name: String?
        let url: String
        let version: String?
    }

    /// 识别 MusicFree 插件订阅清单
    static func parsePluginSubscription(_ text: String) -> [PluginSubscriptionEntry]? {
        guard let data = text.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let plugins = dict["plugins"] as? [Any], !plugins.isEmpty else { return nil }
        let entries: [PluginSubscriptionEntry] = plugins.compactMap { item in
            guard let item = item as? [String: Any],
                  let url = string(in: item, keys: ["url", "script", "src"]) else { return nil }
            return PluginSubscriptionEntry(
                name: string(in: item, keys: ["name", "title"]),
                url: url,
                version: string(in: item, keys: ["version"])
            )
        }
        return entries.isEmpty ? nil : entries
    }

    /// 逐个下载订阅清单里的插件脚本并解析为音源（MusicFree 插件 kind=musicfree，按条目 name 命名）
    static func fetchPluginSubscription(_ entries: [PluginSubscriptionEntry], baseURL: URL? = nil) async throws -> [ThirdPartySource] {
        var collected: [ThirdPartySource] = []
        for entry in entries {
            let url: URL?
            if let direct = URL(string: entry.url), let scheme = direct.scheme?.lowercased(),
               scheme == "http" || scheme == "https" {
                url = direct
            } else if let baseURL {
                url = URL(string: entry.url, relativeTo: baseURL)?.absoluteURL
            } else {
                url = nil
            }
            guard let url else { continue }
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    GlassLogger.shared.log("订阅插件 HTTP \(http.statusCode)：\(url.absoluteString)", level: .warn)
                    continue
                }
                guard let text = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .utf16) else { continue }
                guard let parsed = try? parse(text: text, fallbackName: entry.name), !parsed.isEmpty else {
                    GlassLogger.shared.log("订阅插件无法识别：\(url.absoluteString)", level: .warn)
                    continue
                }
                for var source in parsed {
                    if source.kind.lowercased() == MusicFreePluginManager.kind {
                        if let name = entry.name, !name.isEmpty { source.name = name }
                        if let version = entry.version, !version.isEmpty { source.headers["version"] = version }
                        source.headers["pluginUrl"] = url.absoluteString
                    }
                    collected.append(source)
                }
            } catch {
                GlassLogger.shared.log("订阅插件下载失败：\(entry.url) \(error.localizedDescription)", level: .warn)
            }
        }
        guard !collected.isEmpty else { throw ThirdPartySourceImportError.noValidSource }
        return unique(collected)
    }

    /// 文本导入（粘贴 / 本地文件）统一入口：订阅清单联网拉插件，其它走本地解析
    static func parseOrFetchSubscription(text: String, fallbackName: String? = nil, baseURL: URL? = nil) async throws -> [ThirdPartySource] {
        if let entries = parsePluginSubscription(text) {
            return try await fetchPluginSubscription(entries, baseURL: baseURL)
        }
        return try parse(text: text, fallbackName: fallbackName)
    }

    /// 本地文件导入统一入口（支持本地保存的订阅清单 JSON）
    static func parseOrFetch(fileURL: URL) async throws -> [ThirdPartySource] {
        let data = try Data(contentsOf: fileURL)
        guard let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .unicode) else { throw ThirdPartySourceImportError.unsupported }
        let fallbackName = fileURL.deletingPathExtension().lastPathComponent
        return try await parseOrFetchSubscription(text: text, fallbackName: fallbackName, baseURL: fileURL.deletingLastPathComponent())
    }

    // MARK: - JSON

    private static func parseJSON(_ text: String, fallbackName: String?) -> [ThirdPartySource]? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        if let array = object as? [Any] {
            let sources = array.compactMap { parseDictionary($0 as? [String: Any], fallbackName: fallbackName) }
            return sources.isEmpty ? nil : sources
        }
        if let dict = object as? [String: Any] {
            if let nested = dict["sources"] as? [Any] {
                let sources = nested.compactMap { parseDictionary($0 as? [String: Any], fallbackName: fallbackName) }
                if !sources.isEmpty { return sources }
            }
            if let nested = dict["items"] as? [Any] {
                let sources = nested.compactMap { parseDictionary($0 as? [String: Any], fallbackName: fallbackName) }
                if !sources.isEmpty { return sources }
            }
            if let source = parseDictionary(dict, fallbackName: fallbackName) {
                return [source]
            }
        }
        return nil
    }

    private static func parseDictionary(_ dict: [String: Any]?, fallbackName: String?) -> ThirdPartySource? {
        guard let dict else { return nil }
        let name = string(in: dict, keys: ["name", "title", "sourceName"])
            ?? fallbackName
            ?? glassLocalized("未命名音源", "Untitled source")
        let script = string(in: dict, keys: ["script", "scriptText", "code"])
        let kind = string(in: dict, keys: ["kind", "type"])
            ?? (script == nil ? "keyword" : "script")
        let urlPath = string(in: dict, keys: ["urlPath", "path"]) ?? "url"
        let template = templateString(from: dict)
        guard !template.isEmpty || script?.isEmpty == false else { return nil }
        let quality = string(in: dict, keys: ["quality", "br"]) ?? "320k"

        var headers = dictionary(in: dict, key: "headers")
        if let qualities = qualityStrings(in: dict), !qualities.isEmpty {
            headers["qualities"] = qualities.joined(separator: ",")
        }
        for key in ["source", "quality", "br", "apiKey", "apiKeys", "signSalt", "fingerprint", "cookie", "tx_cookie", "wy_cookie"] {
            if let value = string(in: dict, keys: [key]), !value.isEmpty {
                headers[key] = value
            }
        }

        if headers["source"] == nil, let platform = platformCode(from: dict) {
            headers["source"] = platform
        }

        let enabled = bool(in: dict, keys: ["enabled"], defaultValue: true)
        return ThirdPartySource(
            name: name,
            kind: kind,
            template: template,
            urlPath: urlPath,
            headers: headers,
            quality: quality,
            script: script,
            enabled: enabled
        )
    }

    private static func templateString(from dict: [String: Any]) -> String {
        if let template = string(in: dict, keys: ["template"]), !template.isEmpty {
            return template
        }
        if let url = string(in: dict, keys: ["apiUrl", "baseURL", "baseUrl", "url", "endpoint"]), !url.isEmpty {
            if dict["apiKey"] != nil || dict["signSalt"] != nil || dict["fingerprint"] != nil {
                return url.hasSuffix("/url?source={source}&songId={id}&quality={quality}")
                    ? url
                    : url.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                        + "/url?source={source}&songId={id}&quality={quality}"
            }
            return url
        }
        return ""
    }

    // MARK: - Script / header blocks

    private static func parseScript(_ text: String, fallbackName: String?) -> [ThirdPartySource]? {
        let patterns = [
            #"SERVER_SCRIPT_CONFIG\s*=\s*(\{[\s\S]*?\})"#,
            #"globalThis\[['"]SERVER_SCRIPT_CONFIG['"]\]\s*=\s*(\{[\s\S]*?\})"#,
            #"module\.exports\s*=\s*(\{[\s\S]*?\})"#,
            #"export\s+default\s*(\{[\s\S]*?\})"#
        ]
        for pattern in patterns {
            if let json = extractFirstJSONObject(from: text, pattern: pattern),
               let data = json.data(using: .utf8),
               let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let source = parseDictionary(object, fallbackName: fallbackName) {
                return [source]
            }
        }
        return nil
    }

    private static func parseHeaderStyle(_ text: String, fallbackName: String?) -> [ThirdPartySource]? {
        guard let block = extractCommentBlock(text) else { return nil }
        var values: [String: String] = [:]
        for line in block.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleaned = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "* "))
            guard cleaned.hasPrefix("@") else { continue }
            let content = cleaned.dropFirst()
            let pieces = content.split(maxSplits: 1, omittingEmptySubsequences: false) { $0 == " " || $0 == "\t" || $0 == "=" }
            guard let keyPart = pieces.first else { continue }
            let valuePart = pieces.count > 1 ? String(pieces[1]).trimmingCharacters(in: .whitespaces) : ""
            values[String(keyPart).lowercased()] = valuePart
        }

        guard !values.isEmpty else { return nil }
        let name = values["name"]?.isEmpty == false ? values["name"]! : (fallbackName ?? glassLocalized("未命名音源", "Untitled source"))
        let kind = values["kind"].flatMap { $0.isEmpty ? nil : $0 } ?? "keyword"
        let quality = values["quality"].flatMap { $0.isEmpty ? nil : $0 } ?? values["br"].flatMap { $0.isEmpty ? nil : $0 } ?? "320k"
        let template = values["template"].flatMap { $0.isEmpty ? nil : $0 }
            ?? values["apiurl"].flatMap { $0.isEmpty ? nil : $0 }
            ?? values["url"].flatMap { $0.isEmpty ? nil : $0 }
            ?? ""
        guard !template.isEmpty else { return nil }
        let urlPath = values["urlpath"].flatMap { $0.isEmpty ? nil : $0 } ?? "url"
        var headers: [String: String] = [:]
        if let headersValue = values["headers"], !headersValue.isEmpty {
            if let data = headersValue.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                headers = obj.compactMapValues { $0 as? String }
            } else {
                for pair in headersValue.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" }) {
                    let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                    if parts.count == 2 {
                        headers[String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)] =
                            String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
            }
        }
        for (key, value) in values where key != "name" && key != "kind" && key != "template" && key != "urlpath" && key != "headers" {
            if !value.isEmpty { headers[key] = value }
        }
        if headers["source"] == nil, let platform = values["source"], !platform.isEmpty {
            headers["source"] = platform
        }
        let enabled = boolString(values["enabled"], defaultValue: true)
        return [ThirdPartySource(
            name: name,
            kind: kind,
            template: template,
            urlPath: urlPath,
            headers: headers,
            quality: quality,
            enabled: enabled
        )]
    }

    private static func parseLooseScript(_ text: String, fallbackName: String?) -> [ThirdPartySource]? {
        guard looksLikeScript(text) else { return nil }
        let name = extractHeaderName(text) ?? fallbackName ?? glassLocalized("未命名脚本音源", "Untitled script source")
        let headers = extractLooseHeaders(from: text)
        let quality = headers["quality"] ?? headers["br"] ?? "320k"
        let source = ThirdPartySource(
            name: name,
            kind: "script",
            template: "",
            urlPath: "url",
            headers: headers,
            quality: quality,
            script: text,
            enabled: true
        )
        return [source]
    }

    private static func looksLikeScript(_ text: String) -> Bool {
        let markers = [
            "globalThis.lx",
            "EVENT_NAMES",
            "request(",
            "on(EVENT_NAMES.request",
            "module.exports",
            "export default",
            "MusicPlugin",
            "customFetch",
            "function",
            "const ",
            "let ",
            "var ",
            "=>"
        ]
        return markers.contains { text.contains($0) }
    }

    private static func isLXScript(_ text: String) -> Bool {
        let markers = [
            "globalThis.lx",
            "globalThis['lx']",
            "globalThis[\"lx\"]",
            "EVENT_NAMES.request",
            "EVENT_NAMES['request']",
            "EVENT_NAMES[\"request\"]",
            "on(EVENT_NAMES",
            "lx.request"
        ]
        return markers.contains { text.contains($0) }
    }

    // MARK: - MusicFree 插件

    /// MusicFree 插件特征：module.exports / export default 导出含 getMediaSource / search 等方法的对象
    static func isMusicFreePlugin(_ text: String) -> Bool {
        guard !isLXScript(text) else { return false }
        let methodMarkers = ["getMediaSource", "getLyric", "getMusicSheetInfo", "getAlbumInfo", "importMusicSheet", "getTopLists", "getRecommendSheetsByTag"]
        let hasMethod = methodMarkers.contains { text.contains($0) }
        let hasExport = text.contains("module.exports") || text.contains("export default")
        return hasMethod && (hasExport || text.contains("async function search") || text.contains("function search"))
    }

    private static func parseMusicFreePlugin(_ text: String, fallbackName: String?) -> ThirdPartySource? {
        guard isMusicFreePlugin(text) else { return nil }
        let name = extractHeaderName(text) ?? fallbackName ?? "MusicFree 插件"
        var headers = extractLooseHeaders(from: text)
        // 插件声明的 srcUrl / version 写入 headers，管理页「更新」与展示用
        let patterns: [(String, String)] = [
            ("srcUrl", #"(?m)^\s*srcUrl\s*[:=]\s*['"]([^'"]+)['"]"#),
            ("version", #"(?m)^\s*version\s*[:=]\s*['"]([^'"]+)['"]"#),
            ("platform", #"(?m)^\s*platform\s*[:=]\s*['"]([^'"]+)['"]"#),
        ]
        for (key, pattern) in patterns {
            if headers[key] == nil, let value = firstCapture(pattern, in: text) {
                headers[key] = value
            }
        }
        return ThirdPartySource(
            name: headers["platform"] ?? name,
            kind: MusicFreePluginManager.kind,
            template: "",
            urlPath: "url",
            headers: headers,
            quality: "320k",
            script: text,
            enabled: true
        )
    }

    private static func firstCapture(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    private static func extractHeaderName(_ text: String) -> String? {
        guard let block = extractCommentBlock(text) else { return nil }
        for line in block.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleaned = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "* "))
            guard cleaned.hasPrefix("@name") else { continue }
            let value = cleaned.dropFirst("@name".count).trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { return value }
        }
        return nil
    }

    private static func extractLooseHeaders(from text: String) -> [String: String] {
        var headers: [String: String] = [:]
        guard let block = extractCommentBlock(text) else { return headers }
        for line in block.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleaned = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "* "))
            guard cleaned.hasPrefix("@") else { continue }
            let content = cleaned.dropFirst()
            let pieces = content.split(maxSplits: 1, omittingEmptySubsequences: false) { $0 == " " || $0 == "\t" || $0 == "=" }
            guard let keyPart = pieces.first else { continue }
            let valuePart = pieces.count > 1 ? String(pieces[1]).trimmingCharacters(in: .whitespaces) : ""
            let key = String(keyPart).lowercased()
            if !valuePart.isEmpty {
                headers[key] = valuePart
            }
        }
        return headers
    }

    private static func extractCommentBlock(_ text: String) -> String? {
        if let start = text.range(of: "/*!"),
           let end = text.range(of: "*/", range: start.upperBound..<text.endIndex) {
            return String(text[start.upperBound..<end.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = text.range(of: "/*"),
           let end = text.range(of: "*/", range: start.upperBound..<text.endIndex) {
            return String(text[start.upperBound..<end.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    private static func extractFirstJSONObject(from text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { return nil }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: nsRange),
              match.numberOfRanges >= 2,
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    // MARK: - Helpers

    private static func unique(_ sources: [ThirdPartySource]) -> [ThirdPartySource] {
        var seen = Set<String>()
        return sources.filter { source in
            let scriptFingerprint = source.script?.hashValue.description ?? ""
            let fingerprint = "\(source.name)|\(source.kind)|\(source.template)|\(source.urlPath)|\(source.quality)|\(scriptFingerprint)|\(source.headers.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "&"))"
            return seen.insert(fingerprint).inserted
        }
    }

    private static func string(in dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let value = dict[key] as? String, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let value = dict[key] as? NSNumber {
                return value.stringValue
            }
        }
        return nil
    }

    private static func dictionary(in dict: [String: Any], key: String) -> [String: String] {
        guard let raw = dict[key] else { return [:] }
        if let stringDict = raw as? [String: String] { return stringDict }
        if let obj = raw as? [String: Any] {
            return obj.compactMapValues { $0 as? String }
        }
        return [:]
    }

    private static func bool(in dict: [String: Any], keys: [String], defaultValue: Bool) -> Bool {
        for key in keys {
            if let value = dict[key] as? Bool { return value }
            if let value = dict[key] as? NSNumber { return value.boolValue }
            if let value = dict[key] as? String { return boolString(value, defaultValue: defaultValue) }
        }
        return defaultValue
    }

    private static func boolString(_ value: String?, defaultValue: Bool) -> Bool {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !value.isEmpty else {
            return defaultValue
        }
        switch value {
        case "1", "true", "yes", "on", "enabled": return true
        case "0", "false", "no", "off", "disabled": return false
        default: return defaultValue
        }
    }

    private static func platformCode(from dict: [String: Any]) -> String? {
        let platform = string(in: dict, keys: ["source", "platform", "provider", "musicSource"])?.lowercased()
        switch platform {
        case "netease", "wy", "neteasecloudmusic", "cloud": return "wy"
        case "qq", "tx", "qqmusic": return "tx"
        case "kugou", "kg": return "kg"
        default: return nil
        }
    }

    private static func qualityStrings(in dict: [String: Any]) -> [String]? {
        for key in ["qualities", "qualityOptions", "qualitys"] {
            guard let raw = dict[key] else { continue }
            if let values = raw as? [String] {
                let normalized = values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                if !normalized.isEmpty { return normalized }
            }
            if let values = raw as? [Any] {
                let normalized = values.compactMap { value -> String? in
                    if let string = value as? String { return string }
                    if let number = value as? NSNumber { return number.stringValue }
                    return nil
                }
                if !normalized.isEmpty { return normalized }
            }
            if let value = raw as? String, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return [value]
            }
        }
        return nil
    }
}
