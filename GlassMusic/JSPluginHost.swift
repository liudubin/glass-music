import Foundation
import JavaScriptCore

// MARK: - 回调桥（JS → Swift），结果一律用 JSON 字符串传递，避免任意对象跨边界

@objc protocol JSPluginDoneExports: JSExport {
    func resolve(_ json: String?)
    func reject(_ message: String)
}

final class JSPluginDoneBridge: NSObject, JSPluginDoneExports {
    var onResolve: ((String?) -> Void)?
    var onReject: ((String) -> Void)?

    func resolve(_ json: String?) { onResolve?(json) }
    func reject(_ message: String) { onReject?(message) }
}

/// 通用 JS 宿主：每个脚本一个 JSContext + 一条串行队列；所有求值都在队列上执行，
/// 调用方带超时等待。脚本卡死时 `isStuck` 置真，宿主会被丢弃并在下次调用时重建。
final class JSPluginHost {
    let id: String
    let queue: DispatchQueue
    let context: JSContext
    private(set) var isStuck = false
    private(set) var lastError: String?

    /// 求值超时（脚本顶层代码 / 每次方法调用）
    static let evaluationTimeout: TimeInterval = 8

    init?(id: String, prepare: ((JSContext) -> Void)? = nil) {
        self.id = id
        queue = DispatchQueue(label: "GlassMusic.JSPluginHost.\(id)")
        guard let context = JSContext() else { return nil }
        self.context = context
        context.exceptionHandler = { [weak self] _, exception in
            self?.lastError = exception?.toString()
            if let exception {
                GlassLogger.shared.log("JS 宿主异常 [\(self?.id ?? "?")]：\(exception)", level: .debug)
            }
        }
        prepare?(context)
    }

    /// 在宿主队列上求值并等待结果（同步 JS 片段，例如探测方法是否存在）
    func evaluate(_ script: String, timeout: TimeInterval = JSPluginHost.evaluationTimeout) -> JSValue? {
        var value: JSValue?
        let semaphore = DispatchSemaphore(value: 0)
        queue.async {
            value = self.context.evaluateScript(script)
            semaphore.signal()
        }
        guard semaphore.wait(timeout: .now() + timeout) == .success else {
            markStuck()
            return nil
        }
        return value
    }

    /// 调用一个返回 Promise 的 JS 表达式，等待其 resolve / reject（JSON 字符串）
    func callJSON(_ expression: String, timeout: TimeInterval = JSPluginHost.evaluationTimeout) throws -> Any {
        let done = JSPluginDoneBridge()
        let semaphore = DispatchSemaphore(value: 0)
        var payload: Result<Any, Error>?
        let lock = NSLock()
        done.onResolve = { json in
            let value: Any = (json.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONSerialization.jsonObject(with: $0) }) ?? NSNull()
            lock.lock(); payload = .success(value); lock.unlock()
            semaphore.signal()
        }
        done.onReject = { message in
            lock.lock(); payload = .failure(PluginError.script(message)); lock.unlock()
            semaphore.signal()
        }
        queue.async {
            self.context.setObject(done, forKeyedSubscript: "__done" as NSString)
            _ = self.context.evaluateScript("""
            (function() {
                try {
                    Promise.resolve(\(expression)).then(
                        function(value) { __done.resolve(JSON.stringify(value === undefined ? null : value)); },
                        function(error) { __done.reject(error && error.message ? error.message : String(error)); }
                    );
                } catch (error) {
                    __done.reject(error && error.message ? error.message : String(error));
                }
            })();
            """)
            if let exception = self.context.exception {
                self.lastError = exception.toString()
                lock.lock(); payload = .failure(PluginError.script(exception.toString())); lock.unlock()
                semaphore.signal()
            }
        }
        guard semaphore.wait(timeout: .now() + timeout) == .success else {
            markStuck()
            throw PluginError.timeout
        }
        lock.lock(); defer { lock.unlock() }
        switch payload {
        case .success(let value): return value
        case .failure(let error): throw error
        case nil: throw PluginError.script("empty result")
        }
    }

    func markStuck() {
        isStuck = true
        GlassLogger.shared.log("JS 宿主超时，已标记丢弃 [\(id)]", level: .debug)
    }
}

enum PluginError: LocalizedError {
    case timeout
    case script(String)
    case unsupported(String)
    case invalidPlugin(String)

    var errorDescription: String? {
        switch self {
        case .timeout: return "脚本执行超时"
        case .script(let message): return "脚本错误：\(message)"
        case .unsupported(let name): return "插件不支持：\(name)"
        case .invalidPlugin(let reason): return "无效插件：\(reason)"
        }
    }
}

// MARK: - 内置 JS 模块（MusicFree 插件可 require 的库，均为 MIT 协议）

enum JSBuiltinModules {
    /// 模块名 → (包内文件名, 捕获方式)。UMD 库在局部 module/exports 下求值后挂到 globalThis。
    static let modules: [(name: String, file: String, global: String, wrap: Bool)] = [
        ("crypto-js", "crypto-js.min", "CryptoJS", true),
        ("dayjs", "dayjs.min", "dayjs", true),
        ("qs", "qs.min", "qs", true),
        ("he", "he.min", "he", true),
        ("big-integer", "big-integer.min", "bigInt", false),
        // 常见别名
        ("cryptojs", "crypto-js.min", "CryptoJS", true),
        ("CryptoJS", "crypto-js.min", "CryptoJS", true),
    ]

    static func source(for file: String) -> String? {
        guard let url = Bundle.main.url(forResource: file, withExtension: "js"),
              let data = try? Data(contentsOf: url) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// 在给定上下文里安装全部内置模块，并返回 require 支持的模块名列表
    @discardableResult
    static func install(into context: JSContext) -> [String] {
        var installed: [String] = []
        var loadedGlobals: Set<String> = []
        for module in modules {
            guard !loadedGlobals.contains(module.global), let source = source(for: module.file) else { continue }
            loadedGlobals.insert(module.global)
            if module.wrap {
                context.evaluateScript("""
                (function() {
                    var module = { exports: {} };
                    var exports = module.exports;
                    \(source)
                    globalThis.\(module.global) = module.exports && Object.keys(module.exports).length ? module.exports : (globalThis.\(module.global) || module.exports);
                })();
                """)
            } else {
                context.evaluateScript("(function(){ \(source) globalThis.\(module.global) = typeof \(module.global) !== 'undefined' ? \(module.global) : undefined; })();")
            }
            installed.append(module.name)
        }
        return installed
    }
}
