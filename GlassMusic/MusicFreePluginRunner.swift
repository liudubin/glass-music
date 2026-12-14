import Foundation
import JavaScriptCore

// MARK: - MusicFree 插件运行时
// 以上游 MusicFree 的 Function 编译方式加载插件源码：
//   Function("'use strict';return function(require,__musicfree_require,module,exports,console,env,URL,process){" + source + "\n}")()
// 提供 fetch / Buffer / console / require(内置库) / env / URL / process，方法调用统一走 Promise → JSON。

final class MusicFreePluginRuntime {
    let pluginID: String
    private(set) var platform: String
    private(set) var version: String
    private(set) var srcUrl: String
    private(set) var supportedSearchTypes: [String]
    private(set) var supportedMethods: Set<String>

    private let host: JSPluginHost
    private let bridge: BeansLXScriptBridge

    static let methodNames = [
        "search", "getMediaSource", "getMusicInfo", "getLyric", "getAlbumInfo", "getArtistWorks",
        "getPlaylistInfo", "getTopLists", "getTopListDetail", "getRecommendPlaylistTags",
        "getRecommendPlaylistsByTag", "getMusicComments", "importMusicItem", "importPlaylist",
    ]
    /// 旧版插件的方法别名 → 规范名
    static let deprecatedNames: [String: String] = [
        "getPlaylistInfo": "getMusicSheetInfo",
        "importPlaylist": "importMusicSheet",
        "getRecommendPlaylistTags": "getRecommendSheetTags",
        "getRecommendPlaylistsByTag": "getRecommendSheetsByTag",
    ]

    init?(pluginID: String, name: String, source: String) {
        self.pluginID = pluginID
        let source = ThirdPartySource(name: name, kind: "musicfree", template: "", script: source)
        guard let host = JSPluginHost(id: "musicfree.\(pluginID)") else { return nil }
        self.host = host
        self.bridge = BeansLXScriptBridge(runtimeQueue: host.queue, source: source, script: source.script ?? "")
        platform = ""
        version = ""
        srcUrl = ""
        supportedSearchTypes = ["music", "album", "artist", "playlist", "lyric"]
        supportedMethods = []

        host.context.setObject(bridge, forKeyedSubscript: "lx" as NSString)
        _ = host.evaluate(JSPluginBootstrap.lxCompat)
        _ = host.evaluate(MusicFreeRuntimeBootstrap.script)
        let installed = JSBuiltinModules.install(into: host.context)
        _ = host.evaluate("globalThis.__builtinModules = \(JSONSerializationHelper.string(from: installed));")
        guard !host.isStuck else { return nil }

        let encodedSource = JSONSerializationHelper.string(from: source.script ?? "")
        guard let meta = host.evaluate(MusicFreeRuntimeBootstrap.compileExpression(encodedSource: encodedSource))?.toObject() as? [String: Any],
              let platform = meta["platform"] as? String, !platform.isEmpty else {
            BeansLogger.shared.log("MusicFree 插件无有效 platform：\(pluginID) \(host.lastError ?? "")", level: .debug)
            return nil
        }
        self.platform = platform
        version = meta["version"] as? String ?? ""
        srcUrl = meta["srcUrl"] as? String ?? ""
        if let types = meta["supportedSearchType"] as? [String], !types.isEmpty {
            supportedSearchTypes = types
        }
        if let methods = meta["methods"] as? [String] {
            supportedMethods = Set(methods)
        }
    }

    var isStuck: Bool { host.isStuck }

    private func call(_ method: String, arguments: [Any], timeout: TimeInterval) throws -> Any {
        let canonical: String
        if supportedMethods.contains(method) {
            canonical = method
        } else if let deprecated = Self.deprecatedNames[method], supportedMethods.contains(deprecated) {
            canonical = deprecated
        } else {
            throw PluginError.unsupported(method)
        }
        let args = arguments.map { JSONSerializationHelper.string(from: $0) }.joined(separator: ", ")
        return try host.callJSON("globalThis.__musicfree.definition.\(canonical)(\(args))", timeout: timeout)
    }

    // MARK: 对外方法（参数 / 返回值均为 JSON 可表达的字典）

    func search(query: String, page: Int, type: String, timeout: TimeInterval = JSPluginHost.evaluationTimeout) throws -> (items: [[String: Any]], isEnd: Bool) {
        let wireType = (type == "playlist" && !supportedSearchTypes.contains("playlist") && supportedSearchTypes.contains("sheet")) ? "sheet" : type
        let result = try call("search", arguments: [query, page, wireType], timeout: timeout)
        guard let dict = result as? [String: Any], let data = dict["data"] as? [[String: Any]] else {
            throw PluginError.script("search 返回格式不正确")
        }
        return (data, dict["isEnd"] as? Bool ?? true)
    }

    func mediaSource(item: [String: Any], quality: String, timeout: TimeInterval = JSPluginHost.evaluationTimeout) throws -> [String: Any]? {
        let result = try call("getMediaSource", arguments: [item, quality], timeout: timeout)
        guard let dict = result as? [String: Any] else { return nil }
        return dict
    }

    func lyric(item: [String: Any], timeout: TimeInterval = JSPluginHost.evaluationTimeout) throws -> [String: Any]? {
        let result = try call("getLyric", arguments: [item], timeout: timeout)
        if result is NSNull { return nil }
        if let dict = result as? [String: Any] { return dict }
        if let text = result as? String { return ["rawLrc": text] }
        return nil
    }

    func test() throws -> Bool {
        _ = try search(query: "周杰伦", page: 1, type: "music", timeout: 12)
        return true
    }
}

enum JSONSerializationHelper {
    static func string(from value: Any) -> String {
        if JSONSerialization.isValidJSONObject([value]),
           let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys]),
           let text = String(data: data, encoding: .utf8) {
            return text
        }
        return "null"
    }
}

// MARK: - MusicFree 宿主引导脚本

enum MusicFreeRuntimeBootstrap {
    /// require / env / process / URL polyfill
    static let script = """
    (function() {
        globalThis.__musicfree = { definition: null };
        if (typeof globalThis.URL !== 'function' || !globalThis.URL.prototype.searchParams) {
            var URLPolyfill = function(url, base) {
                var raw = String(url || '');
                if (base) {
                    raw = String(base).replace(/\\/+$/, '') + '/' + raw.replace(/^\\/+/, '');
                }
                var m = /^(https?:)?\\/\\/([^\\/?#]+)([^?#]*)(\\?[^#]*)?(#.*)?$/.exec(raw);
                this.href = raw;
                this.protocol = m && m[1] ? m[1] + ':' : (m && m[2] ? 'http:' : '');
                this.host = m && m[3] ? m[2] : '';
                this.hostname = this.host.replace(/:\\d+$/, '');
                this.pathname = m && m[3] ? m[3] : raw;
                this.search = m && m[4] ? m[4] : '';
                this.hash = m && m[5] ? m[5] : '';
                this.origin = this.protocol + '//' + this.host;
                var self = this;
                var params = {};
                String(this.search).replace(/^\\?/, '').split('&').forEach(function(pair) {
                    if (!pair) return;
                    var parts = pair.split('=');
                    var key = decodeURIComponent(parts[0].replace(/\\+/g, ' '));
                    var value = decodeURIComponent((parts[1] || '').replace(/\\+/g, ' '));
                    if (params[key] === undefined) params[key] = [];
                    params[key].push(value);
                });
                this.searchParams = {
                    get: function(key) { return params[key] ? params[key][0] : null; },
                    getAll: function(key) { return params[key] || []; },
                    has: function(key) { return params[key] !== undefined; },
                    toString: function() {
                        var out = [];
                        Object.keys(params).forEach(function(key) {
                            params[key].forEach(function(value) {
                                out.push(encodeURIComponent(key) + '=' + encodeURIComponent(value));
                            });
                        });
                        return out.length ? '?' + out.join('&') : '';
                    }
                };
                this.toString = function() { return raw; };
            };
            globalThis.URL = URLPolyfill;
        }
        globalThis.require = function(name) {
            var table = globalThis.__builtinModules || [];
            if (table.indexOf(name) >= 0) {
                switch (name) {
                    case 'crypto-js': case 'cryptojs': case 'CryptoJS': return globalThis.CryptoJS;
                    case 'dayjs': return globalThis.dayjs;
                    case 'qs': return globalThis.qs;
                    case 'he': return globalThis.he;
                    case 'big-integer': return globalThis.bigInt;
                }
            }
            if (name === '@react-native-cookies/cookies') {
                return { get: function() { return undefined; }, set: function() {}, flush: function() {} };
            }
            throw new Error('[plugin] 不支持的模块: ' + name);
        };
        globalThis.__musicfree_env = {
            getUserVariables: function() { return {}; },
            userVariables: {},
            appVersion: '1.0.0',
            os: 'ios',
            lang: 'zh-CN',
            capabilities: { structuredLyric: false }
        };
        globalThis.__musicfree_process = { platform: 'ios', version: '1.0.0', env: globalThis.__musicfree_env };
    })();
    """

    /// 编译插件并返回元数据：{ platform, version, srcUrl, supportedSearchType, methods }
    static func compileExpression(encodedSource: String) -> String {
        """
        (function() {
            var module = { exports: {} };
            var exports = module.exports;
            var env = globalThis.__musicfree_env;
            var process = globalThis.__musicfree_process;
            var factory = Function("'use strict';return function(require,__musicfree_require,module,exports,console,env,URL,process){" + \(encodedSource) + "\\n}")();
            factory(globalThis.require, globalThis.require, module, exports, console, env, globalThis.URL, process);
            var exported = module.exports;
            var definition = exported && exported.default ? exported.default : exported;
            globalThis.__musicfree.definition = definition;
            if (!definition || typeof definition.platform !== 'string' || !definition.platform) {
                return null;
            }
            var methods = [];
            var canonical = \(JSONSerializationHelper.string(from: MusicFreePluginRuntime.methodNames));
            for (var i = 0; i < canonical.length; i++) {
                if (typeof definition[canonical[i]] === 'function') methods.push(canonical[i]);
            }
            var aliases = \(JSONSerializationHelper.string(from: MusicFreePluginRuntime.deprecatedNames));
            for (var key in aliases) {
                if (typeof definition[aliases[key]] === 'function' && methods.indexOf(key) < 0) methods.push(key);
            }
            var types = definition.supportedSearchType || definition.supportedSearchTypes;
            return {
                platform: definition.platform,
                version: definition.version || '',
                srcUrl: definition.srcUrl || '',
                supportedSearchType: Array.isArray(types) ? types : null,
                methods: methods
            };
        })()
        """
    }
}
