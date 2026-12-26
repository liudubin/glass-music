import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/data/api/kugou_api.dart';

void main() {
  group('KugouQr parse (iOS pollQR fixtures)', () {
    test('waiting when no credentials yet', () {
      final poll = KugouMusicApi.parseQrPoll({'status': 1});
      expect(poll.status, KugouQrStatus.waiting);
      expect(poll.isSuccess, isFalse);
    });

    test('scanned when status == 2 and no token', () {
      final poll = KugouMusicApi.parseQrPoll({'status': 2, 'error_code': 0});
      expect(poll.status, KugouQrStatus.scanned);
    });

    test('expired when status == 3', () {
      final poll = KugouMusicApi.parseQrPoll({
        'status': 3,
        'data': <String, dynamic>{},
      });
      expect(poll.status, KugouQrStatus.expired);
    });

    test('success extracts nested numeric fields', () {
      final poll = KugouMusicApi.parseQrPoll({
        'status': 1,
        'error_code': 0,
        'data': {
          'token': 'mobile-token',
          'userid': 123456789,
          'nickname': '酷狗用户',
          'avatar': 'https://example.com/avatar.jpg',
          'vip_type': '2',
        },
      });
      expect(poll.status, KugouQrStatus.success);
      expect(poll.isSuccess, isTrue);
      expect(poll.token, 'mobile-token');
      expect(poll.userId, '123456789');
      expect(poll.nickname, '酷狗用户');
      expect(poll.avatar, 'https://example.com/avatar.jpg');
      expect(poll.vipType, 2);
      expect(poll.displayName, '酷狗用户');
    });

    test('success accepts alternative field names and case', () {
      final poll = KugouMusicApi.parseQrPoll({
        'status': 1,
        'info': {
          'User_Token': 'alt-token',
          'KugouID': '987654321',
          'nick': 'Alt',
          'viptype': 3,
        },
      });
      expect(poll.status, KugouQrStatus.success);
      expect(poll.token, 'alt-token');
      expect(poll.userId, '987654321');
      expect(poll.nickname, 'Alt');
      expect(poll.vipType, 3);
    });

    test('userId is digits only and empty userid never counts as success', () {
      final poll = KugouMusicApi.parseQrPoll({
        'status': 1,
        'token': 't',
        'userid': 'o12345',
      });
      expect(poll.userId, '12345');
      expect(poll.status, KugouQrStatus.success);

      final noUser = KugouMusicApi.parseQrPoll({
        'status': 2,
        'token': 't',
        'userid': 'o',
      });
      expect(noUser.status, KugouQrStatus.scanned);
    });

    test('display name falls back to userId', () {
      const poll = KugouQrPoll(
        status: KugouQrStatus.success,
        userId: '42',
        token: 't',
      );
      expect(poll.displayName, '酷狗音乐用户 42');
    });
  });
}
