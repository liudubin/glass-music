import SwiftUI
import UIKit

// MARK: - 启动后自动检查更新（发现新版本弹窗提示）

/// 启动 2.5 秒后自动检查一次更新；发现新版本时由界面层弹窗提示，可直接在 App 内下载 IPA。
/// 手动「检查更新」与这里共用同一套下载流程（Documents/Updates → 系统分享面板）。
/// UI 测试 / 演示模式（-UITestMode）下不自动检查，避免弹窗挡住测试与截图。
@MainActor
final class UpdatePromptCenter: ObservableObject {
    static let shared = UpdatePromptCenter()

    /// 需要弹窗提示的新版本；置空即关闭弹窗
    @Published var pendingInfo: UpdateChecker.ReleaseInfo?
    @Published private(set) var isDownloading = false
    /// 下载完成后弹出系统分享面板
    @Published var downloadedFile: ShareFileItem?

    private var checkedThisLaunch = false
    private var launchCheckTask: Task<Void, Never>?

    private init() {}

    /// 每次启动最多自动检查一次（回到前台不重复打扰）
    func scheduleLaunchCheck() {
        guard !checkedThisLaunch else { return }
        checkedThisLaunch = true
        guard !DemoMode.isEnabled else { return }
        launchCheckTask?.cancel()
        launchCheckTask = Task { [weak self] in
            // 让首帧与恢复播放先完成，不在启动瞬间抢网络
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            let result = await UpdateChecker.checkNow()
            guard !Task.isCancelled, case .update(let info) = result else { return }
            await MainActor.run { self?.pendingInfo = info }
        }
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
                let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
                let dir = docs.appendingPathComponent("Updates", isDirectory: true)
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                let name = info.assetName ?? "GlassMusic-\(info.version)-unsigned.ipa"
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

/// 挂在根视图上：发现新版本时弹窗；下载完成后弹分享面板
struct UpdatePromptModifier: ViewModifier {
    @ObservedObject private var center = UpdatePromptCenter.shared

    func body(content: Content) -> some View {
        content
            .alert(
                "发现新版本\(center.pendingInfo.map { " v\($0.version)" } ?? "")",
                isPresented: Binding(
                    get: { center.pendingInfo != nil },
                    set: { if !$0 { center.dismissPrompt() } }
                )
            ) {
                if let info = center.pendingInfo {
                    Button("立即更新") { center.startDownload(info) }
                    Button("稍后再说", role: .cancel) {}
                }
            } message: {
                Text(center.promptMessage)
            }
            .sheet(item: $center.downloadedFile) { item in
                ShareSheet(items: [item.url])
            }
    }
}

extension View {
    /// 启动自动检查更新 + 新版本弹窗
    func beansUpdatePrompt() -> some View {
        modifier(UpdatePromptModifier())
    }
}
