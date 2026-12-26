import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/app.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/data/api/api_providers.dart';
import 'package:glass_music/data/api/kugou_api.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/api/qq_api.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/extras/snowfall_overlay.dart';
import 'package:glass_music/features/profile/profile_page.dart';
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

Future<void> _pumpApp(
  WidgetTester tester,
  Map<String, Object> values, {
  bool settle = true,
}) async {
  SharedPreferences.setMockInitialValues(values);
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
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  testWidgets('shell renders tabs in the saved order and switches branches', (
    tester,
  ) async {
    await _pumpApp(tester, {GlassPrefKeys.tabOrder: '我的,主页,音乐库,搜索'});

    expect(find.byType(KumoneGlassTabBar), findsOneWidget);
    Finder tabLabel(String label) => find.descendant(
      of: find.byType(KumoneGlassTabBar),
      matching: find.text(label),
    );
    for (final label in ['我的', '主页', '音乐库', '搜索']) {
      expect(tabLabel(label), findsOneWidget);
    }
    // 渲染顺序 = 设置顺序。
    final xs = [
      for (final label in ['我的', '主页', '音乐库', '搜索'])
        tester.getCenter(tabLabel(label)).dx,
    ];
    expect(xs[0] < xs[1] && xs[1] < xs[2] && xs[2] < xs[3], true);

    // 初始分支仍是 discover（枚举 / 路由分支索引），与显示顺序无关。
    expect(find.byType(ProfilePage), findsNothing);

    // 点排在第一位的「我的」→ 切到规范的 profile 分支。
    await tester.tap(tabLabel('我的'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfilePage), findsOneWidget);
    expect(find.text('听歌时长'), findsWidgets);
  });

  testWidgets('shell overlays SnowfallOverlay only when snowfall is on', (
    tester,
  ) async {
    await _pumpApp(tester, {GlassPrefKeys.snowfall: true}, settle: false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SnowfallOverlay), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(SnowfallOverlay),
        matching: find.byType(IgnorePointer),
      ),
      findsWidgets,
    );
  });

  testWidgets('shell draws a wallpaper file behind the tab pages', (
    tester,
  ) async {
    // testWidgets 的 fake async 里真实异步文件 IO 不会完成，这里全部用同步 API。
    final dir = Directory.systemTemp.createTempSync('glass_wallpaper_test');
    addTearDown(() {
      try {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      } catch (_) {
        // ignore
      }
    });
    final png = File('${dir.path}${Platform.pathSeparator}wall.png');
    png.writeAsBytesSync(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );
    // 不用 pumpAndSettle：测试环境里 FileImage 的真实文件解码不会在 fake async 中完成，
    // 只需确认 shell 把壁纸文件画进了背景层。
    await _pumpApp(tester, {
      GlassPrefKeys.wallpaperPath: png.path,
    }, settle: false);
    await tester.pump(const Duration(milliseconds: 300));

    final fileImages = tester
        .widgetList<Image>(find.byType(Image))
        .where((image) => image.image is FileImage)
        .toList();
    expect(fileImages, isNotEmpty);
  });
}
