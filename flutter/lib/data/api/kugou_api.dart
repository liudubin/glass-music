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
  KugouMusicApi({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 30),
            ),
          ),
      _guid = _newGuid();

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

  // gateway.kugou.com 签名（iOS gatewayRequest / cloudlistRequest 用的 3116 profile）。
  static const String _androidSignKey = 'LnT6xpN3khm36zse0QzvmgTZ3waWdRSA';
  static const String _upstreamAppId = '1005';
  static const String _upstreamClientVersion = '20489';
  static const String _upstreamSignSalt = 'OIlwieks28dk2k092lksi2UIkp';
  static const String _commentCode = 'fc4be23b4e972707f36b8a828a93ba8a';
  static const String _commentPageUrl =
      'http://m.comment.service.kugou.com/index.php';

  // 登录网关（扫码 / 电脑版网页登录；iOS KugouMusicAPI qrKey / pollQR / webUserInfo）。
  static const String _loginBase = 'https://login-user.kugou.com';
  static const String _webSignKey = 'NVPh5oo715z5DIWAeQlhMDsWXXQV4hwt';
  static const String _qrAppId = '1001';
  static const String _qrSrcAppId = '2919';

  final Dio _dio;
  final Map<String, String> _auth = {};
  String _guid;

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

  /// 补齐设备标识（iOS `KugouMusicAuth.ensureDevice`）：GUID / MID / MAC / DEV。
  /// 扫码登录前调用，登录成功后随账号凭证一起保存。
  void prepareDevice() {
    _auth['KUGOU_API_GUID'] ??= _guid;
    _auth['KUGOU_API_MID'] ??= _mid;
    _auth['KUGOU_API_MAC'] ??= _randomDeviceString(12);
    _auth['KUGOU_API_DEV'] ??= _randomDeviceString(16);
  }

  static String _randomDeviceString(int length) {
    const chars = '1234567890ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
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

  // MARK: - 登录（酷狗扫码 / 电脑版网页；iOS qrKey / pollQR / webUserInfo）

  Future<Map<String, dynamic>> _loginGatewayRequest(
    String path, {
    Map<String, String> params = const {},
    Map<String, String> headers = const {},
  }) async {
    final finalParams = {..._baseParams(), ...params};
    final keys = finalParams.keys.toList()..sort();
    final body = keys.map((key) => '$key=${finalParams[key] ?? ''}').join();
    finalParams['signature'] = _md5('$_webSignKey$body$_webSignKey');
    Response<dynamic> response;
    try {
      response = await _dio.get<dynamic>(
        '$_loginBase$path',
        queryParameters: finalParams,
        options: Options(
          headers: {
            'User-Agent': _androidUa,
            'kg-rc': '1',
            'kg-thash': '5d816a0',
            'kg-rec': '1',
            'kg-rf': 'B9EDA08A64250DEFFBCADDEE00F8F25F',
            'dfid': dfid,
            'mid': _mid,
            'clienttime': finalParams['clienttime'] ?? '',
            if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
            ...headers,
          },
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

  /// 酷狗扫码登录二维码（iOS `qrKey()`：`/v2/qrcode`）。
  Future<KugouQrLogin> qrKey() async {
    prepareDevice();
    final qrcodeText =
        'https://h5.kugou.com/apps/loginQRCode/html/index.html?appid=$_appId&';
    final json = await _loginGatewayRequest(
      '/v2/qrcode',
      params: {
        'appid': _qrAppId,
        'type': '1',
        'plat': '4',
        'qrcode_txt': qrcodeText,
        'srcappid': _qrSrcAppId,
      },
      headers: {'User-Agent': _browserUa, 'x-router': 'login-user.kugou.com'},
    );
    final key = _deepLoginString(json, const ['qrcode', 'key']);
    if (key.isEmpty) throw ApiException('酷狗二维码生成失败');
    return KugouQrLogin(
      key: key,
      url:
          'https://h5.kugou.com/apps/loginQRCode/html/index.html'
          '?qrcode=${Uri.encodeComponent(key)}',
    );
  }

  /// 轮询酷狗扫码状态（iOS `pollQR(key:)`：`/v2/get_userinfo_qrcode`）。
  /// 成功时返回 token / userid / 昵称 / 头像 / 会员信息，由账号仓库保存；
  /// 这里不直接写登录态，保持 API 无副作用（iOS 在 pollQR 内 saveLogin）。
  Future<KugouQrPoll> pollQr(String key) async {
    final json = await _loginGatewayRequest(
      '/v2/get_userinfo_qrcode',
      params: {
        'plat': '4',
        'appid': _appId,
        'srcappid': _qrSrcAppId,
        'qrcode': key,
      },
      headers: {'User-Agent': _browserUa, 'x-router': 'login-user.kugou.com'},
    );
    return parseQrPoll(json);
  }

  /// 解析扫码轮询响应（iOS `pollQR` 的 deepString / deepInt 取值顺序）。
  static KugouQrPoll parseQrPoll(Map<String, dynamic> json) {
    final status = _deepInt(json, const ['status']);
    final token = _deepLoginString(json, const [
      'token',
      'user_token',
      'access_token',
      'key',
    ]);
    final userId = _deepLoginString(json, const [
      'userid',
      'user_id',
      'uid',
      'kugooid',
      'kugouid',
    ]).replaceAll(RegExp(r'\D'), '');
    if (token.isEmpty || userId.isEmpty) {
      if (status == 2) {
        return const KugouQrPoll(status: KugouQrStatus.scanned);
      }
      if (status == 3) {
        return const KugouQrPoll(status: KugouQrStatus.expired);
      }
      return const KugouQrPoll(status: KugouQrStatus.waiting);
    }
    final nickname = _deepLoginString(json, const [
      'nickname',
      'nick',
      'username',
      'user_name',
      'uname',
    ]);
    final avatar = _deepLoginString(json, const [
      'avatar',
      'pic',
      'img',
      'headpic',
      'user_pic',
      'userpic',
    ]);
    final vip = _deepInt(json, const [
      'vip_type',
      'vipType',
      'viptype',
      'isvip',
      'is_vip',
      'vip',
    ]);
    return KugouQrPoll(
      status: KugouQrStatus.success,
      userId: userId,
      token: token,
      nickname: nickname,
      avatar: avatar,
      vipType: vip,
    );
  }

  /// 电脑版网页登录：用网页 Cookie 里的 token 解析账号信息（iOS `webUserInfo`）。
  /// 先走登录网关 `/v2/get_userinfo`，失败时退回 Cookie 自带的 userid。
  Future<KugouWebUserInfo?> webUserInfo({
    required String token,
    String key = '',
    required Map<String, String> cookies,
  }) async {
    final cookieUser = const [
      'userid',
      'user_id',
      'kg_userid',
      'KUGOU_USERID',
    ].map((name) => cookies[name] ?? '').join().replaceAll(RegExp(r'\D'), '');
    var cookieNick = '';
    for (final name in const ['nick', 'kg_nick', 'nickname', 'uname']) {
      final value = cookies[name] ?? '';
      if (value.isNotEmpty) {
        cookieNick = value;
        break;
      }
    }
    try {
      final json = await _loginGatewayRequest(
        '/v2/get_userinfo',
        params: {
          'appid': _appId,
          'srcappid': _qrSrcAppId,
          'plat': '4',
          'token': token,
          'key': key,
        },
        headers: {'User-Agent': _browserUa, 'x-router': 'login-user.kugou.com'},
      );
      final userId = _deepLoginString(json, const [
        'userid',
        'user_id',
        'uid',
        'kugooid',
        'kugouid',
      ]).replaceAll(RegExp(r'\D'), '');
      if (userId.isNotEmpty) {
        final nick = _deepLoginString(json, const [
          'nickname',
          'nick',
          'username',
          'user_name',
          'uname',
        ]);
        final avatar = _deepLoginString(json, const [
          'avatar',
          'pic',
          'img',
          'headpic',
          'user_pic',
          'userpic',
        ]);
        final vip = _deepInt(json, const [
          'vip_type',
          'vipType',
          'viptype',
          'isvip',
          'is_vip',
          'vip',
        ]);
        return KugouWebUserInfo(
          userId: userId,
          nickname: nick.isEmpty ? cookieNick : nick,
          avatar: avatar,
          vipType: vip,
        );
      }
    } catch (_) {
      // 退回 Cookie 自带 userid
    }
    if (cookieUser.isEmpty) return null;
    return KugouWebUserInfo(
      userId: cookieUser,
      nickname: cookieNick,
      avatar: '',
      vipType: 0,
    );
  }

  /// 大小写不敏感的深度取值（iOS `deepString` / `deepValue`），数字会转字符串。
  static String _deepLoginString(dynamic value, List<String> names) {
    final wanted = {for (final name in names) name.toLowerCase()};
    String? found;
    void walk(dynamic node) {
      if (found != null) return;
      if (node is Map) {
        for (final entry in node.entries) {
          if (!wanted.contains(entry.key.toString().toLowerCase())) continue;
          final child = entry.value;
          if (child is List) {
            for (final item in child) {
              if (item is String || item is num) {
                final text = jsonText(item);
                if (text.isNotEmpty) {
                  found = text;
                  return;
                }
              }
            }
          } else if (child is String || child is num) {
            final text = jsonText(child);
            if (text.isNotEmpty) {
              found = text;
              return;
            }
          }
        }
        for (final child in node.values) {
          walk(child);
          if (found != null) return;
        }
      } else if (node is List) {
        for (final child in node) {
          walk(child);
          if (found != null) return;
        }
      }
    }

    walk(value);
    return found ?? '';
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

  // MARK: - gateway 签名请求（iOS gatewayRequest：3116 profile + androidSignature）

  Map<String, String> _baseParams() {
    final params = <String, String>{
      'dfid': dfid,
      'mid': _mid,
      'uuid': '-',
      'appid': _appId,
      'clientver': _clientVersion,
      'clienttime': '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
    };
    if (isLoggedIn) {
      params['token'] = token;
      params['userid'] = userId;
    }
    return params;
  }

  /// `md5(key + "k=v"按 key 排序拼接 + body + key)`。
  String _signed(
    Map<String, String> params,
    String data, {
    String key = _androidSignKey,
  }) {
    final keys = params.keys.toList()..sort();
    final body = keys.map((k) => '$k=${params[k] ?? ''}').join();
    return _md5('$key$body$data$key');
  }

  /// gateway 请求：query 带签名参数，可选 JSON body（参与签名），统一 kg-* 头与 Cookie。
  Future<Map<String, dynamic>> _gatewayRequest(
    String path, {
    String method = 'GET',
    Map<String, String> params = const {},
    Map<String, dynamic>? body,
    Map<String, String> router = const {},
    Map<String, String> headers = const {},
    Duration? timeout,
  }) async {
    final finalParams = {..._baseParams(), ...params};
    final bodyText = body == null ? '' : jsonEncode(body);
    finalParams['signature'] = _signed(finalParams, bodyText);
    Response<dynamic> response;
    try {
      response = await _dio.request<dynamic>(
        '$_gateway$path',
        queryParameters: finalParams,
        data: bodyText.isEmpty ? null : bodyText,
        options: Options(
          method: method,
          headers: {
            'User-Agent': _androidUa,
            'kg-rc': '1',
            'kg-thash': '5d816a0',
            'kg-rec': '1',
            'kg-rf': 'B9EDA08A64250DEFFBCADDEE00F8F25F',
            'dfid': dfid,
            'mid': _mid,
            'clienttime': finalParams['clienttime'] ?? '',
            if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
            if (bodyText.isNotEmpty) 'Content-Type': 'application/json',
            ...router,
            ...headers,
          },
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
    final json = _decoded(text);
    if (json == null) throw apiErrorFromDecode(text);
    return json;
  }

  /// 旧版 openapi（upstream 1005 profile，POST JSON，iOS legacyArtistSongs）。
  Future<Map<String, dynamic>> _upstreamPost(
    String path, {
    required String baseUrl,
    required Map<String, dynamic> data,
    Map<String, String> headers = const {},
  }) async {
    final clientTime = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final params = <String, String>{
      'dfid': dfid,
      'mid': _mid,
      'uuid': '-',
      'appid': _upstreamAppId,
      'clientver': _upstreamClientVersion,
      'clienttime': '$clientTime',
      if (isLoggedIn) 'token': token,
      if (isLoggedIn) 'userid': userId,
    };
    final body = <String, dynamic>{
      'appid': _upstreamAppId,
      'clientver': _upstreamClientVersion,
      'mid': _mid,
      'clienttime': clientTime,
      'key': _md5(
        '$_upstreamAppId$_upstreamSignSalt$_upstreamClientVersion$clientTime',
      ),
      ...data,
    };
    if (userId.isNotEmpty) {
      body['userid'] = int.tryParse(userId) ?? 0;
      body['kguid'] = int.tryParse(userId) ?? 0;
    }
    if (token.isNotEmpty) body['token'] = token;
    final bodyText = jsonEncode(body);
    params['signature'] = _signed(params, bodyText, key: _upstreamSignSalt);
    Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        '$baseUrl$path',
        queryParameters: params,
        data: bodyText,
        options: Options(
          headers: {
            'User-Agent': _androidUa,
            'kg-rc': '1',
            'kg-thash': '5d816a0',
            'kg-rec': '1',
            'kg-rf': 'B9EDA08A64250DEFFBCADDEE00F8F25F',
            'dfid': dfid,
            'mid': _mid,
            'clienttime': '$clientTime',
            'Content-Type': 'application/json',
            if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
            ...headers,
          },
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

  // MARK: - 评论（iOS comments：新版 mcomment 网关 → 旧版 commentsv2/getCommentWithLike）

  void _requireLogin() {
    if (!isLoggedIn) throw ApiException.unauthorized('请先登录酷狗音乐');
  }

  /// 评论分页：[offset] 按页换算（page = offset ~/ limit + 1），单页上限 30。
  ///
  /// 新版网关 `mcomment/v1/cmtlist` 的 `mixsongid` 用 [Song.kugouAlbumAudioId]（与 iOS 一致）；
  /// 旧版接口的 `childrenid` 必须用 [Song.kugouAudioId]（audio_id），两者不是同一 id 空间。
  /// 热评标记：第一页（page == 1）全部标记为热评（与 iOS 一致）。
  Future<SongCommentPage> commentPage(
    Song song, {
    int limit = 20,
    int offset = 0,
  }) async {
    final pageSize = min(max(limit, 1), 30);
    final page = max(offset, 0) ~/ max(limit, 1) + 1;
    final mixSongId = (song.kugouAlbumAudioId ?? '').trim();
    final audioId = (song.kugouAudioId ?? '').trim();
    var total = 0;
    List<SongComment> comments = const [];
    var responded = false;
    ApiException? lastError;

    if (mixSongId.isNotEmpty) {
      try {
        final json = await _gatewayRequest(
          '/mcomment/v1/cmtlist',
          method: 'POST',
          body: const {},
          router: const {'x-router': 'mcomment.service.kugou.com'},
          params: {
            'mixsongid': mixSongId,
            'need_show_image': '1',
            'p': '$page',
            'pagesize': '$pageSize',
            'show_classify': '1',
            'show_hotword_list': '1',
            'extdata': '0',
            'code': _commentCode,
          },
          timeout: const Duration(seconds: 10),
        );
        responded = true;
        comments = _parseCommentRows(json);
        total = _deepInt(json, const [
          'total',
          'commenttotal',
          'comment_total',
          'count',
        ]);
      } on ApiException catch (error) {
        lastError = error;
      }
    }

    if (comments.isEmpty) {
      final candidates = <String>[
        if (audioId.isNotEmpty) audioId,
        if (mixSongId.isNotEmpty) mixSongId,
      ];
      for (final id in candidates) {
        try {
          final json = await _getJson(
            _commentPageUrl,
            query: {
              'r': 'commentsv2/getCommentWithLike',
              'childrenid': id,
              'code': _commentCode,
              'extdata': '0',
              'p': '$page',
              'pagesize': '$pageSize',
            },
          );
          responded = true;
          final rows = _parseCommentRows(json);
          final count = _deepInt(json, const [
            'count',
            'total',
            'commenttotal',
          ]);
          if (rows.isNotEmpty) {
            comments = rows;
            total = count;
            break;
          }
          if (count > 0 && total == 0) total = count;
        } on ApiException catch (error) {
          lastError = error;
        }
      }
    }

    if (!responded) {
      if (mixSongId.isEmpty && audioId.isEmpty) {
        throw ApiException('酷狗评论缺少歌曲 ID');
      }
      throw lastError ?? ApiException('酷狗评论加载失败');
    }
    final hot = page == 1 ? comments : const <SongComment>[];
    final normal = page == 1 ? const <SongComment>[] : comments;
    return SongCommentPage(
      total: total,
      hot: hot,
      comments: normal,
      hasMore: total <= 0 || offset + comments.length < total,
    );
  }

  /// 歌曲评论平铺列表：第一页全部为热评标记（iOS 行为），之后页为普通评论。
  Future<List<SongComment>> comments(
    Song song, {
    int limit = 20,
    int offset = 0,
  }) async {
    final page = await commentPage(song, limit: limit, offset: offset);
    return page.all;
  }

  List<SongComment> _parseCommentRows(Map<String, dynamic> json) {
    dynamic rows = json['list'] ?? json['commentlist'] ?? json['comments'];
    if (rows is! List) {
      final hot =
          json['hot_comment'] ??
          json['hot_comments'] ??
          json['hot_comment_list'];
      if (hot is List) rows = hot;
    }
    if (rows is! List) {
      rows = _deepArrays(json, const [
        'commentlist',
        'comments',
        'hot_comment',
        'hot_comments',
      ]);
    }
    final seen = <String>{};
    final result = <SongComment>[];
    for (final row in asJsonMapList(rows)) {
      final comment = SongComment.fromKugou(row, isHot: true);
      if (comment.content.isEmpty || !seen.add(comment.id)) continue;
      result.add(comment);
    }
    return result;
  }

  static int _deepInt(dynamic value, List<String> names) {
    var found = 0;
    void walk(dynamic node) {
      if (node is Map) {
        for (final entry in node.entries) {
          final key = entry.key.toString().toLowerCase();
          if (names.contains(key) &&
              entry.value is! List &&
              entry.value is! Map) {
            final parsed = jsonInt(entry.value);
            if (parsed > found) found = parsed;
          }
          walk(entry.value);
        }
      } else if (node is List) {
        for (final child in node) {
          walk(child);
        }
      }
    }

    walk(value);
    return found;
  }

  // MARK: - 歌手 / 专辑

  /// 搜索歌手（gateway `/v1/search/author`，保留 author_id）；失败时用歌曲搜索结果聚合歌手名。
  Future<List<ArtistBrief>> searchArtists(
    String keyword, {
    int limit = 40,
  }) async {
    final result = <ArtistBrief>[];
    final seen = <String>{};
    try {
      final pageSize = min(max(limit, 1), 30);
      final pageCount = max(
        1,
        min(10, (max(limit, 1) + pageSize - 1) ~/ pageSize),
      );
      for (var page = 1; page <= pageCount; page++) {
        final json = await _gatewayRequest(
          '/v1/search/author',
          params: {
            'albumhide': '0',
            'iscorrection': '1',
            'keyword': keyword,
            'nocollect': '0',
            'page': '$page',
            'pagesize': '$pageSize',
            'platform': 'AndroidFilter',
          },
          router: const {'x-router': 'complexsearch.kugou.com'},
        );
        final rows = _deepArrays(json, const [
          'lists',
          'info',
          'authors',
          'artists',
          'author',
          'list',
          'data',
        ]);
        if (rows.isEmpty) break;
        for (final item in rows) {
          final id = jsonText(
            item['author_id'] ??
                item['authorid'] ??
                item['singerid'] ??
                item['singer_id'] ??
                item['AuthorId'],
          );
          final name = cleanTitle(
            jsonText(
              item['author_name'] ??
                  item['authorname'] ??
                  item['singername'] ??
                  item['name'] ??
                  item['AuthorName'],
            ),
          );
          if (id.isEmpty || name.isEmpty || !seen.add(id)) continue;
          final cover = normalizeUrl(
            jsonText(
              item['avatar'] ??
                  item['pic'] ??
                  item['imgurl'] ??
                  item['img_url'] ??
                  item['author_pic'] ??
                  item['Avatar'],
            ).replaceAll('{size}', '400'),
          );
          result.add(
            ArtistBrief(
              id: id,
              name: name,
              avatarUrl: cover.isEmpty ? null : cover,
              source: SongSource.kugou,
            ),
          );
          if (result.length >= limit) return result;
        }
        if (rows.length < pageSize) break;
      }
      if (result.isNotEmpty) return result;
    } catch (_) {
      // fall back to song search
    }
    try {
      final songs = await searchSongs(keyword, limit: limit);
      for (final song in songs) {
        for (final part in song.artists.split(RegExp(r'\s*[/／]\s*'))) {
          final name = part.trim();
          if (name.isEmpty || !seen.add('name:$name')) continue;
          result.add(
            ArtistBrief(
              id: name,
              name: name,
              avatarUrl: song.coverUrl,
              source: SongSource.kugou,
            ),
          );
          if (result.length >= limit) return result;
        }
      }
    } catch (_) {
      // ignore
    }
    return result;
  }

  /// 专辑搜索：酷狗没有独立专辑搜索接口（与 iOS 一致），用歌曲搜索结果的专辑名 + 歌手去重。
  Future<List<AlbumBrief>> searchAlbums(
    String keyword, {
    int limit = 40,
  }) async {
    if (cleanTitle(keyword).isEmpty) return const [];
    final songs = await searchSongs(keyword, limit: min(limit * 2, 100));
    final result = <AlbumBrief>[];
    final seen = <String>{};
    for (final song in songs) {
      final album = cleanTitle(song.album);
      if (album.isEmpty) continue;
      final key = '$album|${song.artists}';
      if (!seen.add(key)) continue;
      result.add(
        AlbumBrief(
          id: key,
          name: album,
          coverUrl: song.coverUrl,
          artistName: song.artists,
          source: SongSource.kugou,
        ),
      );
      if (result.length >= limit) break;
    }
    return result;
  }

  /// 歌手详情。[singerId] 来自 [Song.kugouSingerId] 或 [searchArtists]；传入 [name] 时优先用
  /// 作者搜索结果（含歌曲数 / 专辑数 / MV 数 / 粉丝数 / 头像），否则从作者歌曲接口拼出头像素材。
  /// 酷狗没有可用的歌手简介接口，`description` 为空。
  Future<ArtistDetail> artistInfo(String singerId, {String? name}) async {
    if (singerId.isEmpty) throw ApiException('缺少酷狗歌手信息');
    final keyword = cleanTitle(name ?? '');
    if (keyword.isNotEmpty && int.tryParse(singerId) != null) {
      try {
        final json = await _gatewayRequest(
          '/v1/search/author',
          params: {
            'albumhide': '0',
            'iscorrection': '1',
            'keyword': keyword,
            'nocollect': '0',
            'page': '1',
            'pagesize': '10',
            'platform': 'AndroidFilter',
          },
          router: const {'x-router': 'complexsearch.kugou.com'},
        );
        for (final item in _deepArrays(json, const [
          'lists',
          'info',
          'authors',
          'artists',
          'list',
          'data',
        ])) {
          final id = jsonText(
            item['author_id'] ??
                item['authorid'] ??
                item['singerid'] ??
                item['AuthorId'],
          );
          if (id != singerId) continue;
          final cover = jsonText(
            item['avatar'] ?? item['pic'] ?? item['imgurl'] ?? item['Avatar'],
          ).replaceAll('{size}', '400');
          return ArtistDetail(
            id: singerId,
            name: cleanTitle(
              jsonText(
                item['author_name'] ?? item['authorname'] ?? item['AuthorName'],
              ),
            ),
            avatarUrl: jsonTextOrNull(normalizeUrl(cover)),
            source: SongSource.kugou,
            backgroundUrl: jsonTextOrNull(
              normalizeUrl(
                jsonText(item['FirstFrameImage']).replaceAll('{size}', '800'),
              ),
            ),
            songCount: jsonInt(item['AudioCount'] ?? item['audio_count']),
            albumCount: jsonInt(item['AlbumCount'] ?? item['album_count']),
            mvCount: jsonInt(item['VideoCount'] ?? item['video_count']),
          );
        }
      } catch (_) {
        // fall through
      }
    }
    var albumCount = 0;
    String? avatar;
    var resolvedName = cleanTitle(name ?? '');
    var songCount = 0;
    try {
      final json = await _authorSongsJson(singerId, page: 1, limit: 30);
      final data = asJsonMap(json['data']);
      songCount = jsonInt(
        data['total'] ?? asJsonMap(json['extra'])['page_total'],
      );
      for (final song in _deepArrays(json, const [
        'songs',
        'songlist',
        'list',
        'info',
        'audio',
      ])) {
        final base = asJsonMap(
          asJsonMapList(song['authors']).isEmpty
              ? null
              : asJsonMapList(song['authors']).first['base'],
        );
        avatar ??= jsonTextOrNull(
          normalizeUrl(jsonText(base['avatar']).replaceAll('{size}', '400')),
        );
        if (resolvedName.isEmpty) {
          resolvedName = cleanTitle(
            jsonText(song['author_name'] ?? base['author_name']),
          );
        }
        if (avatar != null && resolvedName.isNotEmpty) break;
      }
    } catch (_) {
      // ignore
    }
    try {
      final albums = await _singerAlbumsJson(singerId, page: 1, limit: 1);
      albumCount = jsonInt(asJsonMap(albums['data'])['total']);
    } catch (_) {
      // ignore
    }
    if (resolvedName.isEmpty) {
      throw ApiException('获取酷狗歌手信息失败');
    }
    return ArtistDetail(
      id: singerId,
      name: resolvedName,
      avatarUrl: avatar,
      source: SongSource.kugou,
      songCount: songCount,
      albumCount: albumCount,
    );
  }

  /// 歌手歌曲（按热度）：gateway `/openapi/kmr/v2/audio_group/author` → 移动端 `singer/song` →
  /// 旧版 openapi（upstream 1005 profile）。每页最多 100 首（iOS artistSongs）。
  Future<List<Song>> artistSongs(
    String singerId, {
    int page = 1,
    int limit = 100,
  }) async {
    if (singerId.isEmpty) return const [];
    final target = min(max(limit, 1), 100);
    final songs = <Song>[];
    final seen = <String>{};

    Future<void> addAll(Iterable<Song?> parsed) async {
      for (final song in parsed) {
        if (song != null && seen.add(song.identityKey)) songs.add(song);
      }
    }

    try {
      final json = await _authorSongsJson(singerId, page: page, limit: target);
      await addAll(
        _deepArrays(json, const [
          'songs',
          'songlist',
          'list',
          'info',
          'audio',
          'data',
        ]).map(_completeTrack).map(Song.fromKugou),
      );
    } catch (_) {
      // try next endpoint
    }
    if (songs.length < target) {
      try {
        final json = await _getJson(
          'https://mobilecdn.kugou.com/api/v3/singer/song',
          query: {
            'format': 'json',
            'singerid': singerId,
            'page': '$page',
            'pagesize': '$target',
            'sorttype': '2',
            'sort': '1',
            'with_res_tag': '1',
            'identity': '3',
            'plat': '0',
            'area_code': '1',
            'version': '9108',
          },
        );
        await addAll(
          _deepArrays(json, const [
            'info',
            'songs',
            'songlist',
            'list',
            'data',
          ]).map(_completeTrack).map(Song.fromKugou),
        );
      } catch (_) {
        // try next endpoint
      }
    }
    if (songs.length < target) {
      try {
        final json = await _upstreamPost(
          '/kmr/v1/audio_group/author',
          baseUrl: 'https://openapi.kugou.com',
          headers: const {'x-router': 'openapi.kugou.com', 'kg-tid': '220'},
          data: {
            'author_id': singerId,
            'pagesize': target,
            'page': max(page, 1),
            'sort': 1,
            'area_code': 'all',
          },
        );
        await addAll(
          _deepArrays(json, const [
            'songs',
            'songlist',
            'list',
            'info',
            'audio',
            'data',
          ]).map(_completeTrack).map(Song.fromKugou),
        );
      } catch (_) {
        // give up
      }
    }
    return songs.take(target).toList();
  }

  Future<Map<String, dynamic>> _authorSongsJson(
    String singerId, {
    required int page,
    required int limit,
  }) {
    return _gatewayRequest(
      '/openapi/kmr/v2/audio_group/author',
      params: {
        'author_id': singerId,
        'area_code': 'all',
        'sort': '1',
        'page': '$page',
        'pagesize': '$limit',
        'replace_api_version': '1',
        'mvdata_need': '1',
        'show_audio_honor': '1',
        'show_audio_tag': '1',
        'replace_need': '1',
      },
      headers: const {'kg-tid': '36'},
    );
  }

  /// 歌手专辑（gateway `/api/v3/singer/album`，移动端接口）；失败时用歌手歌曲聚合专辑。
  Future<List<AlbumBrief>> artistAlbums(
    String singerId, {
    String? name,
    int limit = 50,
  }) async {
    if (singerId.isEmpty) return const [];
    final result = <AlbumBrief>[];
    final seen = <String>{};
    try {
      final json = await _singerAlbumsJson(
        singerId,
        page: 1,
        limit: min(max(limit, 1), 100),
      );
      for (final item in _deepArrays(json, const [
        'info',
        'list',
        'albums',
        'data',
      ])) {
        final albumId = jsonText(
          item['albumid'] ?? item['album_id'] ?? item['AlbumID'],
        );
        final albumName = cleanTitle(
          jsonText(item['albumname'] ?? item['album_name'] ?? item['name']),
        );
        if (albumId.isEmpty || albumName.isEmpty || !seen.add(albumId)) {
          continue;
        }
        final cover = normalizeUrl(
          jsonText(
            item['imgurl'] ??
                item['pic'] ??
                item['cover'] ??
                item['sizable_cover'] ??
                item['album_sizable_cover'],
          ).replaceAll('{size}', '400'),
        );
        result.add(
          AlbumBrief(
            id: albumId,
            name: albumName,
            coverUrl: cover.isEmpty ? null : cover,
            artistName: cleanTitle(
              jsonText(item['singername'] ?? item['singer_name']),
            ),
            artistId: jsonTextOrNull(item['singerid'] ?? item['singer_id']),
            publishTime: jsonTimeMs(
              item['publishtime'] ?? item['publish_time'] ?? item['publisTime'],
            ),
            trackCount: jsonIntOrNull(item['songcount'] ?? item['song_count']),
            source: SongSource.kugou,
          ),
        );
        if (result.length >= limit) break;
      }
      if (result.isNotEmpty) return result;
    } catch (_) {
      // fall back to aggregation
    }
    final songs = await artistSongs(singerId, limit: 100);
    for (final song in songs) {
      final albumId = (song.kugouAlbumId ?? '').trim();
      final key = albumId.isEmpty ? '${song.album}|${song.artists}' : albumId;
      if (song.album.isEmpty || !seen.add(key)) continue;
      result.add(
        AlbumBrief(
          id: albumId.isEmpty ? 'kugou-name-${song.album}' : albumId,
          name: song.album,
          coverUrl: song.coverUrl,
          artistName: song.artists,
          artistId: song.kugouSingerId,
          trackCount: null,
          source: SongSource.kugou,
        ),
      );
    }
    return result.take(limit).toList();
  }

  Future<Map<String, dynamic>> _singerAlbumsJson(
    String singerId, {
    required int page,
    required int limit,
  }) {
    return _gatewayRequest(
      '/api/v3/singer/album',
      params: {
        'singerid': singerId,
        'page': '$page',
        'pagesize': '$limit',
        'with_res_tag': '1',
        'plat': '0',
        'version': '9108',
      },
      router: const {'x-router': 'mobilecdn.kugou.com'},
    );
  }

  /// 专辑详情：gateway `/api/v3/album/info` + `/api/v3/album/song`（自动翻页，最多 300 首）。
  /// [albumId] 来自 [Song.kugouAlbumId] / [artistAlbums]；为 `kugou-name-…` 兜底 id 时按专辑名搜索过滤。
  Future<AlbumDetail> albumDetail(
    String albumId, {
    String? name,
    String? artistName,
  }) async {
    final numericId = int.tryParse(albumId.trim());
    if (numericId != null && numericId > 0) {
      Map<String, dynamic>? info;
      try {
        final json = await _gatewayRequest(
          '/api/v3/album/info',
          params: {
            'albumid': '$numericId',
            'with_res_tag': '1',
            'plat': '0',
            'version': '9108',
          },
          router: const {'x-router': 'mobilecdn.kugou.com'},
        );
        info = asJsonMap(json['data']);
      } catch (_) {
        // songs below still give us a usable album
      }
      final songs = <Song>[];
      final seen = <String>{};
      var page = 1;
      while (songs.length < 300 && page <= 3) {
        Map<String, dynamic> json;
        try {
          json = await _gatewayRequest(
            '/api/v3/album/song',
            params: {
              'albumid': '$numericId',
              'page': '$page',
              'pagesize': '100',
              'with_res_tag': '1',
              'plat': '0',
              'version': '9108',
            },
            router: const {'x-router': 'mobilecdn.kugou.com'},
          );
        } on ApiException {
          break;
        }
        final data = asJsonMap(json['data']);
        final rows = asJsonMapList(data['info']);
        if (rows.isEmpty) break;
        var added = 0;
        for (final row in rows) {
          final song = Song.fromKugou(_albumTrack(row, info));
          if (song == null || !seen.add(song.identityKey)) continue;
          songs.add(song);
          added += 1;
        }
        if (added == 0 || rows.length < 100) break;
        page += 1;
      }
      final albumName = cleanTitle(jsonText(info?['albumname'] ?? name ?? ''));
      if (albumName.isNotEmpty || songs.isNotEmpty) {
        final first = songs.isEmpty ? null : songs.first;
        final cover = normalizeUrl(
          jsonText(info?['imgurl'] ?? info?['pic'] ?? info?['sizable_cover'])
              .replaceAll('{size}', '400'),
        );
        return AlbumDetail(
          id: '$numericId',
          name: albumName.isNotEmpty ? albumName : (first?.album ?? ''),
          coverUrl: cover.isNotEmpty ? cover : first?.coverUrl,
          artistName: cleanTitle(
            jsonText(info?['singername'] ?? artistName ?? first?.artists ?? ''),
          ),
          artistId: jsonTextOrNull(info?['singerid'] ?? first?.kugouSingerId),
          publishTime: jsonTimeMs(info?['publishtime']),
          trackCount:
              jsonIntOrNull(info?['songcount']) ??
              (songs.isEmpty ? null : songs.length),
          source: SongSource.kugou,
          description: jsonText(info?['intro']),
          songs: songs,
        );
      }
    }
    // 搜索兜底：专辑名 + 歌手名过滤。
    final songs = await _searchAlbumSongs(
      albumName: name ?? albumId.replaceAll(RegExp(r'^kugou-name-'), ''),
      artistName: artistName ?? '',
    );
    return AlbumDetail(
      id: albumId,
      name: cleanTitle(name ?? ''),
      artistName: cleanTitle(artistName ?? ''),
      coverUrl: songs.isEmpty ? null : songs.first.coverUrl,
      trackCount: songs.isEmpty ? null : songs.length,
      source: SongSource.kugou,
      songs: songs,
    );
  }

  /// 专辑接口曲目行 → `Song.fromKugou` 可识别字段（filename "歌手 - 歌曲"、duration 秒、trans_param.union_cover）。
  Map<String, dynamic> _albumTrack(
    Map<String, dynamic> row,
    Map<String, dynamic>? info,
  ) {
    final normalized = Map<String, dynamic>.from(row);
    normalized['album_name'] ??= info?['albumname'];
    final duration = jsonDouble(
      row['duration'] ?? row['timelength'] ?? row['time_length'],
    );
    if (duration > 0) {
      normalized['timelength'] = duration > 1000 ? duration : duration * 1000;
    }
    return normalized;
  }

  /// openapi 作者歌曲接口的完整曲目形态 → 扁平化（iOS mapCompleteTrack）。
  Map<String, dynamic> _completeTrack(Map<String, dynamic> raw) {
    final normalized = Map<String, dynamic>.from(raw);
    final audioInfo = asJsonMap(raw['audio_info']);
    final copyright = asJsonMap(raw['copyright']);
    final transParam = asJsonMap(
      raw['trans_param'] ?? copyright['trans_param_departed'],
    );
    final authors = asJsonMapList(raw['authors']);
    if (normalized['singername'] == null && authors.isNotEmpty) {
      final names = authors
          .map(
            (author) => jsonText(
              author['author_name'] ?? asJsonMap(author['base'])['author_name'],
            ),
          )
          .where((item) => item.isNotEmpty)
          .join(' / ');
      if (names.isNotEmpty) normalized['singername'] = names;
    }
    normalized['songname'] =
        raw['SongName'] ??
        raw['FileName'] ??
        raw['audio_name'] ??
        raw['songname'];
    if (raw['FileName'] != null) normalized['filename'] = raw['FileName'];
    normalized['hash'] =
        raw['FileHash'] ?? raw['Hash'] ?? audioInfo['hash'] ?? raw['hash'];
    if (audioInfo['hash_320'] != null) {
      normalized['320hash'] ??= audioInfo['hash_320'];
    }
    if (audioInfo['hash_flac'] != null) {
      normalized['sqhash'] ??= audioInfo['hash_flac'];
    }
    if (audioInfo['timelength'] != null) {
      normalized['timelength'] ??= audioInfo['timelength'];
    }
    normalized['mixsongid'] =
        raw['MixSongID'] ?? raw['mixsongid'] ?? raw['encrypt_id'];
    normalized['audio_id'] =
        raw['audio_id'] ?? raw['audioid'] ?? raw['encrypt_id'];
    normalized['album_id'] = raw['AlbumID'] ?? raw['album_id'];
    normalized['album_sizable_cover'] =
        raw['Image'] ??
        raw['ImageUrl'] ??
        raw['AlbumImg'] ??
        transParam['union_cover'];
    if (transParam['ogg_128_hash'] != null) {
      normalized['trans_param'] = transParam;
    }
    normalized['pay_type'] =
        raw['PayType'] ??
        raw['privilege'] ??
        asJsonMap(raw['goods_info'])['audio_pay_type'] ??
        raw['pay_type'];
    normalized['privilege'] =
        raw['Privilege'] ??
        asJsonMap(raw['privilege_download'])['privilege_128'] ??
        raw['privilege'];
    return normalized;
  }

  Future<List<Song>> _searchAlbumSongs({
    required String albumName,
    required String artistName,
  }) async {
    final expectedAlbum = _normalizeMatch(albumName);
    final expectedTokens = _artistTokens(artistName);
    if (expectedAlbum.isEmpty) return const [];
    final seen = <String>{};
    for (final query in {
      if (artistName.trim().isNotEmpty)
        '${artistName.trim()} $albumName'.trim(),
      albumName.trim(),
    }) {
      final songs = await searchSongs(query, limit: 100);
      final matches = songs.where((song) {
        if (_normalizeMatch(song.album) != expectedAlbum) return false;
        final tokens = _artistTokens(song.artists);
        if (expectedTokens.isEmpty) return true;
        return tokens.any(expectedTokens.contains);
      });
      final result = matches
          .where((song) => seen.add(song.identityKey))
          .toList();
      if (result.isNotEmpty) return result;
    }
    return const [];
  }

  static String _normalizeMatch(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[（(].*?[）)]'), '')
      .replaceAll(RegExp(r'[\s\p{P}]+', unicode: true), '');

  static List<String> _artistTokens(String value) => value
      .split(RegExp(r'[/／,，、&＆+＋|｜;；]'))
      .map(_normalizeMatch)
      .where((part) => part.isNotEmpty)
      .toList();

  // MARK: - 云歌单（需登录；未登录抛出 ApiException.unauthorized）

  /// 当前登录用户的歌单（gateway `/v7/get_all_list`，iOS userPlaylists）。
  Future<List<Playlist>> userPlaylists() async {
    _requireLogin();
    final body = <String, dynamic>{
      'total_ver': 979,
      'type': 2,
      'page': 1,
      'pagesize': 200,
      'userid': int.tryParse(userId) ?? 0,
      'token': token,
    };
    final json = await _gatewayRequest(
      '/v7/get_all_list',
      method: 'POST',
      body: body,
      params: const {
        'total_ver': '979',
        'type': '2',
        'page': '1',
        'pagesize': '200',
      },
      router: const {'x-router': 'cloudlist.service.kugou.com'},
      timeout: const Duration(seconds: 15),
    );
    final status = jsonInt(json['status'], 1);
    final code = jsonInt(json['error_code'] ?? json['errcode'] ?? json['code']);
    if (status == 0 || code != 0) {
      final message = jsonText(
        json['error'] ?? json['error_msg'] ?? json['msg'],
      );
      if (code == 20001 ||
          code == 20002 ||
          code == 10101 ||
          message.contains('登录') ||
          message.contains('token')) {
        throw ApiException.unauthorized('酷狗登录状态已失效，请重新登录');
      }
      throw ApiException(message.isEmpty ? '酷狗歌单加载失败' : message);
    }
    final result = <Playlist>[];
    final seen = <int>{};
    for (final item in _deepArrays(json, const [
      'lists',
      'list',
      'info',
      'data',
      'listinfo',
      'collection_list',
      'playlist',
    ])) {
      final id = jsonInt(
        item['listid'] ??
            item['id'] ??
            item['global_collection_id'] ??
            item['specialid'],
      );
      if (id <= 0 || !seen.add(id)) continue;
      final name = cleanTitle(
        jsonText(
          item['name'] ??
              item['listname'] ??
              item['list_name'] ??
              item['specialname'] ??
              item['title'],
        ),
      );
      final cover = normalizeUrl(
        jsonText(
          item['pic'] ??
              item['img'] ??
              item['cover'] ??
              item['sizable_cover'] ??
              item['list_pic'],
        ).replaceAll('{size}', '240'),
      );
      result.add(
        Playlist(
          id: id,
          name: name.isEmpty ? '酷狗歌单' : name,
          coverUrl: cover.isEmpty ? null : cover,
          trackCount: jsonInt(
            item['count'] ??
                item['song_count'] ??
                item['total'] ??
                item['file_count'] ??
                item['songcount'],
          ),
          source: SongSource.kugou,
        ),
      );
    }
    return result;
  }
}

/// 酷狗扫码登录二维码（iOS `KugouMusicAPI.QRLogin`）。
class KugouQrLogin {
  const KugouQrLogin({required this.key, required this.url});

  final String key;
  final String url;
}

enum KugouQrStatus { waiting, scanned, expired, success }

/// 酷狗扫码轮询结果（iOS `KugouMusicAPI.QRState`）。
class KugouQrPoll {
  const KugouQrPoll({
    required this.status,
    this.userId = '',
    this.token = '',
    this.nickname = '',
    this.avatar = '',
    this.vipType = 0,
  });

  final KugouQrStatus status;
  final String userId;
  final String token;
  final String nickname;
  final String avatar;
  final int vipType;

  bool get isSuccess => status == KugouQrStatus.success;

  String get displayName =>
      nickname.isEmpty ? (userId.isEmpty ? '' : '酷狗音乐用户 $userId') : nickname;
}

/// 酷狗电脑版网页登录解析出的账号信息。
class KugouWebUserInfo {
  const KugouWebUserInfo({
    required this.userId,
    required this.nickname,
    required this.avatar,
    required this.vipType,
  });

  final String userId;
  final String nickname;
  final String avatar;
  final int vipType;
}
