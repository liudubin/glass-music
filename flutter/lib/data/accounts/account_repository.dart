import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/settings/settings_controller.dart';
import '../api/api_exception.dart';
import '../api/api_providers.dart';
import '../api/kugou_api.dart';
import '../models/models.dart';

/// 一个已保存的平台账号。
///
/// credentials 直接保存平台所需的原始凭证（网易云 / QQ 为 Cookie map，酷狗为 auth map）；
/// 仅写入 flutter_secure_storage，不进入日志与普通 preferences。
class GlassAccount {
  const GlassAccount({
    required this.platform,
    required this.userId,
    required this.nickname,
    this.avatarUrl,
    this.vipBadge,
    this.vipType = 0,
    required this.credentials,
    required this.updatedAt,
  });

  final SongSource platform;
  final String userId;
  final String nickname;
  final String? avatarUrl;
  final String? vipBadge;
  final int vipType;
  final Map<String, String> credentials;
  final double updatedAt;

  String get key => '${platform.name}:$userId';

  Map<String, dynamic> toJson() => {
    'platform': platform.name,
    'userId': userId,
    'nickname': nickname,
    if (avatarUrl != null) 'avatarUrl': avatarUrl,
    if (vipBadge != null) 'vipBadge': vipBadge,
    'vipType': vipType,
    'credentials': credentials,
    'updatedAt': updatedAt,
  };

  factory GlassAccount.fromJson(Map<String, dynamic> json) {
    final rawCredentials = asJsonMap(json['credentials']);
    return GlassAccount(
      platform: SongSource.fromRaw(json['platform']),
      userId: jsonText(json['userId']),
      nickname: jsonText(json['nickname']),
      avatarUrl: jsonTextOrNull(json['avatarUrl']),
      vipBadge: jsonTextOrNull(json['vipBadge']),
      vipType: jsonInt(json['vipType']),
      credentials: rawCredentials.map(
        (key, value) => MapEntry(key.toString(), jsonText(value)),
      ),
      updatedAt: jsonDouble(json['updatedAt']),
    );
  }
}

final accountRepositoryProvider =
    AsyncNotifierProvider<AccountRepository, List<GlassAccount>>(
      AccountRepository.new,
    );

/// 多平台多账号管理：安全持久化、当前账号切换、Cookie 导入后的登录态校验与账号信息保存。
class AccountRepository extends AsyncNotifier<List<GlassAccount>> {
  static const _accountsStorageKey = 'glass.accounts.v1';

  FlutterSecureStorage get _secure => ref.read(secureStorageProvider);
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  List<GlassAccount> get accounts => state.asData?.value ?? const [];

  @override
  Future<List<GlassAccount>> build() async {
    final loaded = await _loadAccounts();
    _applyActive(loaded);
    return loaded;
  }

  Future<List<GlassAccount>> _loadAccounts() async {
    try {
      final raw = await _secure.read(key: _accountsStorageKey);
      if (raw == null || raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => GlassAccount.fromJson(asJsonMap(item)))
          .where((account) => account.userId.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _persist(List<GlassAccount> list) async {
    await _secure.write(
      key: _accountsStorageKey,
      value: jsonEncode(list.map((a) => a.toJson()).toList()),
    );
  }

  static String _activeKey(SongSource platform) =>
      'glass.account.active.${platform.name}';

  GlassAccount? activeAccount(
    SongSource platform, [
    List<GlassAccount>? source,
  ]) {
    final list = source ?? accounts;
    final activeKey = _prefs.getString(_activeKey(platform));
    if (activeKey == null || activeKey.isEmpty) return null;
    for (final account in list) {
      if (account.platform == platform && account.key == activeKey) {
        return account;
      }
    }
    return null;
  }

  List<GlassAccount> accountsFor(SongSource platform) => accounts
      .where((account) => account.platform == platform)
      .toList(growable: false);

  /// 把当前选中的账号凭证注入三个 API 客户端；没有选中账号则清空登录态。
  void _applyActive(List<GlassAccount> list) {
    for (final platform in const [
      SongSource.netease,
      SongSource.qq,
      SongSource.kugou,
    ]) {
      final active = activeAccount(platform, list);
      switch (platform) {
        case SongSource.netease:
          final api = ref.read(netEaseApiProvider);
          api.clearCookies();
          if (active != null) api.importCookies(active.credentials);
        case SongSource.qq:
          final api = ref.read(qqMusicApiProvider);
          api.clearCookies();
          if (active != null) api.importCookies(active.credentials);
        case SongSource.kugou:
          final api = ref.read(kugouMusicApiProvider);
          api.clearAuth();
          if (active != null) api.importAuth(active.credentials);
        case SongSource.plugin:
          break;
      }
    }
  }

  Future<GlassAccount> _saveAccount(
    GlassAccount account, {
    bool makeActive = true,
  }) async {
    final list = [...accounts];
    list.removeWhere(
      (item) =>
          item.platform == account.platform && item.userId == account.userId,
    );
    list.add(account);
    await _persist(list);
    if (makeActive) {
      await _prefs.setString(_activeKey(account.platform), account.key);
    }
    _applyActive(list);
    state = AsyncData(list);
    return account;
  }

  Future<GlassAccount> loginWithCookieMap(
    SongSource platform,
    Map<String, String> cookies,
  ) async {
    final cleaned = <String, String>{
      for (final entry in cookies.entries)
        if (entry.key.trim().isNotEmpty && entry.value.trim().isNotEmpty)
          entry.key.trim(): entry.value.trim(),
    };
    if (cleaned.isEmpty) throw ApiException('未读取到 Cookie，请重新登录');

    switch (platform) {
      case SongSource.netease:
        final api = ref.read(netEaseApiProvider);
        api.clearCookies();
        api.importCookies(cleaned);
        final profile = await api.account();
        if (profile == null) {
          throw ApiException('网易云 Cookie 无效或已过期，请重新登录');
        }
        return _saveAccount(
          GlassAccount(
            platform: SongSource.netease,
            userId: profile.userId,
            nickname: profile.nickname.isEmpty ? '网易云用户' : profile.nickname,
            avatarUrl: profile.avatarUrl,
            vipBadge: profile.vipBadge,
            vipType: profile.vipType,
            credentials: Map<String, String>.from(api.cookies),
            updatedAt: DateTime.now().millisecondsSinceEpoch / 1000.0,
          ),
        );
      case SongSource.qq:
        final api = ref.read(qqMusicApiProvider);
        api.importCookies(cleaned);
        if (!api.isLoggedIn) {
          throw ApiException('未读取到有效的 QQ / 微信账号标识或登录凭证，请重新登录');
        }
        final nickname = _decodeCookieText(
          cleaned['ptnick'] ?? cleaned['nick'] ?? cleaned['nickname'] ?? '',
        );
        return _saveAccount(
          GlassAccount(
            platform: SongSource.qq,
            userId: api.uin,
            nickname: nickname.isEmpty ? 'QQ 音乐用户' : nickname,
            credentials: Map<String, String>.from(api.cookies),
            updatedAt: DateTime.now().millisecondsSinceEpoch / 1000.0,
          ),
        );
      case SongSource.kugou:
        final api = ref.read(kugouMusicApiProvider);
        api.clearAuth();
        api.importAuth(_normalizeKugouAuth(cleaned));
        if (!api.isLoggedIn) {
          throw ApiException('酷狗 Cookie 缺少 userid / token，请使用扫码或重新登录');
        }
        final nickname = _decodeCookieText(
          cleaned['nickname'] ?? cleaned['nick'] ?? '',
        );
        return _saveAccount(
          GlassAccount(
            platform: SongSource.kugou,
            userId: api.userId,
            nickname: nickname.isEmpty ? '酷狗音乐用户' : nickname,
            credentials: Map<String, String>.from(api.auth),
            updatedAt: DateTime.now().millisecondsSinceEpoch / 1000.0,
          ),
        );
      case SongSource.plugin:
        throw ApiException('不支持该平台登录');
    }
  }

  Map<String, String> _normalizeKugouAuth(Map<String, String> cookies) {
    final result = <String, String>{};
    for (final entry in cookies.entries) {
      final key = entry.key;
      if (key == 'mid' || key == 'KUGOU_API_MID') {
        result['KUGOU_API_MID'] = entry.value;
      } else if (key == 'userid' || key == 'user_id' || key == 'userId') {
        result['userid'] = entry.value;
      } else {
        result[key] = entry.value;
      }
    }
    return result;
  }

  String _decodeCookieText(String raw) {
    if (raw.isEmpty) return '';
    try {
      return Uri.decodeComponent(raw.replaceAll('+', ' ')).trim();
    } catch (_) {
      return raw.trim();
    }
  }

  /// 网易云扫码成功（qrCheck 返回 803）后调用：读取账号信息并保存 Cookie。
  Future<GlassAccount> completeNeteaseQrLogin() async {
    final api = ref.read(netEaseApiProvider);
    final profile = await api.account();
    if (profile == null) {
      throw ApiException('二维码已确认，但读取网易云账号信息失败，请重试');
    }
    return _saveAccount(
      GlassAccount(
        platform: SongSource.netease,
        userId: profile.userId,
        nickname: profile.nickname.isEmpty ? '网易云用户' : profile.nickname,
        avatarUrl: profile.avatarUrl,
        vipBadge: profile.vipBadge,
        vipType: profile.vipType,
        credentials: Map<String, String>.from(api.cookies),
        updatedAt: DateTime.now().millisecondsSinceEpoch / 1000.0,
      ),
    );
  }

  /// 酷狗扫码登录成功（`KugouMusicApi.pollQr` 返回 success）后调用：
  /// 把 userid / token / 设备标识写入当前 API 与安全存储。
  Future<GlassAccount> completeKugouQrLogin(KugouQrPoll result) async {
    final userId = result.userId.trim();
    final token = result.token.trim();
    if (result.status != KugouQrStatus.success ||
        userId.isEmpty ||
        token.isEmpty) {
      throw ApiException('酷狗二维码登录状态无效，请刷新重试');
    }
    // 保留扫码请求时使用的设备标识（iOS saveLogin 在原有 auth 上追加字段）。
    final api = ref.read(kugouMusicApiProvider);
    final extra = <String, String>{
      for (final key in const [
        'KUGOU_API_GUID',
        'KUGOU_API_MID',
        'KUGOU_API_MAC',
        'KUGOU_API_DEV',
        'dfid',
        'DFID',
      ])
        if ((api.auth[key] ?? '').isNotEmpty) key: api.auth[key]!,
    };
    return _saveKugouLogin(
      userId: userId,
      token: token,
      nickname: _decodeCookieText(result.nickname),
      avatar: result.avatar,
      vipType: result.vipType,
      extra: extra,
    );
  }

  /// 酷狗电脑版网页登录成功后调用：凭证来自网页 Cookie（token + 设备字段），
  /// 账号昵称 / 头像 / 会员由 `webUserInfo` 解析（失败时退回 Cookie 自带 userid）。
  Future<GlassAccount> completeKugouWebLogin({
    required KugouWebUserInfo info,
    required String token,
    required Map<String, String> cookies,
  }) async {
    return _saveKugouLogin(
      userId: info.userId.trim(),
      token: token.trim(),
      nickname: _decodeCookieText(info.nickname),
      avatar: info.avatar,
      vipType: info.vipType,
      extra: cookies,
    );
  }

  Future<GlassAccount> _saveKugouLogin({
    required String userId,
    required String token,
    required String nickname,
    required String avatar,
    required int vipType,
    required Map<String, String> extra,
  }) async {
    if (userId.isEmpty || token.isEmpty) {
      throw ApiException('酷狗登录状态无效，请重试');
    }
    final api = ref.read(kugouMusicApiProvider);
    api.clearAuth();
    final auth = <String, String>{
      for (final entry in extra.entries)
        if (entry.key.trim().isNotEmpty && entry.value.trim().isNotEmpty)
          entry.key.trim(): entry.value.trim(),
      'userid': userId,
      'token': token,
      if (nickname.isNotEmpty) 'nickname': nickname,
      if (avatar.isNotEmpty) 'avatar': avatar,
      'vipType': '$vipType',
    };
    api.importAuth(_normalizeKugouAuth(auth));
    api.prepareDevice();
    if (!api.isLoggedIn) {
      throw ApiException('酷狗登录状态无效，请重试');
    }
    final resolvedNickname = nickname.isEmpty ? '酷狗音乐用户' : nickname;
    return _saveAccount(
      GlassAccount(
        platform: SongSource.kugou,
        userId: api.userId,
        nickname: resolvedNickname,
        avatarUrl: avatar.isEmpty ? null : avatar,
        vipBadge: vipType > 0 ? 'VIP' : null,
        vipType: vipType,
        credentials: Map<String, String>.from(api.auth),
        updatedAt: DateTime.now().millisecondsSinceEpoch / 1000.0,
      ),
    );
  }

  Future<void> switchAccount(SongSource platform, String accountKey) async {
    final list = accounts;
    if (!list.any(
      (account) => account.platform == platform && account.key == accountKey,
    )) {
      return;
    }
    await _prefs.setString(_activeKey(platform), accountKey);
    _applyActive(list);
    state = AsyncData(list);
  }

  Future<void> removeAccount(SongSource platform, String accountKey) async {
    final list = [...accounts]
      ..removeWhere((account) => account.key == accountKey);
    await _persist(list);
    if (_prefs.getString(_activeKey(platform)) == accountKey) {
      final fallback = list
          .where((account) => account.platform == platform)
          .toList();
      if (fallback.isEmpty) {
        await _prefs.remove(_activeKey(platform));
      } else {
        await _prefs.setString(_activeKey(platform), fallback.first.key);
      }
    }
    _applyActive(list);
    state = AsyncData(list);
  }

  Future<void> logout(SongSource platform) async {
    final active = activeAccount(platform);
    if (active != null) {
      await removeAccount(platform, active.key);
    }
  }
}
