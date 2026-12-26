import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/data/api/api_exception.dart';
import 'package:glass_music/data/api/kugou_api.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/api/qq_api.dart';
import 'package:glass_music/data/models/models.dart';

/// 按 URL 路径返回预置 JSON 的 Dio 适配器（不访问网络）。
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);
  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object? json, {int status = 200}) =>
    ResponseBody.fromString(jsonEncode(json), status);

void main() {
  group('Song identifiers', () {
    test(
      'fromNetease captures first artist id and album id, keeps identityKey',
      () {
        final song = Song.fromNetease({
          'id': 186016,
          'name': '晴天',
          'ar': [
            {'id': 6452, 'name': '周杰伦'},
          ],
          'al': {
            'id': 18905,
            'name': '叶惠美',
            'picUrl': 'https://p1.music.126.net/x.jpg',
          },
          'dt': 269000,
          'fee': 1,
        })!;
        expect(song.neteaseArtistId, 6452);
        expect(song.neteaseAlbumId, 18905);
        expect(song.identityKey, 'netease-186016');
        expect(song.duration, 269);
      },
    );

    test('fromNetease legacy artists/album keys also work', () {
      final song = Song.fromNetease({
        'id': 1,
        'name': 'x',
        'artists': [
          {'id': 9, 'name': 'A'},
        ],
        'album': {'id': 77, 'name': 'B'},
        'duration': 1000,
      })!;
      expect(song.neteaseArtistId, 9);
      expect(song.neteaseAlbumId, 77);
    });

    test('fromQQ captures singer mid and album mid', () {
      final song = Song.fromQQ({
        'songid': 97773,
        'songmid': '0039MnYb0qxYhV',
        'songname': '晴天',
        'singer': [
          {'id': 4558, 'mid': '0025NhlN2yWrP4', 'name': '周杰伦'},
        ],
        'albummid': '003RMaRI1iFoYd',
        'albumname': '叶惠美',
        'interval': 269,
      })!;
      expect(song.qqSingerMid, '0025NhlN2yWrP4');
      expect(song.qqAlbumMid, '003RMaRI1iFoYd');
      expect(song.coverUrl, contains('003RMaRI1iFoYd'));
    });

    test('fromKugou captures SingerId list, audio id and album id (songsearch shape)', () {
      final song = Song.fromKugou({
        'SongName': '千山万水',
        'FileName': '周杰伦 - 千山万水',
        'SingerName': '周杰伦',
        'SingerId': [3520],
        'Singers': [
          {'name': '周杰伦', 'id': 3520},
        ],
        'FileHash': '8AC4F90B1E3DF716D216D74223016E17',
        'AlbumID': '2606360',
        'MixSongID': '64574642',
        'Audioid': 304583157,
        'Duration': 247,
      })!;
      expect(song.kugouSingerId, '3520');
      expect(song.kugouAudioId, '304583157');
      expect(song.kugouAlbumAudioId, '64574642');
      expect(song.kugouAlbumId, '2606360');
      expect(song.name, '千山万水');
      expect(song.duration, 247);
    });

    test('fromKugou flattens openapi authors[] shape', () {
      final song = Song.fromKugou({
        'audio_name': '晴天',
        'album_audio_id': 32100650,
        'audio_id': 20505418,
        'album_id': 966846,
        'author_id': 3520,
        'authors': [
          {
            'base': {
              'author_id': 3520,
              'author_name': '周杰伦',
              'avatar': 'http://singerimg.kugou.com/{size}/a.jpg',
            },
          },
        ],
        'audio_info': {
          'hash': 'B3A52A7A',
          'timelength': 269000,
          'hash_320': 'HQ',
        },
        'copyright': {
          'trans_param_departed': {
            'union_cover': 'http://imge.kugou.com/stdmusic/{size}/c.jpg',
          },
        },
        'goods_info': {'audio_pay_type': 3},
      })!;
      expect(song.artists, '周杰伦');
      expect(song.kugouSingerId, '3520');
      expect(song.kugouAudioId, '20505418');
      expect(song.kugouHash, 'B3A52A7A');
      expect(song.kugouQualityHashes?['exhigh'], 'HQ');
      expect(song.duration, 269);
      expect(song.coverUrl, 'https://imge.kugou.com/stdmusic/300/c.jpg');
    });

    test('new identifiers round-trip through toJson/fromJson and legacy JSON still loads', () {
      final song = Song.fromQQ({
        'songid': 97773,
        'songmid': '0039MnYb0qxYhV',
        'songname': '晴天',
        'albummid': '003RMaRI1iFoYd',
        'singer': [
          {'mid': '0025NhlN2yWrP4', 'name': '周杰伦'},
        ],
      })!;
      final restored = Song.fromJson(
        jsonDecode(jsonEncode(song.toJson())) as Map<String, dynamic>,
      );
      expect(restored.qqSingerMid, '0025NhlN2yWrP4');
      expect(restored.qqAlbumMid, '003RMaRI1iFoYd');
      expect(restored.identityKey, song.identityKey);

      final legacy = Song.fromJson({
        'id': 5,
        'name': 'old',
        'artists': 'a',
        'album': 'b',
        'duration': 100.0,
        'source': 'netease',
        'fee': 0,
      });
      expect(legacy.neteaseArtistId, isNull);
      expect(legacy.kugouAudioId, isNull);
      expect(legacy.identityKey, 'netease-5');
      expect(legacy.copyWith(neteaseArtistId: 3).neteaseArtistId, 3);
    });
  });

  group('SongComment parsers', () {
    test('fromNetease parses user, hot flag and nested replies', () {
      final comment = SongComment.fromNetease({
        'commentId': 123,
        'content': '前奏一响就回到了夏天\r\n',
        'user': {
          'userId': 1,
          'nickname': '小A',
          'avatarUrl': 'http://p1.music.126.net/a.jpg',
        },
        'time': 1700000000000,
        'likedCount': 45,
        'replies': [
          {'commentId': 123, 'content': 'self'},
          {
            'commentId': 124,
            'content': 'reply',
            'user': {'nickname': 'B'},
            'time': 1700000001000,
          },
        ],
      }, isHot: true);
      expect(comment.id, '123');
      expect(comment.content, '前奏一响就回到了夏天');
      expect(comment.nickname, '小A');
      expect(comment.avatarUrl, 'https://p1.music.126.net/a.jpg');
      expect(comment.time, 1700000000000);
      expect(comment.likedCount, 45);
      expect(comment.isHot, isTrue);
      expect(comment.replies, hasLength(1));
      expect(comment.replies.single.content, 'reply');
    });

    test('fromQQ decodes emoji, strips @, converts seconds and parses middle replies', () {
      final comment = SongComment.fromQQ({
        'rootcommentid': '1!abc',
        'commentid': '1!abc',
        'rootcommentcontent': '好听[em]e400823[/em]\\n第二行',
        'nick': '@某人',
        'avatarurl': 'http://thirdqq.qlogo.cn/g?b=sdk',
        'time': 1798212517,
        'praisenum': 12,
        'middlecommentcontent': [
          {
            'subcommentcontent': '同意',
            'replynick': '@甲',
            'replyednick': '@某人',
            'subcommentid': '1!r1',
          },
        ],
      });
      expect(comment.id, '1!abc_1!abc');
      expect(comment.content, '好听😄\n第二行');
      expect(comment.nickname, '某人');
      expect(comment.avatarUrl, startsWith('https://'));
      expect(comment.time, 1798212517000);
      expect(comment.likedCount, 12);
      expect(comment.replies.single.content, '回复 某人：同意');
      expect(comment.replies.single.nickname, '甲');
    });

    test('fromKugou parses legacy commentsv2 row with datetime addtime and like count', () {
      final comment = SongComment.fromKugou({
        'id': '1785412130',
        'content': '中考加油',
        'user_name': '一路向北',
        'user_id': 2534043883,
        'user_pic': 'http://imge.kugou.com/kugouicon/165/a.jpg',
        'addtime': '2026-12-25 23:03:58',
        'like': {'likenum': 1, 'count': 1},
        'score': 1798211040,
      }, isHot: true);
      expect(comment.id, '1785412130');
      expect(comment.nickname, '一路向北');
      expect(comment.userId, '2534043883');
      expect(comment.likedCount, 1);
      expect(comment.isHot, isTrue);
      // 2026-12-25 23:03:58 北京时间 == 15:03:58Z
      expect(
        DateTime.fromMillisecondsSinceEpoch(comment.time).toUtc(),
        DateTime.utc(2026, 12, 25, 15, 3, 58),
      );
    });

    test('jsonTimeMs handles seconds, milliseconds and datetime strings', () {
      expect(jsonTimeMs(1798212517), 1798212517000);
      expect(jsonTimeMs('1700000000000'), 1700000000000);
      expect(
        jsonTimeMs('2016-06-24'),
        DateTime.utc(2016, 6, 23, 16).millisecondsSinceEpoch,
      );
      expect(jsonTimeMs(null), 0);
      expect(jsonTimeMs('garbage'), 0);
    });

    test('SongCommentPage.all puts hot comments first', () {
      const page = SongCommentPage(
        total: 3,
        hot: [SongComment(id: '1', content: 'hot', isHot: true)],
        comments: [SongComment(id: '2', content: 'new')],
      );
      expect(page.all.map((c) => c.id), ['1', '2']);
      expect(page.isEmpty, isFalse);
    });
  });

  group('Artist / Album / PlaylistDetail models', () {
    test('ArtistBrief/ArtistDetail const + JSON round trip', () {
      const detail = ArtistDetail(
        id: '6452',
        name: '周杰伦',
        source: SongSource.netease,
        songCount: 1904,
        albumCount: 49,
        mvCount: 286,
        description: '简介',
        alias: ['Jay'],
      );
      final restored = ArtistDetail.fromJson(
        jsonDecode(jsonEncode(detail.toJson())) as Map<String, dynamic>,
      );
      expect(restored.id, '6452');
      expect(restored.songCount, 1904);
      expect(restored.albumCount, 49);
      expect(restored.alias, ['Jay']);
      expect(restored.brief.name, '周杰伦');
      expect(
        ArtistBrief.fromNetease({
          'id': 6452,
          'name': '周杰伦',
          'picUrl': 'http://x/y.jpg',
        })?.avatarUrl,
        'https://x/y.jpg',
      );
      expect(ArtistBrief.fromNetease({'id': 0, 'name': ''}), isNull);
    });

    test('AlbumBrief/AlbumDetail const + JSON round trip + fromNetease', () {
      const detail = AlbumDetail(
        id: '18905',
        name: '叶惠美',
        source: SongSource.netease,
        artistName: '周杰伦',
        artistId: '6452',
        publishTime: 1056019200000,
        company: '杰威尔',
        trackCount: 11,
        description: 'desc',
      );
      final restored = AlbumDetail.fromJson(
        jsonDecode(jsonEncode(detail.toJson())) as Map<String, dynamic>,
      );
      expect(restored.publishTime, 1056019200000);
      expect(restored.trackCount, 11);
      expect(restored.company, '杰威尔');
      expect(restored.brief.id, '18905');

      final brief = AlbumBrief.fromNetease({
        'id': 18905,
        'name': '叶惠美',
        'artist': {'id': 6452, 'name': '周杰伦'},
        'picUrl': 'https://p1/x.jpg',
        'size': 11,
        'publishTime': 1056019200000,
      });
      expect(brief?.artistId, '6452');
      expect(brief?.trackCount, 11);
      expect(AlbumBrief.fromNetease({'id': 0}), isNull);
    });

    test('PlaylistDetail.fromNetease maps creator / stats / tags and is a Playlist', () {
      final detail = PlaylistDetail.fromNetease({
        'id': 715445456,
        'name': '我喜欢的音乐',
        'coverImgUrl': 'https://p1/c.jpg',
        'trackCount': 120,
        'specialType': 5,
        'description': 'desc',
        'creator': {'nickname': 'me', 'avatarUrl': 'http://p1/a.jpg'},
        'playCount': 10,
        'subscribedCount': 20,
        'tags': ['华语', '流行'],
        'createTime': 1600000000000,
        'tracks': [
          {'id': 1, 'name': 's'},
        ],
      })!;
      expect(detail.creatorName, 'me');
      expect(detail.creatorAvatarUrl, 'https://p1/a.jpg');
      expect(detail.specialType, 5);
      expect(detail.tags, ['华语', '流行']);
      expect(detail.createTime, 1600000000000);
      expect(detail.songs, isEmpty);
      Playlist playlist = detail;
      expect(playlist.id, 715445456);
      final restored = PlaylistDetail.fromJson(
        jsonDecode(jsonEncode(detail.copyWith(songs: const []).toJson()))
            as Map<String, dynamic>,
      );
      expect(restored.subscribedCount, 20);
    });
  });

  group('ApiException', () {
    test('unauthorized carries code 401 and isUnauthorized', () {
      final error = ApiException.unauthorized('请先登录网易云');
      expect(error.isUnauthorized, isTrue);
      expect(error.code, ApiException.unauthorizedCode);
      expect(error.toString(), '请先登录网易云');
      expect(ApiException('x').isUnauthorized, isFalse);
      expect(apiErrorFromStatus(401).isUnauthorized, isTrue);
      expect(apiMessage({'code': 400, 'message': '重复'}), '重复');
      expect(apiMessage({'code': 500}), '操作失败（500）');
    });
  });

  group('NetEaseApi (fake dio)', () {
    test(
      'commentPage splits hot/newest, only on first page, and pages by offset',
      () async {
        // weapi 表单是 RSA 加密的，无法读取 offset；按调用顺序区分首页 / 翻页。
        var calls = 0;
        final api = NetEaseApi(
          dio: Dio()
            ..httpClientAdapter = FakeAdapter((options) {
              expect(
                options.uri.path,
                '/weapi/v1/resource/comments/R_SO_4_186016',
              );
              final firstPage = calls++ == 0;
              return jsonBody({
                'code': 200,
                'total': 100,
                if (firstPage)
                  'hotComments': [
                    {
                      'commentId': 1,
                      'content': 'hot',
                      'time': 1,
                      'likedCount': 9,
                    },
                  ],
                'comments': [
                  {
                    'commentId': firstPage ? 2 : 3,
                    'content': firstPage ? 'new' : 'newer',
                    'time': 1,
                  },
                ],
              });
            }),
        );
        final song = const Song(
          id: 186016,
          name: '晴天',
          artists: '周杰伦',
          album: '',
          duration: 0,
          source: SongSource.netease,
        );
        final first = await api.commentPage(song, limit: 1);
        expect(first.hot.single.isHot, isTrue);
        expect(first.comments.single.content, 'new');
        expect(first.total, 100);
        expect(first.hasMore, isTrue);
        final second = await api.commentPage(song, limit: 1, offset: 1);
        expect(second.hot, isEmpty);
        expect(second.comments.single.content, 'newer');
        expect(calls, 2);
        expect(await api.comments(song, limit: 1, offset: 1), hasLength(1));
      },
    );

    test('artistSongs pages until limit and dedupes', () async {
      var page = 0;
      final api = NetEaseApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter((options) {
            expect(options.uri.path, '/weapi/artist/songs');
            final current = page++;
            // 第二页重复返回第一首 + 新增 15 首（共 45），验证去重与提前停止。
            return jsonBody({
              'code': 200,
              'songs': [
                for (var i = 0; i < (current == 0 ? 30 : 16); i++)
                  {
                    'id': current == 0 ? i + 1 : (i == 0 ? 1 : 30 + i),
                    'name': 's$i',
                    'ar': [
                      {'id': 6452, 'name': '周杰伦'},
                    ],
                  },
              ],
            });
          }),
      );
      final songs = await api.artistSongs(6452, limit: 45);
      expect(songs, hasLength(45));
      expect(songs.first.neteaseArtistId, 6452);
      expect(songs.map((s) => s.id).toSet(), hasLength(45));
      expect(page, 2);
    });

    test('artistInfo falls back to artist/head and maps counts', () async {
      final paths = <String>[];
      final api = NetEaseApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter((options) {
            paths.add(options.uri.path);
            if (options.uri.path.contains('/v1/artist/')) {
              return jsonBody({'code': 400, 'msg': 'nope'});
            }
            return jsonBody({
              'code': 200,
              'artist': {
                'id': 6452,
                'name': '周杰伦',
                'cover': 'http://p1/x.jpg',
                'albumSize': 49,
                'musicSize': 1904,
                'mvSize': 286,
                'briefDesc': '简介',
                'alias': ['Jay'],
              },
            });
          }),
      );
      final info = await api.artistInfo(6452);
      expect(info.name, '周杰伦');
      expect(info.avatarUrl, 'https://p1/x.jpg');
      expect(info.albumCount, 49);
      expect(info.songCount, 1904);
      expect(paths, [
        '/weapi/v1/artist/6452',
        '/eapi/v1/artist/6452',
        '/weapi/artist/head',
      ]);
    });

    test('albumDetail parses album meta + songs', () async {
      final api = NetEaseApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter(
            (options) => jsonBody({
              'code': 200,
              'album': {
                'id': 18905,
                'name': '叶惠美',
                'picUrl': 'https://p1/c.jpg',
                'artist': {'id': 6452, 'name': '周杰伦'},
                'publishTime': 1056019200000,
                'company': '杰威尔',
                'description': 'd',
                'size': 2,
              },
              'songs': [
                {
                  'id': 186016,
                  'name': '晴天',
                  'ar': [
                    {'id': 6452, 'name': '周杰伦'},
                  ],
                  'al': {'id': 18905, 'name': '叶惠美'},
                  'dt': 269000,
                },
              ],
            }),
          ),
      );
      final album = await api.albumDetail(18905);
      expect(album.name, '叶惠美');
      expect(album.artistId, '6452');
      expect(album.publishTime, 1056019200000);
      expect(album.company, '杰威尔');
      expect(album.songs.single.neteaseAlbumId, 18905);
      expect(album.trackCount, 2);
    });

    test(
      'cloud playlist APIs throw typed unauthorized when logged out',
      () async {
        final api = NetEaseApi(
          dio: Dio()
            ..httpClientAdapter = FakeAdapter((_) => jsonBody({'code': 200})),
        );
        await expectLater(
          api.userPlaylists(),
          throwsA(
            isA<ApiException>().having(
              (e) => e.isUnauthorized,
              'isUnauthorized',
              isTrue,
            ),
          ),
        );
        await expectLater(
          api.createPlaylist('x'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.isUnauthorized,
              'isUnauthorized',
              isTrue,
            ),
          ),
        );
        await expectLater(
          api.deletePlaylist(1),
          throwsA(
            isA<ApiException>().having(
              (e) => e.isUnauthorized,
              'isUnauthorized',
              isTrue,
            ),
          ),
        );
      },
    );

    test(
      'createPlaylist maps code 301 to unauthorized and returns new id',
      () async {
        var response = <String, dynamic>{'code': 301};
        final api = NetEaseApi(
          dio: Dio()
            ..httpClientAdapter = FakeAdapter((options) {
              // 模拟登录态：MUSIC_U cookie 由 importCookies 注入后才会出现在表单外的 Cookie 头里
              return jsonBody(response);
            }),
        );
        api.importCookies({'MUSIC_U': 'fake-music-u', '__csrf': 'csrf'});
        await expectLater(
          api.createPlaylist('新歌单'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.isUnauthorized,
              'isUnauthorized',
              isTrue,
            ),
          ),
        );
        response = {
          'code': 200,
          'id': 715445456,
          'playlist': {'id': 715445456},
        };
        expect(await api.createPlaylist('新歌单', privacy: true), 715445456);
        response = {'code': 502, 'message': '重复的歌单名'};
        await expectLater(
          api.createPlaylist('新歌单'),
          throwsA(
            isA<ApiException>().having((e) => e.message, 'message', '重复的歌单名'),
          ),
        );
      },
    );

    test(
      'userPlaylists resolves the account first and parses playlists',
      () async {
        final paths = <String>[];
        final api = NetEaseApi(
          dio: Dio()
            ..httpClientAdapter = FakeAdapter((options) {
              paths.add(options.uri.path);
              if (options.uri.path.contains('account')) {
                return jsonBody({
                  'code': 200,
                  'profile': {'userId': 32953014, 'nickname': 'me'},
                });
              }
              return jsonBody({
                'code': 200,
                'playlist': [
                  {
                    'id': 1,
                    'name': '我喜欢的音乐',
                    'specialType': 5,
                    'trackCount': 3,
                  },
                  {
                    'id': 2,
                    'name': '歌单A',
                    'creator': {'nickname': 'me'},
                    'description': 'd',
                    'tags': ['华语'],
                  },
                ],
              });
            }),
        );
        api.importCookies({'MUSIC_U': 'fake'});
        final playlists = await api.userPlaylists();
        expect(paths, ['/weapi/w/nuser/account/get', '/weapi/user/playlist']);
        expect(playlists.map((p) => p.id), [1, 2]);
        expect(playlists.last.tags, ['华语']);
        // 指定 uid 时不再请求账号信息
        paths.clear();
        await api.userPlaylists(uid: 42);
        expect(paths, ['/weapi/user/playlist']);
      },
    );
  });

  group('QQMusicApi (fake dio)', () {
    const song = Song(
      id: 97773,
      name: '晴天',
      artists: '周杰伦',
      album: '叶惠美',
      duration: 269,
      source: SongSource.qq,
    );

    test('commentPage uses numeric songid, hot on first page only, page from offset', () async {
      final pages = <String>[];
      final api = QQMusicApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter((options) {
            final query = options.uri.queryParameters;
            expect(options.uri.path, contains('fcg_global_comment_h5.fcg'));
            expect(query['topid'], '97773');
            pages.add(query['pagenum']!);
            final first = query['pagenum'] == '0';
            return jsonBody({
              'code': 0,
              if (first)
                'hot_comment': {
                  'commentlist': [
                    {
                      'rootcommentid': 'h1',
                      'commentid': 'h1',
                      'rootcommentcontent': '热评',
                      'nick': '@A',
                      'time': 100,
                      'praisenum': 5,
                    },
                  ],
                },
              'comment': {
                'commenttotal': 60,
                // QQ 原始数据普通评论也常带 is_hot=1，不能因此分到热评栏
                'commentlist': [
                  {
                    'rootcommentid': 'c1',
                    'commentid': 'c${first ? 1 : 2}',
                    'rootcommentcontent': '普通',
                    'nick': 'B',
                    'time': 200,
                    'is_hot': 1,
                  },
                ],
              },
            });
          }),
      );
      final first = await api.commentPage(song, limit: 25);
      expect(first.hot.single.content, '热评');
      expect(first.comments.single.content, '普通');
      expect(first.total, 60);
      expect(first.hasMore, isTrue);
      final second = await api.commentPage(song, limit: 25, offset: 25);
      expect(second.hot, isEmpty);
      expect(second.comments.single.id, endsWith('_c2'));
      expect(pages, ['0', '1']);
    });

    test('comments rejects hashed ids and clamps page size to 25', () async {
      final api = QQMusicApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter((options) {
            expect(options.uri.queryParameters['pagesize'], '25');
            return jsonBody({
              'code': 0,
              'comment': {'commentlist': [], 'commenttotal': 0},
            });
          }),
      );
      await expectLater(
        api.comments(
          const Song(
            id: 12345678901234567,
            name: 'x',
            artists: '',
            album: '',
            duration: 0,
            source: SongSource.qq,
          ),
        ),
        throwsA(isA<ApiException>()),
      );
      expect(await api.comments(song, limit: 100), isEmpty);
    });

    test('albumDetail parses fcg_v8_album_info_cp and falls back to search for non-mid ids', () async {
      final api = QQMusicApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter((options) {
            if (options.uri.path.contains('fcg_v8_album_info_cp')) {
              expect(options.uri.queryParameters['albummid'], '003RMaRI1iFoYd');
              return jsonBody({
                'code': 0,
                'data': {
                  'name': '周杰伦的床边故事',
                  'aDate': '2016-06-24',
                  'company': '杰威尔音乐有限公司',
                  'desc': '简介',
                  'total_song_num': 10,
                  'singername': '周杰伦',
                  'singermid': '0025NhlN2yWrP4',
                  'list': [
                    {
                      'songid': 107192078,
                      'songmid': '003OUlho2HcRHC',
                      'songname': '告白气球',
                      'singer': [
                        {'id': 4558, 'mid': '0025NhlN2yWrP4', 'name': '周杰伦'},
                      ],
                      'albumid': 1458791,
                      'albummid': '003RMaRI1iFoYd',
                      'albumname': '周杰伦的床边故事',
                      'interval': 215,
                      'pay': {'pay_play': 1},
                    },
                  ],
                },
              });
            }
            // search fallback (smartbox → fcg_play_single_song)
            if (options.uri.host == 'c.y.qq.com' &&
                options.uri.path.contains('smartbox')) {
              return jsonBody({
                'code': 0,
                'data': {
                  'song': {
                    'itemlist': [
                      {
                        'mid': '003OUlho2HcRHC',
                        'name': '告白气球',
                        'singer': '周杰伦',
                      },
                    ],
                  },
                },
              });
            }
            return jsonBody({
              'code': 0,
              'data': [
                {
                  'songid': 107192078,
                  'songmid': '003OUlho2HcRHC',
                  'songname': '告白气球',
                  'singer': [
                    {'mid': '0025NhlN2yWrP4', 'name': '周杰伦'},
                  ],
                  'albummid': '003RMaRI1iFoYd',
                  'albumname': '周杰伦的床边故事',
                  'interval': 215,
                },
              ],
            });
          }),
      );
      final album = await api.albumDetail('003RMaRI1iFoYd');
      expect(album.name, '周杰伦的床边故事');
      expect(
        album.publishTime,
        DateTime.utc(2016, 6, 23, 16).millisecondsSinceEpoch,
      );
      expect(album.company, '杰威尔音乐有限公司');
      expect(album.songs.single.qqSingerMid, '0025NhlN2yWrP4');
      expect(album.songs.single.isVip, isTrue);

      final fallback = await api.albumDetail(
        'qq-album-0-周杰伦的床边故事',
        name: '周杰伦的床边故事',
        artistName: '周杰伦',
      );
      expect(fallback.songs, hasLength(1));
      expect(fallback.songs.single.album, '周杰伦的床边故事');
    });

    test('artistAlbums uses singermid param and parses albumMID / pubTime / song_count', () async {
      final api = QQMusicApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter((options) {
            expect(options.uri.queryParameters['singermid'], '0025NhlN2yWrP4');
            expect(options.uri.queryParameters['singer_mid'], isNull);
            return jsonBody({
              'code': 0,
              'data': {
                'singer_name': '周杰伦',
                'total': 43,
                'list': [
                  {
                    'albumID': '1458791',
                    'albumMID': '003RMaRI1iFoYd',
                    'albumName': '周杰伦的床边故事',
                    'pubTime': '2016-06-24',
                    'latest_song': {'song_count': 10},
                    'singers': [
                      {
                        'singer_id': '4558',
                        'singer_mid': '0025NhlN2yWrP4',
                        'singer_name': '周杰伦',
                      },
                    ],
                  },
                ],
              },
            });
          }),
      );
      final albums = await api.artistAlbums('0025NhlN2yWrP4');
      expect(albums.single.id, '003RMaRI1iFoYd');
      expect(albums.single.artistId, '0025NhlN2yWrP4');
      expect(albums.single.trackCount, 10);
      expect(
        albums.single.publishTime,
        DateTime.utc(2016, 6, 23, 16).millisecondsSinceEpoch,
      );
    });

    test(
      'artistSongs aggregates hot albums when track endpoint is gone',
      () async {
        final api = QQMusicApi(
          dio: Dio()
            ..httpClientAdapter = FakeAdapter((options) {
              if (options.uri.path.contains('fcg_v8_singer_track_cp')) {
                return ResponseBody.fromString('', 404);
              }
              if (options.uri.path.contains('fcg_v8_singer_album')) {
                return jsonBody({
                  'code': 0,
                  'data': {
                    'list': [
                      {'albumMID': 'A1', 'albumName': '专辑一'},
                      {'albumMID': 'A2', 'albumName': '专辑二'},
                    ],
                  },
                });
              }
              if (options.uri.path.contains('fcg_v8_album_info_cp')) {
                final mid = options.uri.queryParameters['albummid'];
                return jsonBody({
                  'code': 0,
                  'data': {
                    'name': '专辑$mid',
                    'list': [
                      {
                        'songid': mid == 'A1' ? 1 : 2,
                        'songmid': 'm$mid',
                        'songname': '歌$mid',
                        'singer': [
                          {'name': '周杰伦'},
                        ],
                        'interval': 100,
                      },
                      if (mid == 'A2')
                        {
                          'songid': 1,
                          'songmid': 'mA1',
                          'songname': '歌A1',
                          'singer': [
                            {'name': '周杰伦'},
                          ],
                        },
                    ],
                  },
                });
              }
              return jsonBody({
                'code': 0,
                'data': {
                  'song': {'list': []},
                },
              });
            }),
        );
        final songs = await api.artistSongs(
          '0025NhlN2yWrP4',
          name: '周杰伦',
          limit: 10,
        );
        expect(songs.map((s) => s.name), ['歌A1', '歌A2']);
      },
    );

    test('userPlaylists / createPlaylist / deletePlaylist throw unauthorized when logged out', () async {
      final api = QQMusicApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter((_) => jsonBody({'code': 0})),
      );
      for (final call in [
        () => api.userPlaylists(),
        () => api.createPlaylist('x'),
        () => api.deletePlaylist(1),
      ]) {
        await expectLater(
          call(),
          throwsA(
            isA<ApiException>().having(
              (e) => e.isUnauthorized,
              'isUnauthorized',
              isTrue,
            ),
          ),
        );
      }
    });

    test(
      'userPlaylists inserts 我的喜欢 first and filters directory-only entries',
      () async {
        final api = QQMusicApi(
          dio: Dio()
            ..httpClientAdapter = FakeAdapter((options) {
              if (options.uri.path.contains('fcg_user_created_diss')) {
                return jsonBody({
                  'code': 0,
                  'data': {
                    'disslist': [
                      {'dirid': 201, 'dissname': '我喜欢', 'song_cnt': 9},
                      {
                        'dissid': 801,
                        'diss_name': 'B 歌单',
                        'logo': '//y.gtimg.cn/b.jpg',
                        'song_cnt': 2,
                      },
                      {'dissid': 802, 'dissname': 'A 歌单'},
                      {'dirid': 5, 'dissname': '目录项'},
                    ],
                  },
                });
              }
              if (options.uri.path.contains('musicu.fcg')) {
                return jsonBody({
                  'code': 0,
                  'req_1': {
                    'code': 0,
                    'data': {'v_playlist': []},
                  },
                });
              }
              return jsonBody({
                'code': 0,
                'data': {'cdlist': []},
              });
            }),
        );
        api.importCookies({'uin': '123456789', 'qqmusic_key': 'key'});
        final playlists = await api.userPlaylists();
        expect(playlists.first.id, QQMusicApi.qqLikedPlaylistId);
        expect(playlists.first.name, '我的喜欢');
        expect(playlists.map((p) => p.name), ['我的喜欢', 'A 歌单', 'B 歌单']);
        expect(playlists.last.coverUrl, 'https://y.gtimg.cn/b.jpg');
      },
    );
  });

  group('KugouMusicApi (fake dio)', () {
    test('comments fall back from gateway failure to legacy commentsv2 by audio_id', () async {
      final requested = <String>[];
      final api = KugouMusicApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter((options) {
            if (options.uri.path.contains('/mcomment/')) {
              requested.add('gateway');
              return ResponseBody.fromString('<html>502</html>', 502);
            }
            expect(options.uri.host, 'm.comment.service.kugou.com');
            requested.add(
              'legacy:${options.uri.queryParameters['childrenid']}',
            );
            return jsonBody({
              'status': 1,
              'err_code': 0,
              'count': 714780,
              'list': [
                {
                  'id': '1',
                  'content': 'a',
                  'user_name': 'u',
                  'addtime': '2026-12-25 23:03:58',
                  'like': {'likenum': 1},
                },
                {'id': '1', 'content': 'dup', 'user_name': 'u'},
                {
                  'id': '2',
                  'content': 'b',
                  'user_name': 'v',
                  'score': 1798211040,
                },
              ],
            });
          }),
      );
      const song = Song(
        id: 1,
        name: '晴天',
        artists: '周杰伦',
        album: '叶惠美',
        duration: 269,
        source: SongSource.kugou,
        kugouHash: 'B3A5',
        kugouAlbumAudioId: '32100650',
        kugouAudioId: '20505418',
      );
      final page = await api.commentPage(song, limit: 20);
      expect(requested, ['gateway', 'legacy:20505418']);
      expect(page.total, 714780);
      expect(page.hot, hasLength(2));
      expect(page.hot.every((c) => c.isHot), isTrue);
      expect(page.comments, isEmpty);
      expect(page.hasMore, isTrue);
      final second = await api.commentPage(song, limit: 20, offset: 20);
      expect(second.hot, isEmpty);
      expect(second.comments, hasLength(2));
    });

    test('comments throw a typed error when no id is available', () async {
      final api = KugouMusicApi(
        dio: Dio()..httpClientAdapter = FakeAdapter((_) => jsonBody({})),
      );
      await expectLater(
        api.comments(
          const Song(
            id: 1,
            name: 'x',
            artists: '',
            album: '',
            duration: 0,
            source: SongSource.kugou,
          ),
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test('artistSongs parses openapi complete-track rows and carries singer/audio ids', () async {
      final api = KugouMusicApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter((options) {
            expect(options.uri.path, '/openapi/kmr/v2/audio_group/author');
            expect(options.uri.queryParameters['author_id'], '3520');
            expect(options.uri.queryParameters['signature'], hasLength(32));
            expect(options.headers['kg-tid'], '36');
            return jsonBody({
              'status': 1,
              'data': {
                'total': 1904,
                'songs': [
                  {
                    'audio_name': '晴天',
                    'album_audio_id': 32100650,
                    'audio_id': 20505418,
                    'album_id': 966846,
                    'author_id': 3520,
                    'authors': [
                      {
                        'base': {
                          'author_id': 3520,
                          'author_name': '周杰伦',
                          'avatar': 'http://singerimg.kugou.com/{size}/a.jpg',
                        },
                      },
                    ],
                    'audio_info': {
                      'hash': 'B3A52A7A958BF0AED0EBFBA2E9A818B7',
                      'timelength': 269000,
                    },
                    'copyright': {
                      'trans_param_departed': {
                        'union_cover':
                            'http://imge.kugou.com/stdmusic/{size}/c.jpg',
                      },
                    },
                    'goods_info': {'audio_pay_type': 3},
                  },
                ],
              },
            });
          }),
      );
      final songs = await api.artistSongs('3520');
      final song = songs.single;
      expect(song.name, '晴天');
      expect(song.artists, '周杰伦');
      expect(song.duration, 269);
      expect(song.kugouHash, 'B3A52A7A958BF0AED0EBFBA2E9A818B7');
      expect(song.kugouAudioId, '20505418');
      expect(song.kugouSingerId, '3520');
      expect(song.kugouAlbumId, '966846');
      expect(song.coverUrl, 'https://imge.kugou.com/stdmusic/300/c.jpg');
      expect(song.isVip, isTrue);
    });

    test(
      'artistAlbums parses singer/album rows with KG tags stripped',
      () async {
        final api = KugouMusicApi(
          dio: Dio()
            ..httpClientAdapter = FakeAdapter((options) {
              expect(options.uri.path, '/api/v3/singer/album');
              expect(options.headers['x-router'], 'mobilecdn.kugou.com');
              return ResponseBody.fromString(
                '<!--KG_TAG_RES_START-->{"data":{"total":49,"info":[{"albumid":179652761,"albumname":"太阳之子","singername":"周杰伦","singerid":3520,"songcount":13,"publishtime":"2026-03-25 00:00:00","imgurl":"http://imge.kugou.com/stdmusic/{size}/a.jpg"}]}}<!--KG_TAG_RES_END-->',
                200,
              );
            }),
        );
        final albums = await api.artistAlbums('3520');
        expect(albums.single.id, '179652761');
        expect(albums.single.trackCount, 13);
        expect(albums.single.artistId, '3520');
        expect(
          albums.single.publishTime,
          DateTime.utc(2026, 3, 24, 16).millisecondsSinceEpoch,
        );
        expect(
          albums.single.coverUrl,
          'https://imge.kugou.com/stdmusic/400/a.jpg',
        );
      },
    );

    test('albumDetail loads info + paged songs through the gateway', () async {
      final paths = <String>[];
      final api = KugouMusicApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter((options) {
            paths.add(
              '${options.uri.path}?page=${options.uri.queryParameters['page']}',
            );
            if (options.uri.path == '/api/v3/album/info') {
              return ResponseBody.fromString(
                '<!--KG_TAG_RES_START-->{"data":{"albumid":179652761,"albumname":"太阳之子","singerid":3520,"singername":"周杰伦","songcount":13,"publishtime":"2026-03-25 00:00:00","intro":"简介","imgurl":"http://imge.kugou.com/stdmusic/{size}/a.jpg"}}<!--KG_TAG_RES_END-->',
                200,
              );
            }
            expect(options.uri.queryParameters['albumid'], '179652761');
            final page = options.uri.queryParameters['page'];
            final base = page == '1' ? 0 : 100;
            return ResponseBody.fromString(
              '<!--KG_TAG_RES_START-->{"data":{"total":113,"info":${jsonEncode([
                for (var i = 0; i < (page == '1' ? 100 : 13); i++) {
                    'hash': 'H${base + i}',
                    '320hash': 'HQ$i',
                    'album_id': '179652761',
                    'album_audio_id': 855700699 + base + i,
                    'audio_id': 1105012532 + base + i,
                    'duration': 297,
                    'filename': '周杰伦 - 太阳之子',
                    'pay_type': 3,
                    'privilege': 10,
                    'trans_param': {'union_cover': 'http://imge.kugou.com/stdmusic/{size}/c.jpg'},
                  },
              ])}}}<!--KG_TAG_RES_END-->',
              200,
            );
          }),
      );
      final album = await api.albumDetail('179652761');
      expect(album.name, '太阳之子');
      expect(album.description, '简介');
      expect(album.artistId, '3520');
      expect(album.songs, hasLength(113));
      expect(album.songs.first.name, '太阳之子');
      expect(album.songs.first.artists, '周杰伦');
      expect(album.songs.first.duration, 297);
      expect(album.songs.first.kugouAlbumId, '179652761');
      expect(paths, [
        '/api/v3/album/info?page=null',
        '/api/v3/album/song?page=1',
        '/api/v3/album/song?page=2',
      ]);
    });

    test('userPlaylists throws unauthorized when logged out and parses lists when logged in', () async {
      final api = KugouMusicApi(
        dio: Dio()
          ..httpClientAdapter = FakeAdapter((options) {
            expect(options.uri.path, '/v7/get_all_list');
            expect(options.method, 'POST');
            expect(options.headers['x-router'], 'cloudlist.service.kugou.com');
            expect(options.uri.queryParameters['signature'], hasLength(32));
            return jsonBody({
              'status': 1,
              'error_code': 0,
              'data': {
                'lists': [
                  {
                    'listid': 501,
                    'name': '我的收藏',
                    'pic': 'http://imge.kugou.com/{size}/p.jpg',
                    'count': 12,
                  },
                  {'listid': 501, 'name': 'dup'},
                  {'id': 502, 'listname': ' driving ', 'song_count': 3},
                ],
              },
            });
          }),
      );
      await expectLater(
        api.userPlaylists(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.isUnauthorized,
            'isUnauthorized',
            isTrue,
          ),
        ),
      );
      api.importAuth({'userid': '123456', 'token': 'tok'});
      final playlists = await api.userPlaylists();
      expect(playlists.map((p) => p.id), [501, 502]);
      expect(playlists.first.coverUrl, 'https://imge.kugou.com/240/p.jpg');
      expect(playlists.first.trackCount, 12);
    });

    test(
      'userPlaylists maps login-expired responses to unauthorized',
      () async {
        final api = KugouMusicApi(
          dio: Dio()
            ..httpClientAdapter = FakeAdapter(
              (_) =>
                  jsonBody({'status': 0, 'error_code': 20001, 'error': '登录失效'}),
            ),
        )..importAuth({'userid': '1', 'token': 't'});
        await expectLater(
          api.userPlaylists(),
          throwsA(
            isA<ApiException>().having(
              (e) => e.isUnauthorized,
              'isUnauthorized',
              isTrue,
            ),
          ),
        );
      },
    );
  });
}
