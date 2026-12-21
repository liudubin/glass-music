import Foundation
import SwiftUI

// MARK: - 日志级别

enum GlassLogLevel: String, CaseIterable {
    case debug = "DEBUG"
    case info = "INFO"
    case warn = "WARN"
    case error = "ERROR"

    var tint: Color {
        switch self {
        case .debug: return .secondary
        case .info: return .blue
        case .warn: return .orange
        case .error: return .red
        }
    }
}

// MARK: - 单条日志

struct GlassLogEntry: Identifiable, Equatable {
    let id = UUID()
    let date: Date
    let level: GlassLogLevel
    let message: String
}

// MARK: - 全局日志中心

/// 全局日志中心：内存环形缓存（供 App 内查看）+ 文件持久化（Documents/GlassLogs/glass-日期.log，可导出分享）。
/// 任意线程可调用 log()，界面更新自动切回主线程。
final class GlassLogger: ObservableObject {
    static let shared = GlassLogger()

    @Published private(set) var entries: [GlassLogEntry] = []

    private let maxEntries = 5000
    private let maxLogFileBytes = 10 * 1024 * 1024
    private let lock = NSLock()
    private var recentEntries: [GlassLogEntry] = []

    // MARK: 异步批量写盘（避免在调用线程——往往是主线程——同步做文件 IO）
    private let ioQueue = DispatchQueue(label: "Glass.Logger.io", qos: .utility)
    private var pendingLines: [String] = []
    private var pendingFlush: DispatchWorkItem?
    private var publishScheduled = false
    private var writesSinceSizeCheck = 0
    private let flushDelay: TimeInterval = 0.6
    private let flushBatchSize = 64

    private static let lineFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()
    private static let fileStampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        return f
    }()

    private init() {
        log("Glass Music 启动（版本 \(Self.appVersion)）", level: .info)
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    static func dateString(_ date: Date) -> String {
        lineFormatter.string(from: date)
    }

    /// 记录一条日志（任意线程可调用；只做内存追加，写盘在后台队列批量完成）
    func log(_ message: String, level: GlassLogLevel = .debug) {
        let entry = GlassLogEntry(date: Date(), level: level, message: message)
        lock.lock()
        recentEntries.append(entry)
        if recentEntries.count > maxEntries {
            recentEntries.removeFirst(recentEntries.count - maxEntries)
        }
        // 界面日志列表合并刷新：高频日志不会每条都发布一次 @Published 快照
        let needsPublish = !publishScheduled
        if needsPublish { publishScheduled = true }
        pendingLines.append(entry.line + "\n")
        // 写盘合并：攒够一批立即写，否则 0.6 秒后延迟写（同一时间只有一个排队中的 flush）
        let flushImmediately = pendingLines.count >= flushBatchSize
        var delayedWork: DispatchWorkItem?
        if flushImmediately {
            pendingFlush?.cancel()
            pendingFlush = nil
        } else if pendingFlush == nil {
            let item = DispatchWorkItem { [weak self] in self?.flushOnIOQueue() }
            pendingFlush = item
            delayedWork = item
        }
        lock.unlock()

        if needsPublish {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.lock.lock()
                let snapshot = self.recentEntries
                self.publishScheduled = false
                self.lock.unlock()
                self.entries = snapshot
            }
        }
        if flushImmediately {
            ioQueue.async { [weak self] in self?.flushOnIOQueue() }
        } else if let delayedWork {
            ioQueue.asyncAfter(deadline: .now() + flushDelay, execute: delayedWork)
        }
    }

    /// 全部日志文本（按时间正序）
    var fullText: String {
        lock.lock()
        let snapshot = recentEntries
        lock.unlock()
        return snapshot.map(\.line).joined(separator: "\n")
    }

    /// 清空内存日志与日志文件
    func clear() {
        lock.lock()
        recentEntries = [GlassLogEntry(date: Date(), level: .info, message: "日志已清空")]
        pendingLines.removeAll()
        pendingFlush?.cancel()
        pendingFlush = nil
        let snapshot = recentEntries
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.entries = snapshot
        }
        // 先拿到目录再删（getter 会顺带创建目录）；删除后不再写文件，
        // 否则刚清完又生成一个日志文件，「诊断日志」缓存会一直显示几 KB
        let dir = logDirectoryURL
        ioQueue.sync {
            try? FileManager.default.removeItem(at: dir)
            self.cachedDirectoryExists = false
        }
    }

    // MARK: - 文件持久化

    var logDirectoryURL: URL { logDirectory }

    private var cachedDirectoryExists = false
    private let logDirectory: URL = {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GlassLogs", isDirectory: true)
    }()

    private var currentFileURL: URL {
        logDirectory.appendingPathComponent("glass-\(Self.fileStampFormatter.string(from: Date())).log")
    }

    /// 导出日志文件（不存在则先生成一份完整日志）
    func exportLogURL() -> URL {
        flushNow()
        let url = currentFileURL
        if !FileManager.default.fileExists(atPath: url.path) {
            try? fullText.write(to: url, atomically: true, encoding: .utf8)
        }
        return url
    }

    /// 立即把内存缓冲的日志刷到磁盘（导出用）
    func flushNow() {
        ioQueue.sync { self.flushOnIOQueue() }
    }

    /// 只能在 ioQueue 上执行
    private func flushOnIOQueue() {
        lock.lock()
        let lines = pendingLines
        pendingLines.removeAll(keepingCapacity: true)
        pendingFlush = nil
        lock.unlock()
        guard !lines.isEmpty else { return }
        write(lines)
    }

    /// 只能在 ioQueue 上执行：一次打开文件批量追加（原来每条日志都 open/seek/write/close + stat）
    private func write(_ lines: [String]) {
        let fm = FileManager.default
        if !cachedDirectoryExists {
            try? fm.createDirectory(at: logDirectory, withIntermediateDirectories: true)
            cachedDirectoryExists = fm.fileExists(atPath: logDirectory.path)
        }
        let url = currentFileURL
        // 单日日志过大时轮转到 .1，避免无限膨胀；大小检查每 64 批做一次
        writesSinceSizeCheck += 1
        if writesSinceSizeCheck >= 64 {
            writesSinceSizeCheck = 0
            let fileSize = (try? fm.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
            if fileSize > maxLogFileBytes {
                let rotated = url.deletingPathExtension().appendingPathExtension("1.log")
                try? fm.removeItem(at: rotated)
                try? fm.moveItem(at: url, to: rotated)
            }
        }
        let payload = lines.joined().data(using: .utf8) ?? Data()
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: payload)
        } else {
            try? payload.write(to: url, options: .atomic)
        }
    }
}

extension GlassLogEntry {
    var line: String {
        "[\(GlassLogger.dateString(date))] [\(level.rawValue)] \(message)"
    }
}
