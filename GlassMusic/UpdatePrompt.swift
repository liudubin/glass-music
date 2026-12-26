import SwiftUI
import UIKit

/// 更新安装包存放目录（Documents/Updates）与清理。
/// 不挂在 @MainActor 上，缓存统计（后台线程）也能直接读目录。
enum UpdatePackageStore {
    static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Updates", isDirectory: true)
    }

    /// 取资源名的最后一段路径，阻止服务端 JSON 中的 `../` 等路径成分逃出更新包目录。
    static func safeAssetName(_ raw: String?, fallback: String) -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let last = (trimmed as NSString).lastPathComponent
        if last.isEmpty || last == "." || last == ".." { return fallback }
        return last
    }

    /// 删除目录里的全部安装包（目录空了也一并删掉），顺带清掉旧版本可能落在 Documents 根目录的更新包
    static func removeAll() {
        let fm = FileManager.default
        if let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            for item in items { try? fm.removeItem(at: item) }
        }
        if (try? fm.contentsOfDirectory(atPath: directory.path))?.isEmpty == true {
            try? fm.removeItem(at: directory)
        }
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if let docsItems = try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil) {
            for item in docsItems where item.pathExtension.lowercased() == "ipa" {
                let name = item.lastPathComponent
                guard name.hasPrefix("GlassMusic") else { continue }
                try? fm.removeItem(at: item)
            }
        }
    }
}

// MARK: - 启动后自动检查更新（发现新版本弹窗提示）

/// 启动 2.5 秒后自动检查一次更新；发现新版本时弹窗提示，可直接在 App 内下载 IPA。
/// 手动「检查更新」与这里共用同一套下载流程（Documents/Updates → 系统分享面板）。
/// UI 测试 / 演示模式（-UITestMode）下不自动检查，避免弹窗挡住测试与截图。
///
/// 弹窗用 UIKit 的 UIAlertController 从最顶层的 ViewController 弹出：
/// SwiftUI 的 .alert 挂在根视图上时，只要有 fullScreenCover / sheet（播放页、设置页）盖着就弹不出来，
/// 而且绑定值已经是 true 之后不会再重试 —— 表现就是「要杀后台重进才弹」。
@MainActor
final class UpdatePromptCenter: ObservableObject {
    static let shared = UpdatePromptCenter()

    /// 需要弹窗提示的新版本；置空即关闭弹窗
    @Published var pendingInfo: UpdateChecker.ReleaseInfo?
    @Published private(set) var isDownloading = false
    /// 下载完成后弹出系统分享面板
    @Published var downloadedFile: ShareFileItem?

    private var launchCheckScheduled = false
    private var isChecking = false
    private var lastCheckAt: Date?
    private var launchCheckTask: Task<Void, Never>?
    /// 前台轮询：开着 App 时每 5 分钟静默查一次更新，这样新版本发出来后切回前台就能弹窗
    private var foregroundPollTask: Task<Void, Never>?
    /// 本次启动内已经弹过（或用户已处理）的版本号，避免回前台后重复弹
    private var promptedVersions: Set<String> = []
    private var alertVisible = false
    private var presentRetryCount = 0

    private init() {}

    /// 清掉已下载的更新安装包，避免长期占用空间（启动时、分享面板关闭后、开始新下载前都会调用）
    func cleanDownloadedFiles() {
        UpdatePackageStore.removeAll()
    }

    /// 启动 2.5 秒后检查一次更新（只安排一次）
    func scheduleLaunchCheck() {
        cleanDownloadedFiles()
        guard !launchCheckScheduled, !DemoMode.isEnabled else { return }
        launchCheckScheduled = true
        launchCheckTask?.cancel()
        launchCheckTask = Task { [weak self] in
            // 只留极短延迟让首帧出来，检查完立刻弹窗（不再等 2.5 秒）
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }
            await self?.runCheck()
        }
    }

    /// 静默检查一次更新（启动后 / 回到前台 / 前台轮询都走这里）
    private func runCheck() async {
        guard !DemoMode.isEnabled, !isChecking else { return }
        isChecking = true
        lastCheckAt = Date()
        let result = await UpdateChecker.checkNow()
        isChecking = false
        lastCheckAt = Date()
        switch result {
        case .update(let info):
            announce(info)
        case .upToDate:
            break
        case .failed(let reason):
            // 网络没就绪等情况：不弹任何东西，下次回前台会再试
            GlassLogger.shared.log("自动检查更新失败：\(reason ?? "未知")", level: .warn)
        }
    }

    /// 记下新版本并弹窗（同一个版本本次启动只弹一次）
    private func announce(_ info: UpdateChecker.ReleaseInfo) {
        guard !promptedVersions.contains(info.version) else {
            pendingInfo = nil
            return
        }
        pendingInfo = info
        presentRetryCount = 0
        presentPromptIfPossible()
    }

    /// 用 UIAlertController 从最顶层控制器弹出，盖在播放页 / 设置页上也弹得出来
    func presentPromptIfPossible() {
        guard let info = pendingInfo, !alertVisible else { return }
        guard let host = Self.topViewController() else { return }
        // 顶层已经是别的弹窗（例如启动时的首次弹窗）：每隔 1 秒重试，直到能弹
        if host.presentedViewController is UIAlertController {
            schedulePresentRetry()
            return
        }
        alertVisible = true
        presentRetryCount = 0
        let alert = UIAlertController(
            title: "发现新版本 v\(info.version)",
            message: promptMessage,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "稍后再说", style: .cancel) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.promptedVersions.insert(info.version)
                self.alertVisible = false
                self.pendingInfo = nil
            }
        })
        alert.addAction(UIAlertAction(title: "立即更新", style: .default) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.promptedVersions.insert(info.version)
                self.alertVisible = false
                self.pendingInfo = nil
                self.startDownload(info)
            }
        })
        host.present(alert, animated: true) { [weak self] in
            // present 失败（正在转场等）时释放锁，下次回前台还能再弹
            Task { @MainActor in
                guard let self, alert.presentingViewController == nil else { return }
                self.alertVisible = false
                self.schedulePresentRetry()
            }
        }
    }

    /// 被别的弹窗 / 转场挡住时，每 1 秒重试一次（最多 15 次）
    private func schedulePresentRetry() {
        guard pendingInfo != nil, !alertVisible, presentRetryCount < 15 else { return }
        presentRetryCount += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            Task { @MainActor in
                self?.presentPromptIfPossible()
            }
        }
    }

    /// 回到前台时调用：有挂起的弹窗就补弹；否则看距离上次检查是否超过 30 秒，超过就静默再查一次
    /// （应用一直没被杀掉时，新版本发出来也能在这次切回前台时立刻弹窗）
    func handleBecomeActive() {
        guard !DemoMode.isEnabled else { return }
        startForegroundPolling()
        if pendingInfo != nil {
            presentPromptIfPossible()
            return
        }
        if let last = lastCheckAt, Date().timeIntervalSince(last) < 30 { return }
        Task { [weak self] in await self?.runCheck() }
    }

    /// 进入后台时调用：停掉前台轮询
    func handleEnterBackground() {
        foregroundPollTask?.cancel()
        foregroundPollTask = nil
    }

    /// 前台时每 5 分钟静默查一次
    private func startForegroundPolling() {
        guard foregroundPollTask == nil else { return }
        foregroundPollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 300_000_000_000)
                guard !Task.isCancelled else { return }
                await self?.runCheck()
            }
        }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }

    /// 弹窗文案：版本号 + 更新说明（过长截断，完整内容看 App 内更新日志）
    var promptMessage: String {
        guard let info = pendingInfo else { return "" }
        let notes = info.body
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix("- 提交") }
            .map { line -> String in
                var text = line
                for prefix in ["- 版本：", "- 文件：", "- ", "* "] where text.hasPrefix(prefix) {
                    text = String(text.dropFirst(prefix.count))
                }
                return text
            }
            .joined(separator: "\n")
        var text = "当前 v\(UpdateChecker.currentVersion)，最新 v\(info.version)。\n"
        if !notes.isEmpty {
            text += "\n" + (notes.count > 220 ? String(notes.prefix(220)) + "…" : notes)
            text += "\n\n完整更新内容见「我的 → 设置 → 更新日志」。"
        }
        return text
    }

    func dismissPrompt() {
        if let info = pendingInfo { promptedVersions.insert(info.version) }
        pendingInfo = nil
    }

    /// 在 App 内下载最新 IPA 到 Documents/Updates，完成后弹出系统分享面板（可发给签名工具 / 保存到文件）
    func startDownload(_ info: UpdateChecker.ReleaseInfo) {
        guard !isDownloading else { return }
        guard let assetURL = info.assetURL else {
            ToastCenter.shared.show("未找到 IPA 下载地址", duration: 3)
            return
        }
        isDownloading = true
        // 只保留最新这一个安装包：先清掉上次残留的
        cleanDownloadedFiles()
        ToastCenter.shared.show("开始下载 v\(info.version)…")
        Task {
            do {
                let (tempURL, response) = try await ProgressiveDownload.download(
                    URLRequest(url: assetURL),
                    title: "Glass Music v\(info.version) 安装包"
                )
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    throw URLError(.badServerResponse)
                }
                let fm = FileManager.default
                let dir = UpdatePackageStore.directory
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                let fallbackName = "GlassMusic-\(info.buildNumber ?? UpdateChecker.currentBuild)-v\(info.version)-unsigned.ipa"
                let name = UpdatePackageStore.safeAssetName(info.assetName, fallback: fallbackName)
                let dest = dir.appendingPathComponent(name)
                if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
                try fm.moveItem(at: tempURL, to: dest)
                await MainActor.run {
                    isDownloading = false
                    downloadedFile = ShareFileItem(url: dest)
                    ToastCenter.shared.show("更新已下载到本地")
                }
            } catch {
                await MainActor.run {
                    isDownloading = false
                    ToastCenter.shared.show("更新下载失败，请稍后重试", duration: 3)
                }
            }
        }
    }
}

/// 挂在根视图上：下载完成后弹分享面板（新版本弹窗由 UpdatePromptCenter 自己用 UIAlertController 弹出）
struct UpdatePromptModifier: ViewModifier {
    @ObservedObject private var center = UpdatePromptCenter.shared

    func body(content: Content) -> some View {
        content
            .sheet(item: $center.downloadedFile, onDismiss: {
                // 分享 / 保存到文件结束后，安装包已无用，自动清掉
                center.cleanDownloadedFiles()
            }) { item in
                ShareSheet(items: [item.url])
            }
    }
}

extension View {
    /// 启动自动检查更新 + 新版本弹窗
    func glassUpdatePrompt() -> some View {
        modifier(UpdatePromptModifier())
    }
}
