// 共用的 JS 宿主引导脚本：LX 脚本与 MusicFree 插件都用它获得 fetch / Buffer / console / module 等
enum JSPluginBootstrap {
    /// 兼容层：把原生 `lx` 对象包装成脚本熟悉的 globalThis.lx，并提供 fetch / Buffer / Promise.any 等
    static let lxCompat: String = """
(function() {
    var nativeLX = globalThis.lx || lx;
    var glassEnv = {
        platform: nativeLX.env && nativeLX.env.platform ? nativeLX.env.platform : 'ios',
        os: nativeLX.env && nativeLX.env.os ? nativeLX.env.os : 'iOS',
        device: nativeLX.env && nativeLX.env.device ? nativeLX.env.device : 'iPhone',
        isMobile: true
    };
    glassEnv.toString = function() {
        return String(this.platform || 'ios');
    };
    globalThis.lx = {
        EVENT_NAMES: nativeLX.EVENT_NAMES,
        env: glassEnv,
        utils: nativeLX.utils,
        version: nativeLX.version,
        currentScriptInfo: nativeLX.currentScriptInfo,
        on: function(event, handler) {
            return nativeLX.on(event, handler);
        },
        send: function(event, payload) {
            return nativeLX.send(event, payload);
        },
        request: function(url, options, callback) {
            if (typeof options === 'function') {
                callback = options;
                options = {};
            }
            if (typeof callback === 'function') {
                return nativeLX.request(url, options || {}, callback);
            }
            return new Promise(function(resolve, reject) {
                nativeLX.request(url, options || {}, function(error, response) {
                    if (error && error.message) reject(error);
                    else resolve(response);
                });
            });
        }
    };
    if (typeof globalThis.fetch !== 'function') {
        globalThis.fetch = function(url, options) {
            return globalThis.lx.request(url, options || {}).then(function(response) {
                return {
                    ok: response.ok,
                    status: response.statusCode,
                    statusCode: response.statusCode,
                    headers: response.headers,
                    text: function() {
                        return Promise.resolve(response.bodyText || String(response.body || ''));
                    },
                    json: function() {
                        return Promise.resolve(
                            typeof response.body === 'string'
                                ? JSON.parse(response.body)
                                : response.body
                        );
                    }
                };
            });
        };
    }
    if (typeof globalThis.customFetch !== 'function') {
        globalThis.customFetch = function(url, options) {
            return globalThis.lx.request(url, options || {}).then(function(response) {
                if (response && typeof response.bodyText === 'string') {
                    return response.bodyText;
                }
                if (response && typeof response.body === 'string') {
                    return response.body;
                }
                return JSON.stringify(response && response.body ? response.body : {});
            });
        };
    }
    if (typeof globalThis.Buffer === 'undefined') {
        var makeGlassBuffer = function(value, encoding) {
            if (value && value.__glassBuffer) {
                return value;
            }
            var text = value === null || typeof value === 'undefined'
                ? ''
                : String(value);
            var buffer = nativeLX.utils.buffer.from(text, encoding || 'utf8');
            buffer.toString = function(outputEncoding) {
                return nativeLX.utils.buffer.bufToString(buffer, outputEncoding || 'utf8');
            };
            return buffer;
        };
        globalThis.Buffer = {
            from: makeGlassBuffer,
            isBuffer: function(value) {
                return !!(value && value.__glassBuffer);
            }
        };
    }
    if (typeof Promise.any !== 'function') {
        Promise.any = function(iterable) {
            return new Promise(function(resolve, reject) {
                var values = Array.prototype.slice.call(iterable || []);
                if (!values.length) {
                    reject(new Error('All promises were rejected'));
                    return;
                }
                var pending = values.length;
                var errors = [];
                values.forEach(function(value, index) {
                    Promise.resolve(value).then(resolve, function(error) {
                        errors[index] = error;
                        pending -= 1;
                        if (pending === 0) {
                            reject(new Error('All promises were rejected'));
                        }
                    });
                });
            });
        };
    }
    if (!JSON.__glassOriginalParse) {
        JSON.__glassOriginalParse = JSON.parse;
        JSON.parse = function(value) {
            return value !== null && typeof value === 'object'
                ? value
                : JSON.__glassOriginalParse(value);
        };
    }
})();
"""
}
