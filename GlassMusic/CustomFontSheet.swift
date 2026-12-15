import SwiftUI

/// 自定义字体管理：导入多个字体、切换、删除、调整字号
struct CustomFontSheet: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage(BeansFont.scaleKey) private var fontScale = 1.0
    @State private var fonts: [FontManager.CustomFontRecord] = FontManager.customFonts
    @State private var activeName: String? = FontManager.installedFontName
    @State private var showImporter = false
    @State private var message: String?

    private let previewText = "示例：液态玻璃里的音乐 Glass Music 123"

    var body: some View {
        BeansNavigationStack {
            ZStack {
                GlassBackdrop(customColor: theme.backgroundSyncAll ? theme.customBackground : nil)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("当前字体")
                                .font(BeansFont.appFont(13, .semibold))
                                .foregroundStyle(Color.beansComment)
                            Text(activeDisplayName)
                                .font(font(activeName, size: 22, weight: .bold))
                                .foregroundStyle(Color.beansLabel)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text(previewText)
                                .font(font(activeName, size: 15))
                                .foregroundStyle(Color.beansComment)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background { BeansGlass(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)) }
                        .beansCardShadow(radius: 8, y: 3)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("已安装字体")
                                .font(BeansFont.appFont(13, .semibold))
                                .foregroundStyle(Color.beansComment)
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
                                    .font(BeansFont.appFont(12))
                                    .foregroundStyle(Color.beansComment)
                                    .padding(.vertical, 6)
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                BeansHaptics.tap()
                                showImporter = true
                            } label: {
                                Label("导入字体文件", systemImage: "plus.circle.fill")
                                    .font(BeansFont.appFont(14, .semibold))
                                    .foregroundStyle(Color.beansLabel)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background { BeansGlass(shape: RoundedRectangle(cornerRadius: 16, style: .continuous)) }
                            }
                            .buttonStyle(GlassPressButtonStyle(scale: 0.96))
                            Button {
                                BeansHaptics.tap()
                                FontManager.clear()
                                refresh()
                                message = "已恢复系统字体"
                                ToastCenter.shared.show("已恢复系统字体")
                            } label: {
                                Label("恢复默认", systemImage: "arrow.counterclockwise")
                                    .font(BeansFont.appFont(14, .semibold))
                                    .foregroundStyle(Color.beansLabel)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background { BeansGlass(shape: RoundedRectangle(cornerRadius: 16, style: .continuous)) }
                            }
                            .buttonStyle(GlassPressButtonStyle(scale: 0.96))
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("字体大小")
                                    .font(BeansFont.appFont(14, .semibold))
                                    .foregroundStyle(Color.beansLabel)
                                Spacer()
                                Text("\(Int(fontScale * 100))%")
                                    .font(BeansFont.appFont(12))
                                    .foregroundStyle(Color.beansComment)
                                    .monospacedDigit()
                            }
                            Slider(value: $fontScale, in: 0.85...1.3, step: 0.05)
                                .tint(Color.beansAmber)
                        }
                        .padding(16)
                        .background { BeansGlass(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)) }

                        if let message {
                            Text(message)
                                .font(BeansFont.appFont(12))
                                .foregroundStyle(Color.beansComment)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 40)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                }
                .beansScrollIndicatorsHidden()
            }
            .navigationTitle("自定义字体")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { BeansSlowTransition.perform { dismiss() } }
                }
            }
        }
        .beansEdgeSwipeDismiss()
        .fullScreenCover(isPresented: $showImporter) {
            FontDocumentPicker { url in
                showImporter = false
                if let name = FontManager.install(from: url) {
                    refresh()
                    message = "已导入：\(name)"
                    ToastCenter.shared.show("字体已应用")
                    BeansHaptics.success()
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
            return .custom(name, size: size * BeansFont.scale)
        }
        return BeansFont.appFont(size, weight)
    }

    private func refresh() {
        fonts = FontManager.customFonts
        activeName = FontManager.installedFontName
        message = nil
    }

    private func fontRow(name: String?, title: String, subtitle: String) -> some View {
        Button {
            BeansHaptics.select()
            FontManager.selectFont(name)
            refresh()
            message = name == nil ? "已切换为系统字体" : "已应用字体：\(title)"
            BeansHaptics.success()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(font(name, size: 16, weight: .semibold))
                        .foregroundStyle(Color.beansLabel)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.beansComment)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if activeName == name {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.beansAmber)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { BeansGlass(shape: RoundedRectangle(cornerRadius: 16, style: .continuous)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
