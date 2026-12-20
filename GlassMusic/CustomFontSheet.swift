import SwiftUI

/// 自定义字体管理：导入多个字体、切换、删除、调整字号
struct CustomFontSheet: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage(GlassFont.scaleKey) private var fontScale = 1.0
    @State private var fonts: [FontManager.CustomFontRecord] = FontManager.customFonts
    @State private var activeName: String? = FontManager.installedFontName
    @State private var showImporter = false
    @State private var message: String?

    private let previewText = "示例：液态玻璃里的音乐 Glass Music 123"

    var body: some View {
        GlassNavigationStack {
            ZStack {
                GlassBackdrop(frosted: true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("当前字体")
                                .font(GlassFont.appFont(13, .semibold))
                                .foregroundStyle(Color.glassComment)
                            Text(activeDisplayName)
                                .font(font(activeName, size: 22, weight: .bold))
                                .foregroundStyle(Color.glassLabel)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text(previewText)
                                .font(font(activeName, size: 15))
                                .foregroundStyle(Color.glassComment)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background { GlassPane(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)) }
                        .glassCardShadow(radius: 8, y: 3)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("已安装字体")
                                .font(GlassFont.appFont(13, .semibold))
                                .foregroundStyle(Color.glassComment)
                            fontRow(name: nil, title: "系统字体", subtitle: "默认字体")
                            ForEach(fonts) { record in
                                fontRow(name: record.postScriptName, title: record.displayName, subtitle: record.postScriptName)
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            FontManager.remove(record)
                                            refresh()
                                            ToastCenter.shared.show("已删除字体")
                                        } label: {
                                            Label("删除字体", systemImage: "trash")
                                        }
                                    }
                            }
                            if fonts.isEmpty {
                                Text("还没有导入字体，点击下方按钮导入 ttf / otf / ttc 字体文件。")
                                    .font(GlassFont.appFont(12))
                                    .foregroundStyle(Color.glassComment)
                                    .padding(.vertical, 6)
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                GlassHaptics.tap()
                                showImporter = true
                            } label: {
                                Label("导入字体文件", systemImage: "plus.circle.fill")
                                    .font(GlassFont.appFont(14, .semibold))
                                    .foregroundStyle(Color.glassLabel)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background { GlassPane(shape: RoundedRectangle(cornerRadius: 16, style: .continuous)) }
                            }
                            .buttonStyle(GlassPressButtonStyle(scale: 0.96))
                            Button {
                                GlassHaptics.tap()
                                FontManager.clear()
                                refresh()
                                message = "已恢复系统字体"
                                ToastCenter.shared.show("已恢复系统字体")
                            } label: {
                                Label("恢复默认", systemImage: "arrow.counterclockwise")
                                    .font(GlassFont.appFont(14, .semibold))
                                    .foregroundStyle(Color.glassLabel)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background { GlassPane(shape: RoundedRectangle(cornerRadius: 16, style: .continuous)) }
                            }
                            .buttonStyle(GlassPressButtonStyle(scale: 0.96))
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("字体大小")
                                    .font(GlassFont.appFont(14, .semibold))
                                    .foregroundStyle(Color.glassLabel)
                                Spacer()
                                Text("\(Int(fontScale * 100))%")
                                    .font(GlassFont.appFont(12))
                                    .foregroundStyle(Color.glassComment)
                                    .monospacedDigit()
                            }
                            Slider(value: $fontScale, in: 0.85...1.3, step: 0.05)
                                .tint(Color.glassAmber)
                        }
                        .padding(16)
                        .background { GlassPane(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)) }

                        if let message {
                            Text(message)
                                .font(GlassFont.appFont(12))
                                .foregroundStyle(Color.glassComment)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 40)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                }
                .glassScrollIndicatorsHidden()
            }
            .navigationTitle("自定义字体")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { GlassSlideBackTransition.perform { dismiss() } }
                }
            }
        }
        .glassEdgeSwipeDismiss()
        .fullScreenCover(isPresented: $showImporter) {
            FontDocumentPicker { url in
                showImporter = false
                if let name = FontManager.install(from: url) {
                    refresh()
                    message = "已导入：\(name)"
                    ToastCenter.shared.show("字体已应用")
                    GlassHaptics.success()
                } else {
                    message = "字体导入失败，请确认是有效的 ttf / otf / ttc 文件"
                    ToastCenter.shared.show("字体导入失败")
                }
            }
            .ignoresSafeArea()
        }
    }

    private var activeDisplayName: String {
        if let activeName {
            return fonts.first(where: { $0.postScriptName == activeName })?.displayName ?? activeName
        }
        return "系统字体"
    }

    private func font(_ name: String?, size: CGFloat, weight: Font.Weight = .regular) -> Font {
        if let name {
            return .custom(name, size: size * GlassFont.scale)
        }
        return GlassFont.appFont(size, weight)
    }

    private func refresh() {
        fonts = FontManager.customFonts
        activeName = FontManager.installedFontName
        message = nil
    }

    private func fontRow(name: String?, title: String, subtitle: String) -> some View {
        Button {
            GlassHaptics.select()
            FontManager.selectFont(name)
            refresh()
            message = name == nil ? "已切换为系统字体" : "已应用字体：\(title)"
            GlassHaptics.success()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(font(name, size: 16, weight: .semibold))
                        .foregroundStyle(Color.glassLabel)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.glassComment)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if activeName == name {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.glassAmber)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassPane(shape: RoundedRectangle(cornerRadius: 16, style: .continuous)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
