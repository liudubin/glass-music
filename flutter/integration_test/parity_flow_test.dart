// Phase-1 iOS 对齐的端到端冒烟流程（在真机 / 模拟器上运行，需要外网）：
//
//   flutter test integration_test/parity_flow_test.dart -d emulator-5554
//
// 每一步都会截图并立即写入应用临时目录 parity_shots/（失败也会保留已截的图），
// 测试结束会打印目录。导出：
//   adb shell run-as com.liudubin.glassmusic ls cache/parity_shots
//   adb exec-out run-as com.liudubin.glassmusic cat cache/parity_shots/01_home_light.png > 01_home_light.png
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:path_provider/path_provider.dart';

import 'package:glass_music/app.dart';
import 'package:glass_music/core/navigation/feature_routes.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/features/common/song_tile.dart';
import 'package:glass_music/features/downloads/downloads_page.dart';
import 'package:glass_music/features/equalizer/equalizer_page.dart';
import 'package:glass_music/features/player/mini_player.dart';
import 'package:glass_music/features/player/player_page.dart';
import 'package:glass_music/features/profile/profile_page.dart';
import 'package:glass_music/features/sources/third_party_sources_page.dart';
import 'package:glass_music/main.dart' as app;

/// 最小可被识别的 MusicFree 插件脚本（仅用于验证导入链路，不产生真实音源）。
const _kSamplePlugin = '''
module.exports = {
  platform: "测试音源",
  version: "0.0.1",
  srcUrl: "https://example.com/glass-test-plugin.js",
  cacheMediaSource: false,
  async getMediaSource(musicInfo, quality) {
    return { url: "https://example.com/empty.mp3" };
  },
  async getMusicInfo(hash) { return null; },
  async getLyric(musicInfo, quality) {
    return { rawLrc: "[00:00.00]测试歌词", lyric: "[00:00.00]测试歌词" };
  },
  async search(query, page, type) { return { isEnd: true, data: [] }; },
};
''';

final Map<String, String> _summary = {};
String? _shotsDir;

void _note(String step, String detail) {
  _summary[step] = detail;
  debugPrint('[parity] $step: $detail');
}

void _check(String step, Finder finder, {bool required = true}) {
  final count = finder.evaluate().length;
  _note(step, count > 0 ? 'found ($count)' : 'MISSING');
  if (required && count == 0) {
    fail('Step "$step" expected a widget but found none');
  }
}

Future<void> _wait(WidgetTester tester, int seconds) async {
  await tester.runAsync(() => Future<void>.delayed(Duration(seconds: seconds)));
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _pump(WidgetTester tester, [int millis = 800]) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(Duration(milliseconds: millis ~/ 4));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 300));
  final bytes = await tester.runAsync(() async {
    final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    // 根图层坐标系是物理像素，因此直接按物理尺寸、1 倍像素比取图。
    final image = await layer.toImage(
      Offset.zero & tester.view.physicalSize,
      pixelRatio: 1,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  if (_shotsDir == null) {
    final dir = Directory(
      '${(await getTemporaryDirectory()).path}/parity_shots',
    );
    await dir.create(recursive: true);
    _shotsDir = dir.path;
  }
  await File('$_shotsDir/$name.png').writeAsBytes(bytes!, flush: true);
  _note('shot', name);
}

NavigatorState _rootNavigator(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator).first);

Future<void> _popTopRoute(WidgetTester tester) async {
  _rootNavigator(tester).maybePop();
  await _pump(tester);
  await _pump(tester);
}

/// 用弹层自己的关闭控件收起弹层（与真实用户操作一致；直接 Navigator.maybePop
/// 在测试里会让后续长按失效）。
Future<void> _closeSheet(WidgetTester tester) async {
  final closeIcon = find.byIcon(Icons.close_rounded);
  if (closeIcon.evaluate().isNotEmpty) {
    await tester.tap(closeIcon.last);
    await _pump(tester);
    return;
  }
  final done = find.text('完成');
  if (done.evaluate().isNotEmpty) {
    await tester.tap(done.last);
    await _pump(tester);
    return;
  }
  _note('closeSheet', 'no close control found');
  final sheet = find.byType(BottomSheet);
  if (sheet.evaluate().isNotEmpty) {
    Navigator.of(tester.element(sheet.last)).maybePop();
    await _pump(tester);
  }
}

Finder _tab(String label) => find.text(label).last;

/// 长按歌曲行 → 操作面板；面板偶尔不会在第一次长按后出现（关闭上层面板后的手势竞争），
/// 最多重试 3 次，并把面板状态写进摘要。
Future<bool> _openSongActions(
  WidgetTester tester,
  Finder row,
  String expectText,
) async {
  final rows = find.byType(SongTile);
  for (var attempt = 0; attempt < 3; attempt++) {
    final target = rows.evaluate().length > 1 && attempt > 0
        ? rows.at(attempt % rows.evaluate().length)
        : row;
    await tester.longPress(target);
    await _pump(tester);
    if (find.text(expectText).evaluate().isNotEmpty) {
      if (attempt > 0) _note('songActions.retries', '$attempt');
      return true;
    }
    // ignore: avoid_print
    final rect = tester.getRect(target);
    final hit = tester.hitTestOnBinding(rect.center);
    final path = hit.path
        .take(6)
        .map((e) => e.target.runtimeType.toString())
        .join(' > ');
    _note(
      'songActions.retry$attempt',
      'sheets=${find.byType(BottomSheet).evaluate().length} '
          'songs=${find.byType(SongTile).evaluate().length} '
          'barriers=${find.byType(ModalBarrier).evaluate().length} '
          'rect=$rect hit=$path',
    );
    await _wait(tester, 1);
  }
  return false;
}

/// 结果里第一个不带 VIP 标记的歌曲（VIP 歌曲未登录时无法播放）。
Finder _playableRow(WidgetTester tester) {
  final rows = find.byType(SongTile);
  final count = rows.evaluate().length;
  for (var i = 0; i < count; i++) {
    final row = rows.at(i);
    if (find
        .descendant(of: row, matching: find.text('VIP'))
        .evaluate()
        .isEmpty) {
      return row;
    }
  }
  return rows.first;
}

Future<bool> _waitFor(WidgetTester tester, Finder finder, int seconds) async {
  for (var i = 0; i < seconds; i++) {
    await _wait(tester, 1);
    if (finder.evaluate().isNotEmpty) return true;
  }
  return finder.evaluate().isNotEmpty;
}

Future<void> main() async {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('phase-1 parity flow', (tester) async {
    await tester.runAsync(app.main);
    await _pump(tester);
    await _wait(tester, 8);
    _note(
      'tree',
      'widgets=${tester.allWidgets.length} app=${find.byType(GlassApp).evaluate().length}',
    );

    // 1. 首页
    await _shot(tester, '01_home_light');
    _check('home.daily', find.textContaining('每日推荐'), required: false);
    _check('home.charts', find.text('排行榜'));
    _check('home.tabbar', find.text('音乐库'));

    // 2. 搜索 + 结果
    await tester.tap(_tab('搜索'));
    await _wait(tester, 4);
    await _shot(tester, '02_search_light');
    _check('search.hot', find.text('热搜榜'), required: false);
    final field = find.byType(TextField).first;
    await tester.tap(field);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(field, 'Taylor Swift');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await _wait(tester, 8);
    await _shot(tester, '03_search_results');
    _check('search.results', find.byType(SongTile), required: false);

    // 3. 长按歌曲：操作面板 → 评论 / 歌手 / 专辑 / 下载
    if (find.byType(SongTile).evaluate().isNotEmpty) {
      final row = find.byType(SongTile).first;
      if (await _openSongActions(tester, row, '查看评论')) {
        await _shot(tester, '04_song_actions');
        _check('actions.comments', find.text('查看评论'));
        _check('actions.artist', find.text('查看歌手主页'));
        await tester.tap(find.text('查看评论').last);
        await _wait(tester, 6);
        await _shot(tester, '05_comments');
        _check('comments.sheet', find.byType(BottomSheet));
        await _closeSheet(tester);
      }

      if (await _openSongActions(tester, row, '查看歌手主页')) {
        await tester.tap(find.text('查看歌手主页').last);
        await _wait(tester, 8);
        await _shot(tester, '06_artist_home');
        _check('artist.sheet', find.text('歌手主页'), required: false);
        await _closeSheet(tester);
      }

      if (await _openSongActions(tester, row, '查看专辑')) {
        await tester.tap(find.text('查看专辑').last);
        await _wait(tester, 8);
        await _shot(tester, '07_album_detail');
        _check('album.sheet', find.text('播放全部'), required: false);
        await _closeSheet(tester);
      }

      if (await _openSongActions(tester, row, '下载歌曲')) {
        await tester.tap(find.text('下载歌曲').last);
        await _pump(tester);
        await _shot(tester, '08_download_picker');
        final quality = find.text('标准');
        _check('download.picker', quality, required: false);
        if (quality.evaluate().isNotEmpty) {
          await tester.tap(quality.last);
          await _pump(tester, 400);
        }
        final confirm = find.text('下载');
        if (confirm.evaluate().isNotEmpty) {
          await tester.tap(confirm.last);
        } else {
          _note('download.confirm', 'MISSING 下载 button');
        }
        await _wait(tester, 2);
        await _shot(tester, '09_download_banner');
        await _wait(tester, 16);
        await _shot(tester, '10_download_done');
      }
    }

    // 4. 播放一首非 VIP 歌曲
    if (find.byType(SongTile).evaluate().isNotEmpty) {
      await tester.tap(_playableRow(tester));
      final playing = await _waitFor(tester, find.byType(MiniPlayer), 15);
      _note('player.mini', playing ? 'found' : 'MISSING');
      await _shot(tester, '11_mini_player');
    } else {
      _note('player.mini', 'no SongTile to play');
    }

    // 5. 播放器 + 更多操作 + 均衡器
    if (find.byType(MiniPlayer).evaluate().isNotEmpty) {
      await tester.tap(find.byType(MiniPlayer).first);
      await _wait(tester, 3);
      await _shot(tester, '12_player_light');
      _check('player.page', find.byType(PlayerPage));
      final more = find.byIcon(Icons.more_horiz_rounded);
      if (more.evaluate().isNotEmpty) {
        await tester.tap(more.first);
        await _pump(tester);
        await _shot(tester, '13_more_actions');
        final equalizer = find.text('均衡器');
        _check('more.equalizer', equalizer, required: false);
        if (equalizer.evaluate().isNotEmpty) {
          await tester.tap(equalizer.last);
          await _wait(tester, 3);
          await _shot(tester, '14_equalizer');
          _check('equalizer.page', find.byType(EqualizerPage), required: false);
          await _popTopRoute(tester);
        } else {
          await _closeSheet(tester);
        }
      }
      await tester.tap(find.byIcon(Icons.chevron_left_rounded).first);
      await _pump(tester);
    }

    // 6. 下载管理
    final songContext = tester.element(
      find.byType(SongTile).evaluate().isNotEmpty
          ? find.byType(SongTile).first
          : find.byType(MiniPlayer).first,
    );
    final router = GoRouter.of(songContext);
    unawaited(router.push(FeatureRoutes.downloadManager));
    await _pump(tester);
    await _wait(tester, 3);
    _check('downloads.page', find.byType(DownloadsPage), required: false);
    await _shot(tester, '15_downloads');
    if (find.byType(DownloadsPage).evaluate().isNotEmpty) {
      await _popTopRoute(tester);
    }

    // 7. 音乐库（未登录）/ 我的
    await tester.tap(_tab('音乐库'));
    await _wait(tester, 4);
    await _shot(tester, '16_library_light');
    _check('library.loginPrompt', find.textContaining('登录'), required: false);
    await tester.tap(_tab('我的'));
    await _wait(tester, 2);
    await _shot(tester, '17_profile_light');
    _check('profile.page', find.byType(ProfilePage));

    // 8. 设置 + 第三方音源管理 + 导入
    unawaited(router.push('/settings'));
    await _pump(tester);
    await _wait(tester, 2);
    await _shot(tester, '18_settings_light');
    _check('settings.sources', find.text('第三方音源'), required: false);
    unawaited(router.push(FeatureRoutes.thirdPartySources));
    await _pump(tester);
    await _wait(tester, 3);
    _check('sources.page', find.byType(ThirdPartySourcesPage), required: false);
    await _shot(tester, '19_sources');
    if (find.byType(ThirdPartySourcesPage).evaluate().isNotEmpty) {
      final importField = find.byType(TextField).first;
      await tester.tap(importField);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(importField, _kSamplePlugin);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _pump(tester);
      final importButton = find.text('识别并导入');
      _check('sources.importButton', importButton, required: false);
      if (importButton.evaluate().isNotEmpty) {
        await tester.tap(importButton.last);
        await _wait(tester, 4);
        await _shot(tester, '20_sources_imported');
        _note(
          'sources.pluginRow',
          find.textContaining('测试音源').evaluate().isNotEmpty
              ? 'found'
              : 'MISSING',
        );
      }
      await _popTopRoute(tester);
    }
    if (find.text('第三方音源').evaluate().isNotEmpty) {
      await _popTopRoute(tester);
    }

    // 9. 深色模式逐页
    final container = ProviderScope.containerOf(
      tester.element(find.byType(GlassApp)),
    );
    await tester.runAsync(() async {
      container.read(settingsProvider.notifier).setThemeMode(ThemeMode.dark);
    });
    await _pump(tester);
    await tester.tap(_tab('主页'));
    await _wait(tester, 3);
    await _shot(tester, '21_home_dark');
    await tester.tap(_tab('搜索'));
    await _wait(tester, 2);
    await _shot(tester, '22_search_dark');
    await tester.tap(_tab('音乐库'));
    await _wait(tester, 2);
    await _shot(tester, '23_library_dark');
    await tester.tap(_tab('我的'));
    await _wait(tester, 2);
    await _shot(tester, '24_profile_dark');
    if (find.byType(MiniPlayer).evaluate().isNotEmpty) {
      await tester.tap(find.byType(MiniPlayer).first);
      await _wait(tester, 3);
      await _shot(tester, '25_player_dark');
      await _popTopRoute(tester);
    }
    unawaited(router.push('/settings'));
    await _pump(tester);
    await _wait(tester, 2);
    await _shot(tester, '26_settings_dark');
    await tester.runAsync(() async {
      container.read(settingsProvider.notifier).setThemeMode(ThemeMode.system);
    });
    await _pump(tester);

    // 10. 摘要
    await tester.runAsync(() async {
      final dir = Directory(
        _shotsDir ?? '${(await getTemporaryDirectory()).path}/parity_shots',
      );
      await dir.create(recursive: true);
      await File('${dir.path}/summary.txt')
          .writeAsString(const JsonEncoder.withIndent('  ').convert(_summary));
      debugPrint('[parity] shots dir: ${dir.path}');
      debugPrint(
        '[parity] files: ${dir.listSync().map((e) => e.uri.pathSegments.last).join(', ')}',
      );
    });
    debugPrint('[parity] summary: ${jsonEncode(_summary)}');
  });
}
