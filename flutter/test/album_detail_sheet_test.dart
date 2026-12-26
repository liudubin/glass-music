import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/theme/glass_theme.dart';
import 'package:glass_music/core/widgets/glass_kit.dart';
import 'package:glass_music/data/api/api_exception.dart';
import 'package:glass_music/data/api/api_providers.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/common/song_tile.dart';
import 'package:glass_music/features/media/album_detail_sheet.dart';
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
  neteaseAlbumId: 5,
);

class _FakeNetEaseApi extends NetEaseApi {
  _FakeNetEaseApi({this.detail, this.searchResults = const []});

  final AlbumDetail? detail;
  final List<AlbumBrief> searchResults;
  final List<int> detailRequests = [];
  final List<String> searchRequests = [];

  @override
  Future<AlbumDetail> albumDetail(int albumId) async {
    detailRequests.add(albumId);
    final result = detail;
    if (result == null) throw ApiException('专辑信息加载失败');
    return AlbumDetail(
      id: '$albumId',
      name: result.name,
      coverUrl: result.coverUrl,
      artistName: result.artistName,
      publishTime: result.publishTime,
      company: result.company,
      description: result.description,
      songs: result.songs,
    );
  }

  @override
  Future<List<AlbumBrief>> searchAlbums(
    String keyword, {
    int limit = 30,
  }) async {
    searchRequests.add(keyword);
    return searchResults;
  }
}

Future<void> _pumpSheet(
  WidgetTester tester,
  _FakeNetEaseApi api,
  AlbumBrief album,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        netEaseApiProvider.overrideWithValue(api),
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
        home: Scaffold(body: AlbumDetailSheet(album: album)),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

const _album = AlbumBrief(
  id: '5',
  name: '范特西',
  artistName: '周杰伦',
  source: SongSource.netease,
);

AlbumDetail _detail({List<Song> songs = const []}) => AlbumDetail(
  id: '5',
  name: '范特西',
  artistName: '周杰伦',
  publishTime: DateTime(2001, 9, 14).millisecondsSinceEpoch,
  company: '阿尔发音乐',
  description: '第二张专辑',
  songs: songs,
);

/// 按文本 + 字号定位头部文字（歌曲行副标题会重复歌手名）。
Finder _headerText(String text, double fontSize) => find.byWidgetPredicate(
  (widget) =>
      widget is Text &&
      widget.data == text &&
      widget.style?.fontSize == fontSize,
);

void main() {
  testWidgets('album detail renders header meta, actions, search and songs', (
    tester,
  ) async {
    final api = _FakeNetEaseApi(
      detail: _detail(songs: [_song(1, '爱在西元前'), _song(2, '简单爱')]),
    );
    await _pumpSheet(tester, api, _album);

    expect(find.byType(GlassLoadingState), findsNothing);
    expect(find.byType(GlassErrorState), findsNothing);
    expect(api.detailRequests, [5]);
    expect(find.text('范特西'), findsNWidgets(2)); // 顶栏 + 头部卡
    // 头部卡歌手 13pt（歌曲行副标题也含歌手名）
    expect(_headerText('周杰伦', 13), findsOneWidget);
    expect(find.text('2001-09-14 · 阿尔发音乐'), findsOneWidget);
    expect(find.text('2 首'), findsOneWidget);
    expect(find.text('第二张专辑'), findsOneWidget);
    expect(find.text('播放全部'), findsOneWidget);
    expect(find.text('随机播放'), findsOneWidget);
    expect(find.text('搜索歌曲'), findsOneWidget);
    expect(find.byType(SongTile), findsNWidgets(2));
    expect(find.text('爱在西元前'), findsOneWidget);
    expect(find.text('简单爱'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '简单');
    await tester.pump();
    expect(find.byType(SongTile), findsOneWidget);
    expect(find.text('简单爱'), findsOneWidget);
    expect(find.text('爱在西元前'), findsNothing);
  });

  testWidgets(
    'album detail resolves a missing netease id through album search',
    (tester) async {
      final api = _FakeNetEaseApi(
        detail: _detail(songs: [_song(1, '爱在西元前')]),
        searchResults: const [
          AlbumBrief(
            id: '4',
            name: 'Jay',
            artistName: '周杰伦',
            source: SongSource.netease,
          ),
          AlbumBrief(
            id: '5',
            name: '范特西',
            artistName: '周杰伦',
            source: SongSource.netease,
          ),
        ],
      );
      await _pumpSheet(
        tester,
        api,
        const AlbumBrief(
          id: '',
          name: '范特西',
          artistName: '周杰伦',
          source: SongSource.netease,
        ),
      );

      expect(find.byType(GlassErrorState), findsNothing);
      expect(api.searchRequests, ['周杰伦 范特西']);
      expect(api.detailRequests, [5]);
      expect(find.byType(SongTile), findsOneWidget);
    },
  );

  testWidgets(
    'album detail shows an empty state with retry when the album has no songs',
    (tester) async {
      final api = _FakeNetEaseApi(detail: _detail());
      await _pumpSheet(tester, api, _album);

      expect(find.text('没有找到结果'), findsOneWidget);
      expect(find.byType(SongTile), findsNothing);
      await tester.tap(find.text('重试'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(api.detailRequests, [5, 5]);
    },
  );

  testWidgets('album detail shows the error state when loading fails', (
    tester,
  ) async {
    final api = _FakeNetEaseApi();
    await _pumpSheet(tester, api, _album);

    expect(find.byType(GlassErrorState), findsOneWidget);
    expect(find.text('专辑信息加载失败'), findsOneWidget);
    expect(find.byType(SongTile), findsNothing);
  });

  test('hasAlbumReference requires an album name or a platform album id', () {
    expect(
      hasAlbumReference(
        const Song(
          id: 1,
          name: 'a',
          artists: '',
          album: '专辑',
          duration: 0,
          source: SongSource.netease,
        ),
      ),
      isTrue,
    );
    expect(
      hasAlbumReference(
        const Song(
          id: 1,
          name: 'a',
          artists: '',
          album: '',
          duration: 0,
          source: SongSource.qq,
          qqAlbumMid: '002abc',
        ),
      ),
      isTrue,
    );
    expect(
      hasAlbumReference(
        const Song(
          id: 1,
          name: 'a',
          artists: '',
          album: ' ',
          duration: 0,
          source: SongSource.netease,
        ),
      ),
      isFalse,
    );
  });
}
