import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:dio/dio.dart';

import '../models/models.dart';
import 'api_exception.dart';

/// 酷狗音乐官方接口（MVP 子集，按 iOS KugouMusicAPI.swift 简化移植）。
///
/// 搜索 / 榜单 / 推荐歌单 / 播放地址 / 歌词走酷狗公开接口；播放地址按
/// 新版 v5/url → 网页 getdata → trackercdn i/v2 顺序尝试。VIP 未登录时
/// 可能只返回试听地址，后续 P2 由第三方音源兜底。
class KugouMusicApi {
  factory KugouMusicApi({Dio? dio}) => KugouMusicApi._internal(
    dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 15),
            sendTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 30),
          ),
        ),
    _newGuid(),
  );

  static const String _gateway = 'https://gateway.kugou.com';
  static const String _browserUa =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148';
  static const String _playbackUa =
      'Android15-1070-11083-46-0-DiscoveryDRADProtocol-wifi';
  static const String _androidUa =
      'Android15-1070-11440-46-0-DiscoveryDRADProtocol-wifi';
  static const String _upstreamSongClientVersion = '11430';
  static const String _playAppId = '1005';
  static const String _playClientVersion = '20489';
  static const String _playSignSalt = '57ae12eb6890223e355ccfcb74edf70d';
  static const String _playSalt = 'kgcloudv2';
  static const String _appId = '3116';
  static const String _clientVersion = '11440';

  final Dio _dio;
  final Map<String, String> _auth = {};
  String _guid;

  KugouMusicApi._internal(this._dio, this._guid);

  Map<String, String> get auth => Map.unmodifiable(_auth);

  void clearAuth() {
    _auth.clear();
    _guid = _newGuid();
  }

  String get _mid {
    final value = _auth['KUGOU_API_MID'] ?? _auth['mid'];
    if (value != null && value.isNotEmpty) return value;
    final guid = _guid;
    final digest = crypto.md5.convert(utf8.encode(guid)).toString();
    return BigInt.parse(digest.substring(0, 15), radix: 16).toString();
  }

  String get userId {
    final value = _auth['userid'] ?? _auth['user_id'] ?? '';
    return value.replaceAll(RegExp(r'\D'), '');
  }

  String get token => _auth['token'] ?? '';

  String get dfid {
    final value = _auth['dfid'] ?? _auth['DFID'] ?? '';
    return value.isEmpty ? '-' : value;
  }

  int get vipType =>
      int.tryParse(_auth['vipType'] ?? _auth['vip_type'] ?? '') ?? 0;

  bool get isLoggedIn => userId.isNotEmpty && token.isNotEmpty;

  String get cookieHeader {
    final items = <String, String>{
      'userid': userId,
      'token': token,
      'KUGOU_API_MID': _mid,
      'dfid': dfid,
      if (vipType > 0) 'vipType': '$vipType',
      if (vipType > 0) 'viptype': '$vipType',
    };
    return items.entries
        .where((entry) => entry.value.isNotEmpty)
        .map((entry) => '${entry.key}=${entry.value}')
        .join('; ');
  }

  void importAuth(Map<String, String> auth) {
    _auth
      ..clear()
      ..addAll({
        for (final entry in auth.entries)
          if (entry.key.isNotEmpty && entry.value.isNotEmpty)
            entry.key: entry.value,
      });
    _auth['KUGOU_API_GUID'] ??= _guid;
    _auth['KUGOU_API_MID'] ??= _mid;
  }

  static String _newGuid() {
    final random = Random.secure();
    const chars = '0123456789abcdef';
    String block(int length) => List.generate(
      length,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
    return '${block(8)}-${block(4)}-${block(4)}-${block(4)}-${block(12)}';
  }

  // MARK: - HTTP

  Map<String, dynamic>? _decoded(String text) {
    var raw = text.trim();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return asJsonMap(decoded);
    } catch (_) {
      raw = raw
          .replaceAll('<!--KG_TAG_RES_START-->', '')
          .replaceAll('<!--KG_TAG_RES_END-->', '');
      final start = raw.indexOf('{');
      final end = raw.lastIndexOf('}');
      if (start >= 0 && end > start) {
        try {
          final decoded = jsonDecode(raw.substring(start, end + 1));
          if (decoded is Map) return asJsonMap(decoded);
        } catch (_) {
          // ignore
        }
      }
    }
    return null;
  }

  Future<Map<String, dynamic>> _getJson(
    String url, {
    String? userAgent,
    Map<String, dynamic>? query,
    Map<String, String> headers = const {},
  }) async {
    Response<dynamic> response;
    try {
      response = await _dio.get<dynamic>(
        url,
        queryParameters: query,
        options: Options(
          headers: {'User-Agent': userAgent ?? _browserUa, ...headers},
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
        ),
      );
    } on DioException catch (error) {
      throw ApiException('网络连接失败，请检查网络：${error.message ?? ''}'.trim());
    }
    final status = response.statusCode ?? -1;
    final text = response.data?.toString() ?? '';
    if (status != 200) throw apiErrorFromStatus(status, text);
    final json = _decoded(text);
    if (json == null) throw apiErrorFromDecode(text);
    return json;
  }

  static List<Map<String, dynamic>> _deepArrays(
    dynamic value,
    List<String> names,
  ) {
    final result = <Map<String, dynamic>>[];
    void walk(dynamic node) {
      if (node is List) {
        for (final item in node) {
          if (item is Map) {
            result.add(asJsonMap(item));
          } else {
            walk(item);
          }
        }
      } else if (node is Map) {
        for (final entry in node.entries) {
          if (names.contains(entry.key.toString())) {
            final child = entry.value;
            if (child is List) {
              for (final item in child) {
                if (item is Map) result.add(asJsonMap(item));
              }
            }
          }
          walk(entry.value);
        }
      }
    }

    walk(value);
    return result;
  }

  // MARK: - 搜索

  Future<List<Song>> searchSongs(
    String keyword, {
    int limit = 30,
    int offset = 0,
  }) async {
    final pageSize = min(max(limit, 1), 100);
    final page = max(offset, 0) ~/ pageSize + 1;
    final songs = <Song>[];
    final seen = <String>{};

    Future<void> fetch(Future<Map<String, dynamic>> Function() request) async {
      try {
        final json = await request();
        final rows = _deepArrays(json, [
          'info',
          'songs',
          'song',
          'list',
          'data',
        ]);
        for (final row in rows) {
          final song = Song.fromKugou(row);
          if (song != null && seen.add(song.identityKey)) songs.add(song);
        }
      } catch (_) {
        // try next endpoint
      }
    }

    await fetch(
      () => _getJson(
        'https://songsearch.kugou.com/song_search_v2',
        query: {'keyword': keyword, 'page': '$page', 'pagesize': '$pageSize'},
      ),
    );
    if (songs.isEmpty) {
      await fetch(
        () => _getJson(
          'https://mobilecdn.kugou.com/api/v3/search/song',
          query: {
            'format': 'json',
            'keyword': keyword,
            'page': '$page',
            'pagesize': '$pageSize',
            'showtype': '1',
          },
        ),
      );
    }
    return songs.take(limit).toList();
  }

  Future<List<String>> hotWords() async {
    return const [
      '周杰伦',
      '林俊杰',
      '陈奕迅',
      '薛之谦',
      '邓紫棋',
      '凤凰传奇',
      '五月天',
      '毛不易',
      '告五人',
      '热门歌曲',
    ];
  }

  // MARK: - 榜单 / 推荐 / 歌单

  Future<List<GlassTopList>> topLists({int limit = 10}) async {
    final json = await _getJson(
      'https://m.kugou.com/rank/list',
      query: {'json': 'true'},
    );
    final rank = asJsonMap(json['rank']);
    final result = <GlassTopList>[];
    for (final item in asJsonMapList(rank['list'])) {
      final id = jsonInt(item['rankid'] ?? item['id']);
      final name = cleanTitle(jsonText(item['rankname'] ?? item['name']));
      if (id <= 0 || name.isEmpty) continue;
      final cover = normalizeUrl(
        jsonText(item['album_img_9'] ?? item['img_9'] ?? item['imgurl'])
            .replaceAll('{size}', '400'),
      );
      result.add(
        GlassTopList(
          id: id,
          name: name,
          coverUrl: cover.isEmpty ? null : cover,
          updateFrequency: jsonText(
            item['update_frequency'] ?? item['updateFrequency'],
          ),
          source: SongSource.kugou,
        ),
      );
      if (result.length >= limit) break;
    }
    return result;
  }

  Future<List<Song>> rankSongs(int rankID, {int limit = 100}) async {
    final result = <Song>[];
    final seen = <String>{};
    final pageSize = min(max(limit, 1), 100);
    var page = 1;
    while (result.length < limit && page <= 10) {
      final json = await _getJson(
        'https://m.kugou.com/rank/info',
        query: {
          'rankid': '$rankID',
          'page': '$page',
          'pagesize': '$pageSize',
          'json': 'true',
        },
      );
      final rows = asJsonMapList(asJsonMap(json['songs'])['list']);
      if (rows.isEmpty) break;
      for (final row in rows) {
        final song = Song.fromKugou(row);
        if (song != null && seen.add(song.identityKey)) result.add(song);
        if (result.length >= limit) break;
      }
      page += 1;
    }
    return result;
  }

  Future<List<Playlist>> recommendPlaylists({int limit = 18}) async {
    final json = await _getJson(
      'https://m.kugou.com/plist/index',
      query: {'json': 'true', 'page': '1'},
    );
    final plist = asJsonMap(json['plist']);
    final list = asJsonMap(plist['list']);
    final rows = asJsonMapList(list['info']);
    final result = <Playlist>[];
    for (final item in rows) {
      final id = jsonInt(item['specialid'] ?? item['id']);
      final name = cleanTitle(
        jsonText(item['specialname'] ?? item['name'] ?? item['title']),
      );
      if (id <= 0 || name.isEmpty) continue;
      final cover = normalizeUrl(
        jsonText(item['imgurl'] ?? item['pic'] ?? item['cover'])
            .replaceAll('{size}', '400'),
      );
      result.add(
        Playlist(
          id: id,
          name: name,
          coverUrl: cover.isEmpty ? null : cover,
          trackCount: jsonInt(item['songcount'] ?? item['song_count']),
          source: SongSource.kugou,
        ),
      );
      if (result.length >= limit) break;
    }
    return result;
  }

  Future<List<Song>> playlistSongs(int listID) async {
    try {
      final response = await _dio.get<String>(
        'https://www.kugou.com/yy/special/single/$listID.html',
        options: Options(
          headers: {'User-Agent': _browserUa},
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
        ),
      );
      final html = response.data ?? '';
      if ((response.statusCode ?? -1) == 200) {
        final rows = _javascriptArray(html, ['data', 'global.data']);
        final songs = rows.map(Song.fromKugou).whereType<Song>().toList();
        if (songs.isNotEmpty) return songs;
      }
    } catch (_) {
      // fall through
    }
    if (!isLoggedIn) return const [];
    final pid = '$listID';
    final result = <Song>[];
    var page = 1;
    while (page <= 5) {
      final json = await _getJson(
        'https://gateway.kugou.com/v4/get_list_all_file',
        userAgent: _androidUa,
        query: {'listid': pid, 'page': '$page', 'pagesize': '200'},
        headers: {'Cookie': cookieHeader},
      );
      final rows = _deepArrays(json, [
        'songs',
        'songlist',
        'list',
        'info',
        'files',
        'data',
      ]);
      if (rows.isEmpty) break;
      final batch = rows.map(Song.fromKugou).whereType<Song>().toList();
      if (batch.isEmpty) break;
      final before = result.length;
      final ids = result.map((song) => song.identityKey).toSet();
      result.addAll(batch.where((song) => ids.add(song.identityKey)));
      if (rows.length < 200 || result.length == before) break;
      page += 1;
    }
    return result;
  }

  List<Map<String, dynamic>> _javascriptArray(String html, List<String> names) {
    for (final name in names) {
      var start = html.indexOf('$name = [');
      if (start < 0) start = html.indexOf('$name=[');
      if (start < 0) continue;
      final open = html.indexOf('[', start);
      if (open < 0) continue;
      var depth = 0;
      var inString = false;
      var escaped = false;
      int? end;
      for (var i = open; i < html.length; i++) {
        final char = html[i];
        if (inString) {
          if (escaped) {
            escaped = false;
          } else if (char == '\\') {
            escaped = true;
          } else if (char == '"') {
            inString = false;
          }
        } else if (char == '"') {
          inString = true;
        } else if (char == '[') {
          depth += 1;
        } else if (char == ']') {
          depth -= 1;
          if (depth == 0) {
            end = i + 1;
            break;
          }
        }
      }
      if (end == null) continue;
      try {
        final decoded = jsonDecode(html.substring(open, end));
        if (decoded is List) return asJsonMapList(decoded);
      } catch (_) {
        // try next name
      }
    }
    return const [];
  }

  // MARK: - 歌词

  Future<LyricData> lyric(String hash, double durationSeconds) async {
    if (hash.isEmpty) return const LyricData();
    try {
      final search = await _getJson(
        'https://lyrics.kugou.com/search',
        userAgent: _browserUa,
        query: {
          'ver': '1',
          'man': 'yes',
          'client': 'pc',
          'hash': hash.toUpperCase(),
          'duration': '${(durationSeconds * 1000).round()}',
        },
      );
      final candidates = asJsonMapList(search['candidates']);
      if (candidates.isEmpty) return const LyricData();
      final candidate = candidates.first;
      final download = await _getJson(
        'https://lyrics.kugou.com/download',
        userAgent: _browserUa,
        query: {
          'ver': '1',
          'client': 'pc',
          'id': jsonText(candidate['id']),
          'accesskey': jsonText(candidate['accesskey']),
          'fmt': 'lrc',
          'charset': 'utf8',
        },
      );
      final content = jsonText(download['content']).replaceAll('\n', '');
      if (content.isEmpty) return const LyricData();
      final bytes = base64Decode(content);
      return LyricData(lrc: utf8.decode(bytes, allowMalformed: true));
    } catch (_) {
      return const LyricData();
    }
  }

  // MARK: - 播放地址

  List<String> _qualityHashCandidates(Song song, AudioQuality quality) {
    final order = switch (quality) {
      AudioQuality.hires => const ['hires', 'lossless', 'exhigh', 'standard'],
      AudioQuality.lossless => const ['lossless', 'exhigh', 'standard'],
      AudioQuality.exhigh ||
      AudioQuality.higher => const ['exhigh', 'standard'],
      AudioQuality.standard => const ['standard'],
    };
    final result = <String>[];
    final seen = <String>{};
    void add(dynamic raw) {
      final hash = jsonText(raw).trim().toUpperCase();
      if (hash.isNotEmpty && seen.add(hash)) result.add(hash);
    }

    for (final key in order) {
      add(song.kugouQualityHashes?[key]);
    }
    add(song.kugouHash);
    for (final key in const ['hires', 'lossless', 'exhigh', 'standard']) {
      add(song.kugouQualityHashes?[key]);
    }
    return result;
  }

  static String _qualityCode(AudioQuality quality) {
    switch (quality) {
      case AudioQuality.standard:
        return '128';
      case AudioQuality.higher:
      case AudioQuality.exhigh:
        return '320';
      case AudioQuality.lossless:
        return 'flac';
      case AudioQuality.hires:
        return 'hires';
    }
  }

  String _md5(String text) => crypto.md5.convert(utf8.encode(text)).toString();

  static String? _deepString(dynamic value, List<String> names) {
    if (value is Map) {
      for (final entry in value.entries) {
        if (names.contains(entry.key.toString())) {
          final child = entry.value;
          if (child is String && child.isNotEmpty) return child;
          if (child is List) {
            for (final item in child) {
              if (item is String && item.isNotEmpty) return item;
            }
          }
        }
      }
      for (final child in value.values) {
        final found = _deepString(child, names);
        if (found != null) return found;
      }
    } else if (value is List) {
      for (final child in value) {
        final found = _deepString(child, names);
        if (found != null) return found;
      }
    } else if (value is String && names.contains(value)) {
      return null;
    }
    return null;
  }

  Future<String?> _urlV5(Song song, String hash, AudioQuality quality) async {
    final params = <String, String>{
      'album_id': song.kugouAlbumId ?? '0',
      'area_code': '1',
      'hash': hash.toLowerCase(),
      'ssa_flag': 'is_fromtrack',
      'version': _upstreamSongClientVersion,
      'quality': _qualityCode(quality),
      'behavior': 'play',
      'pid': '2',
      'pidversion': '3001',
      'cmd': '26',
      'page_id': '151369488',
      'ppage_id': '463467626,350369493,788954147',
      'cdnBackup': '1',
      'module': '',
      'clientver': _playClientVersion,
      'appid': _playAppId,
      'dfid': dfid,
      'mid': _mid,
      'userid': userId.isEmpty ? '0' : userId,
      'token': token,
      'vipType': '$vipType',
      'key': _md5(
        '${hash.toLowerCase()}$_playSignSalt$_playAppId$_mid${userId.isEmpty ? '0' : userId}',
      ),
    };
    if (song.kugouAlbumAudioId != null && song.kugouAlbumAudioId!.isNotEmpty) {
      params['album_audio_id'] = song.kugouAlbumAudioId!;
    }
    final json = await _getJson(
      '$_gateway/v5/url',
      userAgent: _playbackUa,
      query: params,
      headers: {
        'x-router': 'trackercdn.kugou.com',
        'dfid': dfid,
        'mid': _mid,
        'Cookie': cookieHeader,
      },
    );
    return _deepString(json, [
      'play_url',
      'play_backup_url',
      'url',
      'src',
      'backup_url',
    ]);
  }

  Future<String?> _urlWeb(Song song, String hash) async {
    final params = <String, String>{
      'r': 'play/getdata',
      'hash': hash.toUpperCase(),
      'appid': '1014',
      'platid': '4',
      'mid': _mid,
      'dfid': dfid,
      'userid': userId.isEmpty ? '0' : userId,
      'token': token,
    };
    if (song.kugouAlbumId != null && song.kugouAlbumId!.isNotEmpty) {
      params['album_id'] = song.kugouAlbumId!;
    }
    if (song.kugouAlbumAudioId != null && song.kugouAlbumAudioId!.isNotEmpty) {
      params['album_audio_id'] = song.kugouAlbumAudioId!;
    }
    final json = await _getJson(
      'https://wwwapi.kugou.com/yy/index.php',
      userAgent: _browserUa,
      query: params,
      headers: {'Referer': 'https://www.kugou.com/', 'Cookie': cookieHeader},
    );
    return _deepString(json, [
      'play_url',
      'play_backup_url',
      'url',
      'src',
      'backup_url',
    ]);
  }

  Future<String?> _urlV2(Song song, String hash) async {
    final upper = hash.toUpperCase();
    final user = userId.isEmpty ? '0' : userId;
    final key = _md5('$upper$_playSalt$_appId$_mid$user');
    final params = <String, String>{
      'cmd': '26',
      'hash': upper,
      'behavior': 'play',
      'appid': _appId,
      'pid': '2',
      'mid': _mid,
      'userid': user,
      'version': _clientVersion,
      'vipType': '$vipType',
      'token': token.isEmpty ? '0' : token,
      'key': key,
    };
    if (song.kugouAlbumAudioId != null && song.kugouAlbumAudioId!.isNotEmpty) {
      params['album_audio_id'] = song.kugouAlbumAudioId!;
    }
    if (song.kugouAlbumId != null && song.kugouAlbumId!.isNotEmpty) {
      params['album_id'] = song.kugouAlbumId!;
    }
    final json = await _getJson(
      'https://trackercdn.kugou.com/i/v2/',
      userAgent: _androidUa,
      query: params,
      headers: {'Cookie': cookieHeader},
    );
    return _deepString(json, [
      'play_url',
      'play_backup_url',
      'url',
      'src',
      'backup_url',
    ]);
  }

  Future<ResolvedAudio> resolveSongUrl(Song song, AudioQuality quality) async {
    final hashes = _qualityHashCandidates(song, quality);
    if (hashes.isEmpty) throw ApiException('酷狗歌曲缺少 hash，无法获取播放地址');
    for (final hash in hashes) {
      final attempts = <Future<String?> Function()>[
        () => _urlV5(song, hash, quality),
        () => _urlWeb(song, hash),
        () => _urlV2(song, hash),
      ];
      for (final attempt in attempts) {
        try {
          final url = await attempt();
          if (url != null && url.isNotEmpty) {
            return ResolvedAudio(
              url: normalizeUrl(url),
              song: song,
              quality: quality,
              br: hash,
            );
          }
        } catch (_) {
          // try next channel
        }
      }
    }
    throw ApiException('酷狗没有返回可播放地址（可能是 VIP 歌曲或登录已失效）');
  }
}
