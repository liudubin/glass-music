/// JS 宿主引导脚本，移植自 iOS `JSPluginBootstrap` / `MusicFreeRuntimeBootstrap` /
/// `LXScriptSourceRunner` 里的内联脚本。全部为纯 JS 字符串，由 QuickJS 工作 isolate 求值。
///
/// Dart → JS 暴露的原生函数（由 plugin_isolate 通过 `setToGlobalObject` 注入）：
/// - `__glassHttp(url, optionsJson)` → `Future<String>`（响应 JSON 的 Promise）
/// - `__glassMd5(text)` → hex 字符串
/// - `__glassAesEncrypt(data, mode, key, iv)` → buffer 字典
/// - `__glassBufferFrom(text, encoding)` → buffer 字典
/// - `__glassBufferToString(bufferJson, encoding)` → 字符串
library;

import 'dart:convert';

const String kGlassHttp = '__glassHttp';
const String kGlassMd5 = '__glassMd5';
const String kGlassAesEncrypt = '__glassAesEncrypt';
const String kGlassBufferFrom = '__glassBufferFrom';
const String kGlassBufferToString = '__glassBufferToString';

/// 暴露给 JS 的 Dart 函数名列表（worker 初始化时逐个注入）。
const List<String> glassNativeFunctions = [
  kGlassHttp,
  kGlassMd5,
  kGlassAesEncrypt,
  kGlassBufferFrom,
  kGlassBufferToString,
];

/// LX `request` 的 Promise / 回调封装、`fetch` / `customFetch` / `Buffer` / `Promise.any` 兼容层。
/// 对应 iOS `JSPluginBootstrap.lxCompat`（原生 lx 对象由 [hostObjectJs] 单独构造）。
const String hostCompatJs = r'''
(function() {
    var glassEnv = {
        platform: 'ios',
        os: 'iOS',
        device: 'iPhone',
        isMobile: true
    };
    glassEnv.toString = function() {
        return String(this.platform || 'ios');
    };

    // ---- timers（flutter_js 的 Dart 侧 SetTimeout 通道会调用 __NATIVE_FLUTTER_JS__setTimeoutCallbacks[idx]）----
    if (typeof __NATIVE_FLUTTER_JS__setTimeoutCallbacks === 'undefined') {
        globalThis.__NATIVE_FLUTTER_JS__setTimeoutCallbacks = {};
    }
    globalThis.__glassIntervals = {};
    globalThis.__glassIntervalSeq = 0;
    globalThis.setTimeout = function(fnTimeout, timeout) {
        __NATIVE_FLUTTER_JS__setTimeoutCount += 1;
        var idx = '' + __NATIVE_FLUTTER_JS__setTimeoutCount;
        __NATIVE_FLUTTER_JS__setTimeoutCallbacks[idx] = fnTimeout;
        sendMessage('SetTimeout', JSON.stringify({ timeoutIndex: idx, timeout: timeout }));
        return idx;
    };
    globalThis.clearTimeout = function(id) {
        if (id === undefined || id === null) return;
        delete __NATIVE_FLUTTER_JS__setTimeoutCallbacks[String(id)];
    };
    globalThis.setInterval = function(fnInterval, interval) {
        __glassIntervalSeq += 1;
        var idx = '' + __glassIntervalSeq;
        __glassIntervals[idx] = fnInterval;
        sendMessage('SetInterval', JSON.stringify({ timeoutIndex: idx, timeout: interval }));
        return idx;
    };
    globalThis.clearInterval = function(id) {
        if (id === undefined || id === null) return;
        delete __glassIntervals[String(id)];
    };

    // ---- Buffer（iOS GlassLXScriptBufferBridge 的字典形态）----
    if (typeof globalThis.Buffer === 'undefined') {
        globalThis.Buffer = {
            from: function(value, encoding) {
                if (value && value.__glassBuffer) return value;
                var text = value === null || typeof value === 'undefined' ? '' : String(value);
                var buffer = __glassBufferFrom(text, encoding || 'utf8');
                buffer.toString = function(outputEncoding) {
                    return __glassBufferToString(JSON.stringify({ __glassBuffer: true, base64: buffer.base64 }), outputEncoding || 'utf8');
                };
                return buffer;
            },
            isBuffer: function(value) {
                return !!(value && value.__glassBuffer);
            },
            concat: function(list) {
                var text = '';
                (list || []).forEach(function(item) { text += item && item.text ? item.text : String(item || ''); });
                return Buffer.from(text, 'utf8');
            }
        };
    }

    // ---- Promise.any ----
    if (typeof Promise.any !== 'function') {
        Promise.any = function(iterable) {
            return new Promise(function(resolve, reject) {
                var values = Array.prototype.slice.call(iterable || []);
                if (!values.length) {
                    reject(new Error('All promises were rejected'));
                    return;
                }
                var pending = values.length;
                values.forEach(function(value) {
                    Promise.resolve(value).then(resolve, function() {
                        pending -= 1;
                        if (pending === 0) reject(new Error('All promises were rejected'));
                    });
                });
            });
        };
    }

    // ---- JSON.parse 兼容（已是对象时直接返回）----
    if (!JSON.__glassOriginalParse) {
        JSON.__glassOriginalParse = JSON.parse;
        JSON.parse = function(value) {
            return value !== null && typeof value === 'object' ? value : JSON.__glassOriginalParse(value);
        };
    }

    // ---- HTTP：统一走 __glassHttp（Dart dio），返回 iOS 形态的 response 对象 ----
    function glassRequest(url, options) {
        var payload = (options && typeof options === 'object') ? options : {};
        var body = payload.body;
        var bodyText = null;
        var bodyEncoding = null;
        if (body !== undefined && body !== null) {
            if (typeof body === 'string') {
                bodyText = body;
            } else if (body.__glassBuffer) {
                bodyText = body.base64 || '';
                bodyEncoding = 'base64';
            } else {
                bodyText = JSON.stringify(body);
                bodyEncoding = 'json';
            }
        }
        var request = {
            method: payload.method,
            headers: payload.headers || {},
            timeout: payload.timeout,
            responseType: payload.responseType,
            body: bodyText,
            bodyEncoding: bodyEncoding,
            followRedirects: payload.followRedirects !== false
        };
        var promise = __glassHttp(String(url), JSON.stringify(request)).then(function(text) {
            var response = JSON.parse(text);
            if (response.__error) {
                var error = new Error(response.message || 'request failed');
                error.statusCode = response.statusCode || 0;
                throw error;
            }
            return response;
        });
        return promise.then(function(response) {
            if (!response.ok) {
                var error = new Error('HTTP ' + response.statusCode);
                error.response = response;
                error.statusCode = response.statusCode;
                throw error;
            }
            return response;
        });
    }
    globalThis.__glassRequest = glassRequest;

    if (typeof globalThis.fetch !== 'function') {
        globalThis.fetch = function(url, options) {
            return glassRequest(url, options).then(function(response) {
                return {
                    ok: response.ok,
                    status: response.statusCode,
                    statusCode: response.statusCode,
                    headers: response.headers,
                    text: function() { return Promise.resolve(response.bodyText || String(response.body || '')); },
                    json: function() { return Promise.resolve(response.body); }
                };
            });
        };
    }
    if (typeof globalThis.customFetch !== 'function') {
        globalThis.customFetch = function(url, options) {
            return glassRequest(url, options).then(function(response) {
                if (typeof response.bodyText === 'string') return response.bodyText;
                if (typeof response.body === 'string') return response.body;
                return JSON.stringify(response && response.body ? response.body : {});
            });
        };
    }
    globalThis.__glassHandlers = {};
})();
''';

/// 构造 `globalThis.lx` 对象（LX 脚本入口）。
///
/// 占位符：`__EVENT_NAMES__`、`__VERSION__`、`__SCRIPT_INFO__` 均为 JSON 字面量。
const String hostObjectJs = r'''
(function() {
    var nativeEventNames = __EVENT_NAMES__;
    var version = __VERSION__;
    var currentScriptInfo = __SCRIPT_INFO__;
    var utils = {
        buffer: {
            from: function(text, encoding) { return Buffer.from(text, encoding || 'utf8'); },
            bufToString: function(buffer, encoding) {
                if (buffer && typeof buffer === 'object' && !(buffer instanceof Uint8Array)) {
                    return __glassBufferToString(JSON.stringify(buffer), encoding || 'utf8');
                }
                return __glassBufferToString(String(buffer == null ? '' : buffer), encoding || 'utf8');
            }
        },
        crypto: {
            md5: function(value) { return __glassMd5(String(value == null ? '' : value)); },
            aesEncrypt: function(data, mode, key, iv) {
                return __glassAesEncrypt(String(data == null ? '' : data), String(mode || ''), String(key || ''), String(iv || ''));
            }
        }
    };
    globalThis.lx = {
        EVENT_NAMES: nativeEventNames,
        env: { platform: 'ios', os: 'iOS', device: 'iPhone', isMobile: true },
        utils: utils,
        version: version,
        currentScriptInfo: currentScriptInfo,
        on: function(event, handler) {
            globalThis.__glassHandlers[event] = handler;
            return handler;
        },
        send: function(event, payload) {
            var sources = null;
            try { sources = payload && payload.sources ? Object.keys(payload.sources) : null; } catch (e) {}
            sendMessage('GlassEvent', JSON.stringify({ event: event, sources: sources }));
        },
        request: function(url, options, callback) {
            if (typeof options === 'function') {
                callback = options;
                options = {};
            }
            var promise = __glassRequest(url, options || {});
            if (typeof callback === 'function') {
                promise.then(function(response) { callback(null, response); }, function(error) { callback(error, error && error.response ? error.response : null); });
                return undefined;
            }
            return promise;
        }
    };
    globalThis.cerumusic = {
        request: function(url, options, callback) { return globalThis.lx.request(url, options, callback); },
        utils: globalThis.lx.utils,
        env: globalThis.lx.env,
        version: globalThis.lx.version,
        currentScriptInfo: globalThis.lx.currentScriptInfo,
        NoticeCenter: function() {},
        stopRequests: function() {}
    };
})();
''';

/// LX 脚本求值前的全局环境补齐（`GlassLXScriptRuntime.init`）。
const String lxRuntimePreludeJs = r'''
if (typeof globalThis === 'undefined') { var globalThis = this; }
if (typeof global === 'undefined') { globalThis.global = globalThis; }
if (typeof self === 'undefined') { globalThis.self = globalThis; }
if (typeof console === 'undefined') { globalThis.console = { log: function() {}, info: function() {}, debug: function() {}, warn: function() {}, error: function() {} }; }
if (typeof module === 'undefined') { var module = { exports: {} }; var exports = module.exports; }
1
''';

/// LX 脚本求值后，收集导出入口（`__glassPlugin = module.exports`、`__glassMusicPlugin = MusicPlugin`）。
const String lxRuntimePostludeJs = r'''
(function() {
    try {
        globalThis.__glassPlugin = (typeof module !== 'undefined' && module.exports) ? module.exports : null;
    } catch (e) { globalThis.__glassPlugin = null; }
    globalThis.__glassMusicPlugin = globalThis.MusicPlugin || {};
    return true;
})()
''';

/// 调用脚本的 `musicUrl` 解析入口，对应 iOS `GlassLXScriptRuntime.invokeRequest`。
/// 占位符 `__PAYLOAD__` 为请求 JSON。
const String lxInvokeRequestJs = r'''
(function() {
    var payload = __PAYLOAD__;
    var handler = globalThis.__glassHandlers && globalThis.__glassHandlers['request'];
    if (typeof handler === 'function') {
        return Promise.resolve().then(function() { return handler(payload); });
    }
    var plugin = globalThis.__glassPlugin;
    var musicPlugin = globalThis.__glassMusicPlugin;
    var info = payload.info || {};
    var musicInfo = info.musicInfo || {};
    var id = musicInfo.musicId || musicInfo.songmid || musicInfo.id;
    if (plugin && typeof plugin.musicUrl === 'function') {
        return Promise.resolve(plugin.musicUrl(payload.source, musicInfo, info.type));
    }
    if (musicPlugin && typeof musicPlugin.getMusicUrl === 'function') {
        return Promise.resolve(musicPlugin.getMusicUrl(payload.source, id, info.type));
    }
    if (plugin && typeof plugin.getMusicUrl === 'function') {
        return Promise.resolve(plugin.getMusicUrl(payload.source, id, info.type));
    }
    throw new Error('脚本没有可用的音乐地址解析入口');
})()
''';

/// MusicFree 宿主引导：require / env / process / URL polyfill（iOS `MusicFreeRuntimeBootstrap.script`）。
const String musicFreeBootstrapJs = r'''
(function() {
    globalThis.__musicfree = { definition: null };
    if (typeof globalThis.URL !== 'function' || !globalThis.URL.prototype.searchParams) {
        var URLPolyfill = function(url, base) {
            var raw = String(url || '');
            if (base) {
                raw = String(base).replace(/\/+$/, '') + '/' + raw.replace(/^\/+/, '');
            }
            var m = /^(https?:)?\/\/([^\/?#]+)([^?#]*)(\?[^#]*)?(#.*)?$/.exec(raw);
            this.href = raw;
            this.protocol = m && m[1] ? m[1] + ':' : (m && m[2] ? 'http:' : '');
            this.host = m && m[3] ? m[2] : '';
            this.hostname = this.host.replace(/:\d+$/, '');
            this.pathname = m && m[3] ? m[3] : raw;
            this.search = m && m[4] ? m[4] : '';
            this.hash = m && m[5] ? m[5] : '';
            this.origin = this.protocol + '//' + this.host;
            var params = {};
            String(this.search).replace(/^\?/, '').split('&').forEach(function(pair) {
                if (!pair) return;
                var parts = pair.split('=');
                var key = decodeURIComponent(parts[0].replace(/\+/g, ' '));
                var value = decodeURIComponent((parts[1] || '').replace(/\+/g, ' '));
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
''';

/// MusicFree 方法规范名（iOS `MusicFreePluginRuntime.methodNames`）。
const List<String> kMusicFreeMethodNames = [
  'search',
  'getMediaSource',
  'getMusicInfo',
  'getLyric',
  'getAlbumInfo',
  'getArtistWorks',
  'getPlaylistInfo',
  'getTopLists',
  'getTopListDetail',
  'getRecommendPlaylistTags',
  'getRecommendPlaylistsByTag',
  'getMusicComments',
  'importMusicItem',
  'importPlaylist',
];

/// 旧版插件方法别名 → 规范名（iOS `deprecatedNames`）。
const Map<String, String> kMusicFreeDeprecatedNames = {
  'getPlaylistInfo': 'getMusicSheetInfo',
  'importPlaylist': 'importMusicSheet',
  'getRecommendPlaylistTags': 'getRecommendSheetTags',
  'getRecommendPlaylistsByTag': 'getRecommendSheetsByTag',
};

/// 编译 MusicFree 插件并返回元数据 `{platform, version, srcUrl, supportedSearchType, methods}`
/// （iOS `MusicFreeRuntimeBootstrap.compileExpression`）。
///
/// [encodedSource] 必须是 JSON 字符串字面量（`jsonEncode(source)`）。
String musicFreeCompileExpression(String encodedSource) {
  return '''
(function() {
    var module = { exports: {} };
    var exports = module.exports;
    var env = globalThis.__musicfree_env;
    var process = globalThis.__musicfree_process;
    var factory = Function("'use strict';return function(require,__musicfree_require,module,exports,console,env,URL,process){" + $encodedSource + "\\n}")();
    factory(globalThis.require, globalThis.require, module, exports, console, env, globalThis.URL, process);
    var exported = module.exports;
    var definition = exported && exported.default ? exported.default : exported;
    globalThis.__musicfree.definition = definition;
    if (!definition || typeof definition.platform !== 'string' || !definition.platform) {
        return null;
    }
    var methods = [];
    var canonical = ${_jsonLiteral(kMusicFreeMethodNames)};
    for (var i = 0; i < canonical.length; i++) {
        if (typeof definition[canonical[i]] === 'function') methods.push(canonical[i]);
    }
    var aliases = ${_jsonLiteral(kMusicFreeDeprecatedNames)};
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
''';
}

/// 内置 JS 模块表：模块名 → (全局变量名, 是否 UMD 包装)。来源与 iOS `JSBuiltinModules` 一致（均为 MIT）。
class JsBuiltinModule {
  const JsBuiltinModule({
    required this.name,
    required this.globalName,
    required this.wrap,
  });

  final String name;
  final String globalName;
  final bool wrap;
}

const List<JsBuiltinModule> kJsBuiltinModules = [
  JsBuiltinModule(name: 'crypto-js', globalName: 'CryptoJS', wrap: true),
  JsBuiltinModule(name: 'dayjs', globalName: 'dayjs', wrap: true),
  JsBuiltinModule(name: 'qs', globalName: 'qs', wrap: true),
  JsBuiltinModule(name: 'he', globalName: 'he', wrap: true),
  JsBuiltinModule(name: 'big-integer', globalName: 'bigInt', wrap: false),
];

/// `require()` 可识别的模块名（含常见别名 cryptojs / CryptoJS）。
const List<String> kJsBuiltinModuleNames = [
  'crypto-js',
  'dayjs',
  'qs',
  'he',
  'big-integer',
  'cryptojs',
  'CryptoJS',
];

/// 把 UMD 库源码在局部 module/exports 下求值后挂到 globalThis（iOS `JSBuiltinModules.install`）。
String jsBuiltinModuleWrapper(JsBuiltinModule module, String source) {
  if (module.wrap) {
    return '''
(function() {
    var module = { exports: {} };
    var exports = module.exports;
    $source
    globalThis.${module.globalName} = module.exports && Object.keys(module.exports).length ? module.exports : (globalThis.${module.globalName} || module.exports);
})();
''';
  }
  return '(function(){ $source globalThis.${module.globalName} = typeof ${module.globalName} !== \'undefined\' ? ${module.globalName} : undefined; })();';
}

/// 统一调用入口：对表达式求值，Promise 结果 JSON 化；与 iOS `JSPluginHost.callJSON` 的包装一致。
String callJsonExpression(String expression) =>
    '''
(function() {
    try {
        return Promise.resolve($expression).then(
            function(value) { return JSON.stringify(value === undefined ? null : value); },
            function(error) { throw (error && error.message) ? error.message : String(error); }
        );
    } catch (error) {
        return Promise.reject(error && error.message ? error.message : String(error));
    }
})()
''';

String _jsonLiteral(Object? value) => jsonEncode(value);
