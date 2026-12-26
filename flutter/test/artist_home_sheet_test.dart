import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/theme/glass_theme.dart';
import 'package:glass_music/core/widgets/glass_kit.dart';
import 'package:glass_music/data/api/api_exception.dart';
import 'package:glass_music/data/api/api_providers.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/api/qq_api.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/artist/artist_home_sheet.dart';
import 'package:glass_music/features/common/song_tile.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:glass_music/services/playback/playback_providers.dart';
import 'package:glass_music/services/playback/playback_service.dart';
import 'package:material_ui/material_ui.dart';

Song _song(int id, String name) => Song(
  id: id,
  name: name,
  artists: '周杰伦',
  album: '范特西',
  duration: 240,
  source: SongSource.netease,
);

class _FakeNetEaseApi extends NetEaseApi {
  _FakeNetEaseApi({this.artists = const []});

  final List<ArtistBrief> artists;
  final List<int> infoRequests = [];

  @override
  Future<List<ArtistBrief>> searchArtists(
    String keyword, {
    int limit = 30,
  }) async => artists;

  @override
  Future<ArtistDetail> artistInfo(int artistId) async {
    infoRequests.add(artistId);
    return ArtistDetail(
      id: '$artistId',
      name: '周杰伦',
      source: SongSource.netease,
      alias: const ['Jay'],
      songCount: 300,
      albumCount: 20,
      description: '华语流行歌手',
    );
  }

  @override
  Future<List<Song>> artistSongs(
    int artistId, {
    int limit = 120,
    String? name,
  }) async => [_song(1, '夜曲'), _song(2, '晴天')];

  @override
  Future<List<AlbumBrief>> artistAlbums(int artistId, {int limit = 50}) async =>
      const [
        AlbumBrief(
          id: '11',
          name: '范特西',
          artistName: '周杰伦',
          trackCount: 10,
          source: SongSource.netease,
        ),
      ];
}

/// QQ 风控场景：GetArtistInfo / 专辑接口报错，热门歌曲为空，按歌手名搜索也为空。
class _FakeQQApi extends QQMusicApi {
  _FakeQQApi({this.artists = const []});

  final List<ArtistBrief> artists;
  final List<String> songRequests = [];

  @override
  Future<List<ArtistBrief>> searchArtists(
    String keyword, {
    int limit = 30,
  }) async => artists;

  @override
  Future<ArtistDetail> artistInfo(String singerMid, {String? name}) async {
    throw ApiException('获取 QQ 音乐歌手信息失败');
  }

  @override
  Future<List<Song>> artistSongs(
    String singerMid, {
    String? name,
    int limit = 120,
  }) async {
    songRequests.add(singerMid);
    return const [];
  }

  @override
  Future<List<Song>> searchSongs(
    String keyword, {
    int limit = 30,
    int offset = 0,
  }) async => const [];

  @override
  Future<List<AlbumBrief>> artistAlbums(
    String singerMid, {
    String? name,
    int limit = 30,
    String order = 'time',
  }) async => throw ApiException('风控');
}

Future<void> _pumpSheet(
  WidgetTester tester, {
  required NetEaseApi netease,
  required QQMusicApi qq,
  required String artistName,
  required SongSource source,
  String? artistId,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        netEaseApiProvider.overrideWithValue(netease),
        qqMusicApiProvider.overrideWithValue(qq),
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
          body: ArtistHomeSheet(
            artistName: artistName,
            source: source,
            artistId: artistId,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// 按文本 + 字号定位头部文字（歌曲行副标题会重复歌手名）。
Finder _headerText(String text, double fontSize) => find.byWidgetPredicate(
  (widget) =>
      widget is Text &&
      widget.data == text &&
      widget.style?.fontSize == fontSize,
);

void main() {
  testWidgets(
    'netease artist home resolves the artist by name and renders all sections',
    (tester) async {
      final api = _FakeNetEaseApi(
        artists: const [
          ArtistBrief(id: '6452', name: '周杰伦', source: SongSource.netease),
        ],
      );
      await _pumpSheet(
        tester,
        netease: api,
        qq: _FakeQQApi(),
        artistName: '周杰伦',
        source: SongSource.netease,
      );

      expect(find.byType(GlassLoadingState), findsNothing);
      expect(find.byType(GlassErrorState), findsNothing);
      expect(api.infoRequests, [6452]);
      // 标题 + 完成
      expect(find.text('歌手主页'), findsOneWidget);
      expect(find.text('完成'), findsOneWidget);
      // 头部：名称（20pt 粗体）/ 别名 / 热门歌曲与专辑数 / 简介
      expect(_headerText('周杰伦', 20), findsOneWidget);
      expect(find.text('Jay'), findsOneWidget);
      expect(find.text('热门歌曲 2 首 · 专辑 1 张'), findsOneWidget);
      expect(find.text('华语流行歌手'), findsOneWidget);
      // 热门歌曲区
      expect(find.text('热门歌曲'), findsOneWidget);
      expect(find.text('播放全部'), findsOneWidget);
      expect(find.text('随机播放'), findsOneWidget);
      expect(find.text('搜索歌手歌曲'), findsOneWidget);
      expect(find.byType(SongTile), findsNWidgets(2));
      expect(find.text('夜曲'), findsOneWidget);
      expect(find.text('晴天'), findsOneWidget);
      // 专辑区（点击打开专辑详情）
      expect(find.text('专辑'), findsOneWidget);
      expect(find.text('范特西'), findsOneWidget);
      expect(find.text('10 首'), findsOneWidget);

      // 本地搜索过滤歌曲
      await tester.enterText(find.byType(TextField), '夜');
      await tester.pump();
      expect(find.byType(SongTile), findsOneWidget);
      expect(find.text('夜曲'), findsOneWidget);
      expect(find.text('晴天'), findsNothing);
    },
  );

  testWidgets(
    'QQ artist home degrades gracefully when info and albums are blocked',
    (tester) async {
      final api = _FakeQQApi(
        artists: const [
          ArtistBrief(id: 'mid1', name: '周杰伦', source: SongSource.qq),
        ],
      );
      await _pumpSheet(
        tester,
        netease: _FakeNetEaseApi(),
        qq: api,
        artistName: '周杰伦',
        source: SongSource.qq,
        artistId: 'mid1',
      );

      expect(find.byType(GlassLoadingState), findsNothing);
      expect(find.byType(GlassErrorState), findsNothing);
      expect(api.songRequests, ['mid1']);
      expect(find.text('歌手主页'), findsOneWidget);
      expect(find.text('周杰伦'), findsOneWidget);
      expect(find.text('热门歌曲 · 0 首'), findsOneWidget);
      expect(find.text('暂无歌曲'), findsOneWidget);
      expect(find.text('暂无专辑'), findsOneWidget);
      expect(find.text('播放全部'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets(
    'artist home shows the error state when the artist cannot be found',
    (tester) async {
      var searches = 0;
      final api = _NotFoundNetEaseApi(onSearch: () => searches++);
      await _pumpSheet(
        tester,
        netease: api,
        qq: _FakeQQApi(),
        artistName: '不存在的歌手',
        source: SongSource.netease,
      );

      expect(find.byType(GlassErrorState), findsOneWidget);
      expect(find.text('未找到歌手「不存在的歌手」'), findsOneWidget);
      expect(searches, 1);

      await tester.tap(find.text('重试'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(searches, 2);
    },
  );
}

class _NotFoundNetEaseApi extends NetEaseApi {
  _NotFoundNetEaseApi({required this.onSearch});

  final VoidCallback onSearch;

  @override
  Future<List<ArtistBrief>> searchArtists(
    String keyword, {
    int limit = 30,
  }) async {
    onSearch();
    return const [];
  }
}
