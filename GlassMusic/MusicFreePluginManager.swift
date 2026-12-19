import Foundation
import Combine

/// 已导入的 MusicFree 插件管理：插件保存在 UnblockSourceStore（kind == "musicfree"），
/// 运行时按插件缓存；卡死的运行时会被丢弃并在下次调用时重建。
final class MusicFreePluginManager: ObservableObject {
    static let shared = MusicFreePluginManager()
    static let kind = "musicfree"

    struct SearchResult: Identifiable {
        let plugin: ThirdPartySource
        let songs: [Song]
        let isEnd: Bool
        let error: String?
        var id: String { plugin.id }
    }

    /// 插件 id → 最近一次错误（管理页展示健康状态）
    @Published private(set) var lastErrors: [String: String] = [:]

    private var runtimes: [String: MusicFreePluginRuntime] = [:]
    private let lock = NSLock()

    private init() {}

    var plugins: [ThirdPartySource] {
        UnblockSourceStore.shared.sources.filter { $0.kind.lowercased() == Self.kind }
    }

    var enabledPlugins: [ThirdPartySource] {
        plugins.filter(\.enabled)
    }

    var hasEnabledPlugins: Bool {
        !enabledPlugins.isEmpty
    }

    // MARK: - 运行时

    func runtime(for plugin: ThirdPartySource) -> MusicFreePluginRuntime? {
        lock.lock()
        let cached = runtimes[plugin.id]
        lock.unlock()
        if let cached, !cached.isStuck { return cached }
        guard let script = plugin.script, !script.isEmpty,
              let runtime = MusicFreePluginRuntime(pluginID: plugin.id, name: plugin.name, source: script) else {
            recordError(plugin.id, message: "插件无法加载")
            return nil
        }
        lock.lock()
        runtimes[plugin.id] = runtime
        lock.unlock()
        recordError(plugin.id, message: nil)
        return runtime
    }

    func invalidate(pluginID: String) {
        lock.lock()
        runtimes[pluginID] = nil
        lock.unlock()
    }

    private func recordError(_ pluginID: String, message: String?) {
        DispatchQueue.main.async {
            if let message {
                self.lastErrors[pluginID] = message
            } else {
                self.lastErrors.removeValue(forKey: pluginID)
            }
        }
    }

    // MARK: - 搜索

    func search(query: String, page: Int = 1, type: String = "music") async -> [SearchResult] {
        let plugins = await MainActor.run { enabledPlugins }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !plugins.isEmpty else { return [] }
        let order = Dictionary(uniqueKeysWithValues: plugins.enumerated().map { ($1.id, $0) })
        let results = await withTaskGroup(of: SearchResult.self) { group in
            for plugin in plugins {
                group.addTask { [weak self] in
                    guard let self else { return SearchResult(plugin: plugin, songs: [], isEnd: true, error: "不可用") }
                    guard let runtime = self.runtime(for: plugin) else {
                        return SearchResult(plugin: plugin, songs: [], isEnd: true, error: "插件无法加载")
                    }
                    do {
                        let (items, isEnd) = try runtime.search(query: trimmed, page: page, type: type)
                        let songs = items.compactMap { Song(pluginItem: $0, pluginID: plugin.id, pluginName: runtime.platform) }
                        return SearchResult(plugin: plugin, songs: songs, isEnd: isEnd, error: nil)
                    } catch {
                        self.recordError(plugin.id, message: error.localizedDescription)
                        BeansLogger.shared.log(
                            "第三方音源搜索失败：\(plugin.name) [\(plugin.id)] \(error.localizedDescription)",
                            level: .warn
                        )
                        return SearchResult(plugin: plugin, songs: [], isEnd: true, error: error.localizedDescription)
                    }
                }
            }
            var collected: [SearchResult] = []
            for await result in group { collected.append(result) }
            return collected.sorted { (order[$0.plugin.id] ?? 0) < (order[$1.plugin.id] ?? 0) }
        }
        return results
    }

    // MARK: - 播放地址 / 歌词

    func mediaSource(for song: Song, quality: BeansAudioQuality) async -> [String: Any]? {
        guard song.source == .plugin, let pluginID = song.pluginID,
              let plugin = plugins.first(where: { $0.id == pluginID }), plugin.enabled,
              let runtime = runtime(for: plugin),
              let item = song.pluginItem else { return nil }
        let key: String
        switch quality {
        case .standard: key = "standard"
        case .higher, .exhigh: key = "high"
        case .lossless, .hires: key = "super"
        }
        do {
            var source = try runtime.mediaSource(item: item, quality: key)
            if source?["url"] as? String == nil, key != "standard" {
                source = try runtime.mediaSource(item: item, quality: "standard")
            }
            return source
        } catch {
            recordError(pluginID, message: error.localizedDescription)
            return nil
        }
    }

    func lyric(for song: Song) async -> [String: Any]? {
        guard song.source == .plugin, let pluginID = song.pluginID,
              let plugin = plugins.first(where: { $0.id == pluginID }), plugin.enabled,
              let runtime = runtime(for: plugin),
              let item = song.pluginItem else { return nil }
        do {
            return try runtime.lyric(item: item)
        } catch {
            recordError(pluginID, message: error.localizedDescription)
            return nil
        }
    }

    /// 管理页「测试」：执行一次搜索，返回 nil 表示成功，否则返回错误文案
    func test(plugin: ThirdPartySource) async -> String? {
        guard let runtime = runtime(for: plugin) else { return "插件无法加载" }
        do {
            _ = try runtime.search(query: "周杰伦", page: 1, type: "music", timeout: 12)
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
