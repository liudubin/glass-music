import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/theme/glass_theme.dart';
import 'package:glass_music/data/api/api_providers.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/common/song_tile.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:glass_music/services/playback/playback_providers.dart';
import 'package:glass_music/services/playback/playback_service.dart';
import 'package:material_ui/material_ui.dart';

/// 伪造网易云接口，覆盖歌曲操作单会用到的评论 / 专辑 / 歌手接口并记录调用。
class _FakeNetEaseApi extends NetEaseApi {
  final List<int> commentOffsets = [];
  final List<int> albumRequests = [];
  final List<int> artistRequests = [];

  @override
  Future<SongCommentPage> commentPage(
    Song song, {
    int limit = 20,
    int offset = 0,
  }) async {
    commentOffsets.add(offset);
    return const SongCommentPage();
  }

  @override
  Future<AlbumDetail> albumDetail(int albumId) async {
    albumRequests.add(albumId);
    return AlbumDetail(
      id: '$albumId',
      name: '范特西',
      artistName: '周杰伦',
      source: SongSource.netease,
      songs: const [
        Song(
          id: 2,
          name: '简单爱',
          artists: '周杰伦',
          album: '范特西',
          duration: 240,
          source: SongSource.netease,
          neteaseAlbumId: 5,
        ),
      ],
    );
  }

  @override
  Future<List<ArtistBrief>> searchArtists(
    String keyword, {
    int limit = 30,
  }) async => const [
    ArtistBrief(id: '6452', name: '周杰伦', source: SongSource.netease),
  ];

  @override
  Future<ArtistDetail> artistInfo(int artistId) async =>
      ArtistDetail(id: '$artistId', name: '周杰伦', source: SongSource.netease);

  @override
  Future<List<Song>> artistSongs(
    int artistId, {
    int limit = 120,
    String? name,
  }) async {
    artistRequests.add(artistId);
    return const [];
  }

  @override
  Future<List<AlbumBrief>> artistAlbums(int artistId, {int limit = 50}) async =>
      const [];
}

const _song = Song(
  id: 1,
  name: '夜曲',
  artists: '周杰伦',
  album: '范特西',
  duration: 240,
  source: SongSource.netease,
  neteaseArtistId: 6452,
  neteaseAlbumId: 5,
);

Future<_FakeNetEaseApi> _pumpTile(
  WidgetTester tester,
  Song song, {
  _FakeNetEaseApi? api,
}) async {
  final fake = api ?? _FakeNetEaseApi();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        netEaseApiProvider.overrideWithValue(fake),
        playerStateProvider.overrideWith(
          (ref) => Stream<PlaybackSnapshot>.value(const PlaybackSnapshot()),
        ),
        playerPositionProvider.overrideWith(
          (ref) => Stream<PlayerPosition>.value(const PlayerPosition()),
        ),
      ],
      child: MaterialApp(
        theme: GlassTheme.light(GlassAccent.amber),
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(
          body: ListView(children: [SongTile(song: song)]),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

Future<void> _openActions(WidgetTester tester) async {
  await tester.longPress(find.text('夜曲'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('long-press opens the action sheet with all feature entries', (
    tester,
  ) async {
    await _pumpTile(tester, _song);
    await _openActions(tester);

    for (final label in const [
      '下一首播放',
      '立即播放',
      '加入播放队列',
      '添加到歌单',
      '下载歌曲',
      '查看歌手主页',
      '查看专辑',
      '查看评论',
      '收藏',
    ]) {
      expect(find.text(label), findsOneWidget, reason: 'missing entry: $label');
    }
  });

  testWidgets('view comments opens the comments sheet for that song', (
    tester,
  ) async {
    final api = await _pumpTile(tester, _song);
    await _openActions(tester);

    await tester.tap(find.text('查看评论'));
    await tester.pumpAndSettle();

    expect(api.commentOffsets, [0]);
    expect(find.text('暂无评论'), findsOneWidget);
    // 底层歌曲行 + 评论弹层歌曲头部
    expect(find.text('夜曲'), findsNWidgets(2));
  });

  testWidgets('view album opens the album detail sheet for the song album', (
    tester,
  ) async {
    final api = await _pumpTile(tester, _song);
    await _openActions(tester);

    await tester.tap(find.text('查看专辑'));
    await tester.pumpAndSettle();

    expect(api.albumRequests, [5]);
    expect(find.text('范特西'), findsWidgets);
    expect(find.text('简单爱'), findsOneWidget);
    expect(find.text('播放全部'), findsOneWidget);
  });

  testWidgets('view artist opens the artist home sheet of the first singer', (
    tester,
  ) async {
    final api = await _pumpTile(tester, _song);
    await _openActions(tester);

    await tester.tap(find.text('查看歌手主页'));
    await tester.pumpAndSettle();

    expect(api.artistRequests, [6452]);
    expect(find.text('歌手主页'), findsOneWidget);
    expect(find.text('完成'), findsOneWidget);
    expect(find.text('暂无歌曲'), findsOneWidget);
    expect(find.text('暂无专辑'), findsOneWidget);
  });

  testWidgets(
    'hides album and comments entries when the song cannot resolve them',
    (tester) async {
      await _pumpTile(
        tester,
        const Song(
          id: 123456789012,
          name: '夜曲',
          artists: '歌手',
          album: '',
          duration: 240,
          source: SongSource.qq,
        ),
      );
      await _openActions(tester);

      expect(find.text('查看专辑'), findsNothing);
      expect(find.text('查看评论'), findsNothing);
      expect(find.text('查看歌手主页'), findsOneWidget);
      expect(find.text('下载歌曲'), findsOneWidget);
    },
  );
}
