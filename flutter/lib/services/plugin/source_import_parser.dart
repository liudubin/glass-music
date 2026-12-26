import 'dart:convert';

import 'package:dio/dio.dart';

import 'plugin_models.dart';

/// 导入失败原因（文案与 iOS `ThirdPartySourceImportError` 一致）。
enum SourceImportErrorKind {
  empty,
  unsupported,
  invalidURL,
  network,
  noValidSource,
}

class SourceImportException implements Exception {
  const SourceImportException(this.kind, [this.detail = '']);

  final SourceImportErrorKind kind;
  final String detail;

  String get message {
    switch (kind) {
      case SourceImportErrorKind.empty:
        return '内容为空';
      case SourceImportErrorKind.unsupported:
        return '无法识别该音源格式';
      case SourceImportErrorKind.invalidURL:
        return '链接无效';
      case SourceImportErrorKind.network:
        return detail.isEmpty ? '网络请求失败' : detail;
      case SourceImportErrorKind.noValidSource:
        return '没有可导入的音源';
    }
  }

  @override
  String toString() => message;
}

/// MusicFree 插件订阅清单条目（`{"plugins":[{name,url,version}]}`）。
class PluginSubscriptionEntry {
  const PluginSubscriptionEntry({this.name, required this.url, this.version});

  final String? name;
  final String url;
  final String? version;
}

/// 第三方音源导入解析，移植自 iOS `ThirdPartySourceImportParser`。
///
/// 支持：MusicFree 插件 JS、LX 脚本（`@name/@description/@version/@author` 头）、
/// JSON（数组 / `{sources:[...]}` / `{items:[...]}` / 单个对象 / MusicFree 订阅清单）、
/// `SERVER_SCRIPT_CONFIG` / `module.exports` 配置块、注释头配置、任意“像脚本”的文本。
class SourceImportParser {
  const SourceImportParser._();

  static const musicFreeKind = 'musicfree';

  /// 文本 → 音源列表（纯本地解析，不联网）。
  static List<PluginSource> parse(String text, {String? fallbackName}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const SourceImportException(SourceImportErrorKind.empty);
    }

    final jsonSources = parseJson(trimmed, fallbackName: fallbackName);
    if (jsonSources != null && jsonSources.isNotEmpty) {
      return unique(jsonSources);
    }

    // MusicFree 插件：导出 getMediaSource / search 等方法（先于 LX 判断，二者特征不同）
    final plugin = parseMusicFreePlugin(trimmed, fallbackName: fallbackName);
    if (plugin != null) return [plugin];

    // 完整 LX 脚本可能内含 SERVER_SCRIPT_CONFIG 或 module.exports，保留可执行脚本本身
    if (isLxScript(trimmed)) {
      final scriptSources = parseLooseScript(
        trimmed,
        fallbackName: fallbackName,
      );
      if (scriptSources.isNotEmpty) return unique(scriptSources);
    }
    final scriptSources = parseScript(trimmed, fallbackName: fallbackName);
    if (scriptSources.isNotEmpty) return unique(scriptSources);
    final headerSources = parseHeaderStyle(trimmed, fallbackName: fallbackName);
    if (headerSources.isNotEmpty) return unique(headerSources);
    final loose = parseLooseScript(trimmed, fallbackName: fallbackName);
    if (loose.isNotEmpty) return unique(loose);
    throw const SourceImportException(SourceImportErrorKind.unsupported);
  }

  /// HTTP(S) 订阅地址：返回 JS / JSON 文本或 MusicFree 订阅清单。
  static Future<List<PluginSource>> fetch(
    String url, {
    Dio? dio,
    Map<String, String> headers = const {},
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      throw const SourceImportException(SourceImportErrorKind.invalidURL);
    }
    final client = dio ?? Dio();
    Response<String> response;
    try {
      response = await client.getUri<String>(
        uri,
        options: Options(
          responseType: ResponseType.plain,
          headers: {
            'Accept': 'application/json, text/javascript, text/plain, */*',
            'User-Agent': 'GlassMusic-UserSource/1.0',
            ...headers,
          },
          sendTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
    } on DioException catch (error) {
      throw SourceImportException(
        SourceImportErrorKind.network,
        _dioMessage(error),
      );
    }
    final status = response.statusCode ?? -1;
    if (status < 200 || status > 299) {
      throw SourceImportException(
        SourceImportErrorKind.network,
        'HTTP $status',
      );
    }
    final text = response.data ?? '';
    if (text.trim().isEmpty) {
      throw const SourceImportException(SourceImportErrorKind.unsupported);
    }
    final fallbackName = _fileNameWithoutExtension(uri);
    // MusicFree 插件订阅清单：逐条下载插件脚本再解析
    final entries = parsePluginSubscription(text);
    if (entries != null) {
      return fetchPluginSubscription(entries, baseUrl: uri, dio: client);
    }
    return parse(text, fallbackName: fallbackName);
  }

  /// 文本导入（粘贴 / 本地文件）统一入口：订阅清单联网拉插件，其它走本地解析。
  static Future<List<PluginSource>> parseOrFetchSubscription(
    String text, {
    String? fallbackName,
    Uri? baseUrl,
    Dio? dio,
  }) async {
    final entries = parsePluginSubscription(text);
    if (entries != null) {
      return fetchPluginSubscription(entries, baseUrl: baseUrl, dio: dio);
    }
    return parse(text, fallbackName: fallbackName);
  }

  // MARK: - MusicFree 插件订阅（{"plugins":[{name,url,version}]}）

  /// 识别 MusicFree 插件订阅清单；不是清单返回 null。
  static List<PluginSubscriptionEntry>? parsePluginSubscription(String text) {
    dynamic object;
    try {
      object = jsonDecode(text);
    } catch (_) {
      return null;
    }
    if (object is! Map) return null;
    final plugins = object['plugins'];
    if (plugins is! List || plugins.isEmpty) return null;
    final entries = <PluginSubscriptionEntry>[];
    for (final item in plugins) {
      if (item is! Map) continue;
      final url = _stringIn(item, ['url', 'script', 'src']);
      if (url == null) continue;
      entries.add(
        PluginSubscriptionEntry(
          name: _stringIn(item, ['name', 'title']),
          url: url,
          version: _stringIn(item, ['version']),
        ),
      );
    }
    return entries.isEmpty ? null : entries;
  }

  /// 逐个下载订阅清单里的插件脚本并解析为音源（MusicFree 插件按条目 name 命名）。
  static Future<List<PluginSource>> fetchPluginSubscription(
    List<PluginSubscriptionEntry> entries, {
    Uri? baseUrl,
    Dio? dio,
    void Function(String message)? onWarning,
  }) async {
    final client = dio ?? Dio();
    final collected = <PluginSource>[];
    for (final entry in entries) {
      var uri = Uri.tryParse(entry.url.trim());
      if (uri == null || uri.host.isEmpty) {
        uri = baseUrl?.resolve(entry.url);
      }
      if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
        continue;
      }
      try {
        final response = await client.getUri<String>(
          uri,
          options: Options(
            responseType: ResponseType.plain,
            headers: {'User-Agent': 'GlassMusic-UserSource/1.0'},
            sendTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 20),
          ),
        );
        final status = response.statusCode ?? -1;
        if (status < 200 || status > 299) {
          onWarning?.call('订阅插件 HTTP $status');
          continue;
        }
        final text = response.data ?? '';
        if (text.trim().isEmpty) continue;
        final parsed = parse(text, fallbackName: entry.name);
        for (final source in parsed) {
          var updated = source;
          if (updated.kind == PluginKind.musicfree) {
            final name = entry.name;
            if (name != null && name.isNotEmpty) {
              updated = updated.copyWith(name: name);
            }
            final version = entry.version;
            final headers = Map<String, String>.from(updated.headers);
            if (version != null && version.isNotEmpty) {
              headers['version'] = version;
            }
            headers['pluginUrl'] = uri.toString();
            updated = updated.copyWith(
              headers: headers,
              version: version ?? updated.version,
              sourceUrl: uri.toString(),
            );
          }
          collected.add(updated);
        }
      } on DioException catch (error) {
        onWarning?.call('订阅插件下载失败：${_dioMessage(error)}');
      } on SourceImportException catch (error) {
        onWarning?.call('订阅插件无法识别：${error.message}');
      }
    }
    if (collected.isEmpty) {
      throw const SourceImportException(SourceImportErrorKind.noValidSource);
    }
    return unique(collected);
  }

  // MARK: - JSON

  static List<PluginSource>? parseJson(String text, {String? fallbackName}) {
    dynamic object;
    try {
      object = jsonDecode(text);
    } catch (_) {
      return null;
    }
    if (object is List) {
      final sources = object
          .map(
            (item) => parseDictionary(
              item is Map ? item : null,
              fallbackName: fallbackName,
            ),
          )
          .whereType<PluginSource>()
          .toList();
      return sources.isEmpty ? null : sources;
    }
    if (object is Map) {
      for (final key in ['sources', 'items']) {
        final nested = object[key];
        if (nested is List) {
          final sources = nested
              .map(
                (item) => parseDictionary(
                  item is Map ? item : null,
                  fallbackName: fallbackName,
                ),
              )
              .whereType<PluginSource>()
              .toList();
          if (sources.isNotEmpty) return sources;
        }
      }
      final source = parseDictionary(object, fallbackName: fallbackName);
      if (source != null) return [source];
    }
    return null;
  }

  static PluginSource? parseDictionary(
    Map<dynamic, dynamic>? dict, {
    String? fallbackName,
  }) {
    if (dict == null) return null;
    final name =
        _stringIn(dict, ['name', 'title', 'sourceName']) ??
        fallbackName ??
        '未命名音源';
    final script = _stringIn(dict, ['script', 'scriptText', 'code']);
    final kind =
        _stringIn(dict, ['kind', 'type']) ??
        (script == null ? 'keyword' : 'script');
    final urlPath = _stringIn(dict, ['urlPath', 'path']) ?? 'url';
    final template = _templateString(dict);
    if (template.isEmpty && (script ?? '').isEmpty) return null;
    final quality = _stringIn(dict, ['quality', 'br']) ?? '320k';

    final headers = _stringDictionary(dict['headers']);
    final qualities = _qualityStrings(dict);
    if (qualities != null && qualities.isNotEmpty) {
      headers['qualities'] = qualities.join(',');
    }
    for (final key in const [
      'source',
      'quality',
      'br',
      'apiKey',
      'apiKeys',
      'signSalt',
      'fingerprint',
      'cookie',
      'tx_cookie',
      'wy_cookie',
    ]) {
      final value = _stringIn(dict, [key]);
      if (value != null && value.isNotEmpty) headers[key] = value;
    }
    final declaredSource = headers['source'] ?? '';
    final normalizedSource = _platformCode({'source': declaredSource});
    if (normalizedSource != null) {
      // 规范化为 wy / tx / kg（iOS 原样保留 "netease"，会导致 canUse 判断永远不匹配）
      headers['source'] = normalizedSource;
    } else if (declaredSource.isEmpty) {
      final platform = _platformCode(dict);
      if (platform != null) headers['source'] = platform;
    }
    final sourceUrl = _stringIn(dict, [
      'sourceUrl',
      'pluginUrl',
      'updateUrl',
      'update_url',
      'srcUrl',
    ]);
    if (sourceUrl != null && sourceUrl.isNotEmpty) {
      headers['pluginUrl'] = sourceUrl;
    }

    final enabled = _boolIn(dict, ['enabled'], true);
    return PluginSource.create(
      name: name,
      kind: PluginKind.fromStorage(kind, script: script),
      rawKind: kind,
      template: template,
      urlPath: urlPath,
      headers: headers,
      quality: quality,
      script: script,
      enabled: enabled,
      sourceUrl: sourceUrl,
    );
  }

  static String _templateString(Map<dynamic, dynamic> dict) {
    final template = _stringIn(dict, ['template']);
    if (template != null && template.isNotEmpty) return template;
    final url = _stringIn(dict, [
      'apiUrl',
      'baseURL',
      'baseUrl',
      'url',
      'endpoint',
    ]);
    if (url != null && url.isNotEmpty) {
      if (dict['apiKey'] != null ||
          dict['signSalt'] != null ||
          dict['fingerprint'] != null) {
        return url.endsWith(
              '/url?source={source}&songId={id}&quality={quality}',
            )
            ? url
            : '${url.replaceAll(RegExp(r'/+$'), '')}/url?source={source}&songId={id}&quality={quality}';
      }
      return url;
    }
    return '';
  }

  // MARK: - Script / header blocks

  static List<PluginSource> parseScript(String text, {String? fallbackName}) {
    const patterns = [
      r'SERVER_SCRIPT_CONFIG\s*=\s*(\{[\s\S]*?\})',
      r'''globalThis\[['"]SERVER_SCRIPT_CONFIG['"]\]\s*=\s*(\{[\s\S]*?\})''',
      r'module\.exports\s*=\s*(\{[\s\S]*?\})',
      r'export\s+default\s*(\{[\s\S]*?\})',
    ];
    for (final pattern in patterns) {
      final json = extractFirstJsonObject(text, pattern);
      if (json == null) continue;
      dynamic object;
      try {
        object = jsonDecode(json);
      } catch (_) {
        continue;
      }
      if (object is! Map) continue;
      final source = parseDictionary(object, fallbackName: fallbackName);
      if (source != null) return [source];
    }
    return const [];
  }

  static List<PluginSource> parseHeaderStyle(
    String text, {
    String? fallbackName,
  }) {
    final block = extractCommentBlock(text);
    if (block == null) return const [];
    final values = _headerValues(block);
    if (values.isEmpty) return const [];
    final name = (values['name'] ?? '').isNotEmpty
        ? values['name']!
        : (fallbackName ?? '未命名音源');
    final kind = _nonEmpty(values['kind']) ?? 'keyword';
    final quality =
        _nonEmpty(values['quality']) ?? _nonEmpty(values['br']) ?? '320k';
    final template =
        _nonEmpty(values['template']) ??
        _nonEmpty(values['apiurl']) ??
        _nonEmpty(values['url']) ??
        '';
    if (template.isEmpty) return const [];
    final urlPath = _nonEmpty(values['urlpath']) ?? 'url';
    final headers = <String, String>{};
    final headersValue = values['headers'] ?? '';
    if (headersValue.isNotEmpty) {
      dynamic parsed;
      try {
        parsed = jsonDecode(headersValue);
      } catch (_) {
        parsed = null;
      }
      if (parsed is Map) {
        parsed.forEach((key, value) {
          if (value is String) headers[key.toString()] = value;
        });
      } else {
        for (final pair in headersValue.split(RegExp(r'[,;\n]'))) {
          final parts = pair.split('=');
          if (parts.length >= 2) {
            headers[parts[0].trim()] = parts.sublist(1).join('=').trim();
          }
        }
      }
    }
    for (final entry in values.entries) {
      const reserved = {'name', 'kind', 'template', 'urlpath', 'headers'};
      if (reserved.contains(entry.key)) continue;
      if (entry.value.isNotEmpty) headers[entry.key] = entry.value;
    }
    final declaredSource = values['source'];
    if (declaredSource != null && declaredSource.isNotEmpty) {
      // 规范化为 wy / tx / kg（iOS 原样保留 "qq"，会导致 canUse 判断永远不匹配）
      headers['source'] =
          _platformCode({'source': declaredSource}) ?? declaredSource;
    }
    final enabled = _boolString(values['enabled'], true);
    return [
      PluginSource.create(
        name: name,
        kind: PluginKind.fromStorage(kind),
        rawKind: kind,
        template: template,
        urlPath: urlPath,
        headers: headers,
        quality: quality,
        enabled: enabled,
      ),
    ];
  }

  static List<PluginSource> parseLooseScript(
    String text, {
    String? fallbackName,
  }) {
    if (!looksLikeScript(text)) return const [];
    final name = extractHeaderName(text) ?? fallbackName ?? '未命名脚本音源';
    final headers = extractLooseHeaders(text);
    final quality = headers['quality'] ?? headers['br'] ?? '320k';
    return [
      PluginSource.create(
        name: name,
        kind: PluginKind.lx,
        rawKind: 'script',
        headers: headers,
        quality: quality,
        script: text,
        enabled: true,
      ),
    ];
  }

  static bool looksLikeScript(String text) {
    const markers = [
      'globalThis.lx',
      'EVENT_NAMES',
      'request(',
      'on(EVENT_NAMES.request',
      'module.exports',
      'export default',
      'MusicPlugin',
      'customFetch',
      'function',
      'const ',
      'let ',
      'var ',
      '=>',
    ];
    return markers.any(text.contains);
  }

  static bool isLxScript(String text) {
    const markers = [
      'globalThis.lx',
      "globalThis['lx']",
      'globalThis["lx"]',
      'EVENT_NAMES.request',
      "EVENT_NAMES['request']",
      'EVENT_NAMES["request"]',
      'on(EVENT_NAMES',
      'lx.request',
    ];
    return markers.any(text.contains);
  }

  // MARK: - MusicFree 插件

  /// MusicFree 插件特征：module.exports / export default 导出含 getMediaSource / search 等方法的对象。
  static bool isMusicFreePlugin(String text) {
    if (isLxScript(text)) return false;
    const methodMarkers = [
      'getMediaSource',
      'getLyric',
      'getMusicSheetInfo',
      'getAlbumInfo',
      'importMusicSheet',
      'getTopLists',
      'getRecommendSheetsByTag',
    ];
    final hasMethod = methodMarkers.any(text.contains);
    final hasExport =
        text.contains('module.exports') || text.contains('export default');
    return hasMethod &&
        (hasExport ||
            text.contains('async function search') ||
            text.contains('function search'));
  }

  static PluginSource? parseMusicFreePlugin(
    String text, {
    String? fallbackName,
  }) {
    if (!isMusicFreePlugin(text)) return null;
    final name = extractHeaderName(text) ?? fallbackName ?? 'MusicFree 插件';
    final headers = extractLooseHeaders(text);
    // 插件声明的 srcUrl / version / platform 写入 headers，管理页「更新」与展示用
    // （iOS 的正则只匹配 `platform: 'x'` 形态；这里额外兼容 `let/const/var platform = 'x'`）
    const patterns = <(String, String)>[
      (
        'srcUrl',
        r'''(?m)^\s*(?:let\s+|const\s+|var\s+)?srcUrl\s*[:=]\s*['"]([^'"]+)['"]''',
      ),
      (
        'version',
        r'''(?m)^\s*(?:let\s+|const\s+|var\s+)?version\s*[:=]\s*['"]([^'"]+)['"]''',
      ),
      (
        'platform',
        r'''(?m)^\s*(?:let\s+|const\s+|var\s+)?platform\s*[:=]\s*['"]([^'"]+)['"]''',
      ),
    ];
    for (final (key, pattern) in patterns) {
      if ((headers[key] ?? '').isEmpty) {
        final value = firstCapture(pattern, text);
        if (value != null) headers[key] = value;
      }
    }
    return PluginSource.create(
      name: headers['platform'] ?? name,
      kind: PluginKind.musicfree,
      rawKind: musicFreeKind,
      headers: headers,
      quality: '320k',
      script: text,
      enabled: true,
    );
  }

  // MARK: - Helpers

  static String? firstCapture(String pattern, String text) {
    final RegExp regex;
    try {
      // Dart 不支持内联 (?m)，统一按多行模式编译
      regex = RegExp(
        pattern.replaceFirst(RegExp(r'^\(\?m\)'), ''),
        multiLine: true,
      );
    } catch (_) {
      return null;
    }
    final match = regex.firstMatch(text);
    if (match == null || match.groupCount < 1) return null;
    return match.group(1);
  }

  static String? extractHeaderName(String text) {
    final block = extractCommentBlock(text);
    if (block == null) return null;
    for (final line in block.split(RegExp(r'\r\n|\n|\r'))) {
      final cleaned = line.trim().replaceAll(RegExp(r'^[\*\s]+|[\*\s]+$'), '');
      if (!cleaned.startsWith('@name')) continue;
      final value = cleaned.substring('@name'.length).trim();
      if (value.isNotEmpty) return value;
    }
    return null;
  }

  static Map<String, String> extractLooseHeaders(String text) {
    final block = extractCommentBlock(text);
    if (block == null) return const {};
    return _headerValues(block);
  }

  /// 解析注释块里的 `@key value` 行（key 小写；value 为空时不收录，与 iOS 一致）。
  static Map<String, String> _headerValues(String block) {
    final headers = <String, String>{};
    for (final line in block.split(RegExp(r'\r\n|\n|\r'))) {
      final cleaned = line.trim().replaceAll(RegExp(r'^[\*\s]+|[\*\s]+$'), '');
      if (!cleaned.startsWith('@')) continue;
      final content = cleaned.substring(1);
      final pieces = content.split(RegExp(r'[ \t=]'));
      if (pieces.isEmpty) continue;
      final keyPart = pieces.first;
      final valuePart = pieces.length > 1
          ? content
                .substring(keyPart.length)
                .replaceFirst(RegExp(r'^[ \t=]+'), '')
                .trim()
          : '';
      headers[keyPart.toLowerCase()] = valuePart;
    }
    return headers;
  }

  /// 第一个 `/*! ... */` 或 `/* ... */` 注释块内容。
  static String? extractCommentBlock(String text) {
    var start = text.indexOf('/*!');
    if (start >= 0) {
      final end = text.indexOf('*/', start + 3);
      if (end > start) return text.substring(start + 3, end).trim();
    }
    start = text.indexOf('/*');
    if (start >= 0) {
      final end = text.indexOf('*/', start + 2);
      if (end > start) return text.substring(start + 2, end).trim();
    }
    return null;
  }

  /// 正则定位到起点后，用括号配平截取完整 JSON 对象（比 iOS 的懒惰匹配更稳，嵌套对象也能取到）。
  static String? extractFirstJsonObject(String text, String pattern) {
    final RegExp regex;
    try {
      regex = RegExp(pattern, multiLine: true);
    } catch (_) {
      return null;
    }
    final match = regex.firstMatch(text);
    if (match == null) return null;
    final open = text.indexOf('{', match.start);
    if (open < 0 || open > text.length) return null;
    var depth = 0;
    var inString = false;
    String? quote;
    var escaped = false;
    for (var i = open; i < text.length; i++) {
      final ch = text[i];
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (ch == '\\') {
          escaped = true;
        } else if (ch == quote) {
          inString = false;
        }
        continue;
      }
      if (ch == '"' || ch == "'") {
        inString = true;
        quote = ch;
        continue;
      }
      if (ch == '{') depth++;
      if (ch == '}') {
        depth--;
        if (depth == 0) return text.substring(open, i + 1);
      }
    }
    return null;
  }

  static List<PluginSource> unique(List<PluginSource> sources) {
    final seen = <String>{};
    return sources.where((source) {
      final headers = source.headers.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      final fingerprint = [
        source.name,
        source.rawKind ?? source.kind.storageValue,
        source.template,
        source.urlPath,
        source.quality,
        source.script ?? '',
        headers.map((e) => '${e.key}=${e.value}').join('&'),
      ].join('|');
      return seen.add(fingerprint);
    }).toList();
  }

  static String? _stringIn(Map<dynamic, dynamic> dict, List<String> keys) {
    for (final key in keys) {
      final value = dict[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      if (value is num) return value.toString();
    }
    return null;
  }

  static String? _nonEmpty(String? value) =>
      value == null || value.isEmpty ? null : value;

  static Map<String, String> _stringDictionary(dynamic raw) {
    if (raw is! Map) return {};
    final result = <String, String>{};
    raw.forEach((key, value) {
      if (value is String) result[key.toString()] = value;
    });
    return result;
  }

  static bool _boolIn(
    Map<dynamic, dynamic> dict,
    List<String> keys,
    bool fallback,
  ) {
    for (final key in keys) {
      final value = dict[key];
      if (value is bool) return value;
      if (value is num) return value != 0;
      if (value is String) return _boolString(value, fallback);
    }
    return fallback;
  }

  static bool _boolString(String? value, bool fallback) {
    final normalized = (value ?? '').trim().toLowerCase();
    if (normalized.isEmpty) return fallback;
    switch (normalized) {
      case '1':
      case 'true':
      case 'yes':
      case 'on':
      case 'enabled':
        return true;
      case '0':
      case 'false':
      case 'no':
      case 'off':
      case 'disabled':
        return false;
    }
    return fallback;
  }

  static String? _platformCode(Map<dynamic, dynamic> dict) {
    final platform = _stringIn(dict, [
      'source',
      'platform',
      'provider',
      'musicSource',
    ])?.toLowerCase();
    switch (platform) {
      case 'netease':
      case 'wy':
      case 'neteasecloudmusic':
      case 'cloud':
        return 'wy';
      case 'qq':
      case 'tx':
      case 'qqmusic':
        return 'tx';
      case 'kugou':
      case 'kg':
        return 'kg';
    }
    return null;
  }

  static List<String>? _qualityStrings(Map<dynamic, dynamic> dict) {
    for (final key in ['qualities', 'qualityOptions', 'qualitys']) {
      final raw = dict[key];
      if (raw == null) continue;
      if (raw is String && raw.trim().isNotEmpty) return [raw.trim()];
      if (raw is List) {
        final normalized = raw
            .map(
              (value) => value is String
                  ? value
                  : (value is num ? value.toString() : null),
            )
            .whereType<String>()
            .where((value) => value.trim().isNotEmpty)
            .toList();
        if (normalized.isNotEmpty) return normalized;
      }
    }
    return null;
  }

  static String _fileNameWithoutExtension(Uri uri) {
    final segment = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    final dot = segment.lastIndexOf('.');
    return dot > 0 ? segment.substring(0, dot) : segment;
  }

  static String _dioMessage(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
        return '连接超时';
      case DioExceptionType.sendTimeout:
        return '请求超时';
      case DioExceptionType.receiveTimeout:
        return '响应超时';
      case DioExceptionType.badResponse:
        return 'HTTP ${error.response?.statusCode ?? -1}';
      case DioExceptionType.cancel:
        return '请求已取消';
      case DioExceptionType.connectionError:
        return '网络连接失败';
      case DioExceptionType.badCertificate:
        return '证书校验失败';
      case DioExceptionType.transformTimeout:
        return '转换超时';
      case DioExceptionType.unknown:
        break;
    }
    return error.error?.toString() ?? '网络请求失败';
  }
}
