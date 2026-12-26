import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/settings_controller.dart';
import '../../data/api/api_exception.dart';
import '../../data/models/models.dart';
import 'lx_script_runtime.dart';
import 'musicfree_runtime.dart';
import 'plugin_models.dart';
import 'plugin_providers.dart';
import 'plugin_runtime.dart';
import 'plugin_store.dart';
import 'source_import_parser.dart';
import 'unblock_service.dart';

/// 播放来源（设置页：自动 / 官方 / 第三方），持久化键与 iOS `glass.playback.sourceMode` 一致。
enum PlaybackSourceMode {
  auto,
  official,
  thirdParty;

  static PlaybackSourceMode fromStorage(String? raw) {
    switch (raw) {
      case 'official':
        return PlaybackSourceMode.official;
      case 'thirdParty':
        return PlaybackSourceMode.thirdParty;
      default:
        return PlaybackSourceMode.auto;
    }
  }
}

/// 音源管理状态：已导入的音源（按顺序）+ 最近错误 + 播放来源 / 第三方音质设置。
class PluginManagerState {
  const PluginManagerState({
    this.sources = const [],
    this.lastErrors = const {},
    this.sourceMode = PlaybackSourceMode.auto,
    this.thirdPartyQuality = ThirdPartyAudioQuality.kb320,
  });

  final List<PluginSource> sources;

  /// 插件 id → 最近一次错误（管理页展示健康状态）
  final Map<String, String> lastErrors;
  final PlaybackSourceMode sourceMode;
  final ThirdPartyAudioQuality thirdPartyQuality;

  List<PluginSource> get enabledSources =>
      sources.where((source) => source.enabled).toList();

  /// 参与播放地址兜底解析的脚本音源（不含 MusicFree 插件）。
  List<PluginSource> get enabledScriptSources => enabledSources
      .where(
        (source) =>
            source.kind != PluginKind.musicfree && source.isScriptSource,
      )
      .toList();

  List<PluginSource> get enabledMusicFreePlugins => enabledSources
      .where((source) => source.kind == PluginKind.musicfree)
      .toList();

  bool get hasEnabledSources => enabledSources.isNotEmpty;

  PluginSource? sourceById(String? id) {
    if (id == null) return null;
    for (final source in sources) {
      if (source.id == id) return source;
    }
    return null;
  }

  PluginManagerState copyWith({
    List<PluginSource>? sources,
    Map<String, String>? lastErrors,
    PlaybackSourceMode? sourceMode,
    ThirdPartyAudioQuality? thirdPartyQuality,
  }) {
    return PluginManagerState(
      sources: sources ?? this.sources,
      lastErrors: lastErrors ?? this.lastErrors,
      sourceMode: sourceMode ?? this.sourceMode,
      thirdPartyQuality: thirdPartyQuality ?? this.thirdPartyQuality,
    );
  }
}

/// 第三方音源 / MusicFree 插件管理器（iOS `UnblockSourceStore` + `MusicFreePluginManager` +
/// `LXScriptSourceRunner` 的合体）：运行时按插件缓存，卡死的运行时会被丢弃并在下次调用时重建。
class PluginManager extends AsyncNotifier<PluginManagerState>
    implements LxScriptResolver {
  /// QuickJS 原生库仅随 Android 打包；其它平台 / 单元测试环境不加载脚本。
  static bool get jsRuntimeAvailable => Platform.isAndroid;

  static const sourceModeKey = 'glass.playback.sourceMode';

  /// 运行时缓存跨 ProviderContainer 共享（main() 的 bootstrap 容器与 App 容器各有一份
  /// PluginManager 状态，但脚本宿主 / isolate 只应存在一份）。
  static final Map<String, PluginRuntime> _hosts = {};
  static final Map<String, MusicFreeRuntime> _musicFree = {};
  static final Map<String, LxScriptRuntime> _lx = {};
  static final Map<String, String> _runtimeKeys = {};
  static PluginStore? _store;
  static Future<void>? _builtInInstall;

  @override
  Future<PluginManagerState> build() async {
    // 播放（bootstrap 容器）与界面（App 容器）各有一个管理器实例，常驻避免被回收后重新读盘。
    ref.keepAlive();
    final prefs = ref.watch(sharedPreferencesProvider);
    final directory = await ref.watch(appSupportDirectoryProvider);
    final store = PluginStore(supportDirectory: directory, prefs: prefs);
    _store = store;
    // 内置脚本安装加静态锁：bootstrap / App 两个容器可能同时首次构建
    final previous = _builtInInstall;
    final completer = Completer<void>();
    _builtInInstall = completer.future;
    if (previous != null) {
      try {
        await previous;
      } catch (_) {
        // 忽略上一轮失败
      }
    }
    var sources = <PluginSource>[];
    try {
      // 读取必须放在锁内：两个容器若各自在锁外读到旧文件，后写入的一方会把内置音源覆盖掉
      // （首次安装后「设置里已启用 2 个」而音源列表为空就是这个竞争）。
      sources = await store.load();
      sources = await store.installBuiltIns(sources, loadAsset: _loadAsset);
      await store.save(sources);
    } finally {
      completer.complete();
    }
    return PluginManagerState(
      sources: sources,
      sourceMode: PlaybackSourceMode.fromStorage(
        prefs.getString(sourceModeKey),
      ),
      thirdPartyQuality: ThirdPartyAudioQuality.current(
        prefs.getString(ThirdPartyAudioQuality.storageKey),
      ),
    );
  }

  PluginManagerState get current => state.value ?? const PluginManagerState();

  static Future<String?> _loadAsset(String path) async {
    try {
      return await rootBundle.loadString(path);
    } catch (_) {
      return null;
    }
  }

  // MARK: - 设置

  Future<void> setSourceMode(PlaybackSourceMode mode) async {
    _emit(current.copyWith(sourceMode: mode));
    await ref
        .read(sharedPreferencesProvider)
        .setString(sourceModeKey, mode.name);
  }

  Future<void> setThirdPartyQuality(ThirdPartyAudioQuality quality) async {
    _emit(current.copyWith(thirdPartyQuality: quality));
    await ref
        .read(sharedPreferencesProvider)
        .setString(ThirdPartyAudioQuality.storageKey, quality.rawValue);
  }

  // MARK: - 导入 / 列表管理

  /// 粘贴文本导入（脚本 / JSON / MusicFree 订阅清单），返回导入数量。
  Future<int> importText(String text, {String? fallbackName}) async {
    final sources = await SourceImportParser.parseOrFetchSubscription(
      text,
      fallbackName: fallbackName ?? '粘贴导入',
      dio: ref.read(pluginDioProvider),
    );
    return _finishImport(sources);
  }

  /// 订阅 / 脚本 URL 导入，返回导入数量。
  Future<int> importUrl(String url) async {
    final sources = await SourceImportParser.fetch(
      url,
      dio: ref.read(pluginDioProvider),
    );
    return _finishImport(sources);
  }

  /// 本地文件导入，返回导入数量。
  Future<int> importFile(String path) async {
    final file = File(path);
    final text = await file.readAsString();
    final name = file.uri.pathSegments.isEmpty
        ? null
        : file.uri.pathSegments.last;
    final fallbackName = name == null
        ? null
        : (name.lastIndexOf('.') > 0
              ? name.substring(0, name.lastIndexOf('.'))
              : name);
    final sources = await SourceImportParser.parseOrFetchSubscription(
      text,
      fallbackName: fallbackName,
      baseUrl: file.uri,
      dio: ref.read(pluginDioProvider),
    );
    return _finishImport(sources);
  }

  /// 与 iOS `finishImport` 一致：导入的音源一律分配新 id，再 upsert 进列表。
  Future<int> _finishImport(List<PluginSource> sources) async {
    if (sources.isEmpty) {
      throw const SourceImportException(SourceImportErrorKind.noValidSource);
    }
    final normalized = sources
        .map((source) => source.copyWith(id: newPluginId(), builtIn: false))
        .toList();
    await _mutate((existing) => PluginStore.upsertAll(existing, normalized));
    return normalized.length;
  }

  Future<void> setEnabled(String id, bool enabled) async {
    await _mutate(
      (existing) => [
        for (final source in existing)
          if (source.id == id) source.copyWith(enabled: enabled) else source,
      ],
    );
    if (!enabled) invalidate(id);
  }

  /// 上下移动（iOS `moveSource(id:by:)`）。
  Future<void> move(String id, int offset) => _mutate((existing) {
    final index = existing.indexWhere((source) => source.id == id);
    if (index < 0) return existing;
    final target = (index + offset).clamp(0, existing.length - 1);
    if (target == index) return existing;
    final reordered = List<PluginSource>.from(existing);
    final item = reordered.removeAt(index);
    reordered.insert(target, item);
    return reordered;
  });

  Future<void> reorder(String id, int newIndex) => _mutate((existing) {
    final index = existing.indexWhere((source) => source.id == id);
    if (index < 0) return existing;
    final target = newIndex.clamp(0, existing.length - 1);
    if (target == index) return existing;
    final reordered = List<PluginSource>.from(existing);
    final item = reordered.removeAt(index);
    reordered.insert(target, item);
    return reordered;
  });

  /// 替换 / 新增单个音源（编辑后保存）。
  Future<void> upsert(PluginSource source) =>
      _mutate((existing) => PluginStore.upsertAll(existing, [source]));

  Future<bool> remove(String id) async {
    invalidate(id);
    var removed = false;
    await _mutate((existing) {
      final next = existing.where((source) => source.id != id).toList();
      removed = next.length != existing.length;
      return next;
    });
    return removed;
  }

  /// 按 `sourceUrl` / `@update_url` 重新拉取脚本，保留 id / 启用状态 / 顺序。
  Future<PluginSource> updateSource(PluginSource source) async {
    final url = source.sourceUrl ?? source.updateUrl;
    if (url == null || url.trim().isEmpty) {
      throw const SourceImportException(
        SourceImportErrorKind.invalidURL,
        '该音源没有更新地址',
      );
    }
    final parsed = await SourceImportParser.fetch(
      url,
      dio: ref.read(pluginDioProvider),
    );
    PluginSource? replacement;
    for (final candidate in parsed) {
      if (candidate.kind == source.kind) {
        replacement = candidate;
        break;
      }
    }
    replacement ??= parsed.first;
    final updated = replacement.copyWith(
      id: source.id,
      name: source.builtIn ? source.name : replacement.name,
      enabled: source.enabled,
      builtIn: source.builtIn,
      sourceUrl: url,
      headers: {...replacement.headers, 'pluginUrl': url},
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    invalidate(source.id);
    await upsert(updated);
    return updated;
  }

  /// 管理页「测试」：MusicFree 插件执行一次搜索；脚本音源只验证能否加载。返回 null 表示成功。
  Future<String?> test(PluginSource source) async {
    if (source.kind != PluginKind.musicfree) {
      if (!source.isScriptSource) return '接口音源无需测试';
      if (!jsRuntimeAvailable) return '当前平台不支持脚本音源';
      try {
        await lxRuntimeFor(source);
        return null;
      } on PluginException catch (error) {
        _recordError(source.id, error.message);
        return error.message;
      }
    }
    try {
      final runtime = await musicFreeRuntimeFor(source);
      await runtime.test();
      return null;
    } on PluginException catch (error) {
      _recordError(source.id, error.message);
      return error.message;
    }
  }

  Future<void> _mutate(
    List<PluginSource> Function(List<PluginSource>) mutate,
  ) async {
    final next = mutate(List<PluginSource>.from(current.sources));
    _emit(current.copyWith(sources: next));
    await _store?.save(next);
  }

  void _emit(PluginManagerState next) {
    if (!ref.mounted) return;
    state = AsyncData(next);
  }

  void _recordError(String pluginID, String? message) {
    if (!ref.mounted) return;
    final errors = Map<String, String>.from(current.lastErrors);
    if (message == null) {
      errors.remove(pluginID);
    } else {
      errors[pluginID] = message;
    }
    _emit(current.copyWith(lastErrors: errors));
  }

  // MARK: - 运行时

  void _checkRuntime() {
    if (!jsRuntimeAvailable) {
      throw const PluginException(PluginErrorKind.unavailable, '当前平台不支持脚本音源');
    }
  }

  static String _runtimeKey(PluginSource source) =>
      '${source.id}|${stableHash(source.script ?? '')}';

  /// 丢弃某个插件的运行时（更新 / 关闭 / 卡死后重建）。
  void invalidate(String pluginID) {
    for (final key
        in _runtimeKeys.keys
            .where((key) => key.startsWith('$pluginID|'))
            .toList()) {
      _releaseHost(key);
    }
  }

  void _releaseHost(String key) {
    _runtimeKeys.remove(key);
    _musicFree.remove(key);
    _lx.remove(key);
    final host = _hosts.remove(key);
    unawaited(host?.dispose());
  }

  Future<PluginRuntime> _hostFor(PluginSource source) async {
    _checkRuntime();
    final script = (source.script ?? '').trim();
    if (script.isEmpty) {
      throw const PluginException(PluginErrorKind.unavailable, '插件脚本为空');
    }
    final key = _runtimeKey(source);
    // 脚本变了（更新 / 重新导入）→ 释放旧宿主
    for (final existing
        in _runtimeKeys.keys
            .where((k) => k.startsWith('${source.id}|') && k != key)
            .toList()) {
      _releaseHost(existing);
    }
    var host = _hosts[key];
    if (host != null && (host.isStuck || host.isDead)) {
      _releaseHost(key);
      host = null;
    }
    if (host == null) {
      final modules = await ref.read(jsBuiltinModulesProvider.future);
      final appVersion = await ref.read(appVersionProvider);
      host = PluginRuntime(
        id: source.id,
        kind: source.kind,
        script: script,
        meta: PluginRuntimeMeta(
          name: source.name,
          version: source.version ?? source.headers['version'] ?? '',
          appVersion: appVersion,
        ),
        builtinModules: modules,
        onLog: (level, message) {
          if (level == 'error' || level == 'warn') {
            _recordError(source.id, message);
          }
        },
      );
      _hosts[key] = host;
      _runtimeKeys[key] = source.id;
    }
    return host;
  }

  Future<MusicFreeRuntime> musicFreeRuntimeFor(PluginSource source) async {
    final key = _runtimeKey(source);
    final cached = _musicFree[key];
    if (cached != null && !cached.isStuck) return cached;
    final host = await _hostFor(source);
    try {
      await host.ready;
      final created = MusicFreeRuntime(source: source, host: host);
      await created.load();
      _musicFree[key] = created;
      _recordError(source.id, null);
      return created;
    } on PluginException catch (error) {
      _recordError(source.id, error.message);
      rethrow;
    }
  }

  Future<LxScriptRuntime> lxRuntimeFor(PluginSource source) async {
    final key = _runtimeKey(source);
    final cached = _lx[key];
    if (cached != null && !cached.isStuck) return cached;
    final host = await _hostFor(source);
    try {
      await host.ready;
    } on PluginException {
      _releaseHost(key);
      rethrow;
    }
    final created = LxScriptRuntime(source: source, host: host);
    _lx[key] = created;
    return created;
  }

  /// App 退出 / 测试清理时释放全部脚本宿主。
  static void disposeAllRuntimes() {
    for (final key in _hosts.keys.toList()) {
      final host = _hosts.remove(key);
      _musicFree.remove(key);
      _lx.remove(key);
      _runtimeKeys.remove(key);
      unawaited(host?.dispose());
    }
  }

  // MARK: - 搜索

  /// 并发搜索所有已启用的 MusicFree 插件，结果按插件顺序排列。
  Future<List<MusicFreeSearchResult>> searchAll(
    String query, {
    int page = 1,
    String type = 'music',
  }) async {
    final plugins = current.enabledMusicFreePlugins;
    final trimmed = query.trim();
    if (trimmed.isEmpty || plugins.isEmpty) return const [];
    if (!jsRuntimeAvailable) {
      return [
        for (final plugin in plugins)
          MusicFreeSearchResult(
            plugin: plugin,
            songs: const [],
            isEnd: true,
            error: '当前平台不支持脚本音源',
          ),
      ];
    }
    final results = await Future.wait(
      plugins.map((plugin) async {
        try {
          final runtime = await musicFreeRuntimeFor(plugin);
          final pageResult = await runtime.search(trimmed, page, type: type);
          final songs = pageResult.items
              .map((item) => songFromPluginItem(item, plugin))
              .whereType<Song>()
              .toList();
          return MusicFreeSearchResult(
            plugin: plugin,
            songs: songs,
            isEnd: pageResult.isEnd,
          );
        } on PluginException catch (error) {
          _recordError(plugin.id, error.message);
          return MusicFreeSearchResult(
            plugin: plugin,
            songs: const [],
            isEnd: true,
            error: error.message,
          );
        }
      }),
    );
    return results;
  }

  /// 单个插件搜索（搜索页按音源分栏）。
  Future<MusicFreeSearchResult> search(
    PluginSource plugin,
    String query, {
    int page = 1,
    String type = 'music',
  }) async {
    try {
      final runtime = await musicFreeRuntimeFor(plugin);
      final pageResult = await runtime.search(query.trim(), page, type: type);
      final songs = pageResult.items
          .map((item) => songFromPluginItem(item, plugin))
          .whereType<Song>()
          .toList();
      return MusicFreeSearchResult(
        plugin: plugin,
        songs: songs,
        isEnd: pageResult.isEnd,
      );
    } on PluginException catch (error) {
      _recordError(plugin.id, error.message);
      return MusicFreeSearchResult(
        plugin: plugin,
        songs: const [],
        isEnd: true,
        error: error.message,
      );
    }
  }

  // MARK: - 播放地址 / 歌词

  /// MusicFree 插件歌曲的播放地址（含可选 headers / UA）；高音质拿不到时回落 standard。
  Future<ResolvedAudioWithHeaders?> mediaSource(
    Song song,
    AudioQuality quality,
  ) async {
    if (song.source != SongSource.plugin) return null;
    final plugin = current.sourceById(song.pluginID);
    if (plugin == null || !plugin.enabled) return null;
    final item = pluginItemOf(song);
    if (item == null) return null;
    try {
      final runtime = await musicFreeRuntimeFor(plugin);
      final key = musicFreeQualityKey(quality);
      Map<String, dynamic>? source = await runtime.mediaSource(item, key);
      if (jsonTextOrNull(source?['url']) == null && key != 'standard') {
        source = await runtime.mediaSource(item, 'standard');
      }
      final url = jsonTextOrNull(source?['url']);
      if (url == null) return null;
      final rawHeaders = source?['headers'];
      final headers = <String, String>{};
      if (rawHeaders is Map) {
        rawHeaders.forEach((key, value) {
          if (value != null) headers['$key'] = '$value';
        });
      }
      final ua = jsonTextOrNull(source?['userAgent']);
      if (ua != null) headers['User-Agent'] = ua;
      return ResolvedAudioWithHeaders(
        url: url,
        song: song,
        quality: quality,
        headers: headers,
        sourceName: runtime.platform.isEmpty ? plugin.name : runtime.platform,
      );
    } on PluginException catch (error) {
      _recordError(plugin.id, error.message);
      return null;
    }
  }

  /// MusicFree 插件歌曲歌词（`rawLrc` + `translation`）。
  Future<LyricData> lyric(Song song) async {
    if (song.source != SongSource.plugin) return const LyricData();
    final plugin = current.sourceById(song.pluginID);
    if (plugin == null || !plugin.enabled) return const LyricData();
    final item = pluginItemOf(song);
    if (item == null) return const LyricData();
    try {
      final runtime = await musicFreeRuntimeFor(plugin);
      final raw = await runtime.lyric(item);
      if (raw == null) return const LyricData();
      return LyricData(
        lrc: jsonTextOrNull(raw['rawLrc'] ?? raw['lyric']),
        translationLrc: jsonTextOrNull(raw['translation'] ?? raw['tlyric']),
      );
    } on PluginException catch (error) {
      _recordError(plugin.id, error.message);
      return const LyricData();
    }
  }

  // MARK: - 兜底解析

  UnblockService _unblockService() => UnblockService(
    dio: ref.read(pluginDioProvider),
    prefs: ref.read(sharedPreferencesProvider),
    scriptResolver: this,
    log: (message) => _log(message),
  );

  static void _log(String message) {
    // 预留：接入诊断日志查看器（P2）。不打印 Cookie / 密钥。
    assert(() {
      // ignore: avoid_print
      print('[plugin] $message');
      return true;
    }());
  }

  /// 官方地址不可用时，按歌曲 id 用脚本 / 接口音源解析播放地址（iOS `UnblockService.resolve`）。
  Future<UnblockResolved?> unblock(
    Song song,
    ThirdPartyAudioQuality quality, {
    Set<String> excludedHosts = const {},
  }) async {
    final sources = current.sources;
    if (!sources.any((source) => source.enabled)) return null;
    return _unblockService().resolve(
      sources: sources,
      name: song.name,
      artists: song.artists,
      neteaseID: song.source == SongSource.kugou ? 0 : song.id,
      songSource: song.source,
      qqMid: song.qqMid,
      qqMediaMid: song.qqMediaMid,
      kugouID: song.kugouHash ?? song.kugouAlbumAudioId,
      quality: quality,
      excludedHosts: excludedHosts,
    );
  }

  @override
  Future<UnblockResolved?> resolveWithScript(
    PluginSource source, {
    required SongSource songSource,
    required String songID,
    String? qqMid,
    String? qqMediaMid,
    String? kugouID,
    required String name,
    required String artists,
    required String quality,
    Set<String> excludedHosts = const {},
  }) async {
    if (!jsRuntimeAvailable) return null;
    try {
      final runtime = await lxRuntimeFor(source);
      return await const LxScriptSourceRunner().resolve(
        runtime,
        songSource: songSource,
        songID: songID,
        qqMid: qqMid,
        qqMediaMid: qqMediaMid,
        kugouID: kugouID,
        name: name,
        artists: artists,
        quality: quality,
        excludedHosts: excludedHosts,
      );
    } on PluginException catch (error) {
      if (error.kind == PluginErrorKind.timeout) {
        invalidate(source.id);
      }
      _recordError(source.id, error.message);
      return null;
    }
  }

  /// 官方地址不可用 / VIP 受限时：先用已启用的脚本 / 接口音源按 id 解析；
  /// 未命中再按 歌名+歌手 在 MusicFree 插件里匹配同名歌曲（iOS `matchNetEaseSong` 的匹配 / 评分规则），
  /// 返回可播放的插件歌曲地址。
  Future<ResolvedAudioWithHeaders?> resolvePlayable(
    Song song,
    AudioQuality quality, {
    Set<String> excludedHosts = const {},
  }) async {
    final thirdParty = current.thirdPartyQuality;
    final resolved = await unblock(
      song,
      thirdParty,
      excludedHosts: excludedHosts,
    );
    if (resolved != null) {
      return ResolvedAudioWithHeaders(
        url: resolved.url.toString(),
        song: song,
        quality: quality,
        headers: resolved.headers,
        sourceName: resolved.source,
      );
    }
    if (song.source != SongSource.plugin) {
      final matched = await searchMatchedSong(song);
      if (matched != null) {
        final audio = await mediaSource(matched, quality);
        if (audio != null) return audio;
      }
    }
    return null;
  }

  /// 在已启用的 MusicFree 插件里按 歌名+歌手 匹配同名歌曲；找不到可靠匹配时返回 null（宁可不播也不播错）。
  Future<Song?> searchMatchedSong(Song song, {bool strict = false}) async {
    final keyword = [
      song.name,
      song.artists,
    ].where((e) => e.isNotEmpty).join(' ');
    if (keyword.trim().isEmpty) return null;
    final results = await searchAll(keyword);
    final candidates = <Song>[];
    for (final result in results) {
      candidates.addAll(result.songs);
    }
    if (candidates.isEmpty) return null;
    return matchPluginSong(
      candidates,
      name: song.name,
      artists: song.artists,
      durationSeconds: song.duration,
      strict: strict,
    );
  }

  /// 当前已启用音源的可用音质（去重保序；为空时返回全部）。
  List<ThirdPartyAudioQuality> availableThirdPartyQualities() {
    final options = <ThirdPartyAudioQuality>[];
    for (final source in current.enabledSources) {
      for (final quality in UnblockService.supportedQualities(source)) {
        if (!options.contains(quality)) options.add(quality);
      }
    }
    return options.isEmpty ? ThirdPartyAudioQuality.values : options;
  }

  /// 供 ApiException 场景判断是否需要走兜底。
  bool get externalSourcesEnabled => current.hasEnabledSources;
}

/// 按 歌名+歌手 匹配插件搜索结果（移植 iOS `PlayerManager.matchNetEaseSong`）。
///
/// 优先：歌手匹配 + 时长接近（兼容 Jay Chou 别名）；严格模式找不到原唱直接放弃，绝不返回翻唱；
/// 其次：仅时长接近（必须足够接近才用，避免张冠李戴）。
Song? matchPluginSong(
  List<Song> results, {
  required String name,
  required String artists,
  required double durationSeconds,
  bool strict = false,
}) {
  if (results.isEmpty) return null;
  final target = durationSeconds;
  final loweredArtists = artists.toLowerCase();
  final artistTokens = loweredArtists
      .split(RegExp(r'[ /&]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  final normalizedName = normalizeSongTitle(name);
  bool artistMatches(Song song) {
    final songArtists = song.artists.toLowerCase();
    return artistTokens.any((token) => songArtists.contains(token)) ||
        (songArtists.contains('周杰伦') && loweredArtists.contains('jay chou'));
  }

  if (target > 0) {
    for (final song in results) {
      final durationOk = (song.duration - target).abs() < 12;
      if (durationOk && artistMatches(song)) return song;
    }
    if (strict) return null;
    Song? nearest;
    for (final song in results) {
      if (nearest == null ||
          (song.duration - target).abs() < (nearest.duration - target).abs()) {
        nearest = song;
      }
    }
    if (nearest != null && (nearest.duration - target).abs() < 20) {
      return nearest;
    }
    return null;
  }

  // 原曲时长未知：要求标题一致且歌手匹配
  for (final song in results) {
    if (normalizeSongTitle(song.name) == normalizedName &&
        artistMatches(song)) {
      return song;
    }
  }
  if (strict) return null;
  for (final song in results) {
    if (artistMatches(song) &&
        song.name.toLowerCase().contains(name.toLowerCase())) {
      return song;
    }
  }
  return null;
}

String normalizeSongTitle(String title) => title
    .toLowerCase()
    .replaceAll(RegExp(r"""[\s()（）\[\]【】\-_·・,，.。!！?？'"`]+"""), '')
    .replaceAll(RegExp(r'(live|伴奏|remix|cover|翻唱|dj版|片段)$'), '');

/// 把第三方解析结果转成可交给播放器的音频源描述。
ResolvedAudioWithHeaders toResolvedAudio(
  UnblockResolved resolved,
  Song song,
  AudioQuality quality,
) => ResolvedAudioWithHeaders(
  url: resolved.url.toString(),
  song: song,
  quality: quality,
  headers: resolved.headers,
  sourceName: resolved.source,
);

/// 插件错误 → 可读的 API 异常（给播放器展示）。
ApiException pluginErrorToApiException(
  PluginException error, {
  String? songName,
}) {
  final prefix = songName == null ? '' : '《$songName》';
  return ApiException('$prefix${error.message}');
}
