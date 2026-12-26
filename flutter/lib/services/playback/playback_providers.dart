import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/settings_controller.dart';
import '../../data/api/api_exception.dart';
import '../../data/api/api_providers.dart';
import '../../data/models/models.dart';
import '../download/download_manager.dart';
import '../equalizer/equalizer_controller.dart';
import '../plugin/plugin_manager.dart';
import '../plugin/plugin_models.dart';
import '../plugin/plugin_providers.dart';
import 'playback_service.dart';

/// 由 main() 在 AudioService.init 后 override。
final audioHandlerProvider = Provider<GlassAudioHandler>(
  (ref) =>
      throw StateError('audioHandlerProvider must be overridden in main()'),
);

final playerStateProvider = StreamProvider<PlaybackSnapshot>((ref) async* {
  final handler = ref.watch(audioHandlerProvider);
  // 首次观察播放状态（App 启动）时把下载 / 均衡器挂到播放器
  ref.watch(playbackServiceHooksProvider);
  yield handler.currentState;
  yield* handler.states;
});

final playerPositionProvider = StreamProvider<PlayerPosition>((ref) async* {
  final handler = ref.watch(audioHandlerProvider);
  yield handler.currentPosition;
  yield* handler.positions;
});

/// 官方音源 + 第三方音源兜底的播放地址解析器（对应 iOS PlayerManager 的解析流程）。
///
/// - 插件歌曲：经 PluginManager 向插件要地址（含 headers / UA）；
/// - 官方歌曲：播放来源 = 第三方时先走第三方；否则官方地址失败（含 VIP / 无版权）后再走第三方兜底；
/// - 任何脚本错误 / isolate 超时都转成 [ApiException]，交给播放器既有的自动跳过逻辑。
class AudioUrlResolver {
  AudioUrlResolver(this._ref);

  final Ref _ref;

  Future<PluginManager> _pluginManager() async {
    final notifier = _ref.read(pluginManagerProvider.notifier);
    await _ref.read(pluginManagerProvider.future);
    return notifier;
  }

  UnblockStatus _unblockStatus() {
    try {
      return _ref.read(unblockStatusProvider);
    } catch (_) {
      return const UnblockStatus(
        runtimeAvailable: false,
        sourceMode: PlaybackSourceMode.official,
        hasEnabledSources: false,
        enabledScriptSources: 0,
        enabledMusicFreePlugins: 0,
        thirdPartyQuality: ThirdPartyAudioQuality.kb320,
        zombieIsolates: 0,
      );
    }
  }

  Future<ResolvedAudio> _official(Song song, AudioQuality quality) {
    switch (song.source) {
      case SongSource.netease:
        return _ref.read(netEaseApiProvider).resolveSongUrl(song, quality);
      case SongSource.qq:
        return _ref.read(qqMusicApiProvider).resolveSongUrl(song, quality);
      case SongSource.kugou:
        return _ref.read(kugouMusicApiProvider).resolveSongUrl(song, quality);
      case SongSource.plugin:
        throw ApiException('第三方音源将在后续版本支持');
    }
  }

  Future<ResolvedAudio> resolve(Song song, AudioQuality quality) async {
    final status = _unblockStatus();
    PluginManager? manager;
    if (status.runtimeAvailable || song.source == SongSource.plugin) {
      try {
        manager = await _pluginManager();
      } catch (_) {
        manager = null;
      }
    }
    if (song.source == SongSource.plugin) {
      if (manager == null) {
        throw ApiException('第三方音源不可用：当前平台不支持脚本插件');
      }
      final resolved = await manager.resolvePlayable(song, quality);
      if (resolved == null) {
        throw ApiException('第三方音源无法解析《${song.name}》（插件未启用 / 脚本错误或超时）');
      }
      return resolved;
    }
    if (manager != null && status.preferThirdParty) {
      final resolved = await manager.resolvePlayable(song, quality);
      if (resolved != null) return resolved;
    }
    try {
      return await _official(song, quality);
    } on ApiException {
      if (manager == null || !status.unblockEnabled) rethrow;
      final resolved = await manager.resolvePlayable(song, quality);
      if (resolved != null) return resolved;
      rethrow;
    } on PluginException catch (error) {
      throw pluginErrorToApiException(error, songName: song.name);
    }
  }
}

final audioUrlResolverProvider = Provider<AudioUrlResolver>(
  (ref) => AudioUrlResolver(ref),
);

/// 播放器服务钩子（在 App 容器里首次构建）：
/// - 已下载歌曲优先离线播放（文件缺失回退网络）；
/// - 均衡器按持久化设置下发到当前播放器。
final playbackServiceHooksProvider = Provider<void>((ref) {
  final handler = ref.watch(audioHandlerProvider);
  handler.localFileResolver = (Song song) async {
    // 本地导入的音乐优先于下载缓存（两者都走离线播放路径）。
    final local = song.localPath;
    if (local != null && local.isNotEmpty) {
      try {
        if (await File(local).exists()) return local;
      } catch (_) {
        // 文件不可用时回退到联网解析
      }
    }
    try {
      final file = await ref
          .read(downloadManagerProvider.notifier)
          .localFileFor(song);
      return file?.path;
    } catch (_) {
      return null;
    }
  };
  // 后台播放开关（`glass.player.backgroundPlayback`，默认 true）：关闭后切到后台立即暂停。
  // Android 没有 iOS 的 AVAudioSession 类别切换，用生命周期监听近似实现。
  AppLifecycleListener? lifecycleListener;
  try {
    lifecycleListener = AppLifecycleListener(
      onStateChange: (state) {
        if (state != AppLifecycleState.paused) return;
        final backgroundPlay =
            ref
                .read(sharedPreferencesProvider)
                .getBool('glass.player.backgroundPlayback') ??
            true;
        if (!backgroundPlay) unawaited(handler.pause());
      },
    );
  } catch (_) {
    // 测试环境可能尚未初始化 WidgetsBinding：忽略后台播放监听即可。
    lifecycleListener = null;
  }
  ref.onDispose(() => lifecycleListener?.dispose());
  ref.watch(equalizerProvider);
});
