import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../data/models/models.dart';

/// 登录方式（对应 iOS 各 LoginSheet 的分段控件）。
enum LoginMethod { qr, web, cookie }

/// 各平台提供的登录方式。
/// - 网易云：扫码 / 网页 / 粘贴 Cookie（iOS LoginView + 现有 Cookie 入口）；
/// - QQ 音乐：网页 / 粘贴 Cookie（iOS QQLoginSheet 没有扫码）；
/// - 酷狗音乐：扫码 / 网页 / 粘贴 Cookie（iOS KugouWebLoginSheet 的网页 + 扫码 + 现有 Cookie 入口）。
List<LoginMethod> loginMethodsFor(SongSource platform) {
  return switch (platform) {
    SongSource.netease => const [
      LoginMethod.qr,
      LoginMethod.web,
      LoginMethod.cookie,
    ],
    SongSource.qq => const [LoginMethod.web, LoginMethod.cookie],
    SongSource.kugou => const [
      LoginMethod.qr,
      LoginMethod.web,
      LoginMethod.cookie,
    ],
    SongSource.plugin => const [LoginMethod.cookie],
  };
}

/// 打开登录弹层时默认选中的方式（与 iOS 一致：网页登录为默认）。
LoginMethod defaultLoginMethod(SongSource platform) {
  if (platform == SongSource.plugin) return LoginMethod.cookie;
  return LoginMethod.web;
}

Uri webLoginPageUri(SongSource platform) {
  return switch (platform) {
    SongSource.netease => Uri.parse('https://music.163.com/#/login'),
    SongSource.qq => Uri.parse('https://y.qq.com/'),
    SongSource.kugou => Uri.parse('https://www.kugou.com/'),
    SongSource.plugin => Uri.parse('https://y.qq.com/'),
  };
}

/// 读取 Cookie 时传给 WebView CookieManager 的 URL。
/// Android 的 `CookieManager.getCookie(url)` 只返回匹配该 URL 域的 Cookie，
/// 所以要用各平台的登录主域。
Uri webLoginCookieUri(SongSource platform) {
  return switch (platform) {
    SongSource.netease => Uri.parse('https://music.163.com/'),
    SongSource.qq => Uri.parse('https://y.qq.com/'),
    SongSource.kugou => Uri.parse('https://www.kugou.com/'),
    SongSource.plugin => Uri.parse('https://y.qq.com/'),
  };
}

/// 桌面 Safari UA（iOS 各网页登录面板使用桌面 UA，避免被跳到移动版页面）。
const String desktopWebUserAgent =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15';

const MethodChannel _cookieChannel = MethodChannel(
  'com.liudubin.glassmusic/cookies',
);

/// 读取当前 WebView 中平台登录态 Cookie。
///
/// 优先走 Android 原生 MethodChannel（直接返回 `name=value; ...`，保留值里的 `=`），
/// 通道不可用（例如 iOS 调试）时退回 webview_flutter 的 `WebViewCookieManager`。
Future<Map<String, String>> readWebLoginCookies(SongSource platform) async {
  final uri = webLoginCookieUri(platform);
  Map<String, String> raw = const {};
  try {
    final header = await _cookieChannel.invokeMethod<String>('getCookies', {
      'url': uri.toString(),
    });
    raw = parseCookieHeader(header ?? '');
  } catch (_) {
    // MethodChannel 不可用时走 WebViewCookieManager。
  }
  if (raw.isEmpty) {
    try {
      final cookies = await WebViewCookieManager().getCookies(domain: uri);
      raw = {
        for (final cookie in cookies)
          if (cookie.name.isNotEmpty && cookie.value.isNotEmpty)
            cookie.name: cookie.value,
      };
    } catch (_) {
      raw = const {};
    }
  }
  return extractWebLoginCookies(platform, raw);
}

/// QQ 音乐网页登录关注的 Cookie 名（iOS `QQMusicAuth.webCookieNames`）。
const Set<String> qqWebCookieNames = {
  'uin',
  'wxuin',
  'p_uin',
  'wxopenid',
  'skey',
  'p_skey',
  'qqmusic_key',
  'qm_keyst',
  'music_key',
  'wxskey',
  'wx_skey',
  'musickey',
  'pt4_token',
  'pt2gguin',
  'pt_login_sig',
  'pt4_aid',
  'qmusic_s',
  'pgv_pvid',
  'pgv_info',
  'ptnick',
  'nick',
  'nickname',
};

Map<String, String> _cleanCookies(Map<String, String> cookies) {
  return {
    for (final entry in cookies.entries)
      if (entry.key.trim().isNotEmpty && entry.value.trim().isNotEmpty)
        entry.key.trim(): entry.value.trim(),
  };
}

/// 从 CookieManager 读到的整份 Cookie 中提取平台登录态（iOS readCookies 的等价实现）。
///
/// - 网易云：导入全部 Cookie（iOS 读取 `.163.com` 全部 Cookie，MUSIC_U 必须存在由调用方校验）；
/// - QQ：优先按 iOS `webCookieNames` 过滤（含 `ptnick*`）；微信登录可能是动态 Cookie 名，
///   校验不通过时退回收下全部 Cookie，再由账号仓库校验；
/// - 酷狗：保留全部（iOS 读取 `.kugou.com` 全部 Cookie，`t`/`token` 由调用方解析）。
Map<String, String> extractWebLoginCookies(
  SongSource platform,
  Map<String, String> cookies,
) {
  final cleaned = _cleanCookies(cookies);
  if (platform != SongSource.qq) return cleaned;
  final filtered = <String, String>{
    for (final entry in cleaned.entries)
      if (qqWebCookieNames.contains(entry.key) ||
          entry.key.startsWith('ptnick'))
        entry.key: entry.value,
  };
  if (qqWebLoginIssue(filtered) == null) return filtered;
  // 兜底：微信登录可能使用动态 Cookie 名，收下 QQ 域全部 Cookie。
  return cleaned;
}

bool hasNeteaseLoginCookie(Map<String, String> cookies) =>
    (cookies['MUSIC_U'] ?? '').isNotEmpty;

enum QqWebLoginIssue { missingAccount, missingCredential }

/// 校验 QQ / 微信网页登录 Cookie（iOS `QQMusicAuth.loginValidationMessage`）。
QqWebLoginIssue? qqWebLoginIssue(Map<String, String> cookies) {
  var hasAccount = false;
  for (final key in const ['uin', 'p_uin', 'pt2gguin', 'wxuin']) {
    final digits = (cookies[key] ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.isNotEmpty && digits != '0' && digits.length >= 4) {
      hasAccount = true;
      break;
    }
  }
  if (!hasAccount) return QqWebLoginIssue.missingAccount;
  const credentialKeys = [
    'p_skey',
    'skey',
    'qqmusic_key',
    'qm_keyst',
    'music_key',
    'wxskey',
    'wx_skey',
    'musickey',
  ];
  if (!credentialKeys.any((key) => (cookies[key] ?? '').isNotEmpty)) {
    return QqWebLoginIssue.missingCredential;
  }
  return null;
}

/// 酷狗电脑版网页登录态 token（iOS `KugouWebLoginPanel.token(in:)`）。
String kugouWebToken(Map<String, String> cookies) {
  for (final key in const ['t', 'token', 'kg_token', 'user_token']) {
    final value = cookies[key] ?? '';
    if (value.isNotEmpty) return value;
  }
  return '';
}

/// 酷狗网页登录解析账号信息时传给网关的 `k`（iOS `dict["k"] ?? ""`）。
String kugouWebKey(Map<String, String> cookies) => cookies['k'] ?? '';
