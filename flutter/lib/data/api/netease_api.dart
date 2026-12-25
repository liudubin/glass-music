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
}
