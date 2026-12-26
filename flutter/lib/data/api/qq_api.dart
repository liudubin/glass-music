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

  // MARK: - 表单 POST（fcg 老接口：评论 / 创建删除歌单）

  Future<Map<String, dynamic>> _postForm(
    String url, {
    Map<String, dynamic> form = const {},
    String referer = 'https://y.qq.com/',
    String? cookie,
    Duration? timeout,
  }) {
    final body = form.entries
        .map(
          (entry) =>
              '${entry.key}=${Uri.encodeQueryComponent('${entry.value}')}',
        )
        .join('&');
    return _requestJson(
      url,
      method: 'POST',
      body: body,
      timeout: timeout,
      headers: {
        'Content-Type': Headers.formUrlEncodedContentType,
        'User-Agent': _qqUa,
        'Referer': referer,
        'Cookie': cookie ?? (isLoggedIn ? cookieHeader : _fallbackCookie),
      },
    );
  }

  static int _extractCode(Map<String, dynamic> json) {
    for (final key in const ['code', 'ret']) {
      final value = json[key];
      if (value is int) return value;
      if (value is String) return int.tryParse(value.trim()) ?? -1;
    }
    return -1;
  }

  // MARK: - 评论（iOS comments：fcg_global_comment_h5，热评只在第一页）

  /// QQ 音乐歌曲 id 是否为真实数字 songid（smartbox 兜底解析出的歌曲 id 是稳定哈希，无法查评论）。
  static bool hasRealSongId(Song song) =>
      song.source == SongSource.qq && song.id < 100000000000;

  /// 歌曲评论分页：[offset] 按页换算（page = offset ~/ limit），热评只在第一页返回。
  /// 接口单页上限 25，[limit] 超出会被截断。
  Future<SongCommentPage> commentPage(
    Song song, {
    int limit = 20,
    int offset = 0,
  }) async {
    final pageSize = min(max(limit, 1), 25);
    final page = max(offset, 0) ~/ max(limit, 1);
    if (!hasRealSongId(song)) {
      throw ApiException('该歌曲暂不支持查看评论');
    }
    final json = await _get(
      'https://c.y.qq.com/base/fcgi-bin/fcg_global_comment_h5.fcg',
      referer: 'https://y.qq.com/',
      query: {
        'format': 'json',
        'cid': '205360772',
        'reqtype': '2',
        'biztype': '1',
        'topid': '${song.id}',
        'LoginUin': '0',
        'cmd': '8',
        'pagenum': '$page',
        'pagesize': '$pageSize',
      },
    );
    final hot = page == 0
        ? asJsonMapList(asJsonMap(json['hot_comment'])['commentlist'])
        : const <Map<String, dynamic>>[];
    final comment = asJsonMap(json['comment']);
    final normal = asJsonMapList(comment['commentlist']);
    final total = jsonInt(comment['commenttotal'] ?? json['commenttotal']);
    final seen = <String>{};
    final parsed = <SongComment>[];
    for (final (index, item) in [...hot, ...normal].indexed) {
      final commentItem = SongComment.fromQQ(item, isHot: index < hot.length);
      if (commentItem.content.isEmpty || !seen.add(commentItem.id)) continue;
      parsed.add(commentItem);
    }
    return SongCommentPage(
      total: total,
      hot: parsed.where((item) => item.isHot).toList(),
      comments: parsed.where((item) => !item.isHot).toList(),
      hasMore: total <= 0 || offset + parsed.length < total,
    );
  }

  /// 歌曲评论平铺列表：首页热评在前（`isHot == true`），随后是普通评论。
  Future<List<SongComment>> comments(
    Song song, {
    int limit = 20,
    int offset = 0,
  }) async {
    final page = await commentPage(song, limit: limit, offset: offset);
    return page.all;
  }

  // MARK: - 歌手 / 专辑

  /// 搜索歌手（iOS searchArtists）：musicu search_type=1 → smartbox_new 联想 → 歌曲结果歌手名去重。
  Future<List<ArtistBrief>> searchArtists(
    String keyword, {
    int limit = 30,
  }) async {
    final result = <ArtistBrief>[];
    final seen = <String>{};
    void add(ArtistBrief artist) {
      if (artist.name.isEmpty || !seen.add(artist.id)) return;
      result.add(artist);
    }

    try {
      final json = await _musicu(
        _musicuSearchPayload(keyword, max(limit, 1), 1),
      );
      for (final item in _nestedList(json, [
        'req_1',
        'data',
        'body',
        'singer',
        'list',
      ])) {
        final name = cleanTitle(
          jsonText(item['singerName'] ?? item['name'] ?? item['title']),
        );
        if (name.isEmpty) continue;
        final mid = jsonText(item['singerMID'] ?? item['mid']);
        final numericId = jsonInt(item['singerID'] ?? item['id']);
        add(
          ArtistBrief(
            id: mid.isNotEmpty ? mid : 'qq-$numericId-$name',
            name: name,
            avatarUrl: mid.isEmpty ? null : qqSingerPhotoUrl(mid),
            source: SongSource.qq,
          ),
        );
      }
      if (result.isNotEmpty) return result.take(limit).toList();
    } catch (_) {
      // fall through
    }

    try {
      final smartbox = await _get(
        'https://c.y.qq.com/splcloud/fcgi-bin/smartbox_new.fcg',
        query: {
          'format': 'json',
          's_from': 'pc_header',
          'type': '1',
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
      for (final item in _nestedList(smartbox, [
        'data',
        'singer',
        'itemlist',
      ]).take(limit)) {
        final name = cleanTitle(jsonText(item['name']));
        if (name.isEmpty) continue;
        final mid = jsonText(item['mid']);
        add(
          ArtistBrief(
            id: mid.isNotEmpty ? mid : 'qq-${jsonText(item['id'])}-$name',
            name: name,
            avatarUrl: normalizeQQImage(item['pic']).isEmpty
                ? null
                : normalizeQQImage(item['pic']),
            source: SongSource.qq,
          ),
        );
      }
      if (result.isNotEmpty) return result.take(limit).toList();
    } catch (_) {
      // fall through
    }

    try {
      final songs = await searchSongs(keyword, limit: 40);
      for (final song in songs) {
        for (final part in song.artists.split(' / ')) {
          final name = part.trim();
          if (name.isEmpty || !seen.add('qq-name-$name')) continue;
          result.add(
            ArtistBrief(id: 'qq-name-$name', name: name, source: SongSource.qq),
          );
          if (result.length >= limit) return result;
        }
      }
    } catch (_) {
      // ignore
    }
    return result;
  }

  /// 专辑搜索：musicu search_type=2，空结果时回退 client_search_cp（t=8），与 iOS 一致。
  Future<List<AlbumBrief>> searchAlbums(
    String keyword, {
    int limit = 30,
  }) async {
    final result = <AlbumBrief>[];
    final seen = <String>{};
    final query = cleanTitle(keyword);
    if (query.isEmpty) return result;
    void add(Map<String, dynamic> item) {
      final name = cleanTitle(
        jsonText(item['name'] ?? item['albumname'] ?? item['albumName']),
      );
      if (name.isEmpty) return;
      final mid = jsonText(item['mid'] ?? item['albummid'] ?? item['albumMID']);
      final numeric = jsonInt(item['id'] ?? item['albumID'] ?? item['albumid']);
      final id = mid.isNotEmpty ? mid : 'qq-album-$numeric-$name';
      if (!seen.add(id)) return;
      final singers = asJsonMapList(item['singer'] ?? item['singers']);
      final artistName = cleanTitle(
        singers.isEmpty
            ? jsonText(item['singerName'] ?? item['singername'])
            : singers
                  .map((s) => jsonText(s['name'] ?? s['singer_name']))
                  .join(' / '),
      );
      final cover = normalizeQQImage(
        item['cover'] ?? item['pic'] ?? item['imgurl'],
      );
      result.add(
        AlbumBrief(
          id: id,
          name: name,
          coverUrl: cover.isNotEmpty
              ? cover
              : (mid.isEmpty ? null : qqAlbumPhotoUrl(mid)),
          artistName: artistName,
          trackCount: jsonIntOrNull(item['total'] ?? item['song_count']),
          source: SongSource.qq,
        ),
      );
    }

    try {
      final json = await _musicu(_musicuSearchPayload(query, max(limit, 1), 2));
      for (final item in _nestedList(json, [
        'req_1',
        'data',
        'body',
        'album',
        'list',
      ])) {
        add(item);
      }
      if (result.isNotEmpty) return result.take(limit).toList();
    } catch (_) {
      // fall through
    }
    try {
      final json = await _get(
        _searchBase,
        query: {
          'format': 'json',
          'w': query,
          'n': '${max(limit, 1)}',
          'p': '1',
          't': '8',
        },
      );
      for (final item in _nestedList(json, ['data', 'album', 'list'])) {
        add(item);
      }
    } catch (_) {
      // ignore
    }
    return result.take(limit).toList();
  }

  /// 歌手详情：先尝试 musicu GetArtistInfo（部分网络被风控），失败时用歌手专辑接口的
  /// 歌手信息（名称 / 专辑数）+ T001 头像模板拼出详情。[singerMid] 来自 [Song.qqSingerMid] 或 [searchArtists]。
  Future<ArtistDetail> artistInfo(String singerMid, {String? name}) async {
    if (singerMid.isEmpty) {
      throw ApiException('缺少 QQ 音乐歌手信息');
    }
    try {
      final json = await _musicu({
        'comm': {
          'ct': 24,
          'cv': 0,
          'uin': isLoggedIn ? int.tryParse(uin) ?? 0 : 0,
        },
        'req_1': {
          'module': 'music.musichallSong.ArtistInfoServer',
          'method': 'GetArtistInfo',
          'param': {
            'singerMid': singerMid,
            'groupID': 0,
            'singerID': 0,
            'utf8': 1,
          },
        },
      }, timeout: const Duration(seconds: 6));
      final data = asJsonMap(asJsonMap(json['req_1'])['data']);
      final info = asJsonMap(data['singer_info'] ?? data['singerInfo'] ?? data);
      if (jsonText(info['name'] ?? info['singerName']).isNotEmpty) {
        return ArtistDetail(
          id: singerMid,
          name: jsonText(info['name'] ?? info['singerName']),
          avatarUrl:
              _nonEmpty(
                normalizeQQImage(
                  info['pic'] ?? info['avatar'] ?? info['singerPic'],
                ),
              ) ??
              qqSingerPhotoUrl(singerMid),
          source: SongSource.qq,
          backgroundUrl: _nonEmpty(
            normalizeQQImage(
              info['backpic'] ?? info['background'] ?? info['cover'],
            ),
          ),
          songCount: jsonInt(
            info['songNum'] ?? info['song_num'] ?? info['musicSize'],
          ),
          albumCount: jsonInt(
            info['albumNum'] ?? info['album_num'] ?? info['albumSize'],
          ),
          mvCount: jsonInt(info['mvNum'] ?? info['mv_num'] ?? info['mvSize']),
          description: jsonText(
            info['desc'] ?? info['briefDesc'] ?? info['intro'],
          ),
          alias: asJsonList(info['alias'])
              .map(jsonText)
              .where((item) => item.isNotEmpty)
              .toList(),
        );
      }
    } catch (_) {
      // fall back to album endpoint data
    }
    var detail = ArtistDetail(
      id: singerMid,
      name: cleanTitle(name ?? ''),
      avatarUrl: qqSingerPhotoUrl(singerMid),
      source: SongSource.qq,
    );
    try {
      final albumsJson = await _singerAlbumsJson(
        singerMid,
        order: 'time',
        limit: 1,
      );
      final data = asJsonMap(albumsJson['data']);
      final singerName = cleanTitle(
        jsonText(data['singer_name'] ?? data['singername']),
      );
      detail = ArtistDetail(
        id: singerMid,
        name: singerName.isNotEmpty ? singerName : detail.name,
        avatarUrl: detail.avatarUrl,
        source: SongSource.qq,
        albumCount: jsonInt(data['total']),
      );
    } catch (_) {
      // keep basic detail
    }
    if (detail.name.isEmpty) {
      throw ApiException('获取 QQ 音乐歌手信息失败');
    }
    return detail;
  }

  /// 歌手热门歌曲。iOS 使用的 fcg_v8_singer_track_cp.fcg 已下线（404），这里按顺序尝试：
  /// 1) 该接口（兼容仍可用的网络）；2) 热门专辑（order=list）逐张取曲合并，按专辑热度近似“热门歌曲”；
  /// 3) 按歌手名搜索并过滤。需要 [singerMid]（[Song.qqSingerMid] 或 [searchArtists]）。
  Future<List<Song>> artistSongs(
    String singerMid, {
    String? name,
    int limit = 120,
  }) async {
    if (singerMid.isEmpty) return const [];
    final target = max(limit, 1);
    final songs = <Song>[];
    final seen = <String>{};

    // 1) iOS 原接口（分页）。
    var begin = 0;
    final pageSize = min(target, 30);
    while (songs.length < target) {
      final Map<String, dynamic> json;
      try {
        json = await _get(
          'https://c.y.qq.com/v8/fcg-bin/fcg_v8_singer_track_cp.fcg',
          query: {
            'singer_mid': singerMid,
            'order': 'listen',
            'begin': '$begin',
            'num': '$pageSize',
            'format': 'json',
          },
        );
      } on ApiException {
        break;
      }
      final list = _nestedList(json, ['data', 'list']);
      if (list.isEmpty) break;
      var added = 0;
      for (final item in list) {
        final song = Song.fromQQ(item['musicData'] ?? item);
        if (song == null || !seen.add(song.identityKey)) continue;
        songs.add(song);
        added += 1;
        if (songs.length >= target) break;
      }
      if (added == 0) break;
      begin += list.length;
      if (list.length < pageSize) break;
    }
    if (songs.isNotEmpty) return songs.take(target).toList();

    // 2) 热门专辑逐张取曲（最多取 8 张，避免请求过多）。
    try {
      final albumMids = <String>[];
      final albumsJson = await _singerAlbumsJson(
        singerMid,
        order: 'list',
        limit: 8,
      );
      for (final item in _nestedList(albumsJson, ['data', 'list'])) {
        final mid = jsonText(
          item['albumMID'] ?? item['albummid'] ?? item['mid'],
        );
        if (mid.isNotEmpty) albumMids.add(mid);
      }
      for (final albumMid in albumMids) {
        if (songs.length >= target) break;
        try {
          final album = await albumDetail(albumMid);
          for (final song in album.songs) {
            if (songs.length >= target) break;
            if (seen.add(song.identityKey)) songs.add(song);
          }
        } catch (_) {
          // skip album
        }
      }
    } catch (_) {
      // fall through to search
    }
    if (songs.isNotEmpty) return songs.take(target).toList();

    // 3) 按歌手名搜索（iOS 兜底），只保留歌手名匹配的歌曲。
    final keyword = cleanTitle(name ?? '');
    if (keyword.isEmpty) return const [];
    final expected = _artistTokens(keyword);
    for (var offset = 0; offset < 300 && songs.length < target; offset += 30) {
      final page = await searchSongs(keyword, limit: 30, offset: offset);
      if (page.isEmpty) break;
      for (final song in page) {
        if (_artistTokens(song.artists).any(expected.contains) &&
            seen.add(song.identityKey)) {
          songs.add(song);
          if (songs.length >= target) break;
        }
      }
      if (page.length < 30) break;
    }
    return songs;
  }

  /// 歌手专辑（fcg_v8_singer_album.fcg；注意参数名是 `singermid`，iOS 使用的 `singer_mid` 已失效）。
  /// [order] `time` 按发行时间 / `list` 按热度。
  Future<List<AlbumBrief>> artistAlbums(
    String singerMid, {
    String? name,
    int limit = 30,
    String order = 'time',
  }) async {
    if (singerMid.isEmpty) return const [];
    final json = await _singerAlbumsJson(singerMid, order: order, limit: limit);
    final data = asJsonMap(json['data']);
    final fallbackArtist = cleanTitle(
      name ?? jsonText(data['singer_name'] ?? data['singername']),
    );
    final result = <AlbumBrief>[];
    for (final item in _nestedList(json, ['data', 'list'])) {
      final albumName = cleanTitle(
        jsonText(item['albumName'] ?? item['albumname'] ?? item['name']),
      );
      if (albumName.isEmpty) continue;
      final albumMid = jsonText(
        item['albumMID'] ?? item['albummid'] ?? item['mid'],
      );
      final albumId = jsonInt(item['albumID'] ?? item['albumid'] ?? item['id']);
      final singers = asJsonMapList(item['singers']);
      final artistId =
          jsonTextOrNull(item['singerMID'] ?? item['singermid']) ??
          (singers.isEmpty
              ? null
              : jsonTextOrNull(
                  singers.first['singer_mid'] ?? singers.first['mid'],
                ));
      final artistName = cleanTitle(
        jsonText(
          singers.isEmpty
              ? item['singerName'] ?? item['singername']
              : singers
                    .map((singer) => singer['singer_name'] ?? singer['name'])
                    .join(' / '),
        ),
      );
      final cover = normalizeQQImage(
        item['pic'] ?? item['cover'] ?? item['imgurl'],
      );
      result.add(
        AlbumBrief(
          id: albumMid.isNotEmpty ? albumMid : 'qq-album-$albumId-$albumName',
          name: albumName,
          coverUrl: cover.isNotEmpty
              ? cover
              : (albumMid.isEmpty ? null : qqAlbumPhotoUrl(albumMid)),
          artistName: artistName.isNotEmpty ? artistName : fallbackArtist,
          artistId: artistId,
          publishTime: jsonTimeMs(
            item['pubTime'] ?? item['aDate'] ?? item['publishTime'],
          ),
          company: jsonText(item['company']),
          trackCount: jsonIntOrNull(
            item['latest_song'] is Map
                ? asJsonMap(item['latest_song'])['song_count']
                : item['songnum'] ??
                      item['song_count'] ??
                      item['total_song_num'],
          ),
          source: SongSource.qq,
        ),
      );
      if (result.length >= max(limit, 1)) break;
    }
    return result;
  }

  Future<Map<String, dynamic>> _singerAlbumsJson(
    String singerMid, {
    required String order,
    required int limit,
  }) {
    return _get(
      'https://c.y.qq.com/v8/fcg-bin/fcg_v8_singer_album.fcg',
      query: {
        'singermid': singerMid,
        'order': order,
        'begin': '0',
        'num': '${max(limit, 1)}',
        'format': 'json',
        'g_tk': '5381',
        'loginUin': '0',
        'hostUin': '0',
        'inCharset': 'utf8',
        'outCharset': 'utf-8',
        'platform': 'yqq.json',
        'needNewCode': '0',
      },
    );
  }

  /// 专辑详情（fcg_v8_album_info_cp.fcg → data + data.list）。[albumMid] 来自 [Song.qqAlbumMid] /
  /// [artistAlbums] / 搜索专辑；id 不是 mid 时（`qq-album-…` 兜底 id）用 [name] + [artistName] 搜索过滤。
  Future<AlbumDetail> albumDetail(
    String albumMid, {
    String? name,
    String? artistName,
  }) async {
    final isMid = albumMid.isNotEmpty && !albumMid.startsWith('qq-album-');
    if (isMid) {
      final json = await _get(
        'https://c.y.qq.com/v8/fcg-bin/fcg_v8_album_info_cp.fcg',
        query: {'albummid': albumMid, 'albumid': '', 'format': 'json'},
        referer: 'https://y.qq.com/portal/player.html',
      );
      final data = asJsonMap(json['data']);
      final songs = _nestedList(json, [
        'data',
        'list',
      ]).map(Song.fromQQ).whereType<Song>().toList();
      final albumName = cleanTitle(jsonText(data['name'] ?? data['albumname']));
      if (albumName.isNotEmpty || songs.isNotEmpty) {
        return AlbumDetail(
          id: albumMid,
          name: albumName,
          coverUrl: qqAlbumPhotoUrl(albumMid),
          artistName: jsonText(data['singername']).isNotEmpty
              ? cleanTitle(jsonText(data['singername']))
              : _singersName(data['singer']),
          artistId: jsonTextOrNull(data['singermid']),
          publishTime: jsonTimeMs(
            data['aDate'] ?? data['pubTime'] ?? data['publishTime'],
          ),
          company: jsonText(data['company']),
          trackCount:
              jsonIntOrNull(data['total_song_num'] ?? data['total']) ??
              (songs.isEmpty ? null : songs.length),
          source: SongSource.qq,
          description: jsonText(
            data['desc'] ?? data['albumdesc'] ?? data['description'],
          ),
          songs: songs,
        );
      }
    }
    // 搜索兜底（与 iOS AlbumDetailView 一致：专辑名 + 歌手名搜索后按专辑名 / 歌手过滤）。
    final songs = await _searchAlbumSongs(
      albumName: name ?? albumMid.replaceAll(RegExp(r'^qq-album-\d+-'), ''),
      artistName: artistName ?? '',
    );
    return AlbumDetail(
      id: albumMid,
      name: cleanTitle(name ?? ''),
      artistName: cleanTitle(artistName ?? ''),
      trackCount: songs.isEmpty ? null : songs.length,
      source: SongSource.qq,
      songs: songs,
    );
  }

  /// 按专辑名 + 歌手名搜索并过滤出专辑内歌曲（iOS searchFallbackSongs / albumSongMatches）。
  Future<List<Song>> _searchAlbumSongs({
    required String albumName,
    required String artistName,
  }) async {
    final expectedAlbum = _normalizedAlbum(albumName);
    final expectedTokens = _artistTokens(artistName);
    if (expectedAlbum.isEmpty || expectedTokens.isEmpty) return const [];
    final queries = <String>{
      if (artistName.trim().isNotEmpty && albumName.trim().isNotEmpty)
        '${artistName.trim()} ${albumName.trim()}',
      albumName.trim(),
    }.toList();
    final seen = <String>{};
    for (final query in queries) {
      final songs = await searchSongs(query, limit: 100);
      final matches = songs.where((song) {
        if (_normalizedAlbum(song.album) != expectedAlbum) return false;
        final tokens = _artistTokens(song.artists);
        if (tokens.isEmpty) return false;
        return expectedTokens.any(
          (a) => tokens.any(
            (b) =>
                a == b ||
                (a.length >= 3 &&
                    b.length >= 3 &&
                    (a.startsWith(b) || b.startsWith(a))),
          ),
        );
      });
      final result = matches
          .where((song) => seen.add(song.identityKey))
          .toList();
      if (result.isNotEmpty) return result;
    }
    return const [];
  }

  static String _normalizedAlbum(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[（(].*?[）)]'), '')
      .replaceAll(RegExp(r'[\s\p{P}]+', unicode: true), '');

  static List<String> _artistTokens(String value) => value
      .split(RegExp(r'[/／,，、&＆+＋|｜;；]'))
      .map(
        (part) => part
            .toLowerCase()
            .replaceAll(RegExp(r'[（(].*?[）)]'), '')
            .replaceAll(RegExp(r'[\s\p{P}]+', unicode: true), ''),
      )
      .where((part) => part.isNotEmpty)
      .toList();

  static String _singersName(dynamic singers) =>
      asJsonMapList(singers)
          .map((singer) => jsonText(singer['name']))
          .where((item) => item.isNotEmpty)
          .join(' / ');

  static String? _nonEmpty(String value) => value.isEmpty ? null : value;

  // MARK: - 云歌单（需登录；未登录抛出 ApiException.unauthorized）

  /// QQ「我的喜欢」占位歌单 id（iOS qqLikedPlaylistID）；歌曲用 [favoriteSongs] 加载。
  static const String likedPlaylistCoverUrl =
      'https://y.gtimg.cn/mediastyle/global/img/cover_like.png';

  void _requireLogin() {
    if (!isLoggedIn) throw ApiException.unauthorized('请先登录 QQ 音乐');
  }

  /// 当前登录用户的歌单（创建 + 收藏合并），首项固定为「我的喜欢」占位（id = [qqLikedPlaylistId]），
  /// 其余按名称排序（与 iOS userPlaylists 一致）。
  Future<List<Playlist>> userPlaylists() async {
    _requireLogin();
    final playlists = <Playlist>[];
    final seen = <int>{};
    void append(Map<String, dynamic> item) {
      final playlist = _playlistFromQQDiss(item);
      if (playlist == null || seen.contains(playlist.id)) return;
      final text = '${playlist.name} ${jsonText(item['hostname'])}'
          .toLowerCase();
      if (text.contains('qzone') ||
          text.contains('空间') ||
          text.contains('背景音乐')) {
        return;
      }
      seen.add(playlist.id);
      playlists.add(playlist);
    }

    // 旧版 fcg：创建的歌单 / 收藏的歌单。
    try {
      final created = await _get(
        'https://c.y.qq.com/rsc/fcgi-bin/fcg_user_created_diss',
        referer: 'https://y.qq.com/portal/profile.html',
        query: {
          'hostUin': '0',
          'hostuin': uin,
          'sin': '0',
          'size': '200',
          'g_tk': '$gtk',
          'loginUin': uin,
          'format': 'json',
          'inCharset': 'utf8',
          'outCharset': 'utf-8',
          'notice': '0',
          'platform': 'yqq.json',
          'needNewCode': '0',
        },
      );
      final data = asJsonMap(created['data']);
      for (final item in asJsonMapList(
        data['disslist'] ?? created['disslist'],
      )) {
        append(item);
      }
    } catch (_) {
      // ignore
    }
    try {
      final collected = await _get(
        'https://c.y.qq.com/fav/fcgi-bin/fcg_get_profile_order_asset.fcg',
        referer: 'https://y.qq.com/portal/profile.html',
        query: {
          'ct': '20',
          'cid': '205360956',
          'userid': uin,
          'reqtype': '3',
          'sin': '0',
          'ein': '80',
          'g_tk': '$gtk',
        },
      );
      final data = asJsonMap(collected['data']);
      for (final item in asJsonMapList(data['cdlist'] ?? collected['cdlist'])) {
        append(item);
      }
    } catch (_) {
      // ignore
    }

    // 官方 App 接口：order 1=创建 2=收藏 3=我喜欢。
    final numericUin = int.tryParse(uin) ?? 0;
    for (final order in const [1, 2, 3]) {
      if (order != 3 && playlists.isNotEmpty) continue;
      try {
        final json = await _musicu({
          'comm': {
            'ct': 24,
            'cv': 0,
            'uin': numericUin,
            'g_tk': gtk,
            'platform': 'yqq',
          },
          'req_1': {
            'module': 'music.musichallSong.PlayListDataServer',
            'method': 'GetUserPlaylist',
            'param': {'uin': numericUin, 'sin': 0, 'size': 200, 'order': order},
          },
        }, timeout: const Duration(seconds: 15));
        for (final item in _qqPlaylistArray(json)) {
          append(item);
        }
      } catch (_) {
        // ignore
      }
    }

    if (!seen.contains(qqLikedPlaylistId) &&
        !playlists.any((item) => item.name == '我的喜欢')) {
      playlists.insert(
        0,
        const Playlist(
          id: qqLikedPlaylistId,
          name: '我的喜欢',
          coverUrl: likedPlaylistCoverUrl,
          source: SongSource.qq,
        ),
      );
    }
    bool liked(Playlist item) =>
        item.name.contains('我喜欢') ||
        item.name.contains('我的喜欢') ||
        item.name.contains('喜欢的音乐');
    playlists.sort((a, b) {
      final la = liked(a);
      final lb = liked(b);
      if (la != lb) return la ? -1 : 1;
      return a.name.compareTo(b.name);
    });
    return playlists;
  }

  /// 歌单项解析（旧 fcg 与 musicu GetUserPlaylist 字段兼容），与 iOS playlist(fromQQDiss) 一致。
  static Playlist? _playlistFromQQDiss(Map<String, dynamic> item) {
    final rawName = jsonText(
      item['diss_name'] ?? item['dissname'] ?? item['name'] ?? item['title'],
    );
    final dirid = jsonInt(item['dirid']);
    final dissid = jsonInt(item['dissid'] ?? item['diss_id']);
    final tid = jsonInt(item['tid']);
    final name = rawName.trim();
    if (dirid == 201 || name == '我喜欢' || name == '我的喜欢' || name == '喜欢的音乐') {
      return const Playlist(
        id: qqLikedPlaylistId,
        name: '我的喜欢',
        coverUrl: likedPlaylistCoverUrl,
        source: SongSource.qq,
      );
    }
    // 目录项没有真实歌单 ID，不能展示成可打开但永远为空的歌单。
    if (dissid == 0 && tid == 0 && dirid > 0) return null;
    final id = dissid > 0
        ? dissid
        : (tid > 0 ? tid : (dirid > 0 ? dirid : jsonInt(item['id'])));
    if (id <= 0 || name.isEmpty) return null;
    String cover = '';
    for (final key in const [
      'diss_cover',
      'dir_pic_url',
      'logo',
      'picurl',
      'pic_url',
      'cover',
      'cover_url',
      'headurl',
      'imgurl',
    ]) {
      cover = normalizeQQImage(item[key]);
      if (cover.isNotEmpty) break;
    }
    return Playlist(
      id: id,
      name: name,
      coverUrl: cover.isEmpty ? null : cover,
      trackCount: jsonInt(
        item['song_cnt'] ??
            item['songnum'] ??
            item['total_song_num'] ??
            item['song_count'],
      ),
      source: SongSource.qq,
    );
  }

  List<Map<String, dynamic>> _qqPlaylistArray(Map<String, dynamic> json) {
    for (final path in const [
      ['req_1', 'data', 'v_playlist'],
      ['req_1', 'data', 'playlist'],
      ['req_1', 'data', 'list'],
      ['req_1', 'data', 'data', 'v_playlist'],
      ['req_1', 'data', 'body', 'v_playlist'],
    ]) {
      final list = _nestedList(json, path);
      if (list.isNotEmpty) return list;
    }
    return _deepNamedList(json, 'v_playlist');
  }

  static List<Map<String, dynamic>> _deepNamedList(dynamic node, String name) {
    if (node is Map) {
      final child = node[name];
      if (child is List) return asJsonMapList(child);
      for (final value in node.values) {
        final found = _deepNamedList(value, name);
        if (found.isNotEmpty) return found;
      }
    } else if (node is List) {
      for (final value in node) {
        final found = _deepNamedList(value, name);
        if (found.isNotEmpty) return found;
      }
    }
    return const [];
  }

  // MARK: - 红心收藏（iOS QQMusicAPI.favoriteSongs / like）

  /// 「我的喜欢」歌曲列表（iOS `favoriteSongs(limit:)`；[limit] <= 0 表示持续分页到没有更多）。
  /// 未登录返回空列表（iOS 同）；调用方（LibraryStore）空结果时保留本地收藏。
  Future<List<Song>> favoriteSongs({int limit = 0}) async {
    if (!isLoggedIn) return const [];
    const pageSize = 300;
    final target = limit > 0 ? limit : 1 << 31;

    // 1) 旧版 fcg：201 接口返回真实歌单 ID 后拉歌单详情（iOS 主路径）。
    try {
      final favJson = await _get(
        'https://c.y.qq.com/splcloud/fcgi-bin/fcg_musiclist_getmyfav.fcg',
        referer: 'https://y.qq.com/n/yqq/playlist',
        query: {
          'dirid': '201',
          'dirinfo': '1',
          'g_tk': '$gtk',
          'format': 'json',
          'utf8': '1',
        },
      );
      final mapid = favoriteMapId(favJson);
      if (mapid != null && mapid > 0) {
        final songs = await playlistSongs(mapid, limit: target);
        if (songs.isNotEmpty) return songs.take(target).toList();
      }
    } catch (_) {
      // 尝试官方接口
    }

    // 2) 官方「我的喜欢」详情接口（dirid=201，分页）。
    try {
      final all = <Song>[];
      final seen = <String>{};
      var begin = 0;
      while (all.length < target) {
        final json = await _musicu({
          'comm': {
            'ct': 24,
            'cv': 0,
            'uin': int.tryParse(uin) ?? 0,
            'g_tk': gtk,
            'platform': 'yqq',
          },
          'req_1': {
            'module': 'music.srfDissInfo.DissInfo',
            'method': 'CgiGetDiss',
            'param': {
              'new_format': 1,
              'disstid': 201,
              'dirid': 201,
              'song_begin': begin,
              'song_num': pageSize,
              'enc_host_uin': uin,
              'onlysonglist': 0,
              'userinfo': 1,
            },
          },
        }, timeout: const Duration(seconds: 20));
        final rawPage = favoriteSongArray(json);
        final pageSongs = rawPage
            .map((item) => Song.fromQQ(unwrapFavoriteSong(item)))
            .whereType<Song>()
            .toList();
        final fresh = pageSongs
            .where((song) => seen.add(song.identityKey))
            .toList();
        all.addAll(fresh);
        if (rawPage.length < pageSize || fresh.isEmpty) break;
        begin += rawPage.length;
      }
      if (all.isNotEmpty) return all.take(target).toList();
    } catch (_) {
      // 尝试带身份的旧接口
    }

    // 3) 带身份的 201 收藏夹接口（微信登录等场景）。
    try {
      final favJson = await _get(
        'https://c.y.qq.com/splcloud/fcgi-bin/fcg_musiclist_getmyfav.fcg',
        referer: 'https://y.qq.com/n/ryqq_v2/profile/create',
        query: {
          'dirid': '201',
          'dirinfo': '1',
          'uin': uin,
          'loginUin': uin,
          'hostUin': '0',
          'g_tk': '$gtk',
          'format': 'json',
          'utf8': '1',
        },
      );
      final songs = parseFavoriteSongs(favJson).take(target).toList();
      if (songs.isNotEmpty) return songs;
    } catch (_) {
      // 最后回退：解析「我的喜欢」真实歌单 ID 再拉详情
    }

    final mapid = await _likedPlaylistId();
    if (mapid != null && mapid > 0) {
      try {
        final songs = await playlistSongs(
          mapid,
          limit: limit > 0 ? limit : pageSize,
        );
        if (songs.isNotEmpty) return songs.take(target).toList();
      } catch (_) {
        // 返回空列表，由调用方保留本地收藏
      }
    }
    return const [];
  }

  /// 红心 / 取消红心（iOS `like(songmid:liked:)`：musicu `music.srfDissong do_dissong_op`）。
  Future<bool> like(String songmid, {required bool liked}) async {
    final payload = {
      'comm': {
        'ct': 24,
        'cv': 0,
        'uin': isLoggedIn ? uin : '0',
        'g_tk': 5381,
        'platform': 'yqq',
        'format': 'json',
      },
      'req_0': {
        'module': 'music.srfDissong',
        'method': 'do_dissong_op',
        'param': {
          'songmid': [songmid],
          'op': liked ? 1 : 2,
        },
      },
    };
    final json = await _musicu(payload, cookie: isLoggedIn ? cookieHeader : '');
    final req = asJsonMap(json['req_0']);
    return jsonInt(req['code'], -1) == 0;
  }

  /// 解析 201 接口返回的「我的喜欢」真实歌单 ID（iOS `likedMapID`）。
  static int? favoriteMapId(Map<String, dynamic> json) {
    final data = asJsonMap(json['data']);
    int firstPositive(dynamic value) {
      if (value is Map) {
        final map = asJsonMap(value);
        final preferred = jsonInt(map['201']);
        if (preferred > 0) return preferred;
        for (final child in map.values) {
          final id = jsonInt(child);
          if (id > 0) return id;
        }
        return 0;
      }
      return jsonInt(value);
    }

    for (final value in [
      json['map'],
      json['mapid'],
      json['id'],
      data['map'],
      data['mapid'],
      data['id'],
    ]) {
      final id = firstPositive(value);
      if (id > 0) return id;
    }
    return null;
  }

  /// 递归提取 201 接口可能返回的 songlist / songList 数组（iOS `favoriteSongArray`）。
  static List<Map<String, dynamic>> favoriteSongArray(
    Map<String, dynamic> json,
  ) {
    var result = <Map<String, dynamic>>[];
    void walk(dynamic value) {
      if (result.isNotEmpty) return;
      if (value is Map) {
        final map = asJsonMap(value);
        for (final key in const [
          'songlist',
          'songList',
          'song_list',
          'tracks',
          'tracklist',
        ]) {
          final list = asJsonMapList(map[key]);
          if (list.isNotEmpty) {
            result = list;
            return;
          }
        }
        for (final child in map.values) {
          walk(child);
          if (result.isNotEmpty) return;
        }
      } else if (value is List) {
        for (final child in value) {
          walk(child);
          if (result.isNotEmpty) return;
        }
      }
    }

    walk(json);
    return result;
  }

  /// 收藏接口曲目可能包在 songInfo / track_info / data 内（iOS `unwrapQQSong`）。
  static Map<String, dynamic> unwrapFavoriteSong(Map<String, dynamic> item) {
    if (item.containsKey('songmid') ||
        item.containsKey('mid') ||
        item.containsKey('songname')) {
      return item;
    }
    for (final key in const [
      'songInfo',
      'songinfo',
      'track_info',
      'trackInfo',
      'data',
      'song',
    ]) {
      final nested = item[key];
      if (nested is Map) {
        final unwrapped = unwrapFavoriteSong(asJsonMap(nested));
        if (unwrapped.containsKey('songmid') ||
            unwrapped.containsKey('mid') ||
            unwrapped.containsKey('songname')) {
          return unwrapped;
        }
      }
    }
    return item;
  }

  /// 从收藏接口响应解析歌曲（供测试与 [favoriteSongs] 复用）。
  static List<Song> parseFavoriteSongs(Map<String, dynamic> json) {
    final result = <Song>[];
    final seen = <String>{};
    for (final wrapper in favoriteSongArray(json)) {
      final song = Song.fromQQ(unwrapFavoriteSong(wrapper));
      if (song != null && seen.add(song.identityKey)) result.add(song);
    }
    return result;
  }

  /// 解析「我的喜欢」真实歌单 ID（官方 GetUserPlaylist order=3）。
  Future<int?> _likedPlaylistId() async {
    final numericUin = int.tryParse(uin) ?? 0;
    try {
      final json = await _musicu({
        'comm': {
          'ct': 24,
          'cv': 0,
          'uin': numericUin,
          'g_tk': gtk,
          'platform': 'yqq',
        },
        'req_1': {
          'module': 'music.musichallSong.PlayListDataServer',
          'method': 'GetUserPlaylist',
          'param': {'uin': numericUin, 'sin': 0, 'size': 100, 'order': 3},
        },
      }, timeout: const Duration(seconds: 15));
      for (final item in _qqPlaylistArray(json)) {
        final id = jsonInt(item['dissid'] ?? item['diss_id'] ?? item['tid']);
        if (id > 0) return id;
      }
    } catch (_) {
      // ignore
    }
    return null;
  }

  /// 创建歌单（create_playlist.fcg，需登录；code 0 成功 / 21 重名 / 1 未登录）。
  Future<bool> createPlaylist(String name) async {
    _requireLogin();
    final json = await _postForm(
      'https://c.y.qq.com/splcloud/fcgi-bin/create_playlist.fcg?g_tk=$gtk&format=json&inCharset=utf8&outCharset=utf-8',
      form: {
        'loginUin': uin,
        'hostUin': 0,
        'format': 'json',
        'inCharset': 'utf8',
        'outCharset': 'utf-8',
        'notice': 0,
        'platform': 'yqq',
        'needNewCode': 0,
        'g_tk': gtk,
        'uin': uin,
        'name': name,
        'show': 1,
        'formsender': 1,
        'utf8': 1,
        'qzreferrer':
            'https://y.qq.com/portal/profile.html#sub=other&tab=create&',
      },
    );
    final code = _extractCode(json);
    if (code == 1) throw ApiException.unauthorized('请先登录 QQ 音乐');
    if (code == 21) throw ApiException('已有同名歌单');
    return code == 0;
  }

  /// 删除歌单（fcg_fav_modsongdir.fcg，需登录）。
  Future<bool> deletePlaylist(int dirid) async {
    _requireLogin();
    final json = await _postForm(
      'https://c.y.qq.com/splcloud/fcgi-bin/fcg_fav_modsongdir.fcg?g_tk=$gtk',
      form: {
        'loginUin': uin,
        'hostUin': 0,
        'format': 'fs',
        'inCharset': 'GB2312',
        'outCharset': 'gb2312',
        'notice': 0,
        'platform': 'yqq',
        'needNewCode': 0,
        'g_tk': gtk,
        'uin': uin,
        'delnum': 1,
        'deldirids': dirid,
        'forcedel': 1,
        'formsender': 1,
        'source': 103,
      },
    );
    final code = _extractCode(json);
    if (code == 1) throw ApiException.unauthorized('请先登录 QQ 音乐');
    return code == 0;
  }

  /// 歌单第一首歌曲封面（歌单封面缺失时兜底）。
  Future<String?> firstSongCover(int listId) async {
    try {
      final songs = await playlistSongs(listId, limit: 1);
      return songs.isEmpty ? null : songs.first.coverUrl;
    } catch (_) {
      return null;
    }
  }
}

/// QQ 专辑封面（T002 模板）。
String qqAlbumPhotoUrl(String albumMid) =>
    'https://y.gtimg.cn/music/photo_new/T002R300x300M000$albumMid.jpg';

/// QQ 歌手头像（T001 模板；T002 对歌手 mid 会 404）。
String qqSingerPhotoUrl(String singerMid) =>
    'https://y.gtimg.cn/music/photo_new/T001R300x300M000$singerMid.jpg';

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
