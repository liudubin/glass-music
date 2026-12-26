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

/// 解析为正整数，否则为 null（用于可选 id 字段，0 / 空 / 非法都视为缺失）。
int? jsonIntOrNull(dynamic value) {
  final parsed = jsonInt(value, -1);
  return parsed > 0 ? parsed : null;
}

/// 解析时间戳为 epoch 毫秒：支持毫秒（> 1e11）、秒（num 或数字字符串）以及
/// `yyyy-MM-dd HH:mm:ss` / `yyyy-MM-dd` 字符串（酷狗旧版评论接口；服务器为北京时间，按 UTC+8 解释）。
int jsonTimeMs(dynamic value, [int fallback = 0]) {
  if (value == null) return fallback;
  if (value is num) return _epochSecondsOrMs(value.toDouble());
  final text = value.toString().trim();
  if (text.isEmpty) return fallback;
  final numeric = double.tryParse(text);
  if (numeric != null) return _epochSecondsOrMs(numeric);
  final match = RegExp(
    r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2}))?)?',
  ).firstMatch(text);
  if (match != null) {
    final y = int.parse(match.group(1)!);
    final mo = int.parse(match.group(2)!);
    final d = int.parse(match.group(3)!);
    final h = int.tryParse(match.group(4) ?? '') ?? 0;
    final mi = int.tryParse(match.group(5) ?? '') ?? 0;
    final s = int.tryParse(match.group(6) ?? '') ?? 0;
    if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) {
      final utc = DateTime.utc(y, mo, d, h, mi, s);
      return utc.millisecondsSinceEpoch -
          const Duration(hours: 8).inMilliseconds;
    }
  }
  return fallback;
}

int _epochSecondsOrMs(double value) {
  if (value <= 0) return 0;
  if (value > 100000000000) return value.round(); // 已是毫秒
  return (value * 1000).round();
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

/// 评论正文：只做 trim 与换行归一（保留用户换行，不像 [cleanTitle] 那样折叠空白）。
String commentText(dynamic value) {
  if (value == null) return '';
  if (value is! String) return jsonText(value);
  return value.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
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
    this.neteaseArtistId,
    this.neteaseAlbumId,
    this.qqSingerMid,
    this.qqAlbumMid,
    this.kugouSingerId,
    this.kugouAudioId,
    this.localPath,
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

  // MARK: 歌手主页 / 专辑详情 / 评论所需标识（P1 新增，均可为空，旧持久化 JSON 不含这些键）。
  // 只记录第一位歌手的 id；多歌手歌曲点第二位歌手时 UI 可用 searchArtists(歌手名) 兜底。

  /// 网易云首位歌手 id（`ar[0].id` / `artists[0].id`），用于 artistInfo / artistSongs / artistAlbums。
  final int? neteaseArtistId;

  /// 网易云专辑 id（`al.id` / `album.id`），用于 albumDetail。
  final int? neteaseAlbumId;

  /// QQ 音乐首位歌手 mid（`singer[0].mid`），用于 artistSongs / artistAlbums / artistInfo。
  final String? qqSingerMid;

  /// QQ 音乐专辑 mid（`albummid` / `album.mid`），用于 albumDetail。
  final String? qqAlbumMid;

  /// 酷狗歌手 id（`SingerId[0]` / `Singers[0].id` / `singerid` / `authors[0].base.author_id`）。
  final String? kugouSingerId;

  /// 酷狗 audio_id（`Audioid` / `audio_id`），旧版评论接口按它查询；与 kugouAlbumAudioId
  /// （album_audio_id / MixSongID，用于播放地址）不是同一个 id 空间。
  final String? kugouAudioId;

  /// 本地导入音频文件的绝对路径（Phase 2 本地音乐）；null 表示在线歌曲。
  final String? localPath;

  bool get isLocal => localPath != null && localPath!.isNotEmpty;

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
    int? neteaseArtistId,
    int? neteaseAlbumId,
    String? qqSingerMid,
    String? qqAlbumMid,
    String? kugouSingerId,
    String? kugouAudioId,
    String? localPath,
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
      neteaseArtistId: neteaseArtistId ?? this.neteaseArtistId,
      neteaseAlbumId: neteaseAlbumId ?? this.neteaseAlbumId,
      qqSingerMid: qqSingerMid ?? this.qqSingerMid,
      qqAlbumMid: qqAlbumMid ?? this.qqAlbumMid,
      kugouSingerId: kugouSingerId ?? this.kugouSingerId,
      kugouAudioId: kugouAudioId ?? this.kugouAudioId,
      localPath: localPath ?? this.localPath,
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
    if (neteaseArtistId != null) 'neteaseArtistId': neteaseArtistId,
    if (neteaseAlbumId != null) 'neteaseAlbumId': neteaseAlbumId,
    if (qqSingerMid != null) 'qqSingerMid': qqSingerMid,
    if (qqAlbumMid != null) 'qqAlbumMid': qqAlbumMid,
    if (kugouSingerId != null) 'kugouSingerId': kugouSingerId,
    if (kugouAudioId != null) 'kugouAudioId': kugouAudioId,
    if (localPath != null) 'localPath': localPath,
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
      neteaseArtistId: jsonIntOrNull(json['neteaseArtistId']),
      neteaseAlbumId: jsonIntOrNull(json['neteaseAlbumId']),
      qqSingerMid: jsonTextOrNull(json['qqSingerMid']),
      qqAlbumMid: jsonTextOrNull(json['qqAlbumMid']),
      kugouSingerId: jsonTextOrNull(json['kugouSingerId']),
      kugouAudioId: jsonTextOrNull(json['kugouAudioId']),
      localPath: jsonTextOrNull(json['localPath']),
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
      neteaseArtistId: jsonIntOrNull(
        artistsArray.isEmpty ? null : artistsArray.first['id'],
      ),
      neteaseAlbumId: jsonIntOrNull(albumDict['id']),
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
      qqSingerMid: jsonTextOrNull(
        singers.isEmpty ? null : singers.first['mid'],
      ),
      qqAlbumMid: albumMid.isEmpty ? null : albumMid,
    );
  }

  /// 酷狗歌曲 JSON（移动接口字段大小写混杂；mapping 参考 iOS mapTrack）。
  /// 同时兼容 openapi 作者歌曲接口的嵌套形态（`audio_name` / `audio_info.hash` / `authors[]`）。
  static Song? fromKugou(dynamic value) {
    final raw = asJsonMap(value);
    final trans = asJsonMap(raw['trans_param'] ?? raw['transParam']);
    final audioInfo = asJsonMap(raw['audio_info']);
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
          trans['ogg_128_hash'] ??
          audioInfo['hash'],
    );
    putHash(
      'exhigh',
      raw['320hash'] ??
          raw['HQFileHash'] ??
          trans['ogg_320_hash'] ??
          audioInfo['hash_320'] ??
          raw['hash'],
    );
    putHash(
      'lossless',
      raw['sqhash'] ??
          raw['SQFileHash'] ??
          raw['flac_hash'] ??
          audioInfo['hash_flac'] ??
          raw['hash'],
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
          audioInfo['hash'] ??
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
            raw['audio_name'] ??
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
          raw['interval'] ??
          audioInfo['timelength'],
    );
    final duration = durationRaw > 1000 ? durationRaw / 1000 : durationRaw;
    var cover = jsonText(
      raw['pic'] ??
          raw['img'] ??
          raw['image'] ??
          raw['cover'] ??
          raw['album_sizable_cover'] ??
          raw['sizable_cover'] ??
          trans['union_cover'] ??
          asJsonMap(
            asJsonMap(raw['copyright'])['trans_param_departed'],
          )['union_cover'],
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
    // openapi 作者歌曲接口的 authors[] 形态（author_name / base.author_id）。
    final authors = asJsonMapList(raw['authors']);
    final authorNames = authors
        .map(
          (author) => jsonText(
            author['author_name'] ?? asJsonMap(author['base'])['author_name'],
          ),
        )
        .where((name) => name.isNotEmpty)
        .join(' / ');
    if (artist.isEmpty && authorNames.isNotEmpty) artist = authorNames;
    String? firstOf(dynamic value) {
      if (value is List) {
        for (final item in value) {
          final text = jsonTextOrNull(
            item is Map ? item['id'] ?? item['base'] : item,
          );
          if (text != null) return text;
        }
        return null;
      }
      return jsonTextOrNull(value);
    }

    final firstAuthor = authors.isEmpty ? const {} : authors.first;
    final firstSinger = asJsonMapList(raw['Singers']);
    final singerId =
        firstOf(raw['singerid']) ??
        firstOf(raw['SingerId']) ??
        firstOf(raw['singer_id']) ??
        firstOf(raw['author_id']) ??
        firstOf(asJsonMap(firstAuthor['base'])['author_id']) ??
        firstOf(firstAuthor['author_id']) ??
        (firstSinger.isEmpty ? null : firstOf(firstSinger.first['id']));
    return Song(
      id: stableHash('kugou:$stableKey'),
      name: title,
      artists: artist.isEmpty
          ? cleanTitle(jsonText(raw['h5_author_name']))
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
      kugouSingerId: singerId,
      kugouAudioId: jsonTextOrNull(
        raw['audio_id'] ?? raw['Audioid'] ?? raw['audioId'],
      ),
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

// MARK: - 评论（对齐 iOS SongComment；time 统一为 epoch 毫秒）

class SongComment {
  const SongComment({
    required this.id,
    required this.content,
    this.userId = '',
    this.nickname = '',
    this.avatarUrl,
    this.time = 0,
    this.likedCount = 0,
    this.isHot = false,
    this.replies = const [],
  });

  /// 平台原始评论 id（QQ 为 `rootcommentid_commentid` 字符串，统一存 String）。
  final String id;
  final String content;
  final String userId;
  final String nickname;
  final String? avatarUrl;

  /// epoch 毫秒；0 表示未知。
  final int time;
  final int likedCount;

  /// 热评（网易云 hotComments / QQ 热门评论 / 酷狗首页）。
  final bool isHot;

  /// 楼中楼回复（QQ middlecommentcontent；网易云 / 酷狗目前为空）。
  final List<SongComment> replies;

  DateTime? get dateTime =>
      time <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(time);

  SongComment copyWith({bool? isHot}) => SongComment(
    id: id,
    content: content,
    userId: userId,
    nickname: nickname,
    avatarUrl: avatarUrl,
    time: time,
    likedCount: likedCount,
    isHot: isHot ?? this.isHot,
    replies: replies,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'content': content,
    'userId': userId,
    'nickname': nickname,
    if (avatarUrl != null) 'avatarUrl': avatarUrl,
    'time': time,
    'likedCount': likedCount,
    'isHot': isHot,
    'replies': replies.map((reply) => reply.toJson()).toList(),
  };

  factory SongComment.fromJson(Map<String, dynamic> json) => SongComment(
    id: jsonText(json['id']),
    content: jsonText(json['content']),
    userId: jsonText(json['userId']),
    nickname: jsonText(json['nickname']),
    avatarUrl: jsonTextOrNull(json['avatarUrl']),
    time: jsonInt(json['time']),
    likedCount: jsonInt(json['likedCount']),
    isHot: jsonBool(json['isHot']),
    replies: asJsonMapList(json['replies'])
        .map(SongComment.fromJson)
        .toList(growable: false),
  );

  /// 网易云评论 JSON（`commentId` / `user.nickname` / `user.avatarUrl` / `time` 毫秒 / `likedCount`）。
  factory SongComment.fromNetease(dynamic value, {bool isHot = false}) {
    final json = asJsonMap(value);
    final id = jsonInt(json['commentId'] ?? json['commentid']);
    final content = commentText(json['content']);
    if (id <= 0 || content.isEmpty) {
      return SongComment(id: id.toString(), content: content, isHot: isHot);
    }
    final user = asJsonMap(json['user'] ?? json['beUser']);
    final replies = asJsonMapList(
      json['replies'] ?? json['replys'] ?? json['comments'],
    );
    return SongComment(
      id: id.toString(),
      content: content,
      userId: jsonText(user['userId'] ?? user['userid']),
      nickname: cleanTitle(jsonText(user['nickname'])),
      avatarUrl: jsonTextOrNull(normalizeUrl(user['avatarUrl'])),
      time: jsonTimeMs(json['time'] ?? json['createTime']),
      likedCount: jsonInt(json['likedCount'] ?? json['liked_count']),
      isHot: isHot,
      replies: replies
          .where((reply) => jsonInt(reply['commentId']) != id)
          .map((reply) => SongComment.fromNetease(reply, isHot: false))
          .where((reply) => reply.content.isNotEmpty)
          .toList(growable: false),
    );
  }

  /// QQ 音乐评论 JSON（fcg_global_comment_h5：`rootcommentcontent` / `nick` / `avatarurl` /
  /// `time` 秒 / `praisenum` / `middlecommentcontent[]` 楼中楼）。
  factory SongComment.fromQQ(dynamic value, {bool isHot = false}) {
    final json = asJsonMap(value);
    final rootId = jsonText(json['rootcommentid']);
    final commentId = jsonText(json['commentid'] ?? json['commentidstr']);
    final key = '${rootId}_$commentId';
    String content = decodeQQCommentEmoji(
      jsonText(
        json['rootcommentcontent'] ??
            json['content'] ??
            json['rootcommentcontentstr'],
      ),
    ).replaceAll(r'\n', '\n').trim();
    if (content.isEmpty) {
      content = jsonText(json['rootcommentcontent'])
          .replaceAll(r'\n', '\n')
          .trim();
    }
    var nick = jsonText(json['nick']);
    if (nick.isEmpty) nick = jsonText(json['rootcommentnick']);
    if (nick.startsWith('@')) nick = nick.substring(1);
    final replies = <SongComment>[];
    for (final reply in asJsonMapList(json['middlecommentcontent'])) {
      final replyContent = decodeQQCommentEmoji(
        jsonText(reply['subcommentcontent']),
      ).replaceAll(r'\n', '\n').trim();
      if (replyContent.isEmpty) continue;
      var replyNick = jsonText(reply['replynick']);
      if (replyNick.startsWith('@')) replyNick = replyNick.substring(1);
      var replyTo = jsonText(reply['replyednick']);
      if (replyTo.startsWith('@')) replyTo = replyTo.substring(1);
      replies.add(
        SongComment(
          id: jsonText(reply['subcommentid'] ?? reply['subcommentidstr']),
          content: replyTo.isEmpty ? replyContent : '回复 $replyTo：$replyContent',
          nickname: replyNick,
          time: jsonTimeMs(reply['time'] ?? json['subcommenttime']),
          likedCount: jsonInt(reply['praisenum']),
        ),
      );
    }
    return SongComment(
      id: key,
      content: content,
      userId: jsonText(
        json['encrypt_uin'] ?? json['uin'] ?? json['rootcommentuin'],
      ),
      nickname: nick,
      avatarUrl: jsonTextOrNull(normalizeUrl(json['avatarurl'])),
      time: jsonTimeMs(json['time']),
      likedCount: jsonInt(json['praisenum'] ?? json['praisenumstr']),
      // QQ 原始数据几乎所有评论都带 is_hot=1，不能据此分栏；热评只认 hot_comment 列表（isHot 参数）。
      isHot: isHot,
      replies: replies,
    );
  }

  /// 酷狗评论 JSON（旧版 commentsv2/getCommentWithLike：`content` / `user_name` / `user_pic` /
  /// `addtime` "yyyy-MM-dd HH:mm:ss" 或 `score` 秒 / `like.likenum`；新版 cmtlist 字段同名兼容）。
  factory SongComment.fromKugou(dynamic value, {bool isHot = false}) {
    final json = asJsonMap(value);
    final content = commentText(
      json['content'] ??
          json['comment_content'] ??
          json['commentContent'] ??
          json['text'],
    );
    final id = jsonText(
      json['id'] ?? json['commentid'] ?? json['comment_id'] ?? json['cid'],
    );
    final nickname = cleanTitle(
      jsonText(
        json['user_name'] ??
            json['nick'] ??
            json['nickname'] ??
            json['username'] ??
            json['author_name'],
      ),
    );
    final avatar = jsonText(
      json['user_pic'] ??
          json['avatarurl'] ??
          json['avatar_url'] ??
          json['avatar'] ??
          json['headurl'],
    );
    final like = asJsonMap(json['like']);
    return SongComment(
      id: id.isEmpty
          ? stableHash('kc:$content:${jsonText(json['user_id'])}').toString()
          : id,
      content: content,
      userId: jsonText(json['user_id'] ?? json['userId'] ?? json['uid']),
      nickname: nickname.isEmpty ? '酷狗用户' : nickname,
      avatarUrl: jsonTextOrNull(normalizeUrl(avatar)),
      time: jsonTimeMs(
        json['addtime'] ??
            json['add_time'] ??
            json['time'] ??
            json['timestamp'] ??
            json['created_at'] ??
            json['score'],
      ),
      likedCount: jsonInt(
        like['likenum'] ??
            like['count'] ??
            json['praisenum'] ??
            json['like_count'] ??
            json['likes'],
      ),
      isHot: isHot,
    );
  }
}

/// 评论分页结果（网易云热评 / 最新评论分栏；QQ / 酷狗热评只在首页）。
class SongCommentPage {
  const SongCommentPage({
    this.total = 0,
    this.hot = const [],
    this.comments = const [],
    this.hasMore = false,
  });

  /// 平台返回的评论总数（0 表示未知）。
  final int total;
  final List<SongComment> hot;
  final List<SongComment> comments;

  /// 平台是否还有下一页（网易云按单页是否满页判断；QQ / 酷狗按 total 判断）。
  final bool hasMore;

  /// 热评在前、最新评论在后的平铺列表（供不想分栏的 UI 使用）。
  List<SongComment> get all => [...hot, ...comments];
  bool get isEmpty => hot.isEmpty && comments.isEmpty;
}

// MARK: - 歌手 / 专辑（对齐 iOS Artist / Album；id 统一为 String，带来源前缀由调用方决定）

class ArtistBrief {
  const ArtistBrief({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.source = SongSource.netease,
  });

  /// 网易云为数字 id 字符串；QQ 为 singer mid；酷狗为数字 author_id 字符串（或搜索兜底时的歌手名）。
  final String id;
  final String name;
  final String? avatarUrl;
  final SongSource source;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (avatarUrl != null) 'avatarUrl': avatarUrl,
    'source': source.name,
  };

  factory ArtistBrief.fromJson(Map<String, dynamic> json) => ArtistBrief(
    id: jsonText(json['id']),
    name: jsonText(json['name']),
    avatarUrl: jsonTextOrNull(json['avatarUrl']),
    source: SongSource.fromRaw(json['source']),
  );

  /// 网易云歌手 JSON（cloudsearch type=100 `artists` / `v1/artist` `data.artist`）。
  static ArtistBrief? fromNetease(dynamic value) {
    final json = asJsonMap(value);
    final id = jsonInt(json['id']);
    final name = jsonText(json['name']);
    if (id <= 0 || name.isEmpty) return null;
    return ArtistBrief(
      id: id.toString(),
      name: name,
      avatarUrl: jsonTextOrNull(
        normalizeUrl(
          json['picUrl'] ??
              json['img1v1Url'] ??
              json['cover'] ??
              json['avatar'],
        ),
      ),
      source: SongSource.netease,
    );
  }
}

class ArtistDetail extends ArtistBrief {
  const ArtistDetail({
    required super.id,
    required super.name,
    super.avatarUrl,
    super.source,
    this.backgroundUrl,
    this.songCount = 0,
    this.albumCount = 0,
    this.mvCount = 0,
    this.description = '',
    this.alias = const [],
  });

  final String? backgroundUrl;
  final int songCount;
  final int albumCount;
  final int mvCount;

  /// 简介原文（可能很长，UI 自行截断）。
  final String description;
  final List<String> alias;

  ArtistBrief get brief =>
      ArtistBrief(id: id, name: name, avatarUrl: avatarUrl, source: source);

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    if (backgroundUrl != null) 'backgroundUrl': backgroundUrl,
    'songCount': songCount,
    'albumCount': albumCount,
    'mvCount': mvCount,
    'description': description,
    'alias': alias,
  };

  factory ArtistDetail.fromJson(Map<String, dynamic> json) {
    final brief = ArtistBrief.fromJson(json);
    return ArtistDetail(
      id: brief.id,
      name: brief.name,
      avatarUrl: brief.avatarUrl,
      source: brief.source,
      backgroundUrl: jsonTextOrNull(json['backgroundUrl']),
      songCount: jsonInt(json['songCount']),
      albumCount: jsonInt(json['albumCount']),
      mvCount: jsonInt(json['mvCount']),
      description: jsonText(json['description']),
      alias: asJsonList(json['alias'])
          .map(jsonText)
          .where((item) => item.isNotEmpty)
          .toList(),
    );
  }
}

class AlbumBrief {
  const AlbumBrief({
    required this.id,
    required this.name,
    this.coverUrl,
    this.artistName = '',
    this.artistId,
    this.publishTime,
    this.company = '',
    this.trackCount,
    this.source = SongSource.netease,
  });

  /// 网易云为数字 id 字符串；QQ 为 album mid；酷狗为数字 album_id 字符串。
  final String id;
  final String name;
  final String? coverUrl;
  final String artistName;

  /// 所属歌手 id（与同来源 ArtistBrief.id 同一 id 空间），可能为空。
  final String? artistId;

  /// 发行时间 epoch 毫秒；null 表示未知。
  final int? publishTime;
  final String company;
  final int? trackCount;
  final SongSource source;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (coverUrl != null) 'coverUrl': coverUrl,
    'artistName': artistName,
    if (artistId != null) 'artistId': artistId,
    if (publishTime != null) 'publishTime': publishTime,
    'company': company,
    if (trackCount != null) 'trackCount': trackCount,
    'source': source.name,
  };

  factory AlbumBrief.fromJson(Map<String, dynamic> json) => AlbumBrief(
    id: jsonText(json['id']),
    name: jsonText(json['name']),
    coverUrl: jsonTextOrNull(json['coverUrl'] ?? json['coverURL']),
    artistName: jsonText(json['artistName']),
    artistId: jsonTextOrNull(json['artistId']),
    publishTime: jsonIntOrNull(json['publishTime']),
    company: jsonText(json['company']),
    trackCount: jsonIntOrNull(json['trackCount']),
    source: SongSource.fromRaw(json['source']),
  );

  /// 网易云专辑 JSON（cloudsearch type=10 `albums` / `artist/albums` `hotAlbums` / `album` `album`）。
  static AlbumBrief? fromNetease(dynamic value) {
    final json = asJsonMap(value);
    final id = jsonInt(json['id']);
    final name = jsonText(json['name']);
    if (id <= 0 || name.isEmpty) return null;
    final artist = asJsonMap(json['artist'] ?? json['artists']);
    return AlbumBrief(
      id: id.toString(),
      name: name,
      coverUrl: jsonTextOrNull(
        normalizeUrl(json['picUrl'] ?? json['blurPicUrl']),
      ),
      artistName: jsonText(artist['name']),
      artistId: jsonIntOrNull(artist['id'])?.toString(),
      publishTime: jsonIntOrNull(json['publishTime']),
      company: jsonText(json['company']),
      trackCount: jsonIntOrNull(json['size']),
      source: SongSource.netease,
    );
  }
}

class AlbumDetail extends AlbumBrief {
  const AlbumDetail({
    required super.id,
    required super.name,
    super.coverUrl,
    super.artistName,
    super.artistId,
    super.publishTime,
    super.company,
    super.trackCount,
    super.source,
    this.description = '',
    this.songs = const [],
  });

  final String description;
  final List<Song> songs;

  AlbumBrief get brief => AlbumBrief(
    id: id,
    name: name,
    coverUrl: coverUrl,
    artistName: artistName,
    artistId: artistId,
    publishTime: publishTime,
    company: company,
    trackCount: trackCount,
    source: source,
  );

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    'description': description,
    'songs': songs.map((song) => song.toJson()).toList(),
  };

  factory AlbumDetail.fromJson(Map<String, dynamic> json) {
    final brief = AlbumBrief.fromJson(json);
    return AlbumDetail(
      id: brief.id,
      name: brief.name,
      coverUrl: brief.coverUrl,
      artistName: brief.artistName,
      artistId: brief.artistId,
      publishTime: brief.publishTime,
      company: brief.company,
      trackCount: brief.trackCount,
      source: brief.source,
      description: jsonText(json['description']),
      songs: asJsonMapList(json['songs']).map(Song.fromJson).toList(),
    );
  }
}

/// 云歌单详情（网易云 v6/playlist/detail 等：在 [Playlist] 基础上补充描述 / 标签 / 统计）。
class PlaylistDetail extends Playlist {
  const PlaylistDetail({
    required super.id,
    required super.name,
    super.coverUrl,
    super.trackCount = 0,
    super.creatorName = '',
    super.specialType = 0,
    required super.source,
    this.description = '',
    this.creatorAvatarUrl,
    this.playCount = 0,
    this.subscribedCount = 0,
    this.shareCount = 0,
    this.commentCount = 0,
    this.bookmarked = false,
    this.createTime,
    this.tags = const [],
    this.songs = const [],
  });

  final String description;
  final String? creatorAvatarUrl;
  final int playCount;
  final int subscribedCount;
  final int shareCount;
  final int commentCount;
  final bool bookmarked;

  /// 创建时间 epoch 毫秒；null 表示未知。
  final int? createTime;
  final List<String> tags;

  /// 歌单曲目（只有 [NetEaseApi.playlistDetail] 一次请求填充；列表接口为空）。
  final List<Song> songs;

  Playlist get playlist => Playlist(
    id: id,
    name: name,
    coverUrl: coverUrl,
    trackCount: trackCount,
    creatorName: creatorName,
    specialType: specialType,
    source: source,
  );

  PlaylistDetail copyWith({
    List<Song>? songs,
    bool? bookmarked,
    int? trackCount,
  }) => PlaylistDetail(
    id: id,
    name: name,
    coverUrl: coverUrl,
    trackCount: trackCount ?? this.trackCount,
    creatorName: creatorName,
    specialType: specialType,
    source: source,
    description: description,
    creatorAvatarUrl: creatorAvatarUrl,
    playCount: playCount,
    subscribedCount: subscribedCount,
    shareCount: shareCount,
    commentCount: commentCount,
    bookmarked: bookmarked ?? this.bookmarked,
    createTime: createTime,
    tags: tags,
    songs: songs ?? this.songs,
  );

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    'description': description,
    if (creatorAvatarUrl != null) 'creatorAvatarUrl': creatorAvatarUrl,
    'playCount': playCount,
    'subscribedCount': subscribedCount,
    'shareCount': shareCount,
    'commentCount': commentCount,
    'bookmarked': bookmarked,
    if (createTime != null) 'createTime': createTime,
    'tags': tags,
    'songs': songs.map((song) => song.toJson()).toList(),
  };

  factory PlaylistDetail.fromJson(Map<String, dynamic> json) {
    final base = Playlist.fromJson(json);
    return PlaylistDetail(
      id: base.id,
      name: base.name,
      coverUrl: base.coverUrl,
      trackCount: base.trackCount,
      creatorName: base.creatorName,
      specialType: base.specialType,
      source: base.source,
      description: jsonText(json['description']),
      creatorAvatarUrl: jsonTextOrNull(json['creatorAvatarUrl']),
      playCount: jsonInt(json['playCount']),
      subscribedCount: jsonInt(json['subscribedCount']),
      shareCount: jsonInt(json['shareCount']),
      commentCount: jsonInt(json['commentCount']),
      bookmarked: jsonBool(json['bookmarked']),
      createTime: jsonIntOrNull(json['createTime']),
      tags: asJsonList(json['tags'])
          .map(jsonText)
          .where((item) => item.isNotEmpty)
          .toList(),
      songs: asJsonMapList(json['songs']).map(Song.fromJson).toList(),
    );
  }

  /// 网易云 playlist 对象（`/api/user/playlist` 的列表项 / `/api/v6/playlist/detail` 的 `playlist`）。
  static PlaylistDetail? fromNetease(dynamic value) {
    final json = asJsonMap(value);
    final base = Playlist.fromNetease(json);
    if (base == null) return null;
    final creator = asJsonMap(json['creator']);
    final cover =
        base.coverUrl ?? jsonTextOrNull(json['coverImgUrl'] ?? json['picUrl']);
    return PlaylistDetail(
      id: base.id,
      name: base.name,
      coverUrl: cover,
      trackCount: jsonInt(
        json['trackCount'] ?? asJsonList(json['tracks']).length,
      ),
      creatorName: jsonText(creator['nickname'] ?? base.creatorName),
      specialType: base.specialType,
      source: SongSource.netease,
      description: jsonText(json['description']),
      creatorAvatarUrl: jsonTextOrNull(normalizeUrl(creator['avatarUrl'])),
      playCount: jsonInt(json['playCount']),
      subscribedCount: jsonInt(json['subscribedCount'] ?? json['bookedCount']),
      shareCount: jsonInt(json['shareCount']),
      commentCount: jsonInt(json['commentCount']),
      bookmarked: jsonBool(json['bookmarked']),
      createTime: jsonIntOrNull(json['createTime']),
      tags: asJsonList(json['tags'])
          .map(jsonText)
          .where((item) => item.isNotEmpty)
          .toList(),
    );
  }
}

/// QQ 评论表情 `[em]eXXXXXX[/em]` → Unicode（与 iOS commentEmojis 表一致）。
String decodeQQCommentEmoji(String raw) {
  if (!raw.contains('[em]')) return raw;
  return raw.replaceAllMapped(RegExp(r'\[em\](e\d+)\[/em\]'), (match) {
    return _qqCommentEmojis[match.group(1)] ?? '';
  });
}

const Map<String, String> _qqCommentEmojis = {
  'e400846': '😘',
  'e400874': '😴',
  'e400825': '😃',
  'e400847': '😙',
  'e400835': '😍',
  'e400873': '😳',
  'e400836': '😎',
  'e400867': '😭',
  'e400832': '😊',
  'e400837': '😏',
  'e400875': '😫',
  'e400831': '😉',
  'e400855': '😡',
  'e400823': '😄',
  'e400862': '😨',
  'e400844': '😖',
  'e400841': '😓',
  'e400830': '😈',
  'e400828': '😆',
  'e400833': '😋',
  'e400822': '😀',
  'e400843': '😕',
  'e400829': '😇',
  'e400824': '😂',
  'e400834': '😌',
  'e400877': '😷',
  'e400132': '🍉',
  'e400181': '🍺',
  'e401067': '☕️',
  'e400186': '🥧',
  'e400343': '🐷',
  'e400116': '🌹',
  'e400126': '🍃',
  'e400613': '💋',
  'e401236': '❤️',
  'e400622': '💔',
  'e400637': '💣',
  'e400643': '💩',
  'e400773': '🔪',
  'e400102': '🌛',
  'e401328': '🌞',
  'e400420': '👏',
  'e400914': '🙌',
  'e400408': '👍',
  'e400414': '👎',
  'e401121': '✋',
  'e400396': '👋',
  'e400384': '👉',
  'e401115': '✊',
  'e400402': '👌',
  'e400905': '🙈',
  'e400906': '🙉',
  'e400907': '🙊',
  'e400562': '👻',
  'e400932': '🙏',
  'e400644': '💪',
  'e400611': '💉',
  'e400185': '🎁',
  'e400655': '💰',
  'e400325': '🐥',
  'e400612': '💊',
  'e400198': '🎉',
  'e401685': '⚡️',
  'e400631': '💝',
  'e400768': '🔥',
  'e400432': '👑',
};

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
