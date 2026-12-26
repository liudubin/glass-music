import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings/accent_label.dart';
import '../../core/settings/color_hex.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/glass_theme.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import 'personalization_widgets.dart';

/// 自定义强调色：预设色盘（9 套 + 圣诞）+ 十六进制输入 + 恢复预设。
///
/// 对应 iOS 设置页「主题色 / 自定义强调色」区域（`ProfileView.themeModePanelContent`）。
class CustomAccentPage extends ConsumerWidget {
  const CustomAccentPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final tokens = context.glass;
    final custom = settings.customAccent;
    final currentLabel = custom != null
        ? '#${formatGlassHexColor(custom)}'
        : glassAccentLabel(l10n, settings.accent);
    final preview = custom != null
        ? Color(opaqueColorValue(custom))
        : settings.accent.highlight;
    return GlassPageScaffold(
      title: l10n.customAccent,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          PersonalizationGroup(
            title: l10n.accentColor,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    for (final accent in GlassAccent.values)
                      _PresetAccentDot(
                        accent: accent,
                        label: glassAccentLabel(l10n, accent),
                        selected: custom == null && settings.accent == accent,
                        onTap: () => controller.selectPresetAccent(accent),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          PersonalizationGroup(
            title: l10n.customAccent,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [
                                preview,
                                preview.withValues(alpha: 0.65),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            currentLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GlassFont.of(
                              context,
                              14,
                              GlassFontWeight.semibold,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      custom == null
                          ? glassAccentLabel(l10n, settings.accent)
                          : l10n.customAccent,
                      style: GlassFont.of(
                        context,
                        11.5,
                        GlassFontWeight.regular,
                        color: tokens.secondary,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 12),
                    HexColorField(
                      initialHex: custom,
                      onApply: controller.setCustomAccent,
                      applyLabel: l10n.save,
                    ),
                  ],
                ),
              ),
              const PersonalizationDivider(),
              PersonalizationRow(
                icon: Icons.restart_alt_rounded,
                title: l10n.restoreDefault,
                onTap: custom == null ? null : controller.clearCustomAccent,
                enabled: custom != null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PresetAccentDot extends StatelessWidget {
  const _PresetAccentDot({
    required this.accent,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final GlassAccent accent;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GlassPressable(
        scale: 0.94,
        onTap: onTap,
        child: SizedBox(
          width: 48,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: accent.gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border.all(
                    color: selected ? tokens.label : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: selected
                    ? Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: Colors.white,
                        weight: 800,
                      )
                    : null,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GlassFont.of(
                  context,
                  10,
                  GlassFontWeight.medium,
                  color: selected ? tokens.label : tokens.secondary,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
