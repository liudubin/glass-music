import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings/color_hex.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';

/// 个性化子页面共用的分组卡片：12.5pt 分组标题 + 24pt 圆角玻璃卡
/// （与设置页 `_SettingsGroup`、iOS `SettingsGroupCard` 同一观感）。
class PersonalizationGroup extends StatelessWidget {
  const PersonalizationGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(left: 10, bottom: 8),
            child: Text(
              title!,
              style: GlassFont.of(
                context,
                12.5,
                GlassFontWeight.semibold,
                color: tokens.secondary,
                letterSpacing: 0,
              ),
            ),
          ),
        GlassPane(
          borderRadius: BorderRadius.circular(GlassRadius.card),
          blurSigma: 14,
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(children: children),
        ),
      ],
    );
  }
}

/// 行分隔线（左缩进 60、右 14，与设置页一致）。
class PersonalizationDivider extends StatelessWidget {
  const PersonalizationDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 60, right: 14),
      child: Container(
        height: 0.7,
        color: context.glass.secondary.withValues(alpha: 0.14),
      ),
    );
  }
}

/// 操作行：左侧强调色图标 + 15pt 半粗标题 / 11pt 副标题 + 可选尾注 / 箭头。
class PersonalizationRow extends StatelessWidget {
  const PersonalizationRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final foreground = destructive ? tokens.danger : null;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: GlassPressable(
        scale: 0.985,
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                child: Center(
                  child: Icon(
                    icon,
                    size: 18,
                    color: destructive ? tokens.danger : tokens.accent,
                    weight: 500,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GlassFont.of(
                        context,
                        15,
                        GlassFontWeight.semibold,
                        color: foreground,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: GlassFont.of(
                          context,
                          11,
                          GlassFontWeight.regular,
                          color: tokens.secondary,
                          letterSpacing: 0,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (trailingText != null && trailingText!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.label.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    trailingText!,
                    style: GlassFont.of(
                      context,
                      11.5,
                      GlassFontWeight.medium,
                      color: tokens.secondary,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ?trailing,
              if (onTap != null && trailing == null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: tokens.secondary.withValues(alpha: 0.7),
                  weight: 600,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 开关行。
class PersonalizationToggleRow extends StatelessWidget {
  const PersonalizationToggleRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Center(
              child: Icon(icon, size: 18, color: tokens.accent, weight: 500),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GlassFont.of(
                    context,
                    15,
                    GlassFontWeight.semibold,
                    letterSpacing: -0.2,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      11,
                      GlassFontWeight.regular,
                      color: tokens.secondary,
                      letterSpacing: 0,
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          GlassSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// 十六进制颜色输入（`#RRGGBB` / `RRGGBB`）+ 应用按钮。
///
/// 解析复用 [parseGlassHexColor]（与 iOS `UIColor(hex:)` 等价）；非法输入不会提交，
/// 输入框描边变红提示。
class HexColorField extends StatefulWidget {
  const HexColorField({
    super.key,
    required this.initialHex,
    required this.onApply,
    required this.applyLabel,
    this.hintText = '#RRGGBB',
  });

  final int? initialHex;
  final ValueChanged<int> onApply;
  final String applyLabel;
  final String hintText;

  @override
  State<HexColorField> createState() => _HexColorFieldState();
}

class _HexColorFieldState extends State<HexColorField> {
  late final TextEditingController _controller = TextEditingController(
    text: _textFor(widget.initialHex),
  );
  final FocusNode _focus = FocusNode();
  bool _invalid = false;

  static String _textFor(int? value) =>
      value == null ? '' : '#${formatGlassHexColor(value)}';

  @override
  void didUpdateWidget(covariant HexColorField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialHex != widget.initialHex && !_focus.hasFocus) {
      _controller.text = _textFor(widget.initialHex);
      _invalid = false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _apply() {
    final parsed = parseGlassHexColor(_controller.text);
    if (parsed == null) {
      setState(() => _invalid = true);
      return;
    }
    setState(() => _invalid = false);
    _controller.text = '#${formatGlassHexColor(parsed)}';
    widget.onApply(parsed);
    _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Row(
      children: [
        Expanded(
          child: GlassPane(
            borderRadius: BorderRadius.circular(14),
            blurSigma: 10,
            shadows: const [],
            stroke: _invalid ? tokens.danger : null,
            strokeWidth: _invalid ? 1 : 0.6,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              height: 42,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                cursorColor: tokens.accent,
                style: GlassFont.of(
                  context,
                  14.5,
                  GlassFontWeight.medium,
                  letterSpacing: 0.4,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[#0-9a-fA-F]')),
                  LengthLimitingTextInputFormatter(7),
                ],
                onChanged: (_) {
                  if (_invalid) setState(() => _invalid = false);
                },
                onSubmitted: (_) => _apply(),
                decoration: InputDecoration(
                  hintText: widget.hintText,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  hintStyle: GlassFont.of(
                    context,
                    14.5,
                    GlassFontWeight.regular,
                    color: tokens.secondary,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        GlassButton(title: widget.applyLabel, onPressed: _apply),
      ],
    );
  }
}

/// 圆形颜色色块（预设背景 / 强调色选择）。
class ColorSwatchDot extends StatelessWidget {
  const ColorSwatchDot({
    super.key,
    required this.color,
    required this.selected,
    required this.onTap,
    this.size = 34,
    this.semanticLabel,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      child: GlassPressable(
        scale: 0.92,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(
              color: selected
                  ? tokens.label
                  : tokens.label.withValues(alpha: 0.12),
              width: selected ? 2.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.10),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: selected
              ? Icon(
                  Icons.check_rounded,
                  size: size * 0.5,
                  color:
                      ThemeData.estimateBrightnessForColor(color) ==
                          Brightness.dark
                      ? Colors.white
                      : Colors.black,
                  weight: 800,
                )
              : null,
        ),
      ),
    );
  }
}
