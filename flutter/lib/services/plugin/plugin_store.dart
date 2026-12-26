import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'plugin_models.dart';
import 'source_import_parser.dart';

/// 音源 / 插件持久化：JSON 文件保存在应用支持目录，字段与 iOS `glass.unblock.presets` 一致。
class PluginStore {
  PluginStore({required this.supportDirectory, required this.prefs});

  /// 应用支持目录下的文件名。
  static const fileName = 'third_party_sources.json';

  static const builtInLinglanId = 'glass.builtin.linglan.lx.v9';
  static const builtInLinglanInstalledKey =
      'glass.builtin.linglan.lx.installed';
  static const builtInLinglanAsset = 'assets/js/linglan-lx.js';
  static const builtInLinglanName = '聆澜音源';

  static const builtInChangqingId = 'glass.builtin.changqing.svip.v1';
  static const builtInChangqingInstalledKey =
      'glass.builtin.changqing.svip.installed';
  static const builtInChangqingAsset = 'assets/js/changqing-svip.js';
  static const builtInChangqingName = '长青SVIP音源';

  /// 旧版本的内置预设全部丢弃，只保留用户导入的配置（与 iOS 相同的 id 列表）。
  static const Set<String> removedBuiltInSourceIds = {
    'glass.preset.shiqianjiang.lx.v7',
    'glass.preset.shiqianjiang.cr.v7',
    'glass.preset.shiqianjiang.qt.v7',
    'glass.preset.legacy.guoyue.qq.v1',
    'glass.preset.legacy.guoyue.netease.v1',
    'glass.preset.cerumusic.free.v1',
    'glass.preset.quandouyao.free.v1',
    'glass.special.cr.v1',
  };

  final Directory supportDirectory;
  final SharedPreferences prefs;

  File get file =>
      File('${supportDirectory.path}${Platform.pathSeparator}$fileName');

  Future<List<PluginSource>> load() async {
    try {
      final raw = await file.readAsString();
      final sources = PluginSource.listFromJson(raw);
      final seen = <String>{};
      return sources.where((source) {
        if (removedBuiltInSourceIds.contains(source.id)) return false;
        return seen.add(source.id);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> save(List<PluginSource> sources) async {
    try {
      await supportDirectory.create(recursive: true);
      await file.writeAsString(
        jsonEncode({'version': 1, 'sources': PluginSource.listToJson(sources)}),
        flush: true,
      );
    } catch (_) {
      // 持久化失败不影响内存状态
    }
  }

  /// 把随 App 内置的 LX 音源脚本装入音源列表（仅首次安装，用户删除后不会反复出现）。
  Future<List<PluginSource>> installBuiltIns(
    List<PluginSource> current, {
    required Future<String?> Function(String assetPath) loadAsset,
  }) async {
    var sources = List<PluginSource>.from(current);
    // 列表被清空或文件丢失时（安装标记仍在），重新安装内置音源做自愈。
    final heal = sources.isEmpty;
    sources = await _installBuiltIn(
      sources,
      force: heal,
      sourceId: builtInLinglanId,
      installedKey: builtInLinglanInstalledKey,
      assetPath: builtInLinglanAsset,
      fallbackName: builtInLinglanName,
      fallbackHeaders: const {},
      loadAsset: loadAsset,
    );
    sources = await _installBuiltIn(
      sources,
      force: sources.isEmpty,
      sourceId: builtInChangqingId,
      installedKey: builtInChangqingInstalledKey,
      assetPath: builtInChangqingAsset,
      fallbackName: builtInChangqingName,
      fallbackHeaders: const {'version': '1.2.0'},
      loadAsset: loadAsset,
    );
    return sources;
  }

  Future<List<PluginSource>> _installBuiltIn(
    List<PluginSource> sources, {
    bool force = false,
    required String sourceId,
    required String installedKey,
    required String assetPath,
    required String fallbackName,
    required Map<String, String> fallbackHeaders,
    required Future<String?> Function(String assetPath) loadAsset,
  }) async {
    if (!force && (prefs.getBool(installedKey) ?? false)) return sources;
    final text = (await loadAsset(assetPath))?.trim() ?? '';
    if (text.isEmpty) return sources;
    // 已经手动导入过同一份脚本时不重复添加
    if (sources.any((source) => source.id == sourceId) ||
        sources.any((source) => (source.script ?? '').trim() == text)) {
      await prefs.setBool(installedKey, true);
      return sources;
    }
    PluginSource source;
    final parsed = _tryParse(text, fallbackName);
    if (parsed != null) {
      source = parsed.copyWith(id: sourceId, enabled: true, builtIn: true);
    } else {
      source = PluginSource.create(
        id: sourceId,
        name: fallbackName,
        kind: PluginKind.script,
        rawKind: 'script',
        headers: fallbackHeaders,
        quality: '320k',
        script: text,
        enabled: true,
        builtIn: true,
      );
    }
    if (!sources.any((item) => item.id == sourceId)) {
      sources = [...sources, source];
    }
    await prefs.setBool(installedKey, true);
    return sources;
  }

  static PluginSource? _tryParse(String text, String fallbackName) {
    try {
      final parsed = SourceImportParser.parse(text, fallbackName: fallbackName);
      return parsed.isEmpty ? null : parsed.first;
    } catch (_) {
      return null;
    }
  }

  /// 按顺序合并（id 相同则覆盖），对应 iOS `addSources` / `upsert`。
  static List<PluginSource> upsertAll(
    List<PluginSource> existing,
    List<PluginSource> additions,
  ) {
    var merged = List<PluginSource>.from(existing);
    for (final source in additions) {
      final index = merged.indexWhere((item) => item.id == source.id);
      if (index >= 0) {
        merged[index] = source;
      } else {
        merged = [...merged, source];
      }
    }
    return merged;
  }
}
