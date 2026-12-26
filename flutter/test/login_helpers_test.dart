import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/auth/login_helpers.dart';

void main() {
  group('login methods per platform', () {
    test('NetEase exposes QR, web and cookie', () {
      expect(loginMethodsFor(SongSource.netease), const [
        LoginMethod.qr,
        LoginMethod.web,
        LoginMethod.cookie,
      ]);
      expect(defaultLoginMethod(SongSource.netease), LoginMethod.web);
    });

    test('QQ exposes web and cookie only (iOS has no QR)', () {
      expect(loginMethodsFor(SongSource.qq), const [
        LoginMethod.web,
        LoginMethod.cookie,
      ]);
      expect(defaultLoginMethod(SongSource.qq), LoginMethod.web);
    });

    test('Kugou exposes QR, web and cookie', () {
      expect(loginMethodsFor(SongSource.kugou), const [
        LoginMethod.qr,
        LoginMethod.web,
        LoginMethod.cookie,
      ]);
      expect(defaultLoginMethod(SongSource.kugou), LoginMethod.web);
    });

    test('plugin keeps the cookie fallback', () {
      expect(loginMethodsFor(SongSource.plugin), const [LoginMethod.cookie]);
      expect(defaultLoginMethod(SongSource.plugin), LoginMethod.cookie);
    });

    test('web login URLs match iOS panels', () {
      expect(
        webLoginPageUri(SongSource.netease).toString(),
        'https://music.163.com/#/login',
      );
      expect(
        webLoginCookieUri(SongSource.netease).toString(),
        'https://music.163.com/',
      );
      expect(webLoginPageUri(SongSource.qq).toString(), 'https://y.qq.com/');
      expect(webLoginCookieUri(SongSource.qq).toString(), 'https://y.qq.com/');
      expect(
        webLoginPageUri(SongSource.kugou).toString(),
        'https://www.kugou.com/',
      );
      expect(
        webLoginCookieUri(SongSource.kugou).toString(),
        'https://www.kugou.com/',
      );
      expect(desktopWebUserAgent, contains('Macintosh'));
      expect(desktopWebUserAgent, contains('Safari'));
    });
  });

  group('cookie extraction helpers', () {
    test('NetEase keeps cookies, trims keys and detects MUSIC_U', () {
      final cookies = extractWebLoginCookies(SongSource.netease, {
        'MUSIC_U': 'abc',
        '__csrf': 'xyz',
        ' NMTID ': ' 1 ',
        'empty': '   ',
      });
      expect(cookies, {'MUSIC_U': 'abc', '__csrf': 'xyz', 'NMTID': '1'});
      expect(hasNeteaseLoginCookie(cookies), isTrue);
      expect(hasNeteaseLoginCookie({'__csrf': 'x'}), isFalse);
    });

    test('QQ filters to wanted names when login cookies are valid', () {
      final cookies = extractWebLoginCookies(SongSource.qq, {
        'uin': 'o0123456789',
        'p_skey': 'token',
        'ptnick_abc': 'Nick',
        'random': 'value',
      });
      expect(cookies.keys, containsAll(['uin', 'p_skey', 'ptnick_abc']));
      expect(cookies.containsKey('random'), isFalse);
    });

    test('QQ falls back to all cookies for dynamic WeChat names', () {
      // 动态命名的登录凭证不在 webCookieNames 里：按过滤结果校验会失败，
      // 此时退回整份 QQ 域 Cookie（由账号仓库 / API 再校验）。
      final cookies = extractWebLoginCookies(SongSource.qq, {
        'uin': 'o123456789',
        'dynamic_key': 'x',
      });
      expect(cookies.containsKey('dynamic_key'), isTrue);
      expect(cookies['uin'], 'o123456789');
    });

    test('Kugou keeps all cookies', () {
      final cookies = extractWebLoginCookies(SongSource.kugou, {
        't': 'token',
        'k': 'key',
        'other': 'value',
      });
      expect(cookies, {'t': 'token', 'k': 'key', 'other': 'value'});
    });

    test('QQ validation mirrors iOS loginValidationMessage', () {
      expect(qqWebLoginIssue({'p_skey': 'x'}), QqWebLoginIssue.missingAccount);
      expect(
        qqWebLoginIssue({'uin': '0123456789'}),
        QqWebLoginIssue.missingCredential,
      );
      expect(qqWebLoginIssue({'uin': '0123456789', 'p_skey': 'x'}), isNull);
      expect(qqWebLoginIssue({'wxuin': 'o123456789', 'wxskey': 'x'}), isNull);
    });

    test('Kugou web token and key extraction tries iOS key order', () {
      expect(kugouWebToken({'t': 'a'}), 'a');
      expect(kugouWebToken({'token': 'b'}), 'b');
      expect(kugouWebToken({'kg_token': 'c'}), 'c');
      expect(kugouWebToken({'user_token': 'd'}), 'd');
      expect(kugouWebToken({'k': 'only-key'}), '');
      expect(kugouWebKey({'k': 'kk'}), 'kk');
      expect(kugouWebKey(const {}), '');
    });
  });
}
