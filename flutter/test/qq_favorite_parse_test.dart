import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/data/api/qq_api.dart';

Map<String, dynamic> _track(String mid, String name) => {
  'songmid': mid,
  'songname': name,
  'singer': [
    {'name': '周杰伦', 'mid': 'singer-mid'},
  ],
  'album': {'name': '专辑', 'mid': 'album-mid'},
  'interval': 240,
};

void main() {
  group('QQ favourite response fixtures (iOS favoriteSongs)', () {
    test('favoriteMapId reads map["201"] and scalar / data fallbacks', () {
      expect(
        QQMusicApi.favoriteMapId({
          'map': {'201': '12345'},
        }),
        12345,
      );
      expect(QQMusicApi.favoriteMapId({'map': 999}), 999);
      expect(
        QQMusicApi.favoriteMapId({
          'data': {'mapid': 77},
        }),
        77,
      );
      expect(
        QQMusicApi.favoriteMapId({
          'map': {'201': 0, 'other': '55'},
        }),
        55,
      );
      expect(QQMusicApi.favoriteMapId({'code': 0}), isNull);
    });

    test('parseFavoriteSongs unwraps nested cdlist songlist track_info', () {
      final songs = QQMusicApi.parseFavoriteSongs({
        'data': {
          'cdlist': [
            {
              'songlist': [
                {'track_info': _track('mid1', '夜曲')},
                {'track_info': _track('mid2', '晴天')},
                {
                  'track_info': {'unrelated': true},
                },
              ],
            },
          ],
        },
      });
      expect(songs.map((song) => song.name), ['夜曲', '晴天']);
      expect(songs.map((song) => song.qqMid), ['mid1', 'mid2']);
      expect(songs.first.artists, '周杰伦');
      expect(songs.first.duration, 240);
      expect(songs.first.source.name, 'qq');
    });

    test('unwrapFavoriteSong handles songInfo / data / direct song fields', () {
      expect(
        QQMusicApi.unwrapFavoriteSong({
          'songInfo': _track('mid3', '七里香'),
        })['songname'],
        '七里香',
      );
      expect(
        QQMusicApi.unwrapFavoriteSong({
          'data': {'track_info': _track('mid4', '稻香')},
        }),
        containsPair('songmid', 'mid4'),
      );
      expect(
        QQMusicApi.unwrapFavoriteSong({'songmid': 'direct', 'songname': 'x'}),
        containsPair('songmid', 'direct'),
      );
      expect(
        QQMusicApi.unwrapFavoriteSong({'foo': 'bar'}),
        containsPair('foo', 'bar'),
      );
    });

    test('favoriteSongArray accepts alternate array names', () {
      final fromSongList = QQMusicApi.favoriteSongArray({
        'body': {
          'songList': [
            {'songmid': 'a'},
          ],
        },
      });
      expect(fromSongList, hasLength(1));
      expect(fromSongList.single['songmid'], 'a');

      final fromTracks = QQMusicApi.favoriteSongArray({
        'data': {
          'tracks': [
            {'songmid': 'b'},
          ],
        },
      });
      expect(fromTracks.single['songmid'], 'b');

      expect(QQMusicApi.favoriteSongArray({'data': {}}), isEmpty);
    });
  });
}
