import SwiftUI
import UIKit


/// 日志查看器：展示内存日志（可按级别筛选）或导入的日志文件原文
struct LogViewerSheet: View {
    @ObservedObject private var logger = GlassLogger.shared
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("glass.language") private var languageRaw = AppLanguage.chinese.rawValue
    let importedText: String?

    @State private var filter: GlassLogLevel? = nil
    @State private var showShare = false
    @State private var showClearConfirm = false

    private var filtered: [GlassLogEntry] {
        guard let filter else { return logger.entries }
        return logger.entries.filter { $0.level == filter }
    }

    private var isEnglish: Bool { languageRaw == AppLanguage.english.rawValue }

    private func count(_ level: GlassLogLevel?) -> Int {
        guard let level else { return logger.entries.count }
        return logger.entries.filter { $0.level == level }.count
    }

    var body: some View {
        let _ = theme.accent
        GlassNavigationStack {
            ZStack {
                GlassBackdrop(frosted: true)
                if let importedText {
                    importedLogView(importedText)
                } else {
                    logListView
                }
            }
            .navigationTitle(importedText == nil ? "日志" : "导入的日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .disabled(importedText != nil || logger.entries.isEmpty)
                    .accessibilityLabel(isEnglish ? "Clear logs" : "清空日志")
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            if let importedText {
                                UIPasteboard.general.string = importedText
                            } else {
                                UIPasteboard.general.string = logger.fullText
                            }
                            ToastCenter.shared.show("日志已复制")
                        } label: {
                            Label("复制全部", systemImage: "doc.on.doc")
                        }
                        if importedText == nil {
                            Button {
                                showShare = true
                            } label: {
                                Label("导出日志", systemImage: "square.and.arrow.up")
                            }
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
        .modifier(GlassSheetModifier(detents: [.large], dragIndicator: true))
        .sheet(isPresented: $showShare) {
            ShareSheet(items: [GlassLogger.shared.exportLogURL()])
        }
        .confirmationDialog(
            isEnglish ? "Clear all logs?" : "清空全部日志？",
            isPresented: $showClearConfirm,
            titleVisibility: .visible
        ) {
            Button(isEnglish ? "Clear" : "清空", role: .destructive) {
                logger.clear()
                ToastCenter.shared.show("日志已清空")
            }
            Button(isEnglish ? "Cancel" : "取消", role: .cancel) {}
        } message: {
            Text(isEnglish ? "In-memory logs and log files will both be deleted." : "内存日志和日志文件都会被删除")
        }
    }

    // MARK: 导入的日志

    private func importedLogView(_ text: String) -> some View {
        ScrollView {
            Text(isEnglish ? GlassLogLocalizer.english(text) : text)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color.glassLabel)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background { GlassSurface(shape: RoundedRectangle(cornerRadius: 14, style: .continuous)) }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 30)
        }
        .glassScrollIndicatorsHidden()
    }

    // MARK: 日志列表

    private var logListView: some View {
        VStack(spacing: 0) {
            // 级别筛选胶囊（带条数）
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    levelChip(nil)
                    ForEach(GlassLogLevel.allCases, id: \.self) { level in
                        levelChip(level)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

            if filtered.isEmpty {
                EmptyStateView(icon: "doc.text", text: "暂无日志")
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filtered) { entry in
                            logRow(entry)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 30)
                }
                .glassScrollIndicatorsHidden()
            }
        }
    }

    private func levelChip(_ level: GlassLogLevel?) -> some View {
        let active = filter == level
        let tint: Color = level?.tint ?? Color.glassLabel
        return Button {
            withAnimation(.easeOut(duration: 0.18)) { filter = level }
            GlassHaptics.select()
        } label: {
            HStack(spacing: 5) {
                if let level {
                    Circle().fill(active ? Color.white : level.tint).frame(width: 6, height: 6)
                }
                Text(level?.rawValue ?? (isEnglish ? "All" : "全部"))
                    .font(GlassFont.appFont(11.5, active ? .semibold : .medium))
                Text("\(count(level))")
                    .font(GlassFont.appFont(10.5, .medium, .monospaced))
                    .foregroundStyle(active ? Color.white.opacity(0.85) : Color.glassComment)
            }
            .foregroundStyle(active ? Color.white : Color.glassLabel)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Capsule().fill(active ? tint : Color.glassLabel.opacity(0.08)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(active ? 0.2 : 0.1), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(level?.rawValue ?? (isEnglish ? "All" : "全部"))
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }

    private func logRow(_ entry: GlassLogEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(entry.level.rawValue)
                    .font(GlassFont.appFont(9, .bold, .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(entry.level.tint))
                Spacer(minLength: 0)
                Text(GlassLogger.dateString(entry.date))
                    .font(GlassFont.appFont(9.5, .regular, .monospaced))
                    .foregroundStyle(Color.glassComment)
            }
            Text(isEnglish ? GlassLogLocalizer.english(entry.message) : entry.message)
                .font(GlassFont.appFont(12.5, .medium))
                .foregroundStyle(Color.glassLabel)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(11)
        .background { GlassSurface(shape: RoundedRectangle(cornerRadius: 14, style: .continuous)) }
    }
}

private enum GlassLogLocalizer {
    static func english(_ text: String) -> String {
        var output = text
        for (source, replacement) in replacements {
            output = output.replacingOccurrences(of: source, with: replacement)
        }
        return output
    }

    private static let replacements: [(String, String)] = [
        ("Glass Music 启动", "Glass Music started"),
        ("版本", "version"),
        ("搜索完成", "Search completed"),
        ("搜索失败", "Search failed"),
        ("搜索", "Search"),
        ("结果", "results"),
        ("开始播放", "Start playback"),
        ("播放成功", "Playback started"),
        ("播放失败自动下一首", "Playback failed, auto-skipping to next"),
        ("播放失败", "Playback failed"),
        ("播放地址加载失败", "Failed to load playback URL"),
        ("播放地址为空", "Playback URL is empty"),
        ("无法解析播放地址", "Unable to resolve playback URL"),
        ("解析播放地址失败", "Failed to resolve playback URL"),
        ("官方地址实际不可播放", "Official URL is not playable"),
        ("第三方音源", "third-party source"),
        ("第三方", "third-party"),
        ("音源调用上限", "source API limit"),
        ("地址失效", "URL expired"),
        ("音质", "quality"),
        ("免费听歌", "free listening"),
        ("官方受限", "officially restricted"),
        ("网易云", "NetEase Cloud Music"),
        ("QQ 音乐", "QQ Music"),
        ("QQ音乐", "QQ Music"),
        ("酷狗音乐", "Kugou Music"),
        ("酷狗", "Kugou"),
        ("歌单同步", "playlist sync"),
        ("歌单", "playlist"),
        ("登录成功", "signed in"),
        ("未登录", "not signed in"),
        ("已登录", "signed in"),
        ("同步中", "syncing"),
        ("请求失败", "request failed"),
        ("加载失败", "loading failed"),
        ("加载完成", "loading completed"),
        ("导出备份", "export backup"),
        ("恢复配置备份", "restore backup"),
        ("日志已清空", "logs cleared"),
        ("日志已复制", "logs copied"),
        ("返回", "returned"),
        ("命中", "matched"),
        ("未命中", "not matched"),
        ("已启用", "enabled"),
        ("未启用", "disabled"),
        ("有", "yes"),
        ("无", "no"),
        ("开", "on"),
        ("关", "off"),
        ("首", "songs"),
        ("平台", "platform"),
        ("歌曲", "song"),
        ("原因", "reason"),
        ("错误", "error"),
        ("状态", "status")
    ]
}
