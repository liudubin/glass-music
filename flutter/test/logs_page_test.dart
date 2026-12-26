import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/logging/app_logger.dart';
import 'package:glass_music/core/widgets/glass_kit.dart';
import 'package:glass_music/features/diagnostics/logs_page.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

final _now = DateTime(2026, 12, 26, 19, 4, 29, 123);

AppLogger _makeLogger() {
  final dir = Directory.systemTemp.createTempSync('glass_logs_page_test');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return AppLogger(
    logDirectory: dir,
    minimumLevel: AppLogLevel.debug,
    now: () => _now,
  );
}

Future<void> _pump(WidgetTester tester, AppLogger logger) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  addTearDown(dismissGlassToastForTesting);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: LogsPage(logger: logger),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('empty state shows logsEmpty and the page actions', (
    tester,
  ) async {
    final logger = _makeLogger();
    await _pump(tester, logger);

    expect(find.text('日志'), findsOneWidget);
    expect(find.text('导出日志'), findsOneWidget);
    expect(find.text('暂无日志'), findsOneWidget);
    // 筛选胶囊：全部 / 调试 / 信息 / 警告 / 错误
    for (final label in ['全部', '调试', '信息', '警告', '错误']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('复制全部'), findsOneWidget);
    expect(find.text('清空'), findsOneWidget);
    expect(find.textContaining('[INFO]'), findsNothing);
  });

  testWidgets('entries render newest-first with timestamp, tag and message', (
    tester,
  ) async {
    final logger = _makeLogger();
    logger
      ..i('搜索', '搜索完成')
      ..w('播放', '播放失败')
      ..d('调试', '调试信息');
    await _pump(tester, logger);

    expect(find.text('暂无日志'), findsNothing);
    expect(find.text('搜索完成'), findsOneWidget);
    expect(find.text('播放失败'), findsOneWidget);
    expect(find.text('调试信息'), findsOneWidget);

    // 最新一条（调试信息）在最上面。
    final newestY = tester.getTopLeft(find.text('调试信息')).dy;
    final middleY = tester.getTopLeft(find.text('播放失败')).dy;
    final oldestY = tester.getTopLeft(find.text('搜索完成')).dy;
    expect(newestY, lessThan(middleY));
    expect(middleY, lessThan(oldestY));

    // 时间戳 + 标签在同一行。
    expect(find.text('2026-12-26 19:04:29.123  [搜索]'), findsOneWidget);
    // 级别徽标使用本地化文案（筛选胶囊里也有同名文案）。
    expect(find.text('信息'), findsNWidgets(2));
    expect(find.text('警告'), findsNWidgets(2));
    expect(find.text('调试'), findsNWidgets(2));
  });

  testWidgets('level filter shows only entries of the selected level', (
    tester,
  ) async {
    final logger = _makeLogger();
    logger
      ..i('搜索', 'info message')
      ..w('播放', 'warn message')
      ..e('播放', 'error message');
    await _pump(tester, logger);

    await tester.tap(find.byKey(const ValueKey('log-filter-warn')));
    await tester.pump();
    expect(find.text('warn message'), findsOneWidget);
    expect(find.text('info message'), findsNothing);
    expect(find.text('error message'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('log-filter-error')));
    await tester.pump();
    expect(find.text('error message'), findsOneWidget);
    expect(find.text('warn message'), findsNothing);

    // 没有该级别的日志时显示空态。
    await tester.tap(find.byKey(const ValueKey('log-filter-debug')));
    await tester.pump();
    expect(find.text('暂无日志'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('log-filter-all')));
    await tester.pump();
    expect(find.text('info message'), findsOneWidget);
    expect(find.text('warn message'), findsOneWidget);
    expect(find.text('error message'), findsOneWidget);
  });

  testWidgets('new log entries appear without rebuilding the page', (
    tester,
  ) async {
    final logger = _makeLogger();
    await _pump(tester, logger);
    expect(find.text('暂无日志'), findsOneWidget);

    logger.i('测试', 'new entry');
    await tester.pump();
    expect(find.text('暂无日志'), findsNothing);
    expect(find.text('new entry'), findsOneWidget);
  });
}
