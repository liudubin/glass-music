import 'dart:convert';

import '../../data/models/models.dart';
import 'js_bootstrap.dart';
import 'plugin_models.dart';
import 'plugin_runtime.dart';

/// MusicFree 插件搜索结果（对应 iOS `MusicFreePluginManager.SearchResult`）。
class MusicFreeSearchResult {
  const MusicFreeSearchResult({
    required this.plugin,
    required this.songs,
    required this.isEnd,
    this.error,
  });

  final PluginSource plugin;
  final List<Song> songs;
  final bool isEnd;
  final String? error;

  String get id => plugin.id;
}

/// MusicFree 插件运行时（移植自 iOS `MusicFreePluginRuntime`）。
///
/// 以上游 MusicFree 的 Function 编译方式加载插件源码，方法调用统一走 Promise → JSON。
class MusicFreeRuntime {
  MusicFreeRuntime({required this.source, required this.host});

  final PluginSource source;
  final PluginRuntime host;

  String platform = '';
  String version = '';
  String srcUrl = '';
  List<String> supportedSearchTypes = const [
    'music',
    'album',
    'artist',
    'playlist',
    'lyric',
  ];
  Set<String> supportedMethods = const {};

  bool get isStuck => host.isStuck || host.isDead;

  /// 读取编译元数据（宿主启动时已完成编译）。
  Future<void> load() async {
    await host.ready;
    final meta = host.readyMeta;
    platform = jsonText(meta['platform']);
    version = jsonText(meta['version']);
    srcUrl = jsonText(meta['srcUrl']);
    final types = meta['supportedSearchType'];
    if (types is List && types.isNotEmpty) {
      supportedSearchTypes = types.map((e) => '$e').toList();
    }
    final methods = meta['methods'];
    if (methods is List) {
      supportedMethods = methods.map((e) => '$e').toSet();
    }
  }

  Map<String, dynamic> _call(
    String method,
    List<Object?> arguments,
    Duration timeout,
  ) {
    final canonical = supportedMethods.contains(method)
        ? method
        : (kMusicFreeDeprecatedNames[method] != null &&
              supportedMethods.contains(kMusicFreeDeprecatedNames[method]))
        ? kMusicFreeDeprecatedNames[method]!
        : null;
    if (canonical == null) {
      throw PluginException(PluginErrorKind.unsupported, method);
    }
    final args = arguments.map((argument) => jsonEncode(argument)).join(', ');
    return {
      'expression': 'globalThis.__musicfree.definition.$canonical($args)',
      'timeout': timeout,
    };
  }

  Future<dynamic> _callJson(
    String method,
    List<Object?> arguments,
    Duration timeout,
  ) {
    final call = _call(method, arguments, timeout);
    return host.callJson(
      call['expression'] as String,
      timeout: call['timeout'] as Duration,
    );
  }

  /// 搜索默认 16 秒：海外接口首包常在 3~10 秒，8 秒会误判超时并丢弃运行时。
  Future<({List<Map<String, dynamic>> items, bool isEnd})> search(
    String query,
    int page, {
    String type = 'music',
    Duration timeout = const Duration(seconds: 16),
  }) async {
    final wireType =
        (type == 'playlist' &&
            !supportedSearchTypes.contains('playlist') &&
            supportedSearchTypes.contains('sheet'))
        ? 'sheet'
        : type;
    final result = await _callJson('search', [query, page, wireType], timeout);
    if (result is! Map || result['data'] is! List) {
      throw const PluginException(PluginErrorKind.script, 'search 返回格式不正确');
    }
    final items = (result['data'] as List)
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    return (items: items, isEnd: jsonBool(result['isEnd'], true));
  }

  Future<Map<String, dynamic>?> mediaSource(
    Map<String, dynamic> item,
    String quality, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final result = await _callJson('getMediaSource', [item, quality], timeout);
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  Future<Map<String, dynamic>?> lyric(
    Map<String, dynamic> item, {
    Duration timeout = PluginRuntime.evaluationTimeoutDefault,
  }) async {
    final result = await _callJson('getLyric', [item], timeout);
    if (result is Map) return Map<String, dynamic>.from(result);
    if (result is String) return {'rawLrc': result};
    return null;
  }

  Future<bool> test() async {
    await search('周杰伦', 1, type: 'music', timeout: const Duration(seconds: 16));
    return true;
  }
}

/// 由 MusicFree 插件返回的 MusicItem 构造歌曲（iOS `Song.init?(pluginItem:pluginID:pluginName:)`）。
Song? songFromPluginItem(Map<String, dynamic> pluginItem, PluginSource plugin) {
  final itemID = pluginItem['id']?.toString() ?? '';
  if (itemID.isEmpty || itemID == '<null>') return null;
  final title = jsonText(pluginItem['title'] ?? pluginItem['name']);
  if (title.isEmpty) return null;
  final String artist;
  final rawArtist = pluginItem['artist'];
  if (rawArtist is List) {
    artist = rawArtist.map((e) => '$e').join(' / ');
  } else {
    artist = jsonText(rawArtist);
  }
  final album = jsonText(pluginItem['album']);
  final artwork = jsonText(pluginItem['artwork'] ?? pluginItem['cover']);
  var duration = jsonDouble(pluginItem['duration']);
  if (duration > 10000) duration /= 1000; // 个别插件给毫秒
  final normalized = Map<String, dynamic>.from(pluginItem);
  final platform = jsonText(plugin.platform);
  normalized['platform'] = platform.isEmpty ? plugin.name : platform;
  return Song(
    id: stableHash('${plugin.id}|$itemID'),
    name: title,
    artists: artist,
    album: album,
    coverUrl: artwork.isEmpty ? null : artwork,
    duration: duration,
    source: SongSource.plugin,
    pluginID: plugin.id,
    pluginItemID: itemID,
    pluginRawJson: jsonEncode(normalized),
  );
}

/// 歌曲携带的插件原始音乐项（调用 getMediaSource / getLyric 时原样回传）。
Map<String, dynamic>? pluginItemOf(Song song) {
  final raw = song.pluginRawJson;
  if (raw == null || raw.isEmpty) return null;
  final decoded = jsonDecodeOrNull(raw);
  return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
}

/// MusicFree 音质键（iOS `mediaSource(for:quality:)`）。
String musicFreeQualityKey(AudioQuality quality) {
  switch (quality) {
    case AudioQuality.standard:
      return 'standard';
    case AudioQuality.higher:
    case AudioQuality.exhigh:
      return 'high';
    case AudioQuality.lossless:
    case AudioQuality.hires:
      return 'super';
  }
}

/// 第三方音质 → MusicFree 音质键。
String musicFreeQualityKeyFromThirdParty(ThirdPartyAudioQuality quality) {
  switch (quality) {
    case ThirdPartyAudioQuality.kb128:
      return 'standard';
    case ThirdPartyAudioQuality.kb320:
      return 'high';
    case ThirdPartyAudioQuality.flac:
    case ThirdPartyAudioQuality.flac24bit:
    case ThirdPartyAudioQuality.hires:
    case ThirdPartyAudioQuality.atmos:
    case ThirdPartyAudioQuality.atmosPlus:
    case ThirdPartyAudioQuality.master:
      return 'super';
  }
}
