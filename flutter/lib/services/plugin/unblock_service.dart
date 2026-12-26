import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/models.dart';
import 'lx_script_runtime.dart';
import 'plugin_models.dart';

/// 脚本音源解析入口（由 PluginManager 实现，持有各脚本的运行时缓存）。
abstract class LxScriptResolver {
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
    Set<String> excludedHosts,
  });
}

/// 识别「能连通但只是试听片段」的音频地址（移植自 iOS `AudioPreviewClipDetector`）。
///
/// 判据：用 Range 请求读响应头里的文件总大小。完整歌曲哪怕 128kbps 也在 1.5MB 以上，
/// 试听片段通常几百 KB。只在「明确很小」时判定为片段；拿不到总大小就不下结论。
enum ClipVerdict { full, previewClip, unknown }

class AudioPreviewClipDetector {
  const AudioPreviewClipDetector(this.dio);

  final Dio dio;

  /// 试听片段的文件大小上限（留足余量）。
  static const int previewClipMaxBytes = 1200000;

  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:80.0) Gecko/20100101 Firefox/80.0';

  Future<ClipVerdict> verdict(
    Uri url, {
    String cookie = '',
    String? referer,
    String userAgent = _userAgent,
  }) async {
    if (url.scheme != 'http' && url.scheme != 'https') {
      return ClipVerdict.unknown;
    }
    try {
      final response = await dio.headUri<void>(
        url,
        options: Options(
          headers: {
            'Range': 'bytes=0-2047',
            'User-Agent': userAgent,
            if (referer != null && referer.isNotEmpty) 'Referer': referer,
            if (cookie.isNotEmpty) 'Cookie': cookie,
          },
          sendTimeout: const Duration(seconds: 3),
          receiveTimeout: const Duration(seconds: 4),
          validateStatus: (status) => status != null,
          followRedirects: true,
        ),
      );
      final status = response.statusCode ?? 0;
      if (status != 200 && status != 206) return ClipVerdict.unknown;
      final total = totalBytes(response.headers, status);
      if (total == null || total <= 0) return ClipVerdict.unknown;
      return total < previewClipMaxBytes
          ? ClipVerdict.previewClip
          : ClipVerdict.full;
    } catch (_) {
      return ClipVerdict.unknown;
    }
  }

  /// 206 响应：Content-Range 末尾 "bytes a-b/total"；200 响应：Content-Length。
  static int? totalBytes(Headers headers, int status) {
    final range = headers.value('content-range');
    if (range != null) {
      final slash = range.lastIndexOf('/');
      if (slash >= 0 && slash + 1 < range.length) {
        final total = range.substring(slash + 1).trim();
        if (total != '*') return int.tryParse(total);
      }
    }
    if (status == 200) {
      final length = headers.value('content-length');
      if (length != null) return int.tryParse(length.trim());
    }
    return null;
  }
}

/// 第三方解锁解析（移植自 iOS `UnblockService`）：并发尝试用户导入且可用于当前平台的音源，
/// 返回第一个可用地址；命中后验证不是试听片段。
class UnblockService {
  UnblockService({
    required this.dio,
    required this.prefs,
    required this.scriptResolver,
    AudioPreviewClipDetector? clipDetector,
    this.log,
  }) : clipDetector = clipDetector ?? AudioPreviewClipDetector(dio);

  final Dio dio;
  final SharedPreferences prefs;
  final LxScriptResolver scriptResolver;
  final AudioPreviewClipDetector clipDetector;
  final void Function(String message)? log;

  static const String preferredKeyIndexKeyPrefix =
      'glass.unblock.preferredKeyIndex.';
  static const Set<String> _metadataKeys = {
    'source',
    'quality',
    'qualities',
    'qualityOptions',
    'qualitys',
    'br',
    'level',
    'apiKey',
    'apiKeys',
    'apiKeyQuery',
  };

  /// 入口：并发尝试已启用的音源（脚本或可用于当前平台的模板源），返回第一个可用地址。
  Future<UnblockResolved?> resolve({
    required List<PluginSource> sources,
    required String name,
    required String artists,
    required int neteaseID,
    SongSource songSource = SongSource.netease,
    String? qqMid,
    String? qqMediaMid,
    String? kugouID,
    ThirdPartyAudioQuality quality = ThirdPartyAudioQuality.kb320,
    Set<String> excludedHosts = const {},
  }) async {
    final hasSongIdentity = name.trim().isNotEmpty || artists.trim().isNotEmpty;
    if (!hasSongIdentity) return null;
    final candidates = sources.where((source) {
      if (!source.enabled) return false;
      // MusicFree 插件是独立音源（搜索 + 播放），不参与播放地址兜底解析
      if (source.kind == PluginKind.musicfree) return false;
      return source.isScriptSource ||
          canUse(
            source,
            songSource: songSource,
            neteaseID: neteaseID,
            qqMid: qqMid,
            kugouID: kugouID,
          );
    }).toList();
    if (candidates.isEmpty) {
      log?.call('没有启用的自定义音源：平台=${songSource.name}');
      return null;
    }
    return resolveSources(
      candidates,
      name: name,
      artists: artists,
      neteaseID: neteaseID,
      songSource: songSource,
      qqMid: qqMid,
      qqMediaMid: qqMediaMid,
      kugouID: kugouID,
      quality: quality,
      excludedHosts: excludedHosts,
    );
  }

  Future<UnblockResolved?> resolveSources(
    List<PluginSource> sources, {
    required String name,
    required String artists,
    required int neteaseID,
    required SongSource songSource,
    String? qqMid,
    String? qqMediaMid,
    String? kugouID,
    required ThirdPartyAudioQuality quality,
    required Set<String> excludedHosts,
  }) async {
    if (sources.isEmpty) return null;
    // 相同配置只保留每个请求指纹的第一个，避免重复请求同一个服务。
    final seen = <String>{};
    final uniqueSources = sources
        .where((source) => seen.add(requestFingerprint(source)))
        .toList();

    // 慢源 / 失效源不要拖住播放：全部候选一起请求，最快命中的播放地址直接返回；
    // 但命中后要验一下是不是试听片段（几十秒），是就当没命中，让其它源有机会返回。
    var cancelled = false;
    final tasks = <Future<UnblockResolved?>>[];
    for (final source in uniqueSources) {
      tasks.add(
        _resolveOne(
          source,
          name: name,
          artists: artists,
          neteaseID: neteaseID,
          songSource: songSource,
          qqMid: qqMid,
          qqMediaMid: qqMediaMid,
          kugouID: kugouID,
          quality: quality,
          excludedHosts: excludedHosts,
          isCancelled: () => cancelled,
        ),
      );
    }
    final completer = Completer<UnblockResolved?>();
    var remaining = tasks.length;
    void settle(UnblockResolved? result) {
      if (completer.isCompleted) return;
      if (result != null) {
        cancelled = true;
        completer.complete(result);
        return;
      }
      remaining -= 1;
      if (remaining == 0) completer.complete(null);
    }

    for (final task in tasks) {
      unawaited(
        task.then(
          settle,
          onError: (Object error) {
            log?.call('第三方音源解析异常：$error');
            settle(null);
          },
        ),
      );
    }
    return completer.future;
  }

  Future<UnblockResolved?> _resolveOne(
    PluginSource source, {
    required String name,
    required String artists,
    required int neteaseID,
    required SongSource songSource,
    String? qqMid,
    String? qqMediaMid,
    String? kugouID,
    required ThirdPartyAudioQuality quality,
    required Set<String> excludedHosts,
    required bool Function() isCancelled,
  }) async {
    UnblockResolved? result;
    if (source.isScriptSource) {
      result = await scriptSourceRequest(
        source,
        name: name,
        artists: artists,
        neteaseID: neteaseID,
        songSource: songSource,
        qqMid: qqMid,
        qqMediaMid: qqMediaMid,
        kugouID: kugouID,
        preferredQuality: quality,
        excludedHosts: excludedHosts,
        isCancelled: isCancelled,
      );
    } else {
      result = await presetSourceRequest(
        source,
        name: name,
        artists: artists,
        neteaseID: neteaseID,
        songSource: songSource,
        qqMid: qqMid,
        qqMediaMid: qqMediaMid,
        kugouID: kugouID,
        preferredQuality: quality,
        excludedHosts: excludedHosts,
        isCancelled: isCancelled,
      );
    }
    if (result != null) {
      final clip = await isPreviewClip(result.url);
      if (clip) {
        log?.call('音源返回的是试听片段，弃用：${source.name}｜host=${result.url.host}');
        return null;
      }
    }
    return result;
  }

  /// 第三方音源给的地址是否只是试听片段（几十秒）。
  Future<bool> isPreviewClip(Uri url) async {
    final verdict = await clipDetector.verdict(
      url,
      referer: 'https://music.163.com/',
    );
    return verdict == ClipVerdict.previewClip;
  }

  static bool canUse(
    PluginSource source, {
    required SongSource songSource,
    required int neteaseID,
    String? qqMid,
    String? kugouID,
  }) {
    final expectedProvider = providerCodeFor(songSource);
    final provider = source.headers['source'] ?? '';
    if (provider.isNotEmpty && provider != expectedProvider) return false;
    if (songSource == SongSource.qq) return (qqMid ?? '').isNotEmpty;
    if (songSource == SongSource.kugou) return (kugouID ?? '').isNotEmpty;
    return neteaseID > 0;
  }

  Future<UnblockResolved?> presetSourceRequest(
    PluginSource source, {
    required String name,
    required String artists,
    required int neteaseID,
    required SongSource songSource,
    String? qqMid,
    String? qqMediaMid,
    String? kugouID,
    required ThirdPartyAudioQuality preferredQuality,
    required Set<String> excludedHosts,
    required bool Function() isCancelled,
  }) async {
    if (source.template.trim().isEmpty) return null;
    final expectedProvider = providerCodeFor(songSource);
    final provider = source.headers['source'] ?? '';
    if (provider.isNotEmpty && provider != expectedProvider) return null;
    final List<String> songIDs;
    switch (songSource) {
      case SongSource.netease:
        if (neteaseID <= 0) return null;
        songIDs = ['$neteaseID'];
      case SongSource.qq:
        if ((qqMid ?? '').isEmpty) return null;
        songIDs = qqIDCandidates(
          songID: neteaseID,
          songMid: qqMid!,
          mediaMid: qqMediaMid,
        );
      case SongSource.kugou:
        if ((kugouID ?? '').isEmpty) return null;
        songIDs = [kugouID!];
      case SongSource.plugin:
        return null;
    }
    final apiKeys = orderedAPIKeys(source);
    const apiKeyPlaceholders = ['{apiKey}', '{apikey}', '{key}'];
    final requiresAPIKey = apiKeyPlaceholders.any(source.template.contains);
    if (requiresAPIKey && apiKeys.isEmpty) {
      log?.call('自定义音源缺少请求密钥：${source.name}，已跳过请求');
      return null;
    }
    final qualities = qualityCandidates(
      forSource: source,
      songSource: songSource,
      preferredQuality: preferredQuality,
    );
    for (var idIndex = 0; idIndex < songIDs.length; idIndex++) {
      final songID = songIDs[idIndex];
      var baseURLString = source.template;
      final idValues = <String, String>{
        '{id}': songID,
        '{songId}': songID,
        '{songid}': songID,
        '{songID}': songID,
        '{songmid}': (qqMid ?? '').isEmpty ? songID : qqMid!,
        '{mid}': (qqMid ?? '').isEmpty ? songID : qqMid!,
        '{hash}': (kugouID ?? '').isEmpty ? songID : kugouID!,
      };
      idValues.forEach((placeholder, value) {
        baseURLString = baseURLString.replaceAll(placeholder, value);
      });
      baseURLString = baseURLString.replaceAll('{source}', expectedProvider);
      baseURLString = baseURLString.replaceAll('{name}', urlEncoded(name));
      final keyword = [
        name,
        artists,
      ].where((e) => e.isNotEmpty).join(' ').trim();
      baseURLString = baseURLString.replaceAll(
        '{keyword}',
        urlEncoded(keyword),
      );
      baseURLString = baseURLString.replaceAll('{artist}', urlEncoded(artists));
      for (
        var qualityIndex = 0;
        qualityIndex < qualities.length;
        qualityIndex++
      ) {
        if (isCancelled()) return null;
        final quality = qualities[qualityIndex];
        if (qualityIndex > 0) log?.call('第三方音源自动降级：${source.name} 音质=$quality');
        final urlString = replacingQualityPlaceholders(baseURLString, quality);
        final idLabel = songSource == SongSource.qq && songIDs.length > 1
            ? ' ID=${idIndex + 1}/${songIDs.length}'
            : '';
        if (apiKeys.isNotEmpty) {
          for (final (originalIndex, apiKey) in apiKeys) {
            var keyedURLString = urlString;
            for (final placeholder in apiKeyPlaceholders) {
              keyedURLString = keyedURLString.replaceAll(
                placeholder,
                urlEncoded(apiKey),
              );
            }
            final url = Uri.tryParse(keyedURLString);
            if (url == null || url.host.isEmpty) continue;
            final resolved = await presetSourceRequestOnce(
              source: source,
              url: url,
              apiKey: apiKey,
              keyIndex: originalIndex + 1,
              keyTotal: apiKeys.length,
              quality: quality,
              idLabel: idLabel,
              excludedHosts: excludedHosts,
            );
            if (resolved != null) {
              rememberWorkingKey(originalIndex, source: source);
              return resolved;
            }
          }
        } else if (!requiresAPIKey) {
          final url = Uri.tryParse(urlString);
          if (url != null && url.host.isNotEmpty) {
            final resolved = await presetSourceRequestOnce(
              source: source,
              url: url,
              apiKey: null,
              keyIndex: 0,
              keyTotal: 0,
              quality: quality,
              idLabel: idLabel,
              excludedHosts: excludedHosts,
            );
            if (resolved != null) return resolved;
          }
        }
      }
    }
    if (apiKeys.isNotEmpty) {
      log?.call('第三方音源全部密钥未命中：${source.name} 共 ${apiKeys.length} 个');
    }
    return null;
  }

  Future<UnblockResolved?> scriptSourceRequest(
    PluginSource source, {
    required String name,
    required String artists,
    required int neteaseID,
    required SongSource songSource,
    String? qqMid,
    String? qqMediaMid,
    String? kugouID,
    required ThirdPartyAudioQuality preferredQuality,
    required Set<String> excludedHosts,
    required bool Function() isCancelled,
  }) async {
    if ((source.script ?? '').trim().isEmpty) return null;
    final List<String> songIDs;
    switch (songSource) {
      case SongSource.netease:
        if (neteaseID <= 0) return null;
        songIDs = ['$neteaseID'];
      case SongSource.qq:
        if ((qqMid ?? '').isEmpty) return null;
        final candidates = <String>[qqMid!];
        if ((qqMediaMid ?? '').isNotEmpty) candidates.add(qqMediaMid!);
        if (neteaseID > 0) candidates.add('$neteaseID');
        songIDs = candidates.toSet().toList();
      case SongSource.kugou:
        if ((kugouID ?? '').isEmpty) return null;
        songIDs = [kugouID!];
      case SongSource.plugin:
        return null;
    }
    final qualities = qualityCandidates(
      forSource: source,
      songSource: songSource,
      preferredQuality: preferredQuality,
    );
    for (final songID in songIDs) {
      for (
        var qualityIndex = 0;
        qualityIndex < qualities.length;
        qualityIndex++
      ) {
        if (isCancelled()) return null;
        final quality = qualities[qualityIndex];
        if (qualityIndex > 0) log?.call('脚本音源自动降级：${source.name} 音质=$quality');
        final resolved = await scriptResolver.resolveWithScript(
          source,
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
        if (resolved != null) {
          log?.call('脚本音源命中：${source.name} 音质=$quality');
          return resolved;
        }
      }
    }
    return null;
  }

  Future<UnblockResolved?> presetSourceRequestOnce({
    required PluginSource source,
    required Uri url,
    required String? apiKey,
    required int keyIndex,
    required int keyTotal,
    required String quality,
    String idLabel = '',
    required Set<String> excludedHosts,
  }) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': 'GlassMusic-UserSource/1.0',
      if (apiKey != null && apiKey.isNotEmpty) 'X-API-Key': apiKey,
    };
    for (final entry in source.headers.entries) {
      if (_metadataKeys.contains(entry.key)) continue;
      headers[entry.key] = entry.value
          .replaceAll('{quality}', quality)
          .replaceAll('{source}', source.headers['source'] ?? '');
    }
    headers['quality'] = quality;
    final keyLabel =
        '$idLabel${keyTotal > 1 ? ' 密钥=$keyIndex/$keyTotal' : ''} 音质=$quality';
    Response<String> response;
    try {
      response = await dio.getUri<String>(
        url,
        options: Options(
          headers: headers,
          responseType: ResponseType.plain,
          sendTimeout: const Duration(seconds: 7),
          receiveTimeout: const Duration(seconds: 7),
          validateStatus: (status) => status != null,
        ),
      );
    } on DioException catch (error) {
      log?.call('第三方音源请求失败：${source.name}$keyLabel ${error.type.name}');
      return null;
    }
    final status = response.statusCode ?? -1;
    if (status != 200) {
      log?.call('第三方音源 HTTP 失败：${source.name}$keyLabel 状态=$status');
      return null;
    }
    dynamic object;
    try {
      object = jsonDecode(response.data ?? '');
    } catch (_) {
      log?.call('第三方音源响应格式错误：${source.name}$keyLabel');
      return null;
    }
    if (object is! Map) {
      log?.call('第三方音源响应格式错误：${source.name}$keyLabel');
      return null;
    }
    final code = responseCode(object);
    if (code != null && code != 0 && code != 200) {
      final message = jsonText(
        object['message'] ?? object['msg'],
        'code=$code',
      );
      log?.call('第三方音源返回失败：${source.name}$keyLabel $message');
      return null;
    }
    final value = valueAtAnyPath(object, source.urlPath);
    final resolvedURL = value is String ? value : '';
    final rawPlayURL = Uri.tryParse(resolvedURL);
    if (resolvedURL.isEmpty || rawPlayURL == null || rawPlayURL.host.isEmpty) {
      log?.call('第三方音源响应中没有播放地址：${source.name}$keyLabel');
      return null;
    }
    final playURL = playablePlaybackURL(
      rawPlayURL,
      excludedHosts: excludedHosts,
    );
    if (playURL == null) {
      log?.call('第三方音源跳过已失败节点：${source.name}$keyLabel 域名=${rawPlayURL.host}');
      return null;
    }
    log?.call('第三方音源命中：${source.name}$keyLabel');
    return UnblockResolved(
      url: playURL,
      source: source.name,
      quality:
          ThirdPartyAudioQuality.fromSourceValue(quality) ??
          ThirdPartyAudioQuality.kb320,
    );
  }

  /// 部分第三方接口会固定返回不稳定的 QQ CDN 节点，准备备用节点（首个未排除的候选）。
  static Uri? playablePlaybackURL(
    Uri rawURL, {
    required Set<String> excludedHosts,
  }) {
    for (final candidate in qqPlaybackURLCandidates(rawURL)) {
      final host = candidate.host.toLowerCase();
      if (excludedHosts.contains(host)) continue;
      return candidate;
    }
    return null;
  }

  static List<Uri> qqPlaybackURLCandidates(Uri url) {
    final host = url.host.toLowerCase();
    if (!isQQPlaybackHost(host)) return [url];
    final hosts = [
      host,
      'isure6.ptqqmusic.gitv.tv',
      'isure.stream.qqmusic.qq.com',
      'dl.stream.qqmusic.qq.com',
      'ws.stream.qqmusic.qq.com',
      'streamoc.music.tc.qq.com',
    ];
    final seen = <String>{};
    return hosts
        .where((replacement) => seen.add(replacement))
        .map((replacement) => url.replace(host: replacement))
        .toList();
  }

  static bool isQQPlaybackHost(String host) =>
      host.contains('qq.com') ||
      host.contains('qqmusic') ||
      host.contains('ptqqmusic') ||
      host.contains('gitv.tv');

  static String replacingQualityPlaceholders(String template, String quality) =>
      template
          .replaceAll('{quality}', quality)
          .replaceAll('{br}', quality)
          .replaceAll('{level}', quality);

  /// 候选音质：首选降级链 → 源默认音质降级链 → 平台默认（320k）降级链，再按能力表过滤。
  static List<String> qualityCandidates({
    required PluginSource forSource,
    required SongSource songSource,
    required ThirdPartyAudioQuality preferredQuality,
  }) {
    final provider = providerCodeFor(songSource);
    final supported = supportedQualities(
      forSource,
      providerCode: provider,
    ).toSet();
    final platformSupported = ThirdPartyAudioQuality.supported(provider)
        .toSet();
    final sourceDefault = ThirdPartyAudioQuality.fromSourceValue(
      forSource.quality,
    );
    const platformDefault = ThirdPartyAudioQuality.kb320;

    final ordered = <ThirdPartyAudioQuality>[...preferredQuality.fallbackChain];
    if (sourceDefault != null && sourceDefault != preferredQuality) {
      ordered.addAll(sourceDefault.fallbackChain);
    }
    if (platformDefault != preferredQuality &&
        platformDefault != sourceDefault) {
      ordered.addAll(platformDefault.fallbackChain);
    }
    final filtered = ordered.where(
      (quality) =>
          platformSupported.contains(quality) &&
          (supported.isEmpty || supported.contains(quality)),
    );
    final seen = <String>{};
    final result = filtered
        .map((quality) => quality.rawValue.trim())
        .where((value) => value.isNotEmpty && seen.add(value))
        .toList();
    if (result.isNotEmpty) return result;
    // 若源只声明了非标准档位，至少尝试它声明过的档位，不能越过能力表强行请求未知音质。
    if (supported.isNotEmpty) return supported.map((e) => e.rawValue).toList();
    final fallbackSeen = <String>{};
    return ordered
        .map((quality) => quality.rawValue.trim())
        .where((value) => value.isNotEmpty && fallbackSeen.add(value))
        .toList();
  }

  static List<String> qqIDCandidates({
    required int songID,
    required String songMid,
    String? mediaMid,
  }) {
    final seen = <String>{};
    final numericID = songID > 0 ? '$songID' : null;
    return [numericID, mediaMid, songMid]
        .whereType<String>()
        .where((raw) {
          final value = raw.trim();
          return value.isNotEmpty && seen.add(value);
        })
        .map((raw) => raw.trim())
        .toList();
  }

  static String requestFingerprint(PluginSource source) {
    final headers =
        source.headers.entries.where((entry) => entry.key != 'source').toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    final headerText = headers
        .map((entry) => '${entry.key}=${entry.value}')
        .join('&');
    return '${source.template}|${source.urlPath}|$headerText|${source.quality}|${source.script ?? ''}';
  }

  /// 源声明的音质档位（headers.qualities / script 内 `qualitys: [...]` / 平台能力表）。
  static List<ThirdPartyAudioQuality> supportedQualities(
    PluginSource source, {
    String? providerCode,
  }) {
    final explicit = explicitQualities(
      source.headers['qualities'] ??
          source.headers['qualityOptions'] ??
          source.headers['qualitys'],
    );
    if (explicit.isNotEmpty) {
      if (providerCode != null) {
        final platform = ThirdPartyAudioQuality.supported(providerCode).toSet();
        return explicit.where(platform.contains).toList();
      }
      return explicit;
    }
    final script = source.script;
    if (script != null && script.isNotEmpty) {
      final fromScript = scriptQualities(script);
      if (fromScript != null && fromScript.isNotEmpty) {
        if (providerCode != null) {
          final platform = ThirdPartyAudioQuality.supported(providerCode)
              .toSet();
          return fromScript.where(platform.contains).toList();
        }
        return fromScript;
      }
    }
    if (providerCode != null) {
      return ThirdPartyAudioQuality.supported(providerCode);
    }
    final sourceProvider =
        source.headers['source'] ?? source.headers['platform'];
    if (sourceProvider != null && sourceProvider.isNotEmpty) {
      return ThirdPartyAudioQuality.supported(sourceProvider);
    }
    return ThirdPartyAudioQuality.values;
  }

  static List<ThirdPartyAudioQuality> explicitQualities(String? raw) {
    final text = (raw ?? '').trim();
    if (text.isEmpty) return const [];
    final seen = <ThirdPartyAudioQuality>{};
    return text
        .split(RegExp(r'''[\s,;|/\[\]"']+'''))
        .map(ThirdPartyAudioQuality.fromSourceValue)
        .whereType<ThirdPartyAudioQuality>()
        .where(seen.add)
        .toList();
  }

  static final RegExp _scriptQualitiesPattern = RegExp(
    r'(?:qualitys?|qualityOptions)\s*[:=]\s*\[([^\]]*)\]',
    caseSensitive: false,
  );

  static List<ThirdPartyAudioQuality>? scriptQualities(String script) {
    final match = _scriptQualitiesPattern.firstMatch(script);
    if (match == null || match.groupCount < 1) return null;
    return explicitQualities(match.group(1));
  }

  List<(int, String)> orderedAPIKeys(PluginSource source) {
    final keys = sourceAPIKeys(source);
    final seen = <String>{};
    final unique = <(int, String)>[];
    for (var index = 0; index < keys.length; index++) {
      if (seen.add(keys[index])) unique.add((index, keys[index]));
    }
    final preferred =
        prefs.getInt('$preferredKeyIndexKeyPrefix${source.id}') ?? -1;
    final hit = unique.indexWhere((entry) => entry.$1 == preferred);
    if (hit <= 0) return unique;
    final reordered = List<(int, String)>.from(unique);
    final item = reordered.removeAt(hit);
    reordered.insert(0, item);
    return reordered;
  }

  void rememberWorkingKey(int index, {required PluginSource source}) {
    prefs.setInt('$preferredKeyIndexKeyPrefix${source.id}', index);
  }

  static List<String> sourceAPIKeys(PluginSource source) {
    final keys = <String>[];
    final rawKeys = source.headers['apiKeys'];
    if (rawKeys != null && rawKeys.isNotEmpty) {
      keys.addAll(
        rawKeys.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty),
      );
    }
    final rawKey = (source.headers['apiKey'] ?? '').trim();
    if (rawKey.isNotEmpty) keys.add(rawKey);
    return keys.toSet().toList();
  }

  static int? responseCode(Map<dynamic, dynamic> object) {
    final code = object['code'];
    if (code is num) return code.toInt();
    if (code is String) return int.tryParse(code);
    return null;
  }

  /// 多个点分路径取值：data.music|data.url|url。
  static dynamic valueAtAnyPath(dynamic object, String paths) {
    for (final path in paths.split('|')) {
      final value = valueAtPath(object, path.trim());
      if (value != null) return value;
    }
    return null;
  }

  static String urlEncoded(String text) => Uri.encodeQueryComponent(text);
}
