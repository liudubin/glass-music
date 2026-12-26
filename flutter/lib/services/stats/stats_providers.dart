import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/settings_controller.dart';
import '../../data/api/api_providers.dart';
import 'online_stats_reporter.dart';

/// 全局唯一的上报器。
///
/// `isEnabled` 每次心跳时读取设置，关闭后 tick 直接返回。
/// Debug 构建默认不上报（避免开发机 / 模拟器污染统计），需要联调时用
/// `--dart-define=GLASS_STATS_DEBUG=true` 运行即可。
final onlineStatsReporterProvider = Provider<OnlineStatsReporter>((ref) {
  const debugOverride = bool.fromEnvironment('GLASS_STATS_DEBUG');
  final reporter = OnlineStatsReporter(
    prefs: ref.watch(sharedPreferencesProvider),
    dio: ref.watch(dioProvider),
    isEnabled: () =>
        (kReleaseMode || debugOverride) &&
        ref.read(settingsProvider).usageStatsEnabled,
  );
  ref.onDispose(reporter.stop);
  return reporter;
});
