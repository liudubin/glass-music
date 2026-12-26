// 第二阶段（个性化 / 播放器自定义 / 诊断 / 登录入口）端到端冒烟流程：
//
//   flutter test integration_test/phase2_flow_test.dart -d emulator-5554
//
// 需要外网（播放器皮肤步骤会搜索并播放一首非 VIP 歌曲）。截图写入应用临时目录
// `parity_shots_p2/`，失败也会保留已截的图。
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'package:glass_music/app.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/auth/login_sheet.dart';
import 'package:glass_music/features/common/song_tile.dart';
import 'package:glass_music/features/diagnostics/cache_page.dart';
import 'package:glass_music/features/diagnostics/environment_page.dart';
import 'package:glass_music/features/diagnostics/logs_page.dart';
import 'package:glass_music/features/extras/snowfall_overlay.dart';
import 'package:glass_music/features/player/mini_player.dart';
import 'package:glass_music/features/player/player_apple_music.dart';
import 'package:glass_music/features/player/player_classic.dart';
import 'package:glass_music/features/player/player_prefs.dart';
import 'package:glass_music/features/player/player_vinyl.dart';
import 'package:glass_music/features/settings/tab_order_page.dart';
import 'package:glass_music/main.dart' as app;

final Map<String, String> _summary = {};
String? _shotsDir;

void _note(String step, String detail) {
  _summary[step] = detail;
  debugPrint('[p2] $step: $detail');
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
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _pump(WidgetTester tester, [int millis = 800]) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(Duration(milliseconds: millis ~/ 4));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 250));
  final bytes = await tester.runAsync(() async {
    final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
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
      '${(await getTemporaryDirectory()).path}/parity_shots_p2',
    );
    await dir.create(recursive: true);
    _shotsDir = dir.path;
  }
  await File('$_shotsDir/$name.png').writeAsBytes(bytes!, flush: true);
  _note('shot', name);
}

NavigatorState _nav(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator).first);

Future<void> _pop(WidgetTester tester) async {
  unawaited(_nav(tester).maybePop());
  await _pump(tester);
  await _pump(tester);
}

Future<void> _openRoute(WidgetTester tester, String location) async {
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push(location),
  );
  await _pump(tester);
  await _wait(tester, 2);
}

/// 滚动设置列表直到标题可见并点按它（设置页的 ListView 是树里最后一个 ListView，
/// 其上方还有壳层页面自己的列表；不能依赖 Scrollable.first）。
Future<void> _tapSetting(WidgetTester tester, String title) async {
  final finder = find.text(title);
  for (var i = 0; i < 14 && finder.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(ListView).last, const Offset(0, -480));
    await _pump(tester, 400);
  }
  if (finder.evaluate().isEmpty) {
    fail('setting row "$title" not found after scrolling');
  }
  await tester.ensureVisible(finder.first);
  await _pump(tester, 300);
  await tester.tap(finder.first);
  await _pump(tester);
  await _wait(tester, 1);
}

Finder _playableRow() {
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

Future<void> _switchSkin(WidgetTester tester, String label) async {
  final more = find.byIcon(Icons.more_horiz_rounded);
  await tester.tap(more.first);
  await _pump(tester);
  await tester.tap(find.text('播放器设置').last);
  await _pump(tester);
  await _wait(tester, 1);
  // 播放器风格在最上方；先确保面板滚到顶。
  final list = find.byType(Scrollable).last;
  if (find.text(label).evaluate().isEmpty) {
    await tester.scrollUntilVisible(find.text(label), -260, scrollable: list);
  }
  // 「Apple Music」同时也是按钮样式的选项；播放器风格卡在最上方，取第一个。
  await tester.tap(find.text(label).first);
  await _pump(tester);
  await tester.tap(find.text('完成').last);
  await _pump(tester);
  await _pump(tester);
}

Future<void> main() async {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('phase-2 personalization / player / diagnostics flow', (
    tester,
  ) async {
    await tester.runAsync(app.main);
    await _pump(tester);
    await _wait(tester, 8);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(GlassApp)),
    );

    // 1. 设置页新增入口
    await _openRoute(tester, '/settings');
    _check('settings.page', find.text('设置'));
    _check('settings.customAccent', find.text('自定义强调色'));
    await _shot(tester, '01_settings_top');
    await _tapSetting(tester, '底部标签排序');
    _check('tabOrder.page', find.byType(TabOrderPage));
    final before = container.read(settingsProvider).tabOrder.join(',');
    await tester.tap(find.byTooltip('下移').first);
    await _pump(tester);
    final after = container.read(settingsProvider).tabOrder.join(',');
    _note('tabOrder.reorder', '$before -> $after');
    if (before == after) fail('Tab order did not change after move down');
    await _shot(tester, '02_tab_order');
    container.read(settingsProvider.notifier).resetTabOrder();
    await _pump(tester);
    await _pop(tester);

    // 2. 个性化状态：飘雪 / 背景色 / 自定义强调色 / 图标风格 / 字号
    final notifier = container.read(settingsProvider.notifier);
    await tester.runAsync(() async {
      notifier.setSnowfall(true);
      notifier.setBackgroundHex(0x223344);
      notifier.setCustomAccent(0xB87008);
      notifier.setIconStyle(GlassIconStyle.christmas);
      notifier.setFontScale(1.1);
    });
    await _pump(tester);
    await _pop(tester); // 回到标签壳
    await _pump(tester);
    _check('shell.snowfall', find.byType(SnowfallOverlay));
    final settingsNow = container.read(settingsProvider);
    _note(
      'personalization.state',
      'snow=${settingsNow.snowfall} bg=${settingsNow.backgroundHex} '
          'accent=${settingsNow.customAccent} icon=${settingsNow.iconStyle.name} '
          'scale=${settingsNow.fontScale}',
    );
    await _shot(tester, '03_home_snow_bg');
    await tester.runAsync(() async {
      notifier.setSnowfall(false);
      notifier.setBackgroundHex(null);
      notifier.clearCustomAccent();
      notifier.setIconStyle(GlassIconStyle.ktClay);
      notifier.setFontScale(1.0);
    });
    await _pump(tester);

    // 3. 诊断页面（通过设置行进入）
    await _openRoute(tester, '/settings');
    await _tapSetting(tester, '日志');
    _check('logs.page', find.byType(LogsPage));
    _check(
      'logs.startupEntry',
      find.textContaining('Glass Music'),
      required: false,
    );
    await _shot(tester, '04_logs');
    await _pop(tester);
    await _tapSetting(tester, '运行环境信息');
    _check('environment.page', find.byType(EnvironmentPage));
    await _shot(tester, '05_environment');
    await _pop(tester);
    await _tapSetting(tester, '分类缓存统计');
    _check('cache.page', find.byType(CachePage));
    await _shot(tester, '06_cache');
    await _pop(tester);
    await _pop(tester);

    // 4. 登录入口（弹层 + 模式）
    unawaited(
      showLoginSheet(
        tester.element(find.byType(Scaffold).first),
        SongSource.netease,
      ),
    );
    await _pump(tester);
    await _wait(tester, 2);
    _check('login.sheet', find.byType(BottomSheet), required: false);
    await _shot(tester, '07_login_sheet');
    await _pop(tester);

    // 5. 播放器设置与三套皮肤
    await tester.tap(find.text('搜索').last);
    await _pump(tester);
    await _wait(tester, 2);
    final field = find.byType(TextField).first;
    await tester.tap(field);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(field, 'Taylor Swift');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await _wait(tester, 8);
    _check('search.results', find.byType(SongTile), required: false);
    if (find.byType(SongTile).evaluate().isNotEmpty) {
      await tester.tap(_playableRow());
      await _wait(tester, 12);
      if (find.byType(MiniPlayer).evaluate().isNotEmpty) {
        await tester.tap(find.byType(MiniPlayer).first);
        await _wait(tester, 3);
        _check('player.classic', find.byType(ClassicPlayer), required: false);
        await _shot(tester, '08_player_classic');
        await _switchSkin(tester, '黑胶唱盘');
        _check('player.vinyl', find.byType(VinylPlayer));
        await _shot(tester, '09_player_vinyl');
        await _switchSkin(tester, 'Apple Music');
        _check('player.appleMusic', find.byType(AppleMusicPlayer));
        await _shot(tester, '10_player_apple_music');
        await _switchSkin(tester, '经典封面');
        _check(
          'player.classic.back',
          find.byType(ClassicPlayer),
          required: false,
        );
        await _shot(tester, '11_player_classic_back');
      } else {
        _note('player.mini', 'MISSING');
      }
    }
    _note('player.skinState', container.read(playerPrefsProvider).skin.name);

    // 6. 摘要
    await tester.runAsync(() async {
      final dir = Directory(
        _shotsDir ?? '${(await getTemporaryDirectory()).path}/parity_shots_p2',
      );
      await dir.create(recursive: true);
      await File('${dir.path}/summary.txt')
          .writeAsString(const JsonEncoder().convert(_summary));
      debugPrint('[p2] shots dir: ${dir.path}');
    });
    debugPrint('[p2] summary: ${_summary.toString()}');
  });
}
