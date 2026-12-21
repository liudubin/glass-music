import SwiftUI

/// 液态玻璃风格的设置开关：开 = 强调色轨道 + 圆钮（带对勾）；关 = 半透明灰轨道 + 灰叉。
/// 默认中性色（primary）——不用琥珀；用户设置了自定义强调色时跟随自定义色。
struct GlassSwitchToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        GlassSwitchBody(configuration: configuration)
    }
}

private struct GlassSwitchBody: View {
    let configuration: ToggleStyleConfiguration
    @ObservedObject private var theme = ThemeStore.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// 开启态的轨道颜色：有自定义强调色用自定义色，否则中性 primary
    private var onTrackColors: [Color] {
        if let custom = theme.customAccent {
            return [custom, custom.opacity(0.72)]
        }
        return [Color.primary.opacity(0.86), Color.primary.opacity(0.72)]
    }

    var body: some View {
        HStack(spacing: 12) {
            configuration.label
            Spacer(minLength: 0)
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                    configuration.isOn.toggle()
                }
                GlassHaptics.select()
            } label: {
                switchBody(isOn: configuration.isOn)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(configuration.isOn ? [.isSelected] : [])
        }
    }

    private func switchBody(isOn: Bool) -> some View {
        let trackWidth: CGFloat = 54
        let trackHeight: CGFloat = 32
        let knob: CGFloat = 28
        return ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule(style: .continuous)
                .fill(
                    isOn
                    ? AnyShapeStyle(
                        LinearGradient(
                            colors: onTrackColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    : AnyShapeStyle(Color.glassComment.opacity(reduceTransparency ? 0.35 : 0.24))
                )
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(.white.opacity(isOn ? 0.30 : 0.14), lineWidth: 0.6)
                }
                .overlay {
                    // 开启时轨道上的柔光
                    if isOn && !reduceTransparency {
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [.white.opacity(0.28), .clear],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                            .padding(2)
                    }
                }
            Circle()
                // 中性配色：圆钮用系统背景色（浅色模式白钮 / 深色模式黑钮），与 primary 轨道形成对比
                .fill(Color(uiColor: .systemBackground))
                .frame(width: knob, height: knob)
                .overlay {
                    Image(systemName: isOn ? "checkmark" : "xmark")
                        .font(.system(size: 10.5, weight: .heavy))
                        .foregroundStyle(isOn ? Color.primary : Color.glassComment.opacity(0.5))
                }
                .shadow(color: .black.opacity(0.20), radius: 2.5, y: 1.5)
                .padding(2)
        }
        .frame(width: trackWidth, height: trackHeight)
        .contentShape(Capsule())
        .shadow(color: isOn ? Color.black.opacity(0.18) : .clear, radius: 6, y: 2)
        .animation(.spring(response: 0.3, dampingFraction: 0.78), value: isOn)
    }
}

extension ToggleStyle where Self == GlassSwitchToggleStyle {
    static var glassSwitch: GlassSwitchToggleStyle { GlassSwitchToggleStyle() }
}
