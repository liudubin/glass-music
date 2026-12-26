import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import '../crypto/netease_crypto.dart';
import '../models/models.dart';
import 'api_exception.dart';

/// 网易云音乐官方接口（MVP 子集，按 iOS NetEaseAPI.swift 移植）。
class NetEaseApi {
  NetEaseApi({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 30),
            ),
          ) {
    _nuid = NetEaseCrypto.randomHex(32);
    _deviceId = NetEaseCrypto.randomHex(26);
    _wnMcid =
        '${_randomLowercase(6)}.${DateTime.now().millisecondsSinceEpoch}.01.0';
  }

  static const String domain = 'https://music.163.com';
  static const String apiDomain = 'https://interface.music.163.com';
  static const String _os = 'pc';
  static const String _appver = '3.1.17.204416';
  static const String _osver =
      'Microsoft-Windows-10-Professional-build-19045-64bit';
  static const String _channel = 'netease';
  static const String _weapiUserAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36 Edg/124.0.0.0';
  static const String _eapiUserAgent =
      'NeteaseMusic 9.0.90/5038 (iPhone; iOS 16.2; zh_CN)';

  final Dio _dio;
  late final String _nuid;
  late final String _deviceId;
  late final String _wnMcid;
  final Map<String, String> _cookies = {};

  Map<String, String> get cookies => Map.unmodifiable(_cookies);

  bool get isLoggedIn => (_cookies['MUSIC_U'] ?? '').isNotEmpty;

  void clearCookies() => _cookies.clear();

  /// 多账号切换 / 登录后合并 Cookie（不删除已有键，除非值为空）。
  void importCookies(Map<String, String> cookies) {
    for (final entry in cookies.entries) {
      if (entry.key.isNotEmpty && entry.value.isNotEmpty) {
        _cookies[entry.key] = entry.value;
      }
    }
  }

  String _cookieValue(String name) => _cookies[name] ?? '';

  String get _csrfToken => _cookieValue('__csrf');

  String get _musicU => _cookieValue('MUSIC_U');

  Future<Map<String, dynamic>> _request(
    String uri,
    Map<String, dynamic> payload, {
    required String crypto,
  }) async {
    final String url;
    final String form;
    final Map<String, String> headers;
    final data = Map<String, dynamic>.from(payload);

    if (crypto == 'weapi') {
      url = '$domain/weapi${uri.substring(4)}';
      data['csrf_token'] = _csrfToken;
      final encrypted = NetEaseCrypto.weapi(data);
      form =
          'params=${Uri.encodeComponent(encrypted['params'] ?? '')}'
          '&encSecKey=${Uri.encodeComponent(encrypted['encSecKey'] ?? '')}';
      headers = {
        'Cookie': _weapiCookieHeader(),
        'User-Agent': _weapiUserAgent,
        'Referer': domain,
      };
    } else {
      url = '$apiDomain/eapi${uri.substring(4)}';
      final header = _eapiHeader();
      data['e_r'] = false;
      data['header'] = header;
      final encrypted = NetEaseCrypto.eapi(data, uri);
      form = 'params=${Uri.encodeComponent(encrypted['params'] ?? '')}';
      headers = {
        'Cookie': header.entries
            .map((entry) => '${entry.key}=${Uri.encodeComponent(entry.value)}')
            .join('; '),
        'User-Agent': _eapiUserAgent,
      };
    }

    Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        url,
        data: form,
        options: Options(
          headers: headers,
          contentType: Headers.formUrlEncodedContentType,
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
        ),
      );
    } on DioException catch (error) {
      throw ApiException('网络连接失败，请检查网络：${error.message ?? ''}'.trim());
    }

    _storeCookies(response.headers.map['set-cookie'] ?? const []);
    final status = response.statusCode ?? -1;
    final body = response.data?.toString() ?? '';
    if (status != 200) throw apiErrorFromStatus(status, body);
    final json = _tryDecode(body);
    if (json == null) throw apiErrorFromDecode(body);
    return json;
  }

  Map<String, dynamic>? _tryDecode(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) return asJsonMap(decoded);
    } catch (_) {
      // fall through
    }
    return null;
  }

  void _storeCookies(List<String> setCookies) {
    for (final header in setCookies) {
      for (final part in header.split(RegExp(r',(?=\s*[A-Za-z0-9_-]+=)'))) {
        final first = part.split(';').first.trim();
        final index = first.indexOf('=');
        if (index <= 0) continue;
        final name = first.substring(0, index).trim();
        final value = first.substring(index + 1).trim();
        if (name.isNotEmpty && value.isNotEmpty) _cookies[name] = value;
      }
    }
  }

  String _weapiCookieHeader() {
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final parts = <String>[
      '__remember_me=true',
      'ntes_kaola_ad=1',
      '_ntes_nuid=$_nuid',
      '_ntes_nnid=$_nuid,$timestamp',
      'WNMCID=$_wnMcid',
      'WEVNSM=1.0.0',
      'osver=$_osver',
      'deviceId=$_deviceId',
      'os=$_os',
      'channel=$_channel',
      'appver=$_appver',
      'NMTID=${NetEaseCrypto.randomHex(16)}',
    ];
    if (_musicU.isNotEmpty) parts.add('MUSIC_U=$_musicU');
    if (_csrfToken.isNotEmpty) parts.add('__csrf=$_csrfToken');
    return parts.join('; ');
  }

  Map<String, String> _eapiHeader() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final timestamp = now.toString();
    final header = <String, String>{
      'osver': _osver,
      'deviceId': _deviceId,
      'os': _os,
      'appver': _appver,
      'versioncode': '140',
      'mobilename': '',
      'buildver': timestamp.substring(0, 10),
      'resolution': '1920x1080',
      '__csrf': _csrfToken,
      'channel': _channel,
      'requestId':
          '${timestamp}_${Random().nextInt(1000).toString().padLeft(4, '0')}',
    };
    if (_musicU.isNotEmpty) header['MUSIC_U'] = _musicU;
    return header;
  }

  static String _randomLowercase(int count) {
    const chars = 'abcdefghijklmnopqrstuvwxyz';
    final random = Random.secure();
    return List.generate(
      count,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
  }

  // MARK: - 登录

  Future<String> qrKey() async {
    try {
      final json = await _request('/api/login/qrcode/unikey', {
        'type': 3,
      }, crypto: 'eapi');
      final key = jsonText(json['unikey'] ?? asJsonMap(json['data'])['unikey']);
      if (key.isNotEmpty) return key;
    } catch (_) {
      // fall back to weapi
    }
    final json = await _request('/api/login/qrcode/unikey', {
      'type': 3,
    }, crypto: 'weapi');
    final key = jsonText(json['unikey'] ?? asJsonMap(json['data'])['unikey']);
    if (key.isEmpty) throw ApiException('获取二维码密钥失败');
    return key;
  }

  String qrLoginUrl(String key) => 'https://music.163.com/login?codekey=$key';

  /// 返回网易云二维码状态码：800 过期 / 801 等待 / 802 已扫码 / 803 成功。
  Future<int> qrCheck(String key) async {
    try {
      final json = await _request('/api/login/qrcode/client/login', {
        'key': key,
        'type': 3,
      }, crypto: 'eapi');
      final code = jsonInt(json['code'], -1);
      if (code != -1) return code;
    } catch (_) {
      // fall back to weapi
    }
    final json = await _request('/api/login/qrcode/client/login', {
      'key': key,
      'type': 3,
    }, crypto: 'weapi');
    return jsonInt(json['code'], -1);
  }

  Future<UserProfile?> account() async {
    final json = await _request(
      '/api/w/nuser/account/get',
      const {},
      crypto: 'weapi',
    );
    final profile = asJsonMap(json['profile']);
    final id = jsonInt(profile['userId'] ?? profile['id']);
    if (id <= 0) return null;
    final vipType = jsonInt(profile['vipType']);
    return UserProfile(
      platform: SongSource.netease,
      userId: id.toString(),
      nickname: jsonText(profile['nickname']),
      avatarUrl: jsonTextOrNull(profile['avatarUrl']),
      vipType: vipType,
      vipBadge: vipType >= 11 ? 'SVIP' : (vipType > 0 ? 'VIP' : null),
    );
  }

  // MARK: - 搜索 / 发现

  Future<List<Song>> searchSongs(
    String keyword, {
    int limit = 30,
    int offset = 0,
  }) async {
    final json = await _request('/api/cloudsearch/pc', {
      's': keyword,
      'type': 1,
      'limit': limit,
      'offset': offset,
      'total': true,
    }, crypto: 'weapi');
    final result = asJsonMap(json['result']);
    return asJsonMapList(result['songs'])
        .map(Song.fromNetease)
        .whereType<Song>()
        .toList();
  }

  Future<List<Playlist>> searchPlaylists(
    String keyword, {
    int limit = 30,
    int offset = 0,
  }) async {
    final json = await _request('/api/cloudsearch/pc', {
      's': keyword,
      'type': 1000,
      'limit': limit,
      'offset': offset,
      'total': true,
    }, crypto: 'weapi');
    final result = asJsonMap(json['result']);
    return asJsonMapList(result['playlists'])
        .map(Playlist.fromNetease)
        .whereType<Playlist>()
        .toList();
  }

  Future<List<String>> hotSearch() async {
    final json = await _request('/api/search/hot', {
      'type': 1111,
    }, crypto: 'weapi');
    final result = asJsonMap(json['result']);
    return asJsonMapList(result['hots'])
        .map((item) => jsonText(item['first']))
        .where((text) => text.isNotEmpty)
        .take(10)
        .toList();
  }

  Future<List<GlassTopList>> topLists() async {
    final json = await _request(
      '/api/toplist/detail',
      const {},
      crypto: 'weapi',
    );
    return asJsonMapList(json['list'])
        .take(12)
        .map((item) {
          final id = jsonInt(item['id']);
          if (id <= 0) return null;
          final picture = jsonText(item['coverImgUrl']);
          return GlassTopList(
            id: id,
            name: jsonText(item['name']),
            coverUrl: picture.isEmpty ? null : picture,
            updateFrequency: jsonText(item['updateFrequency']),
          );
        })
        .whereType<GlassTopList>()
        .toList();
  }

  Future<List<Song>> playlistTracks(int id, {int limit = 100000}) async {
    final json = await _request('/api/v6/playlist/detail', {
      'id': id,
      'n': limit,
      's': 8,
    }, crypto: 'eapi');
    final playlist = asJsonMap(json['playlist']);
    return asJsonMapList(playlist['tracks'])
        .map(Song.fromNetease)
        .whereType<Song>()
        .toList();
  }

  Future<List<Song>> dailyRecommend() async {
    final json = await _request(
      '/api/v3/discovery/recommend/songs',
      const {},
      crypto: 'weapi',
    );
    final data = asJsonMap(json['data']);
    return asJsonMapList(data['dailySongs'])
        .map(Song.fromNetease)
        .whereType<Song>()
        .toList();
  }

  Future<List<Playlist>> recommendedPlaylists({
    required bool loggedIn,
    int limit = 18,
  }) async {
    final merged = <Playlist>[];
    final seen = <int>{};

    void addAll(List<Playlist> items) {
      for (final item in items) {
        if (item.id > 0 && seen.add(item.id)) merged.add(item);
      }
    }

    if (loggedIn) {
      try {
        final json = await _request(
          '/api/v1/discovery/recommend/resource',
          const {},
          crypto: 'weapi',
        );
        addAll(
          asJsonMapList(json['recommend'])
              .map(Playlist.fromNetease)
              .whereType<Playlist>()
              .toList(),
        );
      } catch (_) {
        // ignore, fall back to personalized
      }
    }
    try {
      final json = await _request('/api/personalized/playlist', {
        'limit': limit,
        'n': limit,
      }, crypto: 'weapi');
      final personalized = asJsonMapList(json['result'])
          .map(Playlist.fromNetease)
          .whereType<Playlist>()
          .toList();
      addAll(personalized);
    } catch (_) {
      // ignore
    }
    return merged.take(limit).toList();
  }

  // MARK: - 播放地址 / 歌词

  Future<List<Map<String, dynamic>>> _songUrlData(
    List<int> ids,
    String level,
  ) async {
    final payload = {
      'ids': '[${ids.join(',')}]',
      'level': level,
      'encodeType': 'flac',
    };
    try {
      final json = await _request(
        '/api/song/enhance/player/url/v1',
        payload,
        crypto: 'weapi',
      );
      final data = asJsonMapList(json['data']);
      if (data.isNotEmpty) return data;
    } catch (_) {
      // fall through to eapi
    }
    try {
      final json = await _request(
        '/api/song/enhance/player/url/v1',
        payload,
        crypto: 'eapi',
      );
      return asJsonMapList(json['data']);
    } catch (_) {
      return const [];
    }
  }

  Future<({String? url, bool freeTrial})> songUrl(
    int id,
    AudioQuality quality,
  ) async {
    final waseapi = await _songUrlData([id], quality.name);
    for (final item in waseapi) {
      if (jsonInt(item['id']) != id) continue;
      final url = jsonText(item['url']);
      final freeTrial = item['freeTrialInfo'] != null;
      return (url: url.isEmpty ? null : url, freeTrial: freeTrial);
    }
    return (url: null, freeTrial: false);
  }

  /// 官方地址 + 音质降级链；试听片段不作为完整播放地址返回。
  Future<ResolvedAudio> resolveSongUrl(Song song, AudioQuality quality) async {
    for (final candidate in quality.fallbackChain) {
      final result = await songUrl(song.id, candidate);
      if (result.url != null && !result.freeTrial) {
        return ResolvedAudio(url: result.url!, song: song, quality: candidate);
      }
    }
    throw ApiException('网易云没有返回可播放地址（可能是 VIP / 版权歌曲）');
  }

  Future<LyricData> lyric(int id) async {
    final json = await _request('/api/song/lyric', {
      'id': id,
      'lv': -1,
      'kv': -1,
      'tv': -1,
    }, crypto: 'weapi');
    final lrc = jsonTextOrNull(asJsonMap(json['lrc'])['lyric']);
    final tlyric = jsonTextOrNull(asJsonMap(json['tlyric'])['lyric']);
    return LyricData(lrc: lrc, translationLrc: tlyric);
  }

  // MARK: - 评论（iOS songComments：热门评论 + 最新评论，offset 分页）

  /// 歌曲评论分页：热评只在 offset == 0 时返回（与 iOS 一致），`comments` 为最新评论。
  /// [limit] 单页条数（iOS 30），[offset] 偏移量。
  Future<SongCommentPage> commentPage(
    Song song, {
    int limit = 20,
    int offset = 0,
  }) async {
    final page = max(limit, 1);
    final json = await _request('/api/v1/resource/comments/R_SO_4_${song.id}', {
      'rid': song.id,
      'limit': page,
      'offset': max(offset, 0),
      'beforeTime': 0,
    }, crypto: 'weapi');
    final hot = offset > 0
        ? const <SongComment>[]
        : asJsonMapList(json['hotComments'])
              .map((item) => SongComment.fromNetease(item, isHot: true))
              .where((comment) => comment.content.isNotEmpty)
              .toList();
    final comments = asJsonMapList(json['comments'])
        .map(SongComment.fromNetease)
        .where((comment) => comment.content.isNotEmpty)
        .toList();
    return SongCommentPage(
      total: jsonInt(json['total']),
      hot: hot,
      comments: comments,
      hasMore: comments.length >= page,
    );
  }

  /// 歌曲评论平铺列表：首页热评在前（`isHot == true`），随后是最新评论；之后页只有最新评论。
  Future<List<SongComment>> comments(
    Song song, {
    int limit = 20,
    int offset = 0,
  }) async {
    final page = await commentPage(song, limit: limit, offset: offset);
    return page.all;
  }

  // MARK: - 歌手 / 专辑（iOS searchArtists / artistHotSongs / artistAlbums / albumSongs）

  /// 搜索歌手（cloudsearch type=100），用于歌曲缺少 neteaseArtistId 时按名字定位歌手。
  Future<List<ArtistBrief>> searchArtists(
    String keyword, {
    int limit = 30,
  }) async {
    final json = await _request('/api/cloudsearch/pc', {
      's': keyword,
      'type': 100,
      'limit': limit,
      'offset': 0,
      'total': true,
    }, crypto: 'weapi');
    final result = asJsonMap(json['result']);
    return asJsonMapList(result['artists'])
        .map(ArtistBrief.fromNetease)
        .whereType<ArtistBrief>()
        .toList();
  }

  /// 搜索专辑（cloudsearch type=10）。
  Future<List<AlbumBrief>> searchAlbums(
    String keyword, {
    int limit = 30,
  }) async {
    final json = await _request('/api/cloudsearch/pc', {
      's': keyword,
      'type': 10,
      'limit': limit,
      'offset': 0,
      'total': true,
    }, crypto: 'weapi');
    return asJsonMapList(asJsonMap(json['result'])['albums'])
        .map(AlbumBrief.fromNetease)
        .whereType<AlbumBrief>()
        .toList();
  }

  /// 歌手详情：`/api/v1/artist/{id}`（头像 / 别名 / 专辑数 / 歌曲数 / MV 数 / 简介；weapi 失败退 eapi，
  /// 再退 `/api/artist/head`）。需要网易云歌手 id（[Song.neteaseArtistId] 或 [searchArtists]）。
  Future<ArtistDetail> artistInfo(int artistId) async {
    Map<String, dynamic> artist = const {};
    Map<String, dynamic>? lastJson;
    final attempts =
        <({String uri, Map<String, dynamic> payload, String crypto})>[
          (uri: '/api/v1/artist/$artistId', payload: const {}, crypto: 'weapi'),
          (uri: '/api/v1/artist/$artistId', payload: const {}, crypto: 'eapi'),
          (uri: '/api/artist/head', payload: {'id': artistId}, crypto: 'weapi'),
        ];
    for (final attempt in attempts) {
      try {
        final json = await _request(
          attempt.uri,
          attempt.payload,
          crypto: attempt.crypto,
        );
        lastJson = json;
        final data = asJsonMap(json['data']);
        artist = asJsonMap(json['artist'] ?? data['artist']);
        if (jsonText(artist['name']).isNotEmpty) break;
      } on ApiException {
        // try next endpoint
      }
    }
    if (artist.isEmpty || jsonText(artist['name']).isEmpty) {
      throw ApiException(
        lastJson == null ? '获取歌手信息失败' : apiMessage(lastJson, '获取歌手信息失败'),
      );
    }
    return ArtistDetail(
      id: (jsonInt(artist['id']) > 0 ? jsonInt(artist['id']) : artistId)
          .toString(),
      name: jsonText(artist['name']),
      avatarUrl: jsonTextOrNull(
        normalizeUrl(
          artist['cover'] ??
              artist['picUrl'] ??
              artist['img1v1Url'] ??
              artist['avatar'],
        ),
      ),
      source: SongSource.netease,
      backgroundUrl: jsonTextOrNull(normalizeUrl(artist['background'])),
      songCount: jsonInt(artist['musicSize'] ?? artist['songCount']),
      albumCount: jsonInt(artist['albumSize'] ?? artist['albumCount']),
      mvCount: jsonInt(artist['mvSize'] ?? artist['mvCount']),
      description: jsonText(artist['briefDesc'] ?? artist['description']),
      alias: asJsonList(artist['alias'] ?? artist['aliases'])
          .map(jsonText)
          .where((item) => item.isNotEmpty)
          .toList(),
    );
  }

  /// 歌手热门歌曲（按顺序尝试，直到有结果）：
  /// 1) iOS 接口 `/api/artist/songs`（order=hot，自动翻页到 [limit]，单页最多 30；weapi → eapi）；
  /// 2) `/api/v1/artist/{id}` 的 `hotSongs`（约 50 首，按热度；2025 年起 1) 对未登录常返回空）；
  /// 3) 传入 [name] 时按歌手名分页搜索（iOS ArtistHomeSheet 兜底）。
  Future<List<Song>> artistSongs(
    int artistId, {
    int limit = 120,
    String? name,
  }) async {
    final targetCount = max(limit, 1);
    final pageSize = min(targetCount, 30);
    final songs = <Song>[];
    final seen = <String>{};

    for (final crypto in const ['weapi', 'eapi']) {
      var offset = 0;
      while (songs.length < targetCount) {
        final Map<String, dynamic> json;
        try {
          json = await _request('/api/artist/songs', {
            'id': artistId,
            'private_cloud': true,
            'work_type': 1,
            'order': 'hot',
            'offset': offset,
            'limit': pageSize,
          }, crypto: crypto);
        } on ApiException {
          break;
        }
        final list = asJsonMapList(json['songs']);
        if (list.isEmpty) break;
        var added = 0;
        for (final item in list) {
          final song = Song.fromNetease(item);
          if (song == null || !seen.add(song.identityKey)) continue;
          songs.add(song);
          added += 1;
          if (songs.length >= targetCount) break;
        }
        // 某些接口异常时会重复返回同一页，避免陷入无限请求。
        if (added == 0) break;
        offset += list.length;
        if (list.length < pageSize) break;
      }
      if (songs.isNotEmpty) return songs.take(targetCount).toList();
    }

    for (final crypto in const ['weapi', 'eapi']) {
      try {
        final json = await _request(
          '/api/v1/artist/$artistId',
          const {},
          crypto: crypto,
        );
        final data = asJsonMap(json['data']);
        for (final item in asJsonMapList(
          data['hotSongs'] ?? json['hotSongs'],
        )) {
          final song = Song.fromNetease(item);
          if (song == null || !seen.add(song.identityKey)) continue;
          songs.add(song);
          if (songs.length >= targetCount) break;
        }
        if (songs.isNotEmpty) return songs.take(targetCount).toList();
      } on ApiException {
        // try next crypto
      }
    }

    final keyword = cleanTitle(name ?? '');
    if (keyword.isEmpty) return const [];
    for (
      var offset = 0;
      offset < 300 && songs.length < targetCount;
      offset += 30
    ) {
      final List<Song> page;
      try {
        page = await searchSongs(keyword, limit: 30, offset: offset);
      } on ApiException {
        break;
      }
      if (page.isEmpty) break;
      for (final song in page) {
        if (seen.add(song.identityKey)) songs.add(song);
        if (songs.length >= targetCount) break;
      }
      if (page.length < 30) break;
    }
    return songs.take(targetCount).toList();
  }

  /// 歌手专辑：`/api/artist/albums`（weapi，iOS 接口）→ `/api/artist/albums/{id}`（eapi），均取 `hotAlbums`。
  Future<List<AlbumBrief>> artistAlbums(int artistId, {int limit = 50}) async {
    final attempts =
        <({String uri, Map<String, dynamic> payload, String crypto})>[
          (
            uri: '/api/artist/albums',
            payload: {'id': artistId, 'limit': max(limit, 1), 'offset': 0},
            crypto: 'weapi',
          ),
          (
            uri: '/api/artist/albums/$artistId',
            payload: {
              'id': artistId,
              'limit': max(limit, 1),
              'offset': 0,
              'total': true,
            },
            crypto: 'eapi',
          ),
        ];
    Map<String, dynamic>? lastJson;
    ApiException? lastError;
    for (final attempt in attempts) {
      try {
        final json = await _request(
          attempt.uri,
          attempt.payload,
          crypto: attempt.crypto,
        );
        lastJson = json;
        final albums = asJsonMapList(json['hotAlbums'])
            .map(AlbumBrief.fromNetease)
            .whereType<AlbumBrief>()
            .toList();
        if (albums.isNotEmpty) return albums.take(max(limit, 1)).toList();
      } on ApiException catch (error) {
        lastError = error;
      }
    }
    if (lastJson != null && jsonInt(lastJson['code'], 200) != 200) {
      throw ApiException(apiMessage(lastJson, '歌手专辑加载失败'));
    }
    if (lastJson == null && lastError != null) throw lastError;
    return const [];
  }

  /// 专辑详情（`album` + `songs`），包含简介 / 发行时间 / 公司。
  /// 依次尝试 `/api/v1/album/{id}`（eapi → weapi）与 iOS 的 `/api/album`（weapi，2025 年起多返回 404）。
  Future<AlbumDetail> albumDetail(int albumId) async {
    final attempts =
        <({String uri, Map<String, dynamic> payload, String crypto})>[
          (
            uri: '/api/v1/album/$albumId',
            payload: {'id': albumId, 'total': true},
            crypto: 'eapi',
          ),
          (
            uri: '/api/v1/album/$albumId',
            payload: {'id': albumId, 'total': true},
            crypto: 'weapi',
          ),
          (uri: '/api/album', payload: {'id': albumId}, crypto: 'weapi'),
        ];
    Map<String, dynamic>? lastJson;
    ApiException? lastError;
    for (final attempt in attempts) {
      try {
        final json = await _request(
          attempt.uri,
          attempt.payload,
          crypto: attempt.crypto,
        );
        lastJson = json;
        final album = asJsonMap(json['album']);
        final songs = asJsonMapList(json['songs'])
            .map(Song.fromNetease)
            .whereType<Song>()
            .toList();
        final name = jsonText(album['name']);
        if (name.isEmpty && songs.isEmpty) continue;
        final artist = asJsonMap(album['artist']);
        return AlbumDetail(
          id: (jsonInt(album['id']) > 0 ? jsonInt(album['id']) : albumId)
              .toString(),
          name: name,
          coverUrl: jsonTextOrNull(
            normalizeUrl(album['picUrl'] ?? album['blurPicUrl']),
          ),
          artistName: jsonText(artist['name']),
          artistId: jsonIntOrNull(artist['id'])?.toString(),
          publishTime: jsonIntOrNull(album['publishTime']),
          company: jsonText(album['company']),
          trackCount:
              jsonIntOrNull(album['size']) ??
              (songs.isEmpty ? null : songs.length),
          source: SongSource.netease,
          description: jsonText(album['description']),
          songs: songs,
        );
      } on ApiException catch (error) {
        lastError = error;
      }
    }
    throw lastJson == null
        ? (lastError ?? ApiException('专辑信息加载失败'))
        : ApiException(apiMessage(lastJson, '专辑信息加载失败'));
  }

  // MARK: - 收藏（红心；iOS NetEaseAPI.like + FavoritesStore）

  /// 红心 / 取消红心（iOS `like(id:liked:)`：依次尝试三种 payload，任一返回 code 200 即成功）。
  /// 失败不抛异常，返回 false 交给 LibraryStore 回滚本地收藏。
  Future<bool> like(int id, {required bool liked}) async {
    final time = DateTime.now().millisecondsSinceEpoch.toString();
    final payloads = <Map<String, dynamic>>[
      {'alg': 'itembased', 'trackId': id, 'like': liked, 'time': time},
      {'trackId': id, 'like': liked},
      {'songId': id, 'like': liked},
    ];
    for (final payload in payloads) {
      try {
        final json = await _request(
          '/api/song/like?t=${liked ? 'true' : 'false'}',
          payload,
          crypto: 'weapi',
        );
        if (jsonInt(json['code'], -1) == 200) return true;
      } catch (_) {
        // 尝试下一组 payload
      }
    }
    return false;
  }

  /// 当前登录用户「我喜欢的音乐」歌曲 id 列表（`/api/song/like/get`）。
  /// [uid] 缺省时通过 [account] 获取；未登录 / Cookie 失效抛出 [ApiException.unauthorized]。
  Future<List<int>> likedSongIds({int? uid}) async {
    _requireLogin();
    var resolvedUid = uid ?? 0;
    if (resolvedUid <= 0) {
      final profile = await account();
      if (profile == null || profile.userId.isEmpty) {
        throw ApiException.unauthorized('请先登录网易云');
      }
      resolvedUid = int.tryParse(profile.userId) ?? 0;
    }
    if (resolvedUid <= 0) throw ApiException.unauthorized('请先登录网易云');
    final json = await _request('/api/song/like/get', {
      'uid': resolvedUid,
    }, crypto: 'weapi');
    _raiseIfUnauthorized(json);
    final raw = json['ids'] ?? asJsonMap(json['data'])['ids'];
    final result = <int>[];
    final seen = <int>{};
    for (final value in asJsonList(raw)) {
      final id = jsonInt(value);
      if (id > 0 && seen.add(id)) result.add(id);
    }
    return result;
  }

  /// 按 id 批量取歌曲详情（`/api/v3/song/detail`），用于拉取云端红心缺少元数据的新歌曲。
  Future<List<Song>> songsDetail(List<int> ids) async {
    final unique = <int>[];
    final seen = <int>{};
    for (final id in ids) {
      if (id > 0 && seen.add(id)) unique.add(id);
    }
    if (unique.isEmpty) return const [];
    final result = <Song>[];
    for (var offset = 0; offset < unique.length; offset += 500) {
      final chunk = unique.sublist(offset, min(offset + 500, unique.length));
      final json = await _request('/api/v3/song/detail', {
        'c': jsonEncode([
          for (final id in chunk) {'id': id},
        ]),
        'ids': jsonEncode(chunk),
      }, crypto: 'weapi');
      result.addAll(
        asJsonMapList(json['songs']).map(Song.fromNetease).whereType<Song>(),
      );
    }
    return result;
  }

  // MARK: - 音乐库（云歌单；未登录抛出 ApiException.unauthorized）

  /// 当前登录用户的歌单列表（iOS AuthStore.loadLibrary）；[uid] 缺省时通过 [account] 获取。
  /// 结果含「我喜欢的音乐」（specialType == 5），UI 自行决定是否过滤。
  /// 返回 [PlaylistDetail]（含描述 / 标签 / 播放数等），可直接当 [Playlist] 使用。
  Future<List<PlaylistDetail>> userPlaylists({int? uid}) async {
    _requireLogin();
    final int resolvedUid;
    if (uid != null && uid > 0) {
      resolvedUid = uid;
    } else {
      final profile = await account();
      if (profile == null || profile.userId.isEmpty) {
        throw ApiException.unauthorized('请先登录网易云');
      }
      resolvedUid = int.tryParse(profile.userId) ?? 0;
    }
    if (resolvedUid <= 0) throw ApiException.unauthorized('请先登录网易云');
    final json = await _request('/api/user/playlist', {
      'uid': resolvedUid,
      'limit': 1000,
      'offset': 0,
      'includeVideo': true,
    }, crypto: 'weapi');
    _raiseIfUnauthorized(json);
    return asJsonMapList(json['playlist'])
        .map(PlaylistDetail.fromNetease)
        .whereType<PlaylistDetail>()
        .toList();
  }

  /// 歌单详情（描述 / 标签 / 播放数 / 收藏数 / 创建者 + 全部歌曲，一次请求）。
  Future<PlaylistDetail> playlistDetail(int id) async {
    final json = await _request('/api/v6/playlist/detail', {
      'id': id,
      'n': 100000,
      's': 8,
    }, crypto: 'eapi');
    final playlist = json['playlist'];
    final detail = PlaylistDetail.fromNetease(playlist);
    if (detail == null) {
      throw ApiException(apiMessage(json, '歌单信息加载失败'));
    }
    final songs = asJsonMapList(asJsonMap(playlist)['tracks'])
        .map(Song.fromNetease)
        .whereType<Song>()
        .toList();
    return detail.copyWith(songs: songs);
  }

  /// 创建歌单（iOS createPlaylist，`privacy` 为 true 时设为隐私歌单），返回新歌单 id。
  /// 未登录 / Cookie 失效时抛出 [ApiException.unauthorized]。
  Future<int> createPlaylist(String name, {bool privacy = false}) async {
    _requireLogin();
    final json = await _request('/api/playlist/create', {
      'name': name,
      'privacy': privacy ? 10 : 0,
    }, crypto: 'weapi');
    _raiseIfUnauthorized(json);
    final id = jsonInt(json['id'] ?? json['playlistId']);
    if (id <= 0) {
      throw ApiException(apiMessage(json, '创建歌单失败'));
    }
    return id;
  }

  /// 删除歌单（iOS deletePlaylist，`/api/playlist/remove`）。
  Future<bool> deletePlaylist(int id) async {
    _requireLogin();
    final json = await _request('/api/playlist/remove', {
      'ids': '[$id]',
    }, crypto: 'weapi');
    _raiseIfUnauthorized(json);
    return jsonInt(json['code']) == 200;
  }

  /// 加入/移出歌单曲目（iOS addToPlaylist / removeFromPlaylist 的底层）。
  Future<bool> manipulatePlaylistTracks(
    int playlistId,
    List<int> songIds, {
    required bool add,
  }) async {
    _requireLogin();
    final json = await _request('/api/playlist/manipulate/tracks', {
      'op': add ? 'add' : 'del',
      'pid': playlistId,
      'tracks': '[${songIds.join(',')}]',
    }, crypto: 'weapi');
    _raiseIfUnauthorized(json);
    return jsonInt(json['code']) == 200;
  }

  void _requireLogin() {
    if (!isLoggedIn) throw ApiException.unauthorized('请先登录网易云');
  }

  /// 网易云接口 HTTP 200 但 code != 200 时转为异常（301 未登录 → unauthorized）。
  void _raiseIfUnauthorized(Map<String, dynamic> json) {
    final code = jsonInt(json['code'], 200);
    if (code == 301 || code == 302 || code == 401) {
      throw ApiException.unauthorized('请先登录网易云');
    }
  }
}
