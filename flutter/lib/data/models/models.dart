import 'dart:convert';
import 'dart:math' as math;

/// 音质档位，与 iOS `GlassAudioQuality` 对齐。
enum AudioQuality {
  standard,
  higher,
  exhigh,
  lossless,
  hires;

  String get id => name;

  /// 网易云 songURL 的 level 参数 / QQ BR / 酷狗 quality 映射见各 API。
  static const storageKey = 'glass.audioQuality';

  static AudioQuality fromStorage(String? raw) {
    for (final quality in AudioQuality.values) {
      if (quality.name == raw) return quality;
    }
    return AudioQuality.hires;
  }

  /// 降级链：从当前档位向下尝试。
  List<AudioQuality> get fallbackChain {
    switch (this) {
      case AudioQuality.hires:
        return const [
          AudioQuality.hires,
          AudioQuality.lossless,
          AudioQuality.exhigh,
          AudioQuality.higher,
          AudioQuality.standard,
        ];
      case AudioQuality.lossless:
        return const [
          AudioQuality.lossless,
          AudioQuality.exhigh,
          AudioQuality.higher,
          AudioQuality.standard,
        ];
      case AudioQuality.exhigh:
        return const [
          AudioQuality.exhigh,
          AudioQuality.higher,
          AudioQuality.standard,
        ];
      case AudioQuality.higher:
        return const [AudioQuality.higher, AudioQuality.standard];
      case AudioQuality.standard:
        return const [AudioQuality.standard];
    }
  }
}

/// 歌曲来源。plugin 为后续 MusicFree 阶段预留。
enum SongSource {
  netease,
  qq,
  kugou,
  plugin;

  static SongSource fromRaw(dynamic raw) {
    final value = raw?.toString();
    for (final source in SongSource.values) {
      if (source.name == value) return source;
    }
    return SongSource.netease;
  }
}

// MARK: - JSON helpers (defensive; reverse-engineered APIs are inconsistent)

Map<String, dynamic> asJsonMap(dynamic value) {
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  return const {};
}

List<dynamic> asJsonList(dynamic value) {
  if (value is List) return value;
  return const [];
}

List<Map<String, dynamic>> asJsonMapList(dynamic value) {
  return asJsonList(value)
      .whereType<Map>()
      .map(asJsonMap)
      .toList(growable: false);
}

String jsonText(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  if (value is String) return value.trim();
  if (value is num || value is bool) return value.toString();
  return fallback;
}

String? jsonTextOrNull(dynamic value) {
  final text = jsonText(value);
  return text.isEmpty ? null : text;
}

int jsonInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

double jsonDouble(dynamic value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim()) ?? fallback;
  return fallback;
}

bool jsonBool(dynamic value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final lower = value.toLowerCase();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  return fallback;
}

/// 稳定 63 位 FNV-1a 哈希（跨进程一致，用于酷狗等没有稳定数字 id 的来源）。
int stableHash(String text) {
  var hash = 0xcbf29ce484222325;
  const prime = 0x00000100000001b3;
  for (final byte in utf8.encode(text)) {
    hash ^= byte;
    hash = (hash * prime) & 0x7fffffffffffffff;
  }
  return hash == 0 ? 1 : hash;
}

String normalizeUrl(dynamic raw) {
  var value = jsonText(raw);
  if (value.isEmpty) return '';
  if (value.startsWith('//')) value = 'https:$value';
  if (value.startsWith('http://')) {
    value = 'https://${value.substring('http://'.length)}';
  }
  return value;
}

String cleanTitle(String value) {
  var text = value
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .replaceAll(
        RegExp(r'\.(mp3|flac|m4a|aac|ogg|wav)$', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return text;
}

class Song {
  const Song({
    required this.id,
    required this.name,
    required this.artists,
    required this.album,
    this.coverUrl,
    required this.duration,
    required this.source,
    this.qqMid,
    this.qqMediaMid,
    this.kugouHash,
    this.kugouAlbumAudioId,
    this.kugouAlbumId,
    this.kugouQualityHashes,
    this.fee = 0,
    this.pluginID,
    this.pluginItemID,
    this.pluginRawJson,
  });

  final int id;
  final String name;
  final String artists;
  final String album;
  final String? coverUrl;

  /// 秒
  final double duration;
  final SongSource source;
  final String? qqMid;
  final String? qqMediaMid;
  final String? kugouHash;
  final String? kugouAlbumAudioId;
  final String? kugouAlbumId;
  final Map<String, String>? kugouQualityHashes;
  final int fee;

  // MusicFree / LX 阶段使用；MVP 不填。
  final String? pluginID;
  final String? pluginItemID;
  final String? pluginRawJson;

  String get identityKey => '${source.name}-$id';

  bool get isVip {
    switch (source) {
      case SongSource.netease:
        return fee == 1 || fee == 4;
      case SongSource.qq:
      case SongSource.kugou:
        return fee != 0;
      case SongSource.plugin:
        return false;
    }
  }

  String get formattedDuration {
    final total = duration.isFinite ? math.max(0, duration.round()) : 0;
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  Song copyWith({
    String? coverUrl,
    String? qqMediaMid,
    String? kugouHash,
    String? kugouAlbumAudioId,
    String? kugouAlbumId,
    Map<String, String>? kugouQualityHashes,
    int? fee,
  }) {
    return Song(
      id: id,
      name: name,
      artists: artists,
      album: album,
      coverUrl: coverUrl ?? this.coverUrl,
      duration: duration,
      source: source,
      qqMid: qqMid,
      qqMediaMid: qqMediaMid ?? this.qqMediaMid,
      kugouHash: kugouHash ?? this.kugouHash,
      kugouAlbumAudioId: kugouAlbumAudioId ?? this.kugouAlbumAudioId,
      kugouAlbumId: kugouAlbumId ?? this.kugouAlbumId,
      kugouQualityHashes: kugouQualityHashes ?? this.kugouQualityHashes,
      fee: fee ?? this.fee,
      pluginID: pluginID,
      pluginItemID: pluginItemID,
      pluginRawJson: pluginRawJson,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'artists': artists,
    'album': album,
    if (coverUrl != null) 'coverURL': coverUrl,
    'duration': duration,
    'source': source.name,
    if (qqMid != null) 'qqMid': qqMid,
    if (qqMediaMid != null) 'qqMediaMid': qqMediaMid,
    if (kugouHash != null) 'kugouHash': kugouHash,
    if (kugouAlbumAudioId != null) 'kugouAlbumAudioId': kugouAlbumAudioId,
    if (kugouAlbumId != null) 'kugouAlbumId': kugouAlbumId,
    if (kugouQualityHashes != null) 'kugouQualityHashes': kugouQualityHashes,
    'fee': fee,
    if (pluginID != null) 'pluginID': pluginID,
    if (pluginItemID != null) 'pluginItemID': pluginItemID,
    if (pluginRawJson != null) 'pluginRawJSON': pluginRawJson,
  };

  factory Song.fromJson(Map<String, dynamic> json) {
    final rawHashes = json['kugouQualityHashes'];
    return Song(
      id: jsonInt(json['id']),
      name: jsonText(json['name']),
      artists: jsonText(json['artists']),
      album: jsonText(json['album']),
      coverUrl: jsonTextOrNull(json['coverURL']),
      duration: jsonDouble(json['duration']),
      source: SongSource.fromRaw(json['source']),
      qqMid: jsonTextOrNull(json['qqMid']),
      qqMediaMid: jsonTextOrNull(json['qqMediaMid']),
      kugouHash: jsonTextOrNull(json['kugouHash']),
      kugouAlbumAudioId: jsonTextOrNull(json['kugouAlbumAudioId']),
      kugouAlbumId: jsonTextOrNull(json['kugouAlbumId']),
      kugouQualityHashes: rawHashes is Map
          ? rawHashes.map(
              (key, value) => MapEntry(key.toString(), jsonText(value)),
            )
          : null,
      fee: jsonInt(json['fee']),
      pluginID: jsonTextOrNull(json['pluginID']),
      pluginItemID: jsonTextOrNull(json['pluginItemID']),
      pluginRawJson: jsonTextOrNull(json['pluginRawJSON']),
    );
  }

  /// 网易云歌曲 JSON（cloudsearch `songs` / playlist `tracks` 等接口字段兼容）。
  static Song? fromNetease(dynamic value) {
    final json = asJsonMap(value);
    final id = jsonInt(json['id']);
    if (id <= 0) return null;
    final artistsArray = asJsonMapList(json['artists'] ?? json['ar']);
    final artists = artistsArray
        .map((item) => jsonText(item['name']))
        .where((name) => name.isNotEmpty)
        .join(' / ');
    final albumDict = asJsonMap(json['album'] ?? json['al']);
    final album = jsonText(albumDict['name']);
    var cover = jsonText(albumDict['picUrl'] ?? albumDict['blurPicUrl']);
    if (cover.isEmpty) cover = jsonText(albumDict['picUrl']);
    final ms = jsonInt(json['duration'] ?? json['dt']);
    return Song(
      id: id,
      name: jsonText(json['name']),
      artists: artists,
      album: album,
      coverUrl: cover.isEmpty ? null : cover,
      duration: ms / 1000.0,
      source: SongSource.netease,
      fee: jsonInt(json['fee']),
    );
  }

  /// QQ 音乐歌曲 JSON（搜索 / 榜单 / 歌单等字段兼容）。
  static Song? fromQQ(dynamic value) {
    final item = asJsonMap(value);
    final mid = jsonText(item['songmid'] ?? item['mid']);
    final sid = jsonInt(item['songid'] ?? item['id']);
    if (mid.isEmpty && sid <= 0) return null;
    final singers = asJsonMapList(item['singer'] ?? item['songer']);
    final artists = singers
        .map((singer) => jsonText(singer['name']))
        .where((name) => name.isNotEmpty)
        .join(' / ');
    final albumDict = asJsonMap(item['album']);
    final albumName = jsonText(albumDict['name'] ?? item['albumname']);
    final albumMid = jsonText(albumDict['mid'] ?? item['albummid']);
    final interval = jsonInt(item['interval']);
    final pay = asJsonMap(item['pay']);
    final fee = jsonInt(item['fee'] ?? pay['pay_play'] ?? pay['payplay']);
    final file = asJsonMap(item['file']);
    final mediaMid = jsonTextOrNull(
      file['media_mid'] ?? item['strMediaMid'] ?? item['media_mid'],
    );
    return Song(
      id: sid > 0 ? sid : stableHash('qq:$mid'),
      name: jsonText(item['songname'] ?? item['name']),
      artists: artists,
      album: albumName,
      coverUrl: albumMid.isEmpty
          ? null
          : 'https://y.gtimg.cn/music/photo_new/T002R300x300M000$albumMid.jpg',
      duration: interval.toDouble(),
      source: SongSource.qq,
      qqMid: mid.isEmpty ? null : mid,
      qqMediaMid: mediaMid,
      fee: fee,
    );
  }

  /// 酷狗歌曲 JSON（移动接口字段大小写混杂；mapping 参考 iOS mapTrack）。
  static Song? fromKugou(dynamic value) {
    final raw = asJsonMap(value);
    final trans = asJsonMap(raw['trans_param'] ?? raw['transParam']);
    final fileName = cleanTitle(jsonText(raw['filename'] ?? raw['FileName']));

    // 搜索接口常见字段：songname / singername / hash / album_id ...
    final qualityHashes = <String, String>{};
    void putHash(String key, dynamic rawHash) {
      final hash = jsonText(rawHash);
      if (hash.isNotEmpty) qualityHashes[key] = hash;
    }

    putHash(
      'standard',
      raw['128hash'] ??
          raw['hash'] ??
          raw['Hash'] ??
          raw['file_hash'] ??
          raw['FileHash'] ??
          trans['ogg_128_hash'],
    );
    putHash(
      'exhigh',
      raw['320hash'] ??
          raw['HQFileHash'] ??
          trans['ogg_320_hash'] ??
          raw['hash'],
    );
    putHash(
      'lossless',
      raw['sqhash'] ?? raw['SQFileHash'] ?? raw['flac_hash'] ?? raw['hash'],
    );
    putHash(
      'hires',
      raw['hrhash'] ??
          raw['high_hash'] ??
          raw['sqhash'] ??
          raw['SQFileHash'] ??
          raw['hash'],
    );

    var hash = jsonText(
      raw['hash'] ??
          raw['Hash'] ??
          raw['file_hash'] ??
          raw['FileHash'] ??
          raw['audio_hash'] ??
          qualityHashes['exhigh'] ??
          qualityHashes['standard'] ??
          qualityHashes['lossless'],
    );
    if (hash.isEmpty) hash = fileName; // 极端情况下文件名为空由下方 guard 拦截
    final albumAudioId = jsonText(
      raw['album_audio_id'] ??
          raw['albumAudioId'] ??
          raw['audio_id'] ??
          raw['audioid'] ??
          raw['MixSongID'] ??
          raw['mixsongid'] ??
          raw['songid'] ??
          raw['id'],
    );

    var title = cleanTitle(
      jsonText(
        raw['songname'] ??
            raw['SongName'] ??
            raw['song_name'] ??
            raw['name'] ??
            raw['title'] ??
            raw['FileName'] ??
            raw['filename'],
      ),
    );
    var artist = cleanTitle(
      jsonText(
        raw['singername'] ??
            raw['SingerName'] ??
            raw['singer_name'] ??
            raw['author_name'] ??
            raw['singer'] ??
            raw['artist'],
      ),
    );
    final fileNameForSplit = cleanTitle(
      jsonText(raw['filename'] ?? raw['FileName']),
    );
    if (fileName.isNotEmpty) {
      final parts = fileNameForSplit.split(' - ');
      if (parts.length >= 2) {
        if (artist.isEmpty) artist = cleanTitle(parts.first);
        if (title.isEmpty || title == fileNameForSplit) {
          title = cleanTitle(parts.skip(1).join(' - '));
        }
      } else if (title.isEmpty) {
        title = fileNameForSplit;
      }
    }
    if (title.isEmpty || (hash.isEmpty && albumAudioId.isEmpty)) return null;

    // 搜索接口的时间字段（秒或毫秒）
    final durationRaw = jsonDouble(
      raw['timelength'] ??
          raw['Duration'] ??
          raw['time_length'] ??
          raw['timelen'] ??
          raw['duration'] ??
          raw['interval'],
    );
    final duration = durationRaw > 1000 ? durationRaw / 1000 : durationRaw;
    var cover = jsonText(
      raw['pic'] ??
          raw['img'] ??
          raw['image'] ??
          raw['cover'] ??
          raw['album_sizable_cover'] ??
          raw['sizable_cover'] ??
          trans['union_cover'],
    );
    if (cover.isEmpty) {
      final albumImage = jsonText(
        raw['Image'] ?? raw['ImageUrl'] ?? raw['AlbumImg'],
      );
      cover = albumImage;
    }
    final album = jsonText(
      raw['album_name'] ??
          raw['AlbumName'] ??
          raw['albumname'] ??
          raw['album'] ??
          asJsonMap(raw['albuminfo'])['name'],
    );
    final stableKey = hash.isNotEmpty ? hash : albumAudioId;
    return Song(
      id: stableHash('kugou:$stableKey'),
      name: title,
      artists: artist.isEmpty
          ? jsonText(raw['h5_author_name'] ?? raw['authors'])
          : artist,
      album: album,
      coverUrl: cover.isEmpty
          ? null
          : normalizeUrl(cover.replaceAll('{size}', '300')),
      duration: duration,
      source: SongSource.kugou,
      kugouHash: hash,
      kugouAlbumAudioId: albumAudioId.isEmpty ? null : albumAudioId,
      kugouAlbumId: jsonTextOrNull(
        raw['album_id'] ?? raw['albumid'] ?? raw['AlbumID'] ?? raw['albumId'],
      ),
      kugouQualityHashes: qualityHashes.isEmpty ? null : qualityHashes,
      fee: _kugouVipFee(raw),
    );
  }

  /// 列表接口常见包装：`{track_info: {...}}` 或字段大小写差异。
  static Song? fromKugouWrapped(dynamic value) {
    final item = asJsonMap(value);
    if (item.containsKey('track_info')) {
      return Song.fromKugou(item['track_info']);
    }
    return Song.fromKugou(item);
  }
}

int _kugouVipFee(Map<String, dynamic> raw) {
  const explicitKeys = {
    'fee',
    'feetype',
    'fee_type',
    'pay_type',
    'paytype',
    'paytype320',
    'pay_type_320',
    'pay_type_sq',
    'media_pay_type',
    'needpay',
    'need_pay',
  };
  const boolKeys = {
    'vip',
    'isvip',
    'is_vip',
    'onlyvipplayable',
    'only_vip_playable',
    'viprequired',
    'vip_required',
    'needvip',
    'need_vip',
  };
  var explicit = 0;
  var privilege = 0;
  var flag = false;

  void walk(dynamic value) {
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key.toString();
        final lower = key.toLowerCase();
        final normalized = lower.replaceAll('_', '').replaceAll('-', '');
        if (explicitKeys.contains(lower) || explicitKeys.contains(normalized)) {
          final candidate = jsonInt(entry.value);
          if (candidate > explicit) explicit = candidate;
        }
        if (lower == 'privilege' ||
            lower == 'media_privilege' ||
            lower == '320privilege' ||
            lower == 'sqprivilege') {
          final candidate = jsonInt(entry.value);
          if (candidate > privilege) privilege = candidate;
        }
        if (boolKeys.contains(lower) || boolKeys.contains(normalized)) {
          final child = entry.value;
          if (child is bool && child) flag = true;
          if (jsonInt(child) > 0) flag = true;
          final text = jsonText(child).toLowerCase();
          if (text == 'true' || text.contains('vip') || text.contains('会员')) {
            flag = true;
          }
        }
        walk(entry.value);
      }
    } else if (value is List) {
      for (final child in value) {
        walk(child);
      }
    }
  }

  walk(raw);
  if (explicit > 0) return explicit;
  if (privilege >= 9) return 1;
  if (flag) return 1;
  return 0;
}

class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    this.coverUrl,
    this.trackCount = 0,
    this.creatorName = '',
    this.specialType = 0,
    required this.source,
  });

  final int id;
  final String name;
  final String? coverUrl;
  final int trackCount;
  final String creatorName;
  final int specialType;
  final SongSource source;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (coverUrl != null) 'coverURL': coverUrl,
    'trackCount': trackCount,
    'creatorName': creatorName,
    'specialType': specialType,
    'source': source.name,
  };

  factory Playlist.fromJson(Map<String, dynamic> json) => Playlist(
    id: jsonInt(json['id']),
    name: jsonText(json['name']),
    coverUrl: jsonTextOrNull(json['coverURL'] ?? json['coverUrl']),
    trackCount: jsonInt(json['trackCount']),
    creatorName: jsonText(json['creatorName']),
    specialType: jsonInt(json['specialType']),
    source: SongSource.fromRaw(json['source']),
  );

  static Playlist? fromNetease(dynamic value) {
    final json = asJsonMap(value);
    final id = jsonInt(json['id']);
    if (id <= 0) return null;
    final picture = jsonText(json['coverImgUrl'] ?? json['picUrl']);
    return Playlist(
      id: id,
      name: jsonText(json['name']),
      coverUrl: picture.isEmpty ? null : picture,
      trackCount: jsonInt(json['trackCount']),
      creatorName: jsonText(asJsonMap(json['creator'])['nickname']),
      specialType: jsonInt(json['specialType']),
      source: SongSource.netease,
    );
  }
}

class GlassTopList {
  const GlassTopList({
    required this.id,
    required this.name,
    this.coverUrl,
    this.updateFrequency = '',
    this.source = SongSource.netease,
  });

  final int id;
  final String name;
  final String? coverUrl;
  final String updateFrequency;
  final SongSource source;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (coverUrl != null) 'coverURL': coverUrl,
    'updateFrequency': updateFrequency,
    'source': source.name,
  };

  factory GlassTopList.fromJson(Map<String, dynamic> json) => GlassTopList(
    id: jsonInt(json['id']),
    name: jsonText(json['name']),
    coverUrl: jsonTextOrNull(json['coverURL']),
    updateFrequency: jsonText(json['updateFrequency']),
    source: SongSource.fromRaw(json['source']),
  );
}

class LyricLine {
  const LyricLine({required this.time, required this.text, this.translation});

  final double time;
  final String text;
  final String? translation;
}

class LyricData {
  const LyricData({this.lrc, this.translationLrc});

  final String? lrc;
  final String? translationLrc;

  bool get isEmpty => (lrc ?? '').trim().isEmpty;
}

class LyricParser {
  const LyricParser._();

  static final RegExp _timeTag = RegExp(
    r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]',
  );
  static final RegExp _offsetTag = RegExp(r'\[offset:([+-]?\d+)\]');

  static List<LyricLine> parse(String? raw, {String? translationRaw}) {
    if (raw == null || raw.trim().isEmpty) return const [];
    final lines = _parseCore(raw, _declaredOffset(raw));
    if (translationRaw == null || translationRaw.trim().isEmpty) return lines;

    final translation = _parseCore(
      translationRaw,
      _declaredOffset(translationRaw),
    );
    final byTime = <String, String>{};
    for (final line in translation) {
      if (line.text.isNotEmpty) byTime[_timeKey(line.time)] = line.text;
    }
    return [
      for (final line in lines)
        LyricLine(
          time: line.time,
          text: line.text,
          translation: byTime[_timeKey(line.time)],
        ),
    ];
  }

  static String _timeKey(double value) => (value * 1000).round().toString();

  static double _declaredOffset(String raw) {
    final match = _offsetTag.firstMatch(raw);
    if (match == null) return 0;
    return (double.tryParse(match.group(1) ?? '') ?? 0) / 1000.0;
  }

  static List<LyricLine> _parseCore(String raw, double offset) {
    final result = <LyricLine>[];
    for (final rawLine in raw.split(RegExp(r'\r\n|\n|\r'))) {
      for (final match in _timeTag.allMatches(rawLine)) {
        final minutes = double.tryParse(match.group(1) ?? '') ?? 0;
        final seconds = double.tryParse(match.group(2) ?? '') ?? 0;
        var fraction = 0.0;
        final fractionText = match.group(3);
        if (fractionText != null && fractionText.isNotEmpty) {
          fraction =
              (double.tryParse(fractionText) ?? 0) /
              math.pow(10, math.max(fractionText.length, 1));
        }
        final text = rawLine.replaceAll(_timeTag, '').trim();
        final time = math.max(0, minutes * 60 + seconds + fraction + offset);
        result.add(LyricLine(time: time.toDouble(), text: text));
      }
    }
    result.sort((a, b) => a.time.compareTo(b.time));
    return result;
  }

  /// 当前时间对应的歌词行下标（二分查找），无匹配返回 null。
  static int? lineIndex(List<LyricLine> lines, double progress) {
    if (lines.isEmpty) return null;
    var low = 0;
    var high = lines.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (lines[mid].time <= progress) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low == 0 ? null : low - 1;
  }
}

class UserProfile {
  const UserProfile({
    required this.platform,
    required this.userId,
    required this.nickname,
    this.avatarUrl,
    this.vipBadge,
    this.vipType = 0,
  });

  final SongSource platform;
  final String userId;
  final String nickname;
  final String? avatarUrl;
  final String? vipBadge;
  final int vipType;

  Map<String, dynamic> toJson() => {
    'platform': platform.name,
    'userId': userId,
    'nickname': nickname,
    if (avatarUrl != null) 'avatarUrl': avatarUrl,
    if (vipBadge != null) 'vipBadge': vipBadge,
    'vipType': vipType,
  };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    platform: SongSource.fromRaw(json['platform']),
    userId: jsonText(json['userId']),
    nickname: jsonText(json['nickname']),
    avatarUrl: jsonTextOrNull(json['avatarUrl']),
    vipBadge: jsonTextOrNull(json['vipBadge']),
    vipType: jsonInt(json['vipType']),
  );
}

class ResolvedAudio {
  const ResolvedAudio({
    required this.url,
    required this.song,
    this.freeTrial = false,
    this.quality,
    this.br,
  });

  final String url;
  final Song song;
  final bool freeTrial;
  final AudioQuality? quality;
  final String? br;
}

/// 解析 Cookie 头为 map。
Map<String, String> parseCookieHeader(String header) {
  final result = <String, String>{};
  for (final part in header.split(';')) {
    final index = part.indexOf('=');
    if (index <= 0) continue;
    final key = part.substring(0, index).trim();
    final value = part.substring(index + 1).trim();
    if (key.isNotEmpty && value.isNotEmpty) result[key] = value;
  }
  return result;
}

String cookieHeaderOf(Map<String, String> cookies) =>
    cookies.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');
