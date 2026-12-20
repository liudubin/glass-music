import SwiftUI

enum SettingsChevron {
    case right, down, up, none
}

/// 设置页顶栏：左侧玻璃圆形返回键 + 居中标题
struct SettingsTopBar: View {
    @AppStorage(GlassFont.scaleKey) private var rowFontScale = 1.0
    let title: String
    let onBack: () -> Void

    var body: some View {
        let _ = rowFontScale
        ZStack {
            Text(LocalizedStringKey(title))
                .font(GlassFont.appFont(20, .bold))
                .foregroundStyle(Color.glassLabel)
            HStack {
                Button {
                    GlassSlideBackTransition.perform { onBack() }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.glassLabel)
                        .frame(width: 44, height: 44)
                        .background {
                            GlassPane(shape: Circle())
                        }
                }
                .buttonStyle(GlassPressButtonStyle(scale: 0.92))
                .accessibilityIdentifier("settings-back")
                Spacer()
            }
        }
        .frame(height: 48)
        .padding(.top, 4)
    }
}

/// 搜索设置输入框
struct SettingsSearchField: View {
    @AppStorage(GlassFont.scaleKey) private var rowFontScale = 1.0
    @Binding var text: String

    var body: some View {
        let _ = rowFontScale
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.glassLabel.opacity(0.75))
            TextField(LocalizedStringKey("搜索设置"), text: $text)
                .font(GlassFont.appFont(15))
                .foregroundStyle(Color.glassLabel)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.glassComment)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .background { GlassPane(shape: Capsule()) }
    }
}

/// 设置分组卡片：上方小标题 + 玻璃圆角卡片
struct SettingsGroupCard<Content: View>: View {
    @AppStorage(GlassFont.scaleKey) private var rowFontScale = 1.0
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        let _ = rowFontScale
        VStack(alignment: .leading, spacing: 8) {
            Text(LocalizedStringKey(title))
                .font(GlassFont.appFont(13, .semibold))
                .foregroundStyle(Color.glassComment)
                .padding(.leading, 14)
            VStack(spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity)
            .background {
                GlassPane(shape: RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .glassCardShadow(radius: 9, y: 3)
        }
    }
}

struct SettingsRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.glassComment.opacity(0.14))
            .frame(height: 0.7)
            .padding(.leading, 60)
            .padding(.trailing, 14)
    }
}

/// 可点击 / 展开的设置行
struct SettingsActionRow: View {
    @AppStorage(GlassFont.scaleKey) private var rowFontScale = 1.0
    let icon: String
    let title: String
    var subtitle: String? = nil
    var trailingText: String? = nil
    var chevron: SettingsChevron = .right
    var action: () -> Void = {}

    var body: some View {
        let _ = rowFontScale
        Button(action: action) {
            HStack(spacing: 14) {
                GlassSettingsIcon(icon: icon)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(title))
                        .font(GlassFont.appFont(15, .semibold))
                        .foregroundStyle(Color.glassLabel)
                    if let subtitle, !subtitle.isEmpty {
                        Text(LocalizedStringKey(subtitle))
                            .font(GlassFont.appFont(11))
                            .foregroundStyle(Color.glassComment)
                    }
                }
                Spacer(minLength: 8)
                if let trailingText, !trailingText.isEmpty {
                    Text(LocalizedStringKey(trailingText))
                        .font(GlassFont.appFont(12))
                        .foregroundStyle(Color.glassComment)
                }
                switch chevron {
                case .right:
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.glassComment.opacity(0.7))
                case .down:
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.glassComment.opacity(0.7))
                case .up:
                    Image(systemName: "chevron.up")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.glassComment.opacity(0.7))
                case .none:
                    EmptyView()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassPressButtonStyle(scale: 0.985))
    }
}

/// 带开关的设置行
struct SettingsToggleRow: View {
    @AppStorage(GlassFont.scaleKey) private var rowFontScale = 1.0
    let icon: String
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        let _ = rowFontScale
        HStack(spacing: 14) {
            GlassSettingsIcon(icon: icon)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(title))
                    .font(GlassFont.appFont(15, .semibold))
                    .foregroundStyle(Color.glassLabel)
                if let subtitle, !subtitle.isEmpty {
                    Text(LocalizedStringKey(subtitle))
                        .font(GlassFont.appFont(11))
                        .foregroundStyle(Color.glassComment)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.glassSwitch)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
