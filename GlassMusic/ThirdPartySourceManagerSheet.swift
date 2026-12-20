import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ThirdPartySourceManagerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = UnblockSourceStore.shared

    @State private var importMode: ThirdPartySourceImportMode = .paste
    @State private var importText = ""
    @State private var importURL = ""
    @State private var importStatus: String?
    @State private var showImportErrorAlert = false
    @State private var importErrorMessage = ""
    @State private var showFilePicker = false
    @State private var editingDraft: ThirdPartySourceDraft?

    var body: some View {
        NavigationView {
            ScrollView {
                LazyVStack(spacing: 14) {
                    headerCard
                    importCard
                    sourceListCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity)
            }
            .background(GlassBackdrop(frosted: true))
            .navigationTitle(glassLocalized("自定义音源", "Custom Sources"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(glassLocalized("完成", "Done")) { dismiss() }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        editingDraft = ThirdPartySourceDraft()
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .sheet(item: $editingDraft) { draft in
            SourceEditorSheet(draft: draft) { updated in
                store.upsert(updated.toSource())
            }
        }
        .fullScreenCover(isPresented: $showFilePicker) {
            SourceDocumentPicker(
                onPick: { url in
                    showFilePicker = false
                    Task { await importFile(url) }
                },
                onCancel: {
                    showFilePicker = false
                }
            )
            .ignoresSafeArea()
        }
        .alert(glassLocalized("导入失败", "Import Failed"), isPresented: $showImportErrorAlert) {
            Button(glassLocalized("知道了", "OK"), role: .cancel) {}
        } message: {
            Text(importErrorMessage)
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(glassLocalized("导入与管理", "Import & Manage"))
                        .font(GlassFont.appFont(18, .bold))
                        .foregroundStyle(Color.glassLabel)
                    Text(glassLocalized("支持本地文件、远程 URL 和粘贴文本；自动识别 MusicFree 插件、LX 脚本与 HTTP 订阅。", "Supports local files, remote URLs, and pasted text; auto-detects MusicFree plugins, LX scripts and HTTP subscriptions."))
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                    Text(glassLocalized("也支持 LX Music / BakaMusic 风格的 JS 音源脚本。", "Also supports LX Music / BakaMusic style JS source scripts."))
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                }
                Spacer()
                Button {
                    editingDraft = ThirdPartySourceDraft()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 34, height: 34)
                        .background(Color.black, in: Circle())
                }
                .buttonStyle(GlassPressButtonStyle(scale: 0.95))
            }

            if let importStatus {
                Text(importStatus)
                    .font(GlassFont.appFont(12))
                    .foregroundStyle(Color.glassAmber)
                    .lineLimit(2)
            }
        }
        .padding(16)
        .background {
            GlassPane(shape: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .glassCardShadow(radius: 8, y: 3)
    }

    private var importCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(glassLocalized("导入音源", "Import Sources"))
                    .font(GlassFont.appFont(15, .semibold))
                    .foregroundStyle(Color.glassLabel)
                Spacer()
                Picker("", selection: $importMode) {
                    ForEach(ThirdPartySourceImportMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 220)
            }

            Group {
                switch importMode {
                case .paste:
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $importText)
                            .frame(minHeight: 150)
                            .padding(8)
                            .background(Color.clear)
                            .modifier(ScrollContentBackgroundHidden())
                        if importText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(glassLocalized("粘贴 JSON / 配置 / 脚本内容", "Paste JSON / config / script text"))
                                .font(GlassFont.appFont(13))
                                .foregroundStyle(Color.glassComment.opacity(0.8))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 16)
                        }
                    }
                case .url:
                    VStack(alignment: .leading, spacing: 10) {
                        TextField(glassLocalized("输入远程音源地址", "Enter remote source URL"), text: $importURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .font(GlassFont.appFont(14))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.045)) }
                        Button {
                            Task { await importRemoteURL() }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.down.circle.fill")
                                Text(glassLocalized("识别并导入", "Recognize & Import"))
                            }
                            .font(GlassFont.appFont(13, .semibold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.black, in: Capsule())
                        }
                        .buttonStyle(GlassPressButtonStyle(scale: 0.97))
                    }
                case .file:
                    VStack(alignment: .leading, spacing: 10) {
                        Button {
                            showFilePicker = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "doc.badge.plus")
                                Text(glassLocalized("选择本地文件", "Choose Local File"))
                            }
                            .font(GlassFont.appFont(13, .semibold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.black, in: Capsule())
                        }
                        .buttonStyle(GlassPressButtonStyle(scale: 0.97))
                        Text(glassLocalized("支持 JSON、JS、TXT 等文本文件。", "Supports JSON, JS, TXT and other text files."))
                            .font(GlassFont.appFont(12))
                            .foregroundStyle(Color.glassComment)
                    }
                }
            }

            if importMode != .url {
                Button {
                    Task { await importCurrentInput() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                        Text(glassLocalized("识别并导入", "Recognize & Import"))
                    }
                    .font(GlassFont.appFont(13, .semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.black, in: Capsule())
                }
                .buttonStyle(GlassPressButtonStyle(scale: 0.97))
            }

            Text(glassLocalized("支持 JSON 数组、单个配置、`SERVER_SCRIPT_CONFIG` 片段，以及 `@name` / `@template` 头部格式。", "Supports JSON arrays, single configs, `SERVER_SCRIPT_CONFIG` fragments, and `@name` / `@template` header-style blocks."))
                .font(GlassFont.appFont(11))
                .foregroundStyle(Color.glassComment)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background {
            GlassPane(shape: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .glassCardShadow(radius: 8, y: 3)
    }

    private var sourceListCard: some View {
        let visibleSources = store.managementVisibleSources
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(glassLocalized("音源列表", "Source List"))
                    .font(GlassFont.appFont(15, .semibold))
                    .foregroundStyle(Color.glassLabel)
                Spacer()
                Text("\(visibleSources.count)")
                    .font(GlassFont.appFont(12))
                    .foregroundStyle(Color.glassComment)
            }

            if visibleSources.isEmpty {
                EmptyStateView(icon: "shippingbox.fill", text: glassLocalized("还没有音源，先导入一个吧。", "No sources yet. Import one first."))
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(visibleSources.enumerated()), id: \.element.id) { index, source in
                        SourceRow(
                            source: source,
                            canMoveUp: index > 0,
                            canMoveDown: index < visibleSources.count - 1,
                            onEdit: {
                                editingDraft = ThirdPartySourceDraft(source: source)
                            },
                            onRemove: {
                                if store.removeSource(id: source.id) {
                                    importStatus = glassLocalized("已删除音源：\(source.name)", "Deleted source: \(source.name)")
                                }
                            },
                            onMoveUp: {
                                store.moveManagementSource(id: source.id, by: -1)
                            },
                            onMoveDown: {
                                store.moveManagementSource(id: source.id, by: 1)
                            },
                            onToggle: { enabled in
                                store.updateEnabled(id: source.id, enabled: enabled)
                            }
                        )
                    }
                }
            }
        }
        .padding(16)
        .background {
            GlassPane(shape: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .glassCardShadow(radius: 8, y: 3)
    }

    private func importCurrentInput() async {
        do {
            let sources = try await ThirdPartySourceImportParser.parseOrFetchSubscription(
                text: importText,
                fallbackName: glassLocalized("粘贴导入", "Pasted Import")
            )
            try await finishImport(sources)
        } catch {
            await showImportError(message: error.localizedDescription)
        }
    }

    private func importRemoteURL() async {
        let trimmed = importURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else {
            await showImportError(message: ThirdPartySourceImportError.invalidURL.localizedDescription)
            return
        }
        do {
            let sources = try await ThirdPartySourceImportParser.fetch(url: url)
            try await finishImport(sources)
        } catch {
            await showImportError(message: error.localizedDescription)
        }
    }

    private func importFile(_ url: URL) async {
        do {
            let sources = try await ThirdPartySourceImportParser.parseOrFetch(fileURL: url)
            try await finishImport(sources)
        } catch {
            await showImportError(message: error.localizedDescription)
        }
    }

    private func finishImport(_ sources: [ThirdPartySource]) async throws {
        let normalized = sources.map { source in
            var updated = source
            updated.id = UUID().uuidString
            return updated
        }
        guard !normalized.isEmpty else {
            throw ThirdPartySourceImportError.noValidSource
        }
        await MainActor.run {
            store.addSources(normalized)
            importStatus = glassLocalized("已导入 \(normalized.count) 个音源", "Imported \(normalized.count) sources")
            importText = ""
            if importMode == .url { importURL = "" }
            GlassHaptics.success()
        }
    }

    @MainActor
    private func showImportError(message: String) {
        importErrorMessage = message
        showImportErrorAlert = true
    }
}

private enum ThirdPartySourceImportMode: String, CaseIterable, Identifiable {
    case paste
    case url
    case file

    var id: String { rawValue }

    var title: String {
        switch self {
        case .paste: return glassLocalized("文本", "Text")
        case .url: return glassLocalized("链接", "URL")
        case .file: return glassLocalized("文件", "File")
        }
    }
}

private struct SourceRow: View {
    let source: ThirdPartySource
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onEdit: () -> Void
    let onRemove: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onToggle: (Bool) -> Void
    @ObservedObject private var pluginManager = MusicFreePluginManager.shared
    @State private var testing = false

    private var isMusicFree: Bool {
        source.kind.lowercased() == MusicFreePluginManager.kind
    }

    private var subtitle: String {
        let platform = source.headers["source"].map { ThirdPartySourcePlatform(code: $0).title } ?? ""
        let isMusicFree = source.kind.lowercased() == MusicFreePluginManager.kind
        let kind: String
        if isMusicFree {
            let version = source.headers["version"] ?? ""
            kind = version.isEmpty ? "MusicFree" : "MusicFree \(version)"
        } else if source.script?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
            kind = glassLocalized("脚本", "Script")
        } else {
            kind = source.kind.uppercased()
        }
        let path = source.script?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? "" : source.urlPath
        let parts = [
            kind,
            isMusicFree ? "" : source.quality,
            platform,
            path
        ].filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(source.name)
                            .font(GlassFont.appFont(14, .semibold))
                            .foregroundStyle(Color.glassLabel)
                            .lineLimit(1)
                    }
                    Text(subtitle)
                        .font(GlassFont.appFont(11))
                        .foregroundStyle(Color.glassComment)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    if isMusicFree, let error = pluginManager.lastErrors[source.id] {
                        Text("最近错误：\(error)")
                            .font(GlassFont.appFont(10))
                            .foregroundStyle(Color.red.opacity(0.85))
                            .lineLimit(2)
                    }
                }
                Spacer()
                Toggle("", isOn: Binding(get: { source.enabled }, set: onToggle))
                    .labelsHidden()
                    .tint(Color.glassAmber)
            }

            HStack(spacing: 8) {
                Button {
                    onEdit()
                } label: {
                    Label(glassLocalized("编辑", "Edit"), systemImage: "slider.horizontal.3")
                        .foregroundStyle(Color.glassAmber)
                }
                .buttonStyle(GlassPressButtonStyle(scale: 0.96))

                if isMusicFree {
                    Button {
                        testing = true
                        let plugin = source
                        Task {
                            let error = await MusicFreePluginManager.shared.test(plugin: plugin)
                            await MainActor.run {
                                testing = false
                                GlassHaptics.success()
                                let failureMessage = error.map { "测试失败：\($0)" }
                                ToastCenter.shared.show(failureMessage ?? "「\(plugin.name)」 可用")
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if testing {
                                GlassLoader(size: .mini)
                            } else {
                                Image(systemName: "bolt.horizontal")
                            }
                            Text("测试")
                        }
                        .foregroundStyle(Color.glassAmber)
                    }
                    .buttonStyle(GlassPressButtonStyle(scale: 0.96))
                    .disabled(testing)
                }

                Button {
                    onMoveUp()
                } label: {
                    Image(systemName: "chevron.up")
                }
                .buttonStyle(.plain)
                .disabled(!canMoveUp)
                .foregroundStyle(canMoveUp ? Color.glassAmber : Color.glassComment.opacity(0.35))

                Button {
                    onMoveDown()
                } label: {
                    Image(systemName: "chevron.down")
                }
                .buttonStyle(.plain)
                .disabled(!canMoveDown)
                .foregroundStyle(canMoveDown ? Color.glassAmber : Color.glassComment.opacity(0.35))

                Spacer()

                Button {
                    onRemove()
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(Color.red.opacity(0.9))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        }
    }
}

private struct ThirdPartySourceDraft: Identifiable {
    var id: String = UUID().uuidString
    var name: String = ""
    var kind: String = "keyword"
    var template: String = ""
    var urlPath: String = "url"
    var headersText: String = ""
    var quality: String = "320k"
    var scriptText: String = ""
    var enabled: Bool = true
    var platform: ThirdPartySourcePlatform = .all

    init() {}

    init(source: ThirdPartySource) {
        id = source.id
        name = source.name
        kind = source.kind
        template = source.template
        urlPath = source.urlPath
        quality = source.quality.isEmpty ? "320k" : source.quality
        scriptText = source.script ?? ""
        enabled = source.enabled
        if let code = source.headers["source"] {
            platform = ThirdPartySourcePlatform(code: code)
        }
        headersText = source.headers
            .filter { $0.key != "source" && $0.key != "quality" && $0.key != "br" }
            .sorted { $0.key < $1.key }
            .map { "\($0.key): \($0.value)" }
            .joined(separator: "\n")
    }

    func toSource() -> ThirdPartySource {
        var headers = Self.parseHeaders(headersText)
        if let code = platform.code {
            headers["source"] = code
        }
        headers["quality"] = quality.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "320k" : quality
        return ThirdPartySource(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? glassLocalized("未命名音源", "Untitled source") : name,
            kind: kind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "keyword" : kind,
            template: template.trimmingCharacters(in: .whitespacesAndNewlines),
            urlPath: urlPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "url" : urlPath,
            headers: headers,
            quality: quality.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "320k" : quality,
            script: scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : scriptText,
            enabled: enabled
        )
    }

    private static func parseHeaders(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let separators: [Character] = [":", "="]
            if let separator = separators.first(where: { line.contains($0) }) {
                let pieces = line.split(separator: separator, maxSplits: 1, omittingEmptySubsequences: false)
                if pieces.count == 2 {
                    let key = pieces[0].trimmingCharacters(in: .whitespacesAndNewlines)
                    let value = pieces[1].trimmingCharacters(in: .whitespacesAndNewlines)
                    if !key.isEmpty, !value.isEmpty {
                        result[key] = value
                    }
                }
            }
        }
        return result
    }
}

private enum ThirdPartySourcePlatform: String, CaseIterable, Identifiable {
    case all
    case netease
    case qq
    case kugou

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return glassLocalized("全部平台", "All Platforms")
        case .netease: return glassLocalized("网易云音乐", "NetEase Cloud Music")
        case .qq: return glassLocalized("QQ音乐", "QQ Music")
        case .kugou: return glassLocalized("酷狗音乐", "Kugou Music")
        }
    }

    var code: String? {
        switch self {
        case .all: return nil
        case .netease: return "wy"
        case .qq: return "tx"
        case .kugou: return "kg"
        }
    }

    init(code: String) {
        switch code.lowercased() {
        case "wy", "netease", "cloud":
            self = .netease
        case "tx", "qq", "qqmusic":
            self = .qq
        case "kg", "kugou":
            self = .kugou
        default:
            self = .all
        }
    }
}

private struct SourceEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ThirdPartySourceDraft
    let onSave: (ThirdPartySourceDraft) -> Void

    init(draft: ThirdPartySourceDraft, onSave: @escaping (ThirdPartySourceDraft) -> Void) {
        _draft = State(initialValue: draft)
        self.onSave = onSave
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    editorCard
                }
                .padding(16)
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity)
            }
            .background(GlassBackdrop(frosted: true))
            .navigationTitle(glassLocalized("编辑音源", "Edit Source"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(glassLocalized("保存", "Save")) {
                        onSave(draft)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(glassLocalized("取消", "Cancel")) { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(glassLocalized("音源名称", "Source Name"), text: $draft.name)
                .font(GlassFont.appFont(14))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.045)) }

            TextField(glassLocalized("类型", "Type"), text: $draft.kind)
                .font(GlassFont.appFont(14))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.045)) }

            Picker(glassLocalized("适用平台", "Platform"), selection: $draft.platform) {
                ForEach(ThirdPartySourcePlatform.allCases) { platform in
                    Text(platform.title).tag(platform)
                }
            }
            .pickerStyle(.segmented)

            Picker(glassLocalized("音质", "Quality"), selection: $draft.quality) {
                Text("128k").tag("128k")
                Text("192k").tag("192k")
                Text("320k").tag("320k")
                Text("FLAC").tag("flac")
                Text("FLAC 24-bit").tag("flac24bit")
                Text("Hi-Res").tag("hires")
                Text("Master").tag("master")
            }
            .pickerStyle(.menu)
            .tint(Color.glassAmber)

            if !draft.kind.lowercased().contains("script") {
                TextField(glassLocalized("URL 模板", "URL Template"), text: $draft.template)
                    .font(GlassFont.appFont(14))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.045)) }
            }

            if draft.kind.lowercased().contains("script") || !draft.scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(glassLocalized("脚本内容", "Script Content"))
                        .font(GlassFont.appFont(13, .semibold))
                        .foregroundStyle(Color.glassLabel)
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $draft.scriptText)
                            .frame(minHeight: 180)
                            .padding(8)
                            .background(Color.clear)
                            .modifier(ScrollContentBackgroundHidden())
                        if draft.scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(glassLocalized("粘贴 LX / Baka 风格 JS 音源脚本", "Paste LX / Baka style JS source script"))
                                .font(GlassFont.appFont(12))
                                .foregroundStyle(Color.glassComment.opacity(0.85))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 16)
                        }
                    }
                    .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.045)) }
                }
            }

            if !draft.kind.lowercased().contains("script") {
                TextField(glassLocalized("字段路径", "Value Path"), text: $draft.urlPath)
                    .font(GlassFont.appFont(14))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.045)) }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(glassLocalized("请求头", "Headers"))
                    .font(GlassFont.appFont(13, .semibold))
                    .foregroundStyle(Color.glassLabel)
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $draft.headersText)
                        .frame(minHeight: 140)
                        .padding(8)
                        .background(Color.clear)
                        .modifier(ScrollContentBackgroundHidden())
                    if draft.headersText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(glassLocalized("每行一个 key: value", "One key: value per line"))
                            .font(GlassFont.appFont(12))
                            .foregroundStyle(Color.glassComment.opacity(0.85))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 16)
                    }
                }
                .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.045)) }
            }

            Toggle(isOn: $draft.enabled) {
                Text(glassLocalized("启用", "Enabled"))
                    .font(GlassFont.appFont(14))
                    .foregroundStyle(Color.glassLabel)
            }
            .tint(Color.glassAmber)

        }
        .padding(16)
        .background {
            // 编辑页里有长脚本 TextEditor，实时 Liquid Glass 会随输入 / 滚动掉帧；改用轻量磨砂
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private struct ScrollContentBackgroundHidden: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.scrollContentBackground(.hidden)
        } else {
            content
        }
    }
}

private struct SourceDocumentPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.json, .plainText, .item],
            asCopy: true
        )
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: SourceDocumentPicker
        init(_ parent: SourceDocumentPicker) { self.parent = parent }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            parent.onPick(url)
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.onCancel()
        }
    }
}
