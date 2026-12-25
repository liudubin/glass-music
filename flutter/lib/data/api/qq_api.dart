import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import '../models/models.dart';
import 'api_exception.dart';

/// QQ 音乐官方接口（MVP 子集，按 iOS QQMusicAPI.swift 移植）。
class QQMusicApi {
  QQMusicApi({Dio? dio, String? guid})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 30),
            ),
          ),
      guid = guid ?? _randomGuid();

  static const String _base = 'https://u.y.qq.com/cgi-bin/musicu.fcg';
  static const String _searchBase =
      'https://c.y.qq.com/soso/fcgi-bin/search_for_qq_cp';
  static const String _qqUa =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 QQMusic/9.0.5';
  static const String _musicuUa =
      'Mozilla/5.0 (compatible; MSIE 9.0; Windows NT 6.1; WOW64; Trident/5.0)';
  static const String _vkeyUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:80.0) Gecko/20100101 Firefox/80.0';

  static const int qqLikedPlaylistId = -201;

  final Dio _dio;
  final Map<String, String> _cookies = {};
  String guid;

  Map<String, String> get cookies => Map.unmodifiable(_cookies);

  void clearCookies() => _cookies.clear();

  /// 导入网页登录 / 粘贴的 Cookie。与 iOS 一致，整份替换当前登录态。
  void importCookies(Map<String, String> cookies) {
    _cookies
      ..clear()
      ..addAll({
        for (final entry in cookies.entries)
          if (entry.key.isNotEmpty && entry.value.isNotEmpty)
            entry.key: entry.value,
      });
  }

  static String _randomGuid() {
    return (Random.secure().nextInt(900000000) + 100000000).toString();
  }

  static String _normalizeUin(String? raw) {
    var value = (raw ?? '').trim();
    if (value.startsWith('o') || value.startsWith('O')) {
      value = value.substring(1);
    }
    final digits = RegExp(r'\d')
        .allMatches(value)
        .map((match) => match.group(0)!)
        .join();
    return digits.isEmpty ? '0' : digits;
  }

  static bool _usableUin(String? raw) {
    final value = _normalizeUin(raw);
    return value != '0' && value.length >= 4;
  }

  String get _accountId {
    for (final key in ['uin', 'p_uin', 'pt2gguin', 'wxuin']) {
      final raw = _cookies[key];
      if (_usableUin(raw)) return _normalizeUin(raw);
    }
    return '0';
  }

  String get uin => _accountId;

  String? get _loginKey {
    for (final key in [
      'qm_keyst',
      'qqmusic_key',
      'music_key',
      'wxskey',
      'musickey',
      'p_skey',
    ]) {
      final value = _cookies[key] ?? '';
      if (value.isNotEmpty) return value;
    }
    return null;
  }

  String get loginKey => _loginKey ?? '';

  bool get isLoggedIn => uin != '0' && loginKey.isNotEmpty;

  int get gtk {
    String key = '';
    for (final name in [
      'qqmusic_key',
      'qm_keyst',
      'wxskey',
      'p_skey',
      'skey',
    ]) {
      final value = _cookies[name] ?? '';
      if (value.isNotEmpty) {
        key = value;
        break;
      }
    }
    if (key.isEmpty) return 5381;
    var hash = 5381;
    for (final code in key.codeUnits) {
      hash = ((hash << 5) + hash + code) & 0x7fffffff;
    }
    return hash;
  }

  String get cookieHeader {
    final order = [
      'uin',
      'wxuin',
      'p_uin',
      'wxopenid',
      'qm_keyst',
      'qqmusic_key',
      'music_key',
      'wxskey',
      'wx_skey',
      'musickey',
      'p_skey',
      'skey',
      'pt4_token',
    ];
    final pairs = <String>[];
    for (final name in order) {
      final value = _cookies[name] ?? '';
      if (value.isNotEmpty) pairs.add('$name=$value');
    }
    if (!_usableUin(_cookies['uin']) && (_cookies['wxuin'] ?? '').isNotEmpty) {
      pairs.insert(0, 'uin=${_cookies['wxuin']}');
    }
    return pairs.join('; ');
  }

  String get _fallbackCookie => 'uin=0; qqmusic_fromtag=66';

  // MARK: - HTTP

  Map<String, dynamic>? _parseJson(String text) {
    var raw = text.trim();
    if (raw.startsWith('while(1);')) raw = raw.substring('while(1);'.length);
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return asJsonMap(decoded);
    } catch (_) {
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

  Future<Map<String, dynamic>> _requestJson(
    String url, {
    String method = 'GET',
    Map<String, dynamic>? query,
    String? body,
    Map<String, String> headers = const {},
    Duration? timeout,
  }) async {
    Response<dynamic> response;
    try {
      response = await _dio.request<dynamic>(
        url,
        queryParameters: query,
        data: body,
        options: Options(
          method: method,
          headers: headers,
          responseType: ResponseType.plain,
          sendTimeout: timeout,
          receiveTimeout: timeout,
          validateStatus: (_) => true,
        ),
      );
    } on DioException catch (error) {
      throw ApiException('网络连接失败，请检查网络：${error.message ?? ''}'.trim());
    }
    final status = response.statusCode ?? -1;
    final text = response.data?.toString() ?? '';
    if (status != 200) throw apiErrorFromStatus(status, text);
    final json = _parseJson(text);
    if (json == null) throw apiErrorFromDecode(text);
    return json;
  }

  Future<Map<String, dynamic>> _get(
    String url, {
    String referer = 'https://y.qq.com/',
    String? cookie,
    Map<String, dynamic>? query,
  }) {
    return _requestJson(
      url,
      query: query,
      headers: {
        'User-Agent': _qqUa,
        'Referer': referer,
        'Cookie': cookie ?? (isLoggedIn ? cookieHeader : _fallbackCookie),
      },
    );
  }

  Future<Map<String, dynamic>> _musicu(
    Map<String, dynamic> payload, {
    String? cookie,
    Duration timeout = const Duration(seconds: 8),
    Map<String, dynamic>? query,
  }) {
    return _requestJson(
      _base,
      method: 'POST',
      query: query,
      body: jsonEncode(payload),
      timeout: timeout,
      headers: {
        'Content-Type': 'application/json',
        'User-Agent': _musicuUa,
        'Referer': 'https://y.qq.com/',
        if ((cookie ?? (isLoggedIn ? cookieHeader : '')).isNotEmpty)
          'Cookie': cookie ?? cookieHeader,
      },
    );
  }

  Map<String, dynamic> _musicuSearchPayload(
    String keyword,
    int limit,
    int type, {
    int page = 1,
  }) {
    return {
      'comm': {'ct': 19, 'cv': 1859, 'uin': '0', 'format': 'json'},
      'req_1': {
        'module': 'music.search.SearchCgiService',
        'method': 'DoSearchForQQMusicDesktop',
        'param': {
          'query': keyword,
          'num_per_page': limit,
          'page_num': page,
          'search_type': type,
          'grp': 1,
        },
      },
    };
  }

  List<Map<String, dynamic>> _nestedList(
    Map<String, dynamic> json,
    List<String> path,
  ) {
    dynamic current = json;
    for (final key in path) {
      if (current is Map) {
        current = current[key];
      } else {
        return const [];
      }
    }
    return asJsonMapList(current);
  }

  // MARK: - 搜索

  Future<List<Song>> searchSongs(
    String keyword, {
    int limit = 30,
    int offset = 0,
  }) async {
    final pageSize = max(limit, 1);
    final page = max(offset, 0) ~/ pageSize + 1;
    // 优先 musicu（与 iOS 一致）；部分网络会被风控返回 req_1.code=2001 且列表为空。
    try {
      final json = await _musicu(
        _musicuSearchPayload(keyword, pageSize, 0, page: page),
      );
      final list = _nestedList(json, ['req_1', 'data', 'body', 'song', 'list']);
      if (list.isNotEmpty) {
        return list.map(Song.fromQQ).whereType<Song>().toList();
      }
    } catch (_) {
      // fall through
    }

    // client_search_cp 对部分网络返回 500，smartbox 仍可用；拿到 songmid 后再用
    // play_single_song 补全专辑 / 时长 / 音质字段。
    if (page == 1) {
      try {
        final smartbox = await _get(
          'https://c.y.qq.com/splcloud/fcgi-bin/smartbox_new.fcg',
          query: {
            'format': 'json',
            'key': keyword,
            'g_tk': '5381',
            'loginUin': '0',
            'hostUin': '0',
            'inCharset': 'utf8',
            'outCharset': 'utf-8',
            'notice': '0',
            'platform': 'yqq.json',
            'needNewCode': '0',
          },
        );
        final items = _nestedList(smartbox, ['data', 'song', 'itemlist']);
        final details = await Future.wait(
          items.take(limit).map(_smartboxDetail),
        );
        final songs = details.whereType<Song>().toList();
        if (songs.isNotEmpty) return songs;
      } catch (_) {
        // fall through to client_search_cp
      }
    }

    final json = await _get(
      _searchBase,
      referer: 'https://y.qq.com/portal/player.html',
      query: {
        'format': 'json',
        'w': keyword,
        'n': '$pageSize',
        'p': '$page',
        't': '0',
      },
    );
    final list = _nestedList(json, ['data', 'song', 'list']);
    return list.map(Song.fromQQ).whereType<Song>().toList();
  }

  Future<Song?> _smartboxDetail(Map<String, dynamic> item) async {
    final mid = jsonText(item['mid']);
    if (mid.isEmpty) return null;
    final fallback = Song(
      id: stableHash('qq:$mid'),
      name: cleanTitle(jsonText(item['name'])),
      artists: cleanTitle(jsonText(item['singer'])),
      album: '',
      duration: 0,
      source: SongSource.qq,
      qqMid: mid,
    );
    try {
      final json = await _get(
        'https://c.y.qq.com/v8/fcg-bin/fcg_play_single_song.fcg',
        query: {
          'format': 'json',
          'songmid': mid,
          'platform': 'yqq',
          'needNewCode': '0',
        },
      );
      final data = asJsonMapList(json['data']);
      if (data.isNotEmpty) {
        final detailed = Song.fromQQ(data.first);
        if (detailed != null && detailed.name.isNotEmpty) return detailed;
      }
    } catch (_) {
      // keep smartbox metadata
    }
    return fallback.name.isEmpty ? null : fallback;
  }

  Future<List<Playlist>> searchPlaylists(
    String keyword, {
    int limit = 30,
    int offset = 0,
  }) async {
    final page = max(offset, 0) ~/ max(limit, 1) + 1;
    final json = await _musicu(
      _musicuSearchPayload(keyword, max(limit, 1), 3, page: page),
    );
    final lists = <Map<String, dynamic>>[
      ..._nestedList(json, ['req_1', 'data', 'body', 'playlist', 'list']),
      ..._nestedList(json, ['req_1', 'data', 'body', 'songlist', 'list']),
    ];
    final result = <Playlist>[];
    for (final item in lists) {
      final id = jsonInt(item['dissid'] ?? item['tid'] ?? item['id']);
      if (id <= 0) continue;
      final logo = normalizeQQImage(
        item['logo'] ?? item['cover'] ?? item['pic'],
      );
      final name = cleanTitle(jsonText(item['dissname'] ?? item['title']));
      if (name.isEmpty) continue;
      result.add(
        Playlist(
          id: id,
          name: name,
          coverUrl: logo.isEmpty ? null : logo,
          trackCount: jsonInt(item['song_count'] ?? item['songnum']),
          creatorName: jsonText(
            asJsonMap(item['creator'])['name'] ?? item['nick'],
          ),
          source: SongSource.qq,
        ),
      );
      if (result.length >= limit) break;
    }
    return result;
  }

  Future<List<String>> hotKeys({int limit = 10}) async {
    final json = await _get(
      'https://c.y.qq.com/splcloud/fcgi-bin/gethotkey.fcg',
      query: {'format': 'json', 'inCharset': 'utf8', 'outCharset': 'utf-8'},
    );
    final data = asJsonMap(json['data']);
    return asJsonMapList(data['hotkey'])
        .map((item) => jsonText(item['k']))
        .where((text) => text.isNotEmpty)
        .take(limit)
        .toList();
  }

  // MARK: - 榜单 / 推荐 / 歌单

  Future<List<GlassTopList>> topLists() async {
    final json = await _get(
      'https://c.y.qq.com/v8/fcg-bin/fcg_myqq_toplist.fcg',
      query: {'format': 'json'},
    );
    final data = asJsonMap(json['data'] ?? json);
    final result = <GlassTopList>[];
    for (final item in asJsonMapList(data['topList'])) {
      final id = jsonInt(item['id']);
      if (id <= 0) continue;
      final name = jsonText(item['topTitle'] ?? item['title']);
      if (id == 201 || id == 75) continue;
      final lower = name.toLowerCase();
      if (lower.contains('mv') || name.contains('有声') || name.contains('电台')) {
        continue;
      }
      final cover = normalizeQQImage(item['picUrl']);
      result.add(
        GlassTopList(
          id: id,
          name: name,
          coverUrl: cover.isEmpty ? null : cover,
          updateFrequency: jsonText(item['subTitle']),
          source: SongSource.qq,
        ),
      );
    }
    return result;
  }

  Future<List<Song>> topListSongs(int topid, {int limit = 100}) async {
    final json = await _get(
      'https://c.y.qq.com/v8/fcg-bin/fcg_v8_toplist_cp.fcg',
      query: {
        'format': 'json',
        'page': 'detail',
        'type': 'top',
        'topid': '$topid',
        'song_begin': '0',
        'song_num': '$limit',
      },
    );
    final result = <Song>[];
    for (final item in asJsonMapList(json['songlist'])) {
      final source = item['data'] is Map ? asJsonMap(item['data']) : item;
      final song = Song.fromQQ(source);
      if (song != null) result.add(song);
    }
    return result;
  }

  Future<List<Playlist>> recommendPlaylists({int limit = 18}) async {
    final json = await _musicu({
      'comm': {'ct': 24, 'cv': 0},
      'req_1': {
        'module': 'music.srfDissInfo.RecommendPlaylist',
        'method': 'GetRecommendPlaylist',
        'param': {'uin': 0, 'lastDissid': 0, 'songtype': 1, 'scene': 0},
      },
    });
    final result = <Playlist>[];
    for (final item in _nestedList(json, ['req_1', 'data', 'v_playlist'])) {
      final id = jsonInt(item['tid'] ?? item['id']);
      if (id <= 0) continue;
      final cover = normalizeQQImage(item['cover'] ?? item['pic_url']);
      result.add(
        Playlist(
          id: id,
          name: cleanTitle(jsonText(item['title'] ?? item['name'])),
          coverUrl: cover.isEmpty ? null : cover,
          trackCount: jsonInt(item['songnum']),
          source: SongSource.qq,
        ),
      );
      if (result.length >= limit) break;
    }
    return result;
  }

  Future<List<Song>> playlistSongs(int listID, {int limit = 300}) async {
    final detailUrl =
        'https://c.y.qq.com/qzone/fcg-bin/fcg_ucc_getcdinfo_byids_cp.fcg';
    try {
      final json = await _get(
        detailUrl,
        referer: 'https://y.qq.com/n/yqq/playlist',
        query: {
          'type': '1',
          'json': '1',
          'utf8': '1',
          'onlysong': '0',
          'new_format': '1',
          'disstid': '$listID',
          'loginUin': uin,
          'hostUin': '0',
          'format': 'json',
          'inCharset': 'utf8',
          'outCharset': 'utf-8',
          'notice': '0',
          'platform': 'yqq.json',
          'needNewCode': '0',
        },
      );
      final cdlist = asJsonMapList(json['cdlist']);
      if (cdlist.isNotEmpty) {
        final songs = asJsonMapList(cdlist.first['songlist'])
            .map((item) => Song.fromQQ(item['track_info'] ?? item))
            .whereType<Song>()
            .take(limit)
            .toList();
        if (songs.isNotEmpty) return songs;
      }
    } catch (_) {
      // fall back to musicu
    }
    final json = await _musicu({
      'comm': {
        'ct': 24,
        'cv': 0,
        'uin': int.tryParse(uin) ?? 0,
        'g_tk': gtk,
        'platform': 'yqq',
      },
      'req_1': {
        'module': 'music.playlist.PlayListDataServer',
        'method': 'GetPlaylistDetail',
        'param': {
          'id': listID,
          'uin': int.tryParse(uin) ?? 0,
          'song_begin': 0,
          'song_num': limit,
        },
      },
    });
    return _nestedList(json, ['req_1', 'data', 'songlist'])
        .map((item) => Song.fromQQ(item['track_info'] ?? item))
        .whereType<Song>()
        .take(limit)
        .toList();
  }

  // MARK: - 歌词 / 播放地址

  Future<LyricData> lyric(String songmid) async {
    final json = await _get(
      'https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg',
      referer: 'https://y.qq.com/portal/player.html',
      query: {
        'songmid': songmid,
        'format': 'json',
        'nobase64': '1',
        'g_tk': '5381',
      },
    );
    final text = jsonText(json['lyric']);
    if (text.isEmpty) return const LyricData();
    return LyricData(lrc: _decodeHtml(text));
  }

  String _decodeHtml(String input) {
    return input
        .replaceAll('&#58;', ':')
        .replaceAll('&#46;', '.')
        .replaceAll('&#91;', '[')
        .replaceAll('&#93;', ']')
        .replaceAll('&#10;', '\n')
        .replaceAll('&apos;', "'")
        .replaceAll('&quot;', '"')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&');
  }

  Future<String> _resolveMediaMid(String songmid, String? provided) async {
    if (provided != null && provided.isNotEmpty) return provided;
    try {
      final json = await _musicu({
        'comm': {
          'ct': 24,
          'cv': 0,
          'uin': isLoggedIn ? int.tryParse(uin) ?? 0 : 0,
        },
        'songinfo': {
          'module': 'music.pf_song_detail_svr',
          'method': 'get_song_detail_yqq',
          'param': {'song_mid': songmid},
        },
      });
      final songInfo = asJsonMap(json['songinfo']);
      final data = asJsonMap(songInfo['data']);
      final trackInfo = asJsonMap(data['track_info']);
      final file = asJsonMap(trackInfo['file']);
      final mediaMid = jsonText(file['media_mid']);
      if (mediaMid.isNotEmpty) return mediaMid;
    } catch (_) {
      // ignore
    }
    return songmid;
  }

  Future<String?> _vkeyUrl(String songmid, String mediaMid, String br) async {
    final ext = br.startsWith('F')
        ? 'flac'
        : (br.startsWith('C') ? 'm4a' : 'mp3');
    final mid = mediaMid.isEmpty ? songmid : mediaMid;
    final filenames = <String>{
      '$br$songmid$mid.$ext',
      '$br$mid.$ext',
      '$br$songmid$songmid.$ext',
      '$br$songmid.$ext',
    }.toList();
    final param = {
      'filename': filenames,
      'guid': guid,
      'songmid': List.filled(filenames.length, songmid),
      'songtype': List.filled(filenames.length, 0),
      'uin': uin,
      'loginflag': isLoggedIn ? 1 : 0,
      'platform': '20',
    };
    final comm = <String, dynamic>{
      'uin': int.tryParse(uin) ?? 0,
      'format': 'json',
      'ct': loginKey.isEmpty ? 24 : 19,
      'cv': 0,
      'g_tk': gtk,
    };
    if (loginKey.isNotEmpty) comm['authst'] = loginKey;
    final payload = {
      'comm': comm,
      'req': {
        'module': 'CDN.SrfCdnDispatchServer',
        'method': 'GetCdnDispatch',
        'param': {'guid': guid, 'calltype': 0, 'userip': ''},
      },
      'req_0': {
        'module': 'vkey.GetVkeyServer',
        'method': 'CgiGetVkey',
        'param': param,
      },
    };
    final json = await _requestJson(
      _base,
      query: {'format': 'json', 'data': jsonEncode(payload)},
      headers: {
        'User-Agent': _vkeyUa,
        'Referer': 'https://y.qq.com/',
        'Origin': 'https://y.qq.com',
        'Cookie': isLoggedIn ? cookieHeader : _fallbackCookie,
      },
    );
    final reqData = asJsonMap(asJsonMap(json['req_0'])['data']);
    final infos = asJsonMapList(reqData['midurlinfo']);
    final sips = asJsonList(reqData['sip'])
        .map(jsonText)
        .where((s) => s.isNotEmpty)
        .toList();
    final cdnBases = _cdnBases(sips);
    for (final info in infos) {
      final purl = jsonText(info['purl']);
      if (purl.isEmpty) continue;
      final candidates = <String>[];
      if (purl.startsWith('http')) {
        candidates.add(purl);
      } else {
        for (final base in cdnBases) {
          var secure = base;
          if (secure.startsWith('http://')) {
            secure = 'https://${secure.substring(7)}';
          }
          final suffix = purl.startsWith('/') ? purl.substring(1) : purl;
          candidates.add('$secure$suffix');
        }
      }
      for (final candidate in candidates) {
        if (Uri.tryParse(candidate) != null) {
          // 不在这里做 Range 探测：部分 QQ CDN 拒绝探测但播放器携带 Cookie/Referer 可播。
          // 试听片段过滤在 P2 做（与 AudioPreviewClipDetector 对齐）。
          return candidate;
        }
      }
    }
    return null;
  }

  static List<String> _cdnBases(List<String> sips) {
    const fallbacks = [
      'https://isure.stream.qqmusic.qq.com/',
      'https://dl.stream.qqmusic.qq.com/',
      'https://ws.stream.qqmusic.qq.com/',
      'https://streamoc.music.tc.qq.com/',
    ];
    final result = <String>[];
    final seen = <String>{};
    for (final raw in [...sips, ...fallbacks]) {
      var base = raw.trim();
      if (base.isEmpty) continue;
      if (!base.startsWith('http://') && !base.startsWith('https://')) {
        base = 'https://$base';
      }
      if (!base.endsWith('/')) base = '$base/';
      if (seen.add(base.toLowerCase())) result.add(base);
    }
    return result;
  }

  Future<ResolvedAudio> resolveSongUrl(Song song, AudioQuality quality) async {
    final songmid = song.qqMid;
    if (songmid == null || songmid.isEmpty) {
      throw ApiException('QQ 音乐缺少 songmid，无法获取播放地址');
    }
    final mediaMid = await _resolveMediaMid(songmid, song.qqMediaMid);
    final preferred = switch (quality) {
      AudioQuality.standard => 'M500',
      AudioQuality.higher || AudioQuality.exhigh => 'M800',
      AudioQuality.lossless || AudioQuality.hires => 'F000',
    };
    final brs = <String>{preferred, 'F000', 'M800', 'M500'}.toList();
    for (final br in brs) {
      final url = await _vkeyUrl(songmid, mediaMid, br);
      if (url != null) {
        return ResolvedAudio(url: url, song: song, quality: quality, br: br);
      }
    }
    throw ApiException('QQ 音乐没有返回可播放地址（可能是 VIP 歌曲或登录已失效）');
  }
}

String normalizeQQImage(dynamic raw) {
  var value = jsonText(raw);
  if (value.isEmpty) return '';
  value = value.replaceAll(r'\/', '/');
  if (value.startsWith('data:image')) return '';
  if (value.startsWith('http://')) {
    value = 'https://${value.substring(7)}';
  } else if (value.startsWith('//')) {
    value = 'https:$value';
  } else if (value.startsWith('/')) {
    value = 'https://y.gtimg.cn$value';
  } else if (!value.startsWith('https://')) {
    value = 'https://y.gtimg.cn/${value.replaceAll(RegExp(r'^/+'), '')}';
  }
  return value;
}
