import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/logging/app_logger.dart';
import 'core/settings/settings_controller.dart';
import 'data/accounts/account_repository.dart';
import 'data/api/api_providers.dart';
import 'data/library/library_store.dart';
import 'services/playback/playback_providers.dart';
import 'services/playback/playback_service.dart';
import 'services/stats/stats_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 日志：把框架 / 平台未捕获错误写入应用日志，供「设置 → 日志」查看与导出。
  installGlobalErrorHandlers();
  AppLog.i('app', 'Glass Music 启动');
  final prefs = await SharedPreferences.getInstance();

  // AudioService.init 需要先有播放器实例，而播放器回调又需要 App 的 ProviderContainer。
  // 先用一个 bootstrap 容器装载 API 客户端与账号，再创建 handler，最后用同一个
  // API 实例组装真正供 UI 使用的容器。
  final bootstrap = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  try {
    await bootstrap.read(accountRepositoryProvider.future);
  } catch (_) {
    // 账号读取失败不影响启动；用户仍可重新登录。
  }
  final resolver = bootstrap.read(audioUrlResolverProvider);
  final netEaseApi = bootstrap.read(netEaseApiProvider);
  final qqApi = bootstrap.read(qqMusicApiProvider);
  final kugouApi = bootstrap.read(kugouMusicApiProvider);

  late final ProviderContainer appContainer;
  final handler = await AudioService.init(
    builder: () => GlassAudioHandler(
      resolver: resolver.resolve,
      prefs: prefs,
      onListening: (seconds) {
        // 匿名听歌时长统计：随下一次心跳上报（可在设置中关闭）
        appContainer.read(onlineStatsReporterProvider).addListening(seconds);
        return appContainer
            .read(libraryProvider.notifier)
            .addListeningSeconds(seconds);
      },
      onPlayed: (song) =>
          appContainer.read(libraryProvider.notifier).recordPlayed(song),
    ),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.liudubin.glassmusic.channel.audio',
      androidNotificationChannelName: 'Glass Music',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );

  appContainer = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      netEaseApiProvider.overrideWithValue(netEaseApi),
      qqMusicApiProvider.overrideWithValue(qqApi),
      kugouMusicApiProvider.overrideWithValue(kugouApi),
      audioHandlerProvider.overrideWithValue(handler),
    ],
  );

  // 匿名在线 / 听歌时长上报：播放状态决定「后台播放也算活跃」，启动即开始心跳
  final statsReporter = appContainer.read(onlineStatsReporterProvider);
  handler.playbackState.listen(
    (state) => statsReporter.setPlaying(state.playing),
  );
  statsReporter.start();

  runApp(
    UncontrolledProviderScope(container: appContainer, child: const GlassApp()),
  );

  // Android 13+ 需要运行时通知权限，否则后台播放通知 / 锁屏媒体控制可能不显示。
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(Permission.notification.request());
  });
}
