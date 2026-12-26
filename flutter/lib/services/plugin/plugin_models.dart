import 'dart:convert';
import 'dart:math';

import '../../data/models/models.dart';

/// 第三方音源音质，与 iOS `ThirdPartyAudioQuality` 对齐（rawValue 可直接写入 SharedPreferences）。
enum ThirdPartyAudioQuality {
  kb128('128k'),
  kb320('320k'),
  flac('flac'),
  flac24bit('flac24bit'),
  hires('hires'),
  atmos('atmos'),
  atmosPlus('atmos_plus'),
  master('master');

  const ThirdPartyAudioQuality(this.rawValue);

  final String rawValue;

  static const storageKey = 'glass.thirdPartyAudioQuality';
  static const downloadStorageKey = 'glass.downloadAudioQuality';

  /// 兼容第三方脚本常见的音质别名（例如 24bit / lossless）。
  static ThirdPartyAudioQuality? fromSourceValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    switch (normalized) {
      case '128':
      case '128k':
      case 'low':
      case 'standard':
        return kb128;
      case '320':
      case '320k':
      case 'high':
      case 'exhigh':
        return kb320;
      case 'flac':
      case 'lossless':
        return flac;
      case '24bit':
      case 'flac24':
      case 'flac24bit':
      case 'hires24':
        return flac24bit;
      case 'hires':
      case 'highres':
      case 'high-resolution':
        return hires;
      case 'atmos':
      case 'dolby':
        return atmos;
      case 'atmosplus':
      case 'atmos_plus':
      case 'dolbyplus':
        return atmosPlus;
      case 'master':
      case 'masterquality':
        return master;
    }
    return null;
  }

  static ThirdPartyAudioQuality fromSourceValueOrDefault(
    String? raw, [
    ThirdPartyAudioQuality fallback = kb320,
  ]) => fromSourceValue(raw) ?? fallback;

  /// 当前第三方音源优先音质（iOS `ThirdPartyAudioQuality.current`）。
  static ThirdPartyAudioQuality current(String? stored) =>
      fromSourceValueOrDefault(stored);

  String get displayName {
    switch (this) {
      case kb128:
        return '128k';
      case kb320:
        return '320k';
      case flac:
        return '无损 FLAC';
      case flac24bit:
        return 'FLAC 24 位';
      case hires:
        return 'Hi-Res';
      case atmos:
        return 'Atmos';
      case atmosPlus:
        return 'Atmos+';
      case master:
        return 'Master';
    }
  }

  /// 网易云 player/url 的 level 参数。
  String get neteaseLevel {
    switch (this) {
      case kb128:
        return 'standard';
      case kb320:
        return 'exhigh';
      case flac:
        return 'lossless';
      case flac24bit:
      case hires:
      case atmos:
      case atmosPlus:
      case master:
        return 'hires';
    }
  }

  /// QQ vkey 的 br 参数。
  String get qqBR {
    switch (this) {
      case kb128:
        return 'M500';
      case kb320:
        return 'M800';
      case flac:
      case flac24bit:
      case hires:
      case atmos:
      case atmosPlus:
      case master:
        return 'F000';
    }
  }

  /// 官方接口所能理解的音质档位。
  AudioQuality get glassQuality {
    switch (this) {
      case kb128:
        return AudioQuality.standard;
      case kb320:
        return AudioQuality.exhigh;
      case flac:
        return AudioQuality.lossless;
      case flac24bit:
      case hires:
      case atmos:
      case atmosPlus:
      case master:
        return AudioQuality.hires;
    }
  }

  /// 官方音质档位 → 第三方档位（下载设置等场景）。
  static ThirdPartyAudioQuality fromAudioQuality(AudioQuality quality) {
    switch (quality) {
      case AudioQuality.standard:
        return kb128;
      case AudioQuality.higher:
      case AudioQuality.exhigh:
        return kb320;
      case AudioQuality.lossless:
        return flac;
      case AudioQuality.hires:
        return hires;
    }
  }

  String get defaultFileExtension {
    switch (this) {
      case kb128:
      case kb320:
        return 'mp3';
      case flac:
      case flac24bit:
      case hires:
      case atmos:
      case atmosPlus:
      case master:
        return 'flac';
    }
  }

  /// 按第三方接口的平台代码返回可用档位。
  static List<ThirdPartyAudioQuality> supported(String providerCode) {
    switch (providerCode.trim().toLowerCase()) {
      case 'kw':
      case 'mg':
        return const [kb128, kb320, flac, flac24bit, hires];
      case 'kg':
        return const [kb128, kb320, flac, flac24bit, hires, atmos, master];
      case 'tx':
        return ThirdPartyAudioQuality.values;
      case 'wy':
        return const [kb128, kb320, flac, flac24bit, hires, atmos, master];
      case 'git':
        return const [kb128, kb320, flac];
      default:
        return ThirdPartyAudioQuality.values;
    }
  }

  static List<ThirdPartyAudioQuality> supportedFor(SongSource source) {
    switch (source) {
      case SongSource.netease:
        return supported('wy');
      case SongSource.qq:
        return supported('tx');
      case SongSource.kugou:
        return supported('kg');
      case SongSource.plugin:
        return ThirdPartyAudioQuality.values;
    }
  }

  /// 从高到低的降级链。
  List<ThirdPartyAudioQuality> get fallbackChain {
    switch (this) {
      case kb128:
        return const [kb128];
      case kb320:
        return const [kb320, kb128];
      case flac:
        return const [flac, kb320, kb128];
      case flac24bit:
        return const [flac24bit, flac, kb320, kb128];
      case hires:
        return const [hires, flac24bit, flac, kb320, kb128];
      case atmos:
        return const [atmos, hires, flac24bit, flac, kb320, kb128];
      case atmosPlus:
        return const [atmosPlus, atmos, hires, flac24bit, flac, kb320, kb128];
      case master:
        return const [
          master,
          atmosPlus,
          atmos,
          hires,
          flac24bit,
          flac,
          kb320,
          kb128,
        ];
    }
  }
}

/// 音源类型（iOS 以字符串保存：musicfree / script / keyword / ...）。
enum PluginKind {
  /// MusicFree 插件（module.exports 导出 search / getMediaSource / getLyric ...）
  musicfree,

  /// LX Music 源脚本（globalThis.lx + EVENT_NAMES.request）
  lx,

  /// 其它可执行脚本（Baka / cerumusic 等，导出 musicUrl / getMusicUrl）
  script,

  /// URL 模板音源（HTTP 接口，占位符 {id} {source} {quality}）
  http;

  String get storageValue {
    switch (this) {
      case musicfree:
        return 'musicfree';
      case lx:
        return 'lx';
      case script:
        return 'script';
      case http:
        return 'http';
    }
  }

  /// 是否属于“可执行脚本”音源（走 QuickJS）。
  bool get isScript => this == musicfree || this == lx || this == script;

  static PluginKind fromStorage(String? raw, {String? script}) {
    final value = (raw ?? '').trim().toLowerCase();
    if (value == 'musicfree') return PluginKind.musicfree;
    if (value == 'lx' || value == 'lxmusic' || value == 'lx-music') {
      return PluginKind.lx;
    }
    if (value.contains('script')) return PluginKind.script;
    // 保存过脚本内容但类型未知的，一律按脚本处理
    if ((script ?? '').trim().isNotEmpty) return PluginKind.script;
    return PluginKind.http;
  }
}

final Random _pluginIdRandom = Random.secure();

/// 与 iOS UUID 格式一致的新 id。
String newPluginId() {
  const hex = '0123456789abcdef';
  final buffer = StringBuffer();
  for (var i = 0; i < 32; i++) {
    if (i == 12) {
      buffer.write('4');
    } else if (i == 16) {
      buffer.write(hex[8 + _pluginIdRandom.nextInt(4)]);
    } else {
      buffer.write(hex[_pluginIdRandom.nextInt(16)]);
    }
  }
  final raw = buffer.toString();
  return '${raw.substring(0, 8)}-${raw.substring(8, 12)}-'
      '${raw.substring(12, 16)}-${raw.substring(16, 20)}-${raw.substring(20, 32)}';
}

/// 第三方音源 / 插件配置，字段与 iOS `ThirdPartySource`（UnblockSourceStore）对齐。
///
/// `headers` 同时承担 iOS 里的“元数据”角色（version / platform / srcUrl / qualities ...）。
class PluginSource {
  const PluginSource({
    required this.id,
    required this.name,
    required this.kind,
    this.rawKind,
    this.template = '',
    this.urlPath = 'url',
    this.headers = const {},
    this.quality = '320k',
    this.script,
    this.enabled = true,
    this.platform,
    this.version,
    this.sourceUrl,
    this.updatedAt,
    this.builtIn = false,
  });

  factory PluginSource.create({
    String? id,
    required String name,
    required PluginKind kind,
    String? rawKind,
    String template = '',
    String urlPath = 'url',
    Map<String, String> headers = const {},
    String quality = '320k',
    String? script,
    bool enabled = true,
    String? sourceUrl,
    int? updatedAt,
    bool builtIn = false,
  }) {
    return PluginSource(
      id: id ?? newPluginId(),
      name: name,
      kind: kind,
      rawKind: rawKind ?? kind.storageValue,
      template: template,
      urlPath: urlPath,
      headers: headers,
      quality: quality,
      script: script,
      enabled: enabled,
      platform: platformOf(headers),
      version: headers['version'],
      sourceUrl: sourceUrl ?? headers['pluginUrl'],
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
      builtIn: builtIn,
    );
  }

  /// 平台代码 / MusicFree platform：优先 headers.platform，其次 headers.source。
  static String? platformOf(Map<String, String> headers) {
    final direct = headers['platform'];
    if (direct != null && direct.isNotEmpty) return direct;
    final src = headers['source'];
    if (src != null && src.isNotEmpty) return src;
    return null;
  }

  final String id;
  final String name;

  /// 规范化类型（用于运行时分派）。
  final PluginKind kind;

  /// iOS 原始 kind 字符串（musicfree / script / keyword / 自定义），JSON 往返保留。
  final String? rawKind;

  /// 请求 URL 模板，支持 {id}、{source}、{quality} 等占位符。
  final String template;
  final String urlPath;

  /// 可选请求头与内置元数据（version / platform / srcUrl / qualities / apiKey ...）。
  final Map<String, String> headers;
  final String quality;

  /// 脚本内容（LX / MusicFree / 其它）。
  final String? script;
  final bool enabled;

  /// MusicFree 插件 platform（或模板音源的平台代码 wy / tx / kg）。
  final String? platform;
  final String? version;

  /// 导入来源（订阅 URL / 插件 srcUrl），管理页“更新”用。
  final String? sourceUrl;
  final int? updatedAt;
  final bool builtIn;

  /// iOS `isScriptSource`：类型含 script 或带有脚本内容。
  bool get isScriptSource => kind.isScript || (script ?? '').trim().isNotEmpty;

  bool get isMusicFree => kind == PluginKind.musicfree;

  /// 脚本 `@update_url` / `@updateUrl` 头，或 MusicFree 插件声明的 srcUrl。
  String? get updateUrl =>
      headers['update_url'] ??
      headers['updateUrl'] ??
      sourceUrl ??
      headers['srcUrl'];

  String get displayKind {
    switch (kind) {
      case PluginKind.musicfree:
        return 'MusicFree';
      case PluginKind.lx:
        return 'LX';
      case PluginKind.script:
        return '脚本';
      case PluginKind.http:
        return '接口';
    }
  }

  PluginSource copyWith({
    String? id,
    String? name,
    PluginKind? kind,
    String? rawKind,
    String? template,
    String? urlPath,
    Map<String, String>? headers,
    String? quality,
    String? script,
    bool? enabled,
    String? platform,
    String? version,
    String? sourceUrl,
    int? updatedAt,
    bool? builtIn,
  }) {
    final mergedHeaders = headers ?? this.headers;
    return PluginSource(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      rawKind: rawKind ?? this.rawKind,
      template: template ?? this.template,
      urlPath: urlPath ?? this.urlPath,
      headers: mergedHeaders,
      quality: quality ?? this.quality,
      script: script ?? this.script,
      enabled: enabled ?? this.enabled,
      platform: platform ?? platformOf(mergedHeaders),
      version: version ?? mergedHeaders['version'],
      sourceUrl: sourceUrl ?? this.sourceUrl,
      updatedAt: updatedAt ?? this.updatedAt,
      builtIn: builtIn ?? this.builtIn,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'kind': rawKind ?? kind.storageValue,
    'type': kind.storageValue,
    'template': template,
    'urlPath': urlPath,
    'headers': headers,
    'quality': quality,
    if (script != null) 'script': script,
    'enabled': enabled,
    if (platform != null) 'platform': platform,
    if (version != null) 'version': version,
    if (sourceUrl != null) 'sourceUrl': sourceUrl,
    if (updatedAt != null) 'updatedAt': updatedAt,
    if (builtIn) 'builtIn': true,
  };

  factory PluginSource.fromJson(Map<String, dynamic> json) {
    final script = jsonTextOrNull(json['script']);
    final headers = <String, String>{};
    final rawHeaders = json['headers'];
    if (rawHeaders is Map) {
      rawHeaders.forEach((key, value) {
        final text = jsonText(value);
        if (text.isNotEmpty) headers[key.toString()] = text;
      });
    }
    final rawKind = jsonTextOrNull(json['kind']);
    final type = jsonTextOrNull(json['type']);
    final kind = PluginKind.fromStorage(type ?? rawKind, script: script);
    final headerPlatform = platformOf(headers);
    return PluginSource(
      id: jsonText(json['id']).isEmpty ? newPluginId() : jsonText(json['id']),
      name: jsonText(json['name'], '未命名音源'),
      kind: kind,
      rawKind: rawKind,
      template: jsonText(json['template']),
      urlPath: jsonText(json['urlPath'], 'url'),
      headers: headers,
      quality: jsonText(json['quality'], headers['quality'] ?? '320k'),
      script: script,
      enabled: jsonBool(json['enabled'], true),
      platform: jsonTextOrNull(json['platform']) ?? headerPlatform,
      version: jsonTextOrNull(json['version']) ?? headers['version'],
      sourceUrl:
          jsonTextOrNull(json['sourceUrl'] ?? json['pluginUrl']) ??
          headers['pluginUrl'],
      updatedAt: json['updatedAt'] is num
          ? (json['updatedAt'] as num).toInt()
          : null,
      builtIn: jsonBool(json['builtIn'], false),
    );
  }

  /// 与 iOS `ThirdPartySource` 的 JSON 字段兼容（可直接解码 iOS 备份数组）。
  static List<PluginSource> listFromJson(dynamic raw) {
    final list = raw is String ? _decodeList(raw) : raw;
    return asJsonList(list)
        .whereType<Map>()
        .map((item) => PluginSource.fromJson(asJsonMap(item)))
        .toList();
  }

  static List<dynamic> _decodeList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded : const [];
    } catch (_) {
      return const [];
    }
  }

  static List<Map<String, dynamic>> listToJson(List<PluginSource> sources) =>
      sources.map((source) => source.toJson()).toList();
}

/// 插件 / 脚本错误。消息为给 UI 展示的中文文本（与 iOS `PluginError` 一致）。
enum PluginErrorKind {
  timeout,
  script,
  unsupported,
  invalidPlugin,
  isolateCrash,
  unavailable,
}

class PluginException implements Exception {
  const PluginException(this.kind, [this.detail = '']);

  final PluginErrorKind kind;
  final String detail;

  String get message {
    switch (kind) {
      case PluginErrorKind.timeout:
        return '脚本执行超时';
      case PluginErrorKind.script:
        return '脚本错误：$detail';
      case PluginErrorKind.unsupported:
        return '插件不支持：$detail';
      case PluginErrorKind.invalidPlugin:
        return '无效插件：$detail';
      case PluginErrorKind.isolateCrash:
        return '脚本运行环境已崩溃${detail.isEmpty ? '' : '（$detail）'}';
      case PluginErrorKind.unavailable:
        return detail.isEmpty ? '插件无法加载' : detail;
    }
  }

  @override
  String toString() => message;
}

/// 第三方解析结果（URL + 来源名 + 音质），对应 iOS `UnblockService.Resolved`。
class UnblockResolved {
  const UnblockResolved({
    required this.url,
    required this.source,
    this.quality = ThirdPartyAudioQuality.kb320,
    this.headers = const {},
  });

  final Uri url;
  final String source;
  final ThirdPartyAudioQuality quality;
  final Map<String, String> headers;
}

/// 播放地址解析结果，附带插件要求的请求头（MusicFree getMediaSource 可返回 headers）。
class ResolvedAudioWithHeaders extends ResolvedAudio {
  const ResolvedAudioWithHeaders({
    required super.url,
    required super.song,
    super.freeTrial = false,
    super.quality,
    super.br,
    this.headers = const {},
    this.sourceName,
  });

  final Map<String, String> headers;
  final String? sourceName;
}

/// JSON 编码（脚本参数 / 结果统一走 JSON 字符串，与 iOS 宿主一致）。
String jsonEncodeForJs(Object? value) => jsonEncode(value);

dynamic jsonDecodeOrNull(String raw) {
  try {
    return jsonDecode(raw);
  } catch (_) {
    return null;
  }
}
