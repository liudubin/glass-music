import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/app.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/core/theme/glass_theme.dart';
import 'package:glass_music/data/api/api_providers.dart';
import 'package:glass_music/data/api/kugou_api.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/api/qq_api.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/shell/glass_shell.dart';
import 'package:glass_music/services/playback/playback_providers.dart';
import 'package:glass_music/services/playback/playback_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNetEaseApi extends NetEaseApi {
  @override
  Future<List<GlassTopList>> topLists() async => const [];

  @override
  Future<List<Playlist>> recommendedPlaylists({
    required bool loggedIn,
    int limit = 18,
  }) async => const [];

  @override
  Future<List<Song>> dailyRecommend() async => const [];

  @override
  Future<List<String>> hotSearch() async => const [];
}

class _FakeQQApi extends QQMusicApi {
  @override
  Future<List<GlassTopList>> topLists() async => const [];

  @override
  Future<List<Playlist>> recommendPlaylists({int limit = 18}) async => const [];

  @override
  Future<List<String>> hotKeys({int limit = 10}) async => const [];
}

class _FakeKugouApi extends KugouMusicApi {
  @override
  Future<List<GlassTopList>> topLists({int limit = 10}) async => const [];

  @override
  Future<List<Playlist>> recommendPlaylists({int limit = 18}) async => const [];

  @override
  Future<List<String>> hotWords() async => const [];
}

Future<void> _pumpApp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        netEaseApiProvider.overrideWithValue(_FakeNetEaseApi()),
        qqMusicApiProvider.overrideWithValue(_FakeQQApi()),
        kugouMusicApiProvider.overrideWithValue(_FakeKugouApi()),
        playerStateProvider.overrideWith(
          (ref) => Stream<PlaybackSnapshot>.value(const PlaybackSnapshot()),
        ),
        playerPositionProvider.overrideWith(
          (ref) => Stream<PlayerPosition>.value(const PlayerPosition()),
        ),
      ],
      child: const GlassApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shell shows four destinations and switches tabs', (
    tester,
  ) async {
    await _pumpApp(tester);

    expect(find.byType(GlassTabBar), findsOneWidget);
    expect(find.text('主页'), findsWidgets);
    expect(find.text('搜索'), findsOneWidget);
    expect(find.text('音乐库'), findsOneWidget);
    expect(find.text('我的'), findsOneWidget);

    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(find.text('搜索'), findsNWidgets(2));
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('fresh install defaults to the dark liquid-glass theme', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    expect(container.read(settingsProvider).themeMode, ThemeMode.dark);
  });

  testWidgets('language and theme settings persist through SharedPreferences', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    final notifier = container.read(settingsProvider.notifier);
    notifier.setLanguage('en');
    notifier.setThemeMode(ThemeMode.dark);
    notifier.setAccent(GlassAccent.mint);
    notifier.setAudioQuality(AudioQuality.lossless);
    notifier.setAutoSkipOnFailure(false);

    expect(prefs.getString(GlassPrefKeys.language), 'en');
    expect(prefs.getString(GlassPrefKeys.themeMode), 'dark');
    expect(prefs.getString(GlassPrefKeys.accent), '青碧湖绿');
    expect(prefs.getString(AudioQuality.storageKey), 'lossless');
    expect(prefs.getBool(GlassPrefKeys.autoSkipOnFailure), false);

    final restored = container.read(settingsProvider);
    expect(restored.language, 'en');
    expect(restored.themeMode, ThemeMode.dark);
    expect(restored.accent, GlassAccent.mint);
    expect(restored.audioQuality, AudioQuality.lossless);
    expect(restored.autoSkipOnFailure, false);
  });
}
