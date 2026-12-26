/// 第三方音源 / 插件相关的 Provider 集合（UI 层直接 watch 这些）。
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/models/models.dart';
import 'js_bootstrap.dart';
import 'plugin_manager.dart';
import 'plugin_models.dart';
import 'plugin_runtime.dart';

/// 脚本桥接与订阅下载共用的 Dio（8s 连接 / 12s 读取，同 iOS）。
final pluginDioProvider = Provider<Dio>(
  (ref) => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      sendTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 12),
      followRedirects: true,
      validateStatus: (status) =>
          status != null && status >= 200 && status < 300,
    ),
  ),
);

/// 应用支持目录（插件 JSON、下载索引都放在这里）；测试可 override。
final appSupportDirectoryProvider = Provider<Future<Directory>>(
  (ref) => getApplicationSupportDirectory(),
);

/// 应用文档目录（下载文件）；测试可 override。
final appDocumentsDirectoryProvider = Provider<Future<Directory>>(
  (ref) => getApplicationDocumentsDirectory(),
);

/// 应用版本号（LX `lx.version` / `currentScriptInfo`）。
final appVersionProvider = Provider<Future<String>>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    return info.version.isEmpty ? '1.0.0' : info.version;
  } catch (_) {
    return '1.0.0';
  }
});

/// MusicFree 插件 `require()` 可用的内置 JS 库源码（assets/js/modules，均为 MIT）。
final jsBuiltinModulesProvider = FutureProvider<Map<String, String>>((
  ref,
) async {
  final modules = <String, String>{};
  for (final module in kJsBuiltinModules) {
    final path = 'assets/js/modules/${module.name}.min.js';
    try {
      final source = await rootBundle.loadString(path);
      if (source.trim().isNotEmpty) modules[module.name] = source;
    } catch (_) {
      // 资源缺失时跳过，require 该模块会报“不支持的模块”
    }
  }
  return modules;
});

/// 已导入的音源列表 + 运行时（import / list / toggle / reorder / search / resolve / lyric / unblock）。
final pluginManagerProvider =
    AsyncNotifierProvider<PluginManager, PluginManagerState>(PluginManager.new);

/// 插件歌曲歌词（MusicFree getLyric）。UI 可直接 `ref.watch(pluginLyricProvider(song).future)`。
final pluginLyricProvider = FutureProvider.autoDispose.family<LyricData, Song>(
  (ref, song) => ref.read(pluginManagerProvider.notifier).lyric(song),
);

/// 兜底状态摘要（设置页 / 播放页提示用）。
class UnblockStatus {
  const UnblockStatus({
    required this.runtimeAvailable,
    required this.sourceMode,
    required this.hasEnabledSources,
    required this.enabledScriptSources,
    required this.enabledMusicFreePlugins,
    required this.thirdPartyQuality,
    required this.zombieIsolates,
  });

  final bool runtimeAvailable;
  final PlaybackSourceMode sourceMode;
  final bool hasEnabledSources;
  final int enabledScriptSources;
  final int enabledMusicFreePlugins;
  final ThirdPartyAudioQuality thirdPartyQuality;
  final int zombieIsolates;

  /// 当前是否允许官方地址失败后走第三方兜底（iOS `enableUnblock`）。
  bool get unblockEnabled =>
      runtimeAvailable &&
      hasEnabledSources &&
      sourceMode != PlaybackSourceMode.official;

  /// 播放来源 = 第三方时优先走第三方（iOS `preferThirdParty`）。
  bool get preferThirdParty =>
      unblockEnabled && sourceMode == PlaybackSourceMode.thirdParty;
}

final unblockStatusProvider = Provider<UnblockStatus>((ref) {
  final state =
      ref.watch(pluginManagerProvider).value ?? const PluginManagerState();
  return UnblockStatus(
    runtimeAvailable: PluginManager.jsRuntimeAvailable,
    sourceMode: state.sourceMode,
    hasEnabledSources: state.hasEnabledSources,
    enabledScriptSources: state.enabledScriptSources.length,
    enabledMusicFreePlugins: state.enabledMusicFreePlugins.length,
    thirdPartyQuality: state.thirdPartyQuality,
    zombieIsolates: PluginRuntime.zombieIsolateCount,
  );
});
