import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/settings/settings_controller.dart';
import 'core/theme/glass_theme.dart';
import 'l10n/gen/app_localizations.dart';
import 'router/glass_router.dart';

class GlassApp extends ConsumerWidget {
  const GlassApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(glassRouterProvider);
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: GlassTheme.light(settings.accent),
      darkTheme: GlassTheme.dark(settings.accent),
      themeMode: settings.themeMode,
      locale: settings.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
    );
  }
}
