import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/glass_tab.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../player/mini_player.dart';

/// 四标签壳：环境背景 + 透明页面 + 悬浮玻璃迷你播放器 / 玻璃 Dock。
class GlassShell extends ConsumerWidget {
  const GlassShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.glass;
    final song = ref.watch(
      playerStateProvider.select((state) => state.asData?.value.currentSong),
    );
    final overlay = tokens.isDark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        extendBody: true,
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            AmbientBackground(coverUrl: song?.coverUrl),
            navigationShell,
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const MiniPlayer(),
                GlassTabBar(navigationShell: navigationShell),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class GlassTabBar extends StatelessWidget {
  const GlassTabBar({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final theme = Theme.of(context);
    return GlassSurface(
      borderRadius: BorderRadius.circular(28),
      blurSigma: 32,
      padding: const EdgeInsets.fromLTRB(7, 6, 7, 5),
      child: Row(
        children: [
          for (var i = 0; i < GlassTab.values.length; i++)
            Expanded(
              child: _GlassTabButton(
                tab: GlassTab.values[i],
                label: GlassTab.values[i].label(l10n),
                selected: navigationShell.currentIndex == i,
                tokens: tokens,
                theme: theme,
                onTap: () => navigationShell.goBranch(
                  i,
                  initialLocation: i == navigationShell.currentIndex,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GlassTabButton extends StatelessWidget {
  const _GlassTabButton({
    required this.tab,
    required this.label,
    required this.selected,
    required this.tokens,
    required this.theme,
    required this.onTap,
  });

  final GlassTab tab;
  final String label;
  final bool selected;
  final GlassThemeColors tokens;
  final ThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: 38,
                  height: 27,
                  decoration: BoxDecoration(
                    color: selected ? tokens.activeTabFill : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected ? tokens.glassBorder : Colors.transparent,
                    ),
                  ),
                  child: Icon(
                    selected ? tab.selectedIcon : tab.icon,
                    size: 19,
                    color: selected ? tokens.ink : tokens.inkSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: selected ? tokens.ink : tokens.inkTertiary,
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
