import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/glass_tab.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../core/widgets/glass_sticker.dart';
import '../../l10n/gen/app_localizations.dart';
import 'personalization_widgets.dart';

/// 底部标签排序：上移 / 下移按钮调整 4 个标签顺序，可恢复默认。
///
/// 对应 iOS `TabOrderSheet`（拖动排序）；Android 用上下按钮（需求指定 `moveUp` / `moveDown`）。
class TabOrderPage extends ConsumerWidget {
  const TabOrderPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final tokens = context.glass;
    final order = GlassTab.orderedFrom(settings.tabOrder);
    final isDefault =
        order.length == GlassTab.defaultOrder.length &&
        List.generate(
          order.length,
          (index) => order[index] == GlassTab.defaultOrder[index],
        ).every((same) => same);
    return GlassPageScaffold(
      title: l10n.tabOrder,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
            child: Text(
              l10n.tabOrderHint,
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.regular,
                color: tokens.secondary,
                letterSpacing: 0,
                height: 1.35,
              ),
            ),
          ),
          PersonalizationGroup(
            children: [
              for (var i = 0; i < order.length; i++) ...[
                if (i > 0) const PersonalizationDivider(),
                _TabOrderRow(
                  tab: order[i],
                  label: order[i].label(l10n),
                  canMoveUp: i > 0,
                  canMoveDown: i < order.length - 1,
                  onMoveUp: () => controller.moveTabUp(order[i]),
                  onMoveDown: () => controller.moveTabDown(order[i]),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          PersonalizationGroup(
            children: [
              PersonalizationRow(
                icon: Icons.restart_alt_rounded,
                title: l10n.resetTabOrder,
                enabled: !isDefault,
                onTap: controller.resetTabOrder,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TabOrderRow extends StatelessWidget {
  const _TabOrderRow({
    required this.tab,
    required this.label,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  final GlassTab tab;
  final String label;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: Row(
        children: [
          GlassSticker(
            slot: tab.slot,
            size: 26,
            fallback: tab.icon,
            fallbackSize: 18,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GlassFont.of(
                context,
                15,
                GlassFontWeight.semibold,
                letterSpacing: -0.2,
              ),
            ),
          ),
          _MoveButton(
            icon: Icons.arrow_upward_rounded,
            tooltip: l10n.moveUp,
            enabled: canMoveUp,
            onTap: onMoveUp,
          ),
          const SizedBox(width: 2),
          _MoveButton(
            icon: Icons.arrow_downward_rounded,
            tooltip: l10n.moveDown,
            enabled: canMoveDown,
            onTap: onMoveDown,
          ),
          const SizedBox(width: 2),
          SizedBox(
            width: 26,
            child: Icon(
              Icons.drag_handle_rounded,
              size: 16,
              color: tokens.secondary.withValues(alpha: 0.45),
            ),
          ),
        ],
      ),
    );
  }
}

class _MoveButton extends StatelessWidget {
  const _MoveButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.3,
      child: GlassIconButton(
        icon: icon,
        size: 34,
        iconSize: 17,
        tooltip: tooltip,
        onPressed: enabled ? onTap : null,
      ),
    );
  }
}
