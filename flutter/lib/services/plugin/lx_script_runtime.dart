import 'dart:convert';

import '../../data/models/models.dart';
import 'js_bootstrap.dart';
import 'plugin_models.dart';
import 'plugin_runtime.dart';

/// LX 脚本运行时：脚本已由宿主求值完成，这里只负责调用 `musicUrl` 解析入口
/// （对应 iOS `GlassLXScriptRuntime.invokeRequest`）。
class LxScriptRuntime {
  LxScriptRuntime({required this.source, required this.host});

  final PluginSource source;
  final PluginRuntime host;

  bool get isStuck => host.isStuck || host.isDead;

  /// 调用脚本解析播放地址；脚本拒绝 / 无入口时返回 null（错误记录在 [lastError]）。
  Future<dynamic> invokeRequest(
    Map<String, dynamic> payload, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    try {
      return await host.callJson(
        lxInvokeRequestJs.replaceFirst('__PAYLOAD__', jsonEncode(payload)),
        timeout: timeout,
      );
    } on PluginException catch (error) {
      if (error.kind == PluginErrorKind.timeout) rethrow;
      host.onLog?.call('debug', '${source.name}：${error.message}');
      return null;
    }
  }
}

/// 平台代码（iOS `providerCode`）：wy / tx / kg。
String providerCodeFor(SongSource source) {
  switch (source) {
    case SongSource.netease:
      return 'wy';
    case SongSource.qq:
      return 'tx';
    case SongSource.kugou:
      return 'kg';
    case SongSource.plugin:
      return '';
  }
}

/// LX / 脚本音源解析（移植自 iOS `LXScriptSourceRunner`）。
class LxScriptSourceRunner {
  const LxScriptSourceRunner();

  Future<UnblockResolved?> resolve(
    LxScriptRuntime runtime, {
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
    final payload = <String, dynamic>{
      'action': 'musicUrl',
      'source': providerCodeFor(songSource),
      'info': {
        'type': quality,
        'musicInfo': musicInfoPayload(
          songSource: songSource,
          songID: songID,
          qqMid: qqMid,
          qqMediaMid: qqMediaMid,
          kugouID: kugouID,
          name: name,
          artists: artists,
        ),
      },
    };
    final raw = await runtime.invokeRequest(payload);
    if (raw == null) return null;
    final urlString = extractUrlString(raw);
    if (urlString == null) return null;
    final url = Uri.tryParse(urlString);
    if (url == null || url.host.isEmpty) return null;
    if (excludedHosts.contains(url.host.toLowerCase())) return null;
    return UnblockResolved(
      url: url,
      source: runtime.source.name,
      quality:
          ThirdPartyAudioQuality.fromSourceValue(quality) ??
          ThirdPartyAudioQuality.kb320,
    );
  }

  /// 与 iOS 完全一致的 musicInfo 载荷（各种字段别名铺平，供不同脚本取用）。
  Map<String, dynamic> musicInfoPayload({
    required SongSource songSource,
    required String songID,
    String? qqMid,
    String? qqMediaMid,
    String? kugouID,
    required String name,
    required String artists,
  }) {
    final qqSongMid = (qqMid ?? '').trim();
    final qqSongMediaMid = (qqMediaMid ?? '').trim();
    final primaryID = (songSource == SongSource.qq ? qqSongMid : '');
    final primary = primaryID.isEmpty ? songID : primaryID;
    final resolvedHash =
        (songSource == SongSource.kugou ? (kugouID ?? '') : '').isEmpty
        ? songID
        : kugouID!;
    final artistList = artists
        .split(RegExp(r'[/&,]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return {
      'id': songID,
      'songId': songID,
      'musicId': primary,
      'musicrid': songID,
      'mid': primary,
      'songmid': primary,
      'mediaId': qqSongMediaMid.isEmpty ? primary : qqSongMediaMid,
      'media_mid': qqSongMediaMid.isEmpty ? primary : qqSongMediaMid,
      'mediaMid': qqSongMediaMid.isEmpty ? primary : qqSongMediaMid,
      'strMediaMid': qqSongMediaMid.isEmpty ? primary : qqSongMediaMid,
      'copyrightId': songID,
      'contentId': songID,
      'hash': resolvedHash,
      'rid': songID,
      'name': name,
      'songName': name,
      'singer': artists,
      'artist': artists,
      'artists': artistList,
      'source': providerCodeFor(songSource),
      'album': '',
      'albumName': '',
      'albumId': '',
      'albumAudioId': '',
      'interval': '',
      '_types': <String, dynamic>{},
      'meta': <String, dynamic>{},
    };
  }
}

/// 从脚本返回值里提取播放地址（字符串 / 数组 / 字典多路径，递归只进可能的载荷容器）。
String? extractUrlString(dynamic raw) {
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('//')) return 'https:$trimmed';
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      try {
        return extractUrlString(jsonDecode(trimmed));
      } catch (_) {
        return null;
      }
    }
    return null;
  }
  if (raw is List) {
    for (final item in raw) {
      final url = extractUrlString(item);
      if (url != null) return url;
    }
    return null;
  }
  if (raw is Map) {
    const paths = [
      'musicUrl',
      'musicurl',
      'music',
      'url',
      'play_url',
      'playUrl',
      'src',
      'audioUrl',
      'audio_url',
      'link',
      'purl',
      'data.url',
      'data.musicUrl',
      'data.musicurl',
      'data.music',
      'data.play_url',
      'data.playUrl',
      'data.src',
      'data.audioUrl',
      'data.audio_url',
      'data.link',
      'result.url',
      'result.musicUrl',
      'result.musicurl',
      'result.music',
      'result.play_url',
      'result.playUrl',
      'result.src',
      'result.audioUrl',
      'result.link',
    ];
    for (final path in paths) {
      final url = extractUrlString(valueAtPath(raw, path));
      if (url != null) return url;
    }
    // 有些音源返回带平台专属 key 的包装；只递归可能的载荷容器，避免误取封面地址。
    for (final key in [
      'data',
      'result',
      'response',
      'body',
      'payload',
      'musicInfo',
    ]) {
      final url = extractUrlString(raw[key]);
      if (url != null) return url;
    }
  }
  return null;
}

dynamic valueAtPath(dynamic object, String path) {
  dynamic current = object;
  for (final key in path.split('.')) {
    if (current is Map && current.containsKey(key)) {
      current = current[key];
    } else {
      return null;
    }
  }
  return current;
}
