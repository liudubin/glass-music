import 'package:material_ui/material_ui.dart';

import '../../core/navigation/glass_tab.dart';
import '../../l10n/gen/app_localizations.dart';

/// P0 占位页：保留独立 AppBar，后续阶段按标签逐个替换为真实页面。
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({super.key, required this.tab});

  final GlassTab tab;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tab.label(l10n))),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                tab.selectedIcon,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                tab.placeholder(l10n),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.mvpWip,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
