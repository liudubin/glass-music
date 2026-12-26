import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/theme/glass_theme.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/common/song_tile.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:glass_music/services/playback/playback_providers.dart';
import 'package:glass_music/services/playback/playback_service.dart';
import 'package:material_ui/material_ui.dart';

const _localSong = Song(
  id: 123456,
  name: '本地歌',
  artists: '歌手',
  album: '',
  duration: 0,
  source: SongSource.netease,
  localPath: 'C:/music/song.mp3',
);

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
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
          body: ListView(
            children: [
              SongTile(song: _localSong, showSource: true, onRemove: () {}),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('local songs show the local-file subtitle instead of platform', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('本地文件 · 歌手'), findsOneWidget);
    expect(find.text('网易云音乐 · 歌手'), findsNothing);
    expect(find.byTooltip('移除歌曲'), findsOneWidget);
  });

  testWidgets('local song action sheet hides online-only entries', (
    tester,
  ) async {
    await _pump(tester);
    await tester.longPress(find.text('本地歌'));
    await tester.pumpAndSettle();

    for (final label in const ['下一首播放', '立即播放', '加入播放队列', '添加到歌单', '收藏']) {
      expect(find.text(label), findsOneWidget, reason: 'missing entry: $label');
    }
    for (final label in const ['下载歌曲', '查看歌手主页', '查看专辑', '查看评论']) {
      expect(
        find.text(label),
        findsNothing,
        reason: 'should be hidden: $label',
      );
    }
  });
}
