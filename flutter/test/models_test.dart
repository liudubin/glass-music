import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/data/models/models.dart';

void main() {
  test('lyric parser merges translation and applies offset', () {
    final lines = LyricParser.parse(
      '[offset:500]\n[00:01.00]Hello\n[00:02.50]World\n',
      translationRaw: '[offset:500]\n[00:01.00]你好\n[00:02.50]世界\n',
    );
    expect(lines, hasLength(2));
    expect(lines.first.time, closeTo(1.5, 0.001));
    expect(lines.first.text, 'Hello');
    expect(lines.first.translation, '你好');
    expect(lines[1].text, 'World');
  });

  test('lyric parser handles multiple timestamps on one line', () {
    final lines = LyricParser.parse('[00:01.00][00:05.00]Repeat');
    expect(lines.map((line) => line.text).toList(), ['Repeat', 'Repeat']);
    expect(lines.map((line) => line.time).toList(), [1.0, 5.0]);
  });

  test('lyric line index uses binary search', () {
    final lines = LyricParser.parse('[00:01.00]A\n[00:03.00]B\n');
    expect(LyricParser.lineIndex(lines, 0.5), isNull);
    expect(LyricParser.lineIndex(lines, 1.0), 0);
    expect(LyricParser.lineIndex(lines, 2.9), 0);
    expect(LyricParser.lineIndex(lines, 3.0), 1);
  });

  test('parseCookieHeader trims and splits', () {
    final cookies = parseCookieHeader('A=1; B=two; broken; C=');
    expect(cookies, {'A': '1', 'B': 'two'});
    expect(cookieHeaderOf(cookies), 'A=1; B=two');
  });

  test('Song.fromQQ parses search JSON and builds cover', () {
    final song = Song.fromQQ({
      'songmid': 'abc',
      'songid': 42,
      'songname': '晴天',
      'singer': [
        {'name': '周杰伦'},
      ],
      'album': {'mid': 'alb', 'name': '叶惠美'},
      'interval': 269,
      'pay': {'pay_play': 1},
    });
    expect(song, isNotNull);
    expect(song!.source, SongSource.qq);
    expect(song.qqMid, 'abc');
    expect(song.name, '晴天');
    expect(song.artists, '周杰伦');
    expect(song.album, '叶惠美');
    expect(song.duration, 269);
    expect(song.isVip, isTrue);
    expect(song.coverUrl, contains('T002R300x300M000alb.jpg'));
  });

  test('Song.fromKugou handles filename split and quality hashes', () {
    final song = Song.fromKugou({
      'filename': '周杰伦 - 七里香.mp3',
      'hash': 'ABC123',
      '320hash': 'HQHASH',
      'duration': 299,
      'album_id': '99',
      'album_audio_id': '777',
      'pay_type': 3,
    });
    expect(song, isNotNull);
    expect(song!.source, SongSource.kugou);
    expect(song.name, '七里香');
    expect(song.artists, '周杰伦');
    expect(song.kugouHash, 'ABC123');
    expect(song.kugouQualityHashes?['exhigh'], 'HQHASH');
    expect(song.isVip, isTrue);
    expect(song.kugouAlbumId, '99');
  });

  test('Song JSON round trip keeps fields', () {
    final song = Song.fromQQ({
      'songmid': 'abc',
      'songid': 42,
      'songname': '晴天',
      'interval': 269,
    })!;
    final restored = Song.fromJson(song.toJson());
    expect(restored.identityKey, song.identityKey);
    expect(restored.qqMid, song.qqMid);
    expect(restored.qqMediaMid, song.qqMediaMid);
    expect(restored.source, SongSource.qq);
  });

  test('stableHash is deterministic and non-negative', () {
    final first = stableHash('kugou:ABC');
    final second = stableHash('kugou:ABC');
    expect(first, second);
    expect(first, greaterThan(0));
  });
}
