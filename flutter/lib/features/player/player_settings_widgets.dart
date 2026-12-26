import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import 'player_prefs.dart';

/// 极少数 iOS 设置文案在 Android ARB 里没有对应 key，用双语内联文案兜底。
String playerBilingual(BuildContext context, String zh, String en) {
  final code = Localizations.maybeLocaleOf(context)?.languageCode ?? 'zh';
  return code == 'en' ? en : zh;
}

/// 播放器设置 / 编辑器使用的玻璃卡片。
class PlayerSettingCard extends StatelessWidget {
  const PlayerSettingCard({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(18),
      blurSigma: 16,
      shadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.12),
          blurRadius: 14,
          offset: const Offset(0, 6),
        ),
      ],
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GlassFont.of(
              context,
              14,
              GlassFontWeight.bold,
              color: tokens.label,
            ),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class PlayerSettingDivider extends StatelessWidget {
  const PlayerSettingDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        height: 0.6,
        color: context.glass.label.withValues(alpha: 0.10),
      ),
    );
  }
}

/// 设置行小标题（如「歌词界面背景」「封面页文字颜色」）。
class PlayerSettingLabel extends StatelessWidget {
  const PlayerSettingLabel(this.text, {super.key, this.caption});

  final String text;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: GlassFont.of(
              context,
              13,
              GlassFontWeight.semibold,
              color: tokens.label,
            ),
          ),
          if (caption != null) ...[
            const SizedBox(height: 2),
            Text(
              caption!,
              style: GlassFont.of(
                context,
                11.5,
                GlassFontWeight.regular,
                color: tokens.secondary,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 开关行：标题 + 可选说明 + [GlassSwitch]。
class PlayerSettingToggle extends StatelessWidget {
  const PlayerSettingToggle({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.caption,
  });

  final String title;
  final String? caption;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GlassFont.of(
                    context,
                    13.5,
                    GlassFontWeight.medium,
                    color: tokens.label,
                  ),
                ),
                if (caption != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    caption!,
                    style: GlassFont.of(
                      context,
                      11.5,
                      GlassFontWeight.regular,
                      color: tokens.secondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          GlassSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// 滑杆行：标题 + 当前值 + [Slider]。
class PlayerSettingSlider extends StatelessWidget {
  const PlayerSettingSlider({
    super.key,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    this.step,
    required this.valueText,
    required this.onChanged,
  });

  final String title;
  final double value;
  final double min;
  final double max;
  final double? step;
  final String valueText;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final divisions = step == null ? null : ((max - min) / step!).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: GlassFont.of(
                    context,
                    13,
                    GlassFontWeight.regular,
                    color: tokens.label,
                  ),
                ),
              ),
              Text(
                valueText,
                style: GlassFont.of(
                  context,
                  12,
                  GlassFontWeight.semibold,
                  color: tokens.accent,
                  monospaced: true,
                ),
              ),
            ],
          ),
          SizedBox(
            height: 32,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: value.clamp(min, max),
                min: min,
                max: max,
                divisions: divisions,
                activeColor: tokens.accent,
                inactiveColor: tokens.label.withValues(alpha: 0.14),
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 选项胶囊行：[options] 为 (存储值, 显示文案)。
class PlayerSettingOptions<T> extends StatelessWidget {
  const PlayerSettingOptions({
    super.key,
    this.title,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.expand = false,
  });

  final String? title;
  final List<({T value, String label})> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final chips = <Widget>[
      for (final option in options)
        GlassPressable(
          scale: 0.96,
          onTap: () => onSelected(option.value),
          child: GlassPane(
            borderRadius: BorderRadius.circular(999),
            fill: option.value == selected
                ? tokens.accent
                : tokens.label.withValues(alpha: 0.07),
            stroke: option.value == selected
                ? Colors.transparent
                : tokens.label.withValues(alpha: 0.10),
            strokeWidth: 0.6,
            shadows: const [],
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              option.label,
              textAlign: TextAlign.center,
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.semibold,
                color: option.value == selected
                    ? Theme.of(context).colorScheme.onPrimary
                    : tokens.label,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) PlayerSettingLabel(title!),
          if (expand)
            Row(
              children: [
                for (var i = 0; i < chips.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(child: chips[i]),
                ],
              ],
            )
          else
            Wrap(spacing: 6, runSpacing: 6, children: chips),
        ],
      ),
    );
  }
}

/// 颜色预设色盘（跟随封面 / 清除 + 一组预设色 + 当前值）。
class PlayerColorSwatches extends StatelessWidget {
  const PlayerColorSwatches({
    super.key,
    required this.selectedHex,
    required this.onChanged,
    this.clearLabel,
    this.colors = playerColorPresets,
  });

  final String selectedHex;
  final ValueChanged<String> onChanged;
  final String? clearLabel;
  final List<PlayerColorChoice> colors;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final selected = selectedHex.toUpperCase();
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (clearLabel != null)
          GlassPressable(
            scale: 0.96,
            onTap: () => onChanged(''),
            child: GlassPane(
              borderRadius: BorderRadius.circular(999),
              fill: selected.isEmpty
                  ? tokens.accent
                  : tokens.label.withValues(alpha: 0.07),
              stroke: Colors.transparent,
              shadows: const [],
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(
                clearLabel!,
                style: GlassFont.of(
                  context,
                  11,
                  GlassFontWeight.semibold,
                  color: selected.isEmpty
                      ? Theme.of(context).colorScheme.onPrimary
                      : tokens.label,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
        for (final choice in colors)
          Tooltip(
            message: choice.hex,
            child: GlassPressable(
              scale: 0.9,
              onTap: () => onChanged(choice.hex),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: choice.color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected == choice.hex.toUpperCase()
                        ? tokens.accent
                        : Colors.white.withValues(alpha: 0.28),
                    width: selected == choice.hex.toUpperCase() ? 3 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 4,
                      offset: const Offset(0, 1.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 小号强调色文字按钮（恢复默认 / 重置等）。
class PlayerSettingActionButton extends StatelessWidget {
  const PlayerSettingActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.expanded = false,
    this.icon,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool expanded;
  final IconData? icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final color = destructive ? tokens.danger : tokens.accent;
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 15, color: color, weight: 600),
          const SizedBox(width: 6),
        ],
        Text(
          label,
          style: GlassFont.of(
            context,
            12.5,
            GlassFontWeight.semibold,
            color: color,
            letterSpacing: 0,
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: GlassPressable(
        scale: 0.97,
        onTap: onTap,
        child: GlassPane(
          borderRadius: BorderRadius.circular(999),
          fill: color.withValues(alpha: 0.12),
          stroke: Colors.transparent,
          shadows: const [],
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: expanded
              ? SizedBox(width: double.infinity, child: child)
              : child,
        ),
      ),
    );
  }
}
