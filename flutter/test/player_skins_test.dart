import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/core/widgets/glass_kit.dart';
import 'package:glass_music/data/library/library_store.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/player/lyric_provider.dart';
import 'package:glass_music/features/player/player_apple_music.dart';
import 'package:glass_music/features/player/player_classic.dart';
import 'package:glass_music/features/player/player_layout.dart';
import 'package:glass_music/features/player/player_layout_editors.dart';
import 'package:glass_music/features/player/player_lyrics.dart';
import 'package:glass_music/features/player/player_page.dart';
import 'package:glass_music/features/player/player_prefs.dart';
import 'package:glass_music/features/player/player_settings_panel.dart';
import 'package:glass_music/features/player/player_settings_widgets.dart';
import 'package:glass_music/features/player/player_vinyl.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:glass_music/services/playback/playback_providers.dart';
import 'package:glass_music/services/playback/playback_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 固定空音乐库，避免播放页测试触碰 API / 网络。
class _FakeLibrary extends LibraryStore {
  @override
  LibraryState build() => const LibraryState();
}

const _testSong = Song(
  id: 1,
  name: '晴天',
  artists: '周杰伦',
  album: '叶惠美',
  duration: 240,
  source: SongSource.netease,
);

const _playing = PlaybackSnapshot(
  queue: [_testSong],
  index: 0,
  playing: true,
  mode: PlayMode.sequential,
  speed: 1.0,
  duration: Duration(seconds: 240),
);

const _position = PlayerPosition(
  position: Duration(seconds: 30),
  duration: Duration(seconds: 240),
);

const _lyrics = LyricData(
  lrc: '[00:00.00]第一行\n[00:20.00]第二行\n[00:35.00]第三行',
  translationLrc: '[00:20.00]翻译行',
);

List<LocalizationsDelegate<dynamic>> get _delegates => [
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];

Future<ProviderContainer> _pumpPlayer(
  WidgetTester tester, {
  Map<String, Object> prefsValues = const {},
  PlaybackSnapshot snapshot = _playing,
}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({...prefsValues});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        playerStateProvider.overrideWithValue(AsyncData(snapshot)),
        playerPositionProvider.overrideWithValue(const AsyncData(_position)),
        libraryProvider.overrideWith(_FakeLibrary.new),
        lyricProvider.overrideWith((ref, key) async => _lyrics),
      ],
      child: MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: _delegates,
        home: const PlayerPage(),
      ),
    ),
  );
  // 等待歌词 / 封面调色板等异步 Provider 完成（播放态有循环动画，不能 pumpAndSettle）。
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
  return ProviderScope.containerOf(tester.element(find.byType(PlayerPage)));
}

void main() {
  testWidgets('classic skin renders by default and switches skins live', (
    tester,
  ) async {
    final container = await _pumpPlayer(tester);
    expect(find.byType(ClassicPlayer), findsOneWidget);
    expect(find.byType(AppleMusicPlayer), findsNothing);
    expect(find.byType(VinylPlayer), findsNothing);
    expect(find.text('晴天'), findsWidgets);
    expect(find.text('周杰伦 · 叶惠美'), findsOneWidget);
    // 30 秒处的预览歌词（当前行前后各两行）。
    expect(find.text('第二行'), findsOneWidget);
    expect(find.text('翻译行'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final notifier = container.read(playerPrefsProvider.notifier);
    notifier.setSkin(PlayerSkin.vinyl);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(find.byType(VinylPlayer), findsOneWidget);
    expect(find.byType(VinylTurntable), findsOneWidget);
    expect(find.byType(ClassicPlayer), findsNothing);
    expect(tester.takeException(), isNull);

    notifier.setSkin(PlayerSkin.appleMusic);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(find.byType(AppleMusicPlayer), findsOneWidget);
    expect(find.byType(VinylPlayer), findsNothing);
    expect(tester.takeException(), isNull);

    notifier.setSkin(PlayerSkin.classic);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(find.byType(ClassicPlayer), findsOneWidget);
  });

  testWidgets(
    'Apple Music skin shows cover page and opens inline lyrics page',
    (tester) async {
      final container = await _pumpPlayer(
        tester,
        prefsValues: {'glass.coverPlayerStyle': 'appleMusic'},
      );
      expect(find.byType(AppleMusicPlayer), findsOneWidget);
      expect(find.byType(PlayerLyricsView), findsNothing);
      // 三行预览中的当前行（30 秒 → 第二行）。
      expect(find.text('第二行'), findsOneWidget);
      expect(find.text('周杰伦 · 叶惠美'), findsOneWidget);

      await tester.tap(find.text('第二行'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(PlayerLyricsView), findsOneWidget);
      expect(find.text('第二行'), findsWidgets);
      expect(tester.takeException(), isNull);

      // 打开实时布局编辑器（glass.playerLayoutMode）。
      container.read(playerPrefsProvider.notifier).setLayoutMode(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(AppleMusicLayoutEditor), findsOneWidget);
      expect(find.text('Apple Music 实时布局'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('vinyl skin shows turntable and switches to full lyrics on tap', (
    tester,
  ) async {
    await _pumpPlayer(tester, prefsValues: {'glass.coverPlayerStyle': 'vinyl'});
    expect(find.byType(VinylPlayer), findsOneWidget);
    expect(find.byType(VinylTurntable), findsOneWidget);
    expect(find.text('第二行'), findsOneWidget);
    expect(find.byType(PlayerLyricsView), findsNothing);

    await tester.tap(find.byType(VinylTurntable), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayerLyricsView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'classic layout editor appears in edit mode and sliders persist',
    (tester) async {
      final container = await _pumpPlayer(
        tester,
        prefsValues: {
          'glass.playerLayoutMode': true,
          'glass.playerLayoutSelectedPart': '封面',
        },
      );
      expect(find.byType(ClassicLayoutEditor), findsOneWidget);
      expect(find.byType(PlayerLayoutGrid), findsOneWidget);
      expect(find.text('自定义布局'), findsOneWidget);
      expect(find.byType(Slider), findsNWidgets(3));

      final prefs = container.read(sharedPreferencesProvider);
      expect(prefs.getString('glass.playerLayoutData'), isNull);
      await tester.drag(find.byType(Slider).first, const Offset(80, 0));
      await tester.pump();
      final entry = container.read(playerLayoutProvider)['封面'];
      expect(entry, isNotNull);
      expect(entry!.x, isNot(0));
      expect(prefs.getString('glass.playerLayoutData'), contains('封面'));

      // 完成按钮退出编辑模式，面板消失且开关持久化。
      await tester.tap(find.text('完成'));
      await tester.pump();
      expect(prefs.getBool('glass.playerLayoutMode'), isFalse);
      expect(find.byType(ClassicLayoutEditor), findsNothing);
    },
  );

  testWidgets('player settings panel renders sections and controls persist', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 8000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryProvider.overrideWith(_FakeLibrary.new),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: _delegates,
          home: const Scaffold(body: PlayerSettingsPanel()),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('播放器设置'), findsOneWidget);
    expect(find.text('播放器按钮样式'), findsOneWidget);
    expect(find.text('控件跟随封面取色'), findsOneWidget);
    expect(find.text('预解析下一首'), findsOneWidget);
    expect(find.text('Apple Music 外观'), findsWidgets);
    expect(find.text('字体大小'), findsOneWidget);
    expect(find.text('左右滑动切歌'), findsOneWidget);
    expect(find.text('背景浮尘'), findsOneWidget);
    expect(find.text('DJ 节奏脉冲光效'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 左右滑动切歌 → 关闭并写入 glass.swipeSwitchSong。
    final swipeRow = find.ancestor(
      of: find.text('左右滑动切歌'),
      matching: find.byType(PlayerSettingToggle),
    );
    expect(swipeRow, findsOneWidget);
    await tester.tap(
      find.descendant(of: swipeRow, matching: find.byType(GlassSwitch)),
    );
    await tester.pump();
    expect(prefs.getBool('glass.swipeSwitchSong'), isFalse);

    // 进度条样式选择「极光」→ glass.progressBarStyle = 2。
    await tester.ensureVisible(find.text('极光'));
    await tester.tap(find.text('极光'));
    await tester.pump();
    expect(prefs.getInt('glass.progressBarStyle'), 2);

    // 显示底部指示线开关（布局卡片）。
    final indicatorRow = find.ancestor(
      of: find.text('显示底部指示线'),
      matching: find.byType(PlayerSettingToggle),
    );
    await tester.ensureVisible(indicatorRow);
    await tester.tap(
      find.descendant(of: indicatorRow, matching: find.byType(GlassSwitch)),
    );
    await tester.pump();
    expect(prefs.getBool('glass.deckGrabberEnabled'), isFalse);
  });

  testWidgets(
    'vinyl turntable painter smoke: dust and DJ glow stay static when paused',
    (tester) async {
      await _pumpPlayer(
        tester,
        prefsValues: {
          'glass.coverPlayerStyle': 'vinyl',
          'glass.playerDustMode': 'snow',
          'glass.djVisual': true,
        },
        snapshot: const PlaybackSnapshot(
          queue: [_testSong],
          index: 0,
          playing: false,
          duration: Duration(seconds: 240),
        ),
      );
      // 暂停时没有无限动画，可以安全 settle。
      await tester.pumpAndSettle();
      expect(find.byType(VinylPlayer), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
