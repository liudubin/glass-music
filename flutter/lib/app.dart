import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/settings/settings_controller.dart';
import 'core/theme/glass_theme.dart';
import 'features/settings/update_dialog.dart';
import 'l10n/gen/app_localizations.dart';
import 'router/glass_router.dart';
import 'services/update/update_service.dart';

class GlassApp extends ConsumerStatefulWidget {
  const GlassApp({super.key});

  @override
  ConsumerState<GlassApp> createState() => _GlassAppState();
}

class _GlassAppState extends ConsumerState<GlassApp>
    with WidgetsBindingObserver {
  final UpdateService _updateService = UpdateService();
  final Set<String> _prompted = {};
  Timer? _timer;
  bool _checking = false;
  DateTime? _lastCheck;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!kDebugMode) {
      _timer = Timer(const Duration(milliseconds: 700), _autoCheck);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || kDebugMode) return;
    final last = _lastCheck;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 5)) {
      return;
    }
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 1), _autoCheck);
  }

  Future<void> _autoCheck() async {
    if (_checking || !mounted) return;
    _checking = true;
    _lastCheck = DateTime.now();
    try {
      final result = await _updateService.check();
      if (!mounted) return;
      final update = result.update;
      if (update == null) return;
      final key = '${update.version}+${update.build}';
      if (_prompted.contains(key)) return;
      _prompted.add(key);
      final navigatorContext = glassRootNavigatorKey.currentContext;
      if (navigatorContext != null && navigatorContext.mounted) {
        await showUpdateDialog(navigatorContext, update, _updateService);
      }
    } catch (_) {
      // 自动检查静默失败；用户可在设置中手动检查。
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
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
