import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/logging/app_logger.dart';
import 'package:glass_music/core/widgets/glass_kit.dart';
import 'package:glass_music/features/diagnostics/cache_page.dart';
import 'package:glass_music/features/diagnostics/cache_service.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 固定大小、可延迟返回的假缓存服务：不触碰文件系统。
class _FakeCacheInspector extends CacheInspector {
  _FakeCacheInspector(this.sizes)
    : super(
        supportDirectory: Future<Directory>.value(Directory('support')),
        documentsDirectory: Future<Directory>.value(Directory('documents')),
        temporaryDirectory: Future<Directory>.value(Directory('temp')),
      );

  CacheSizes sizes;
  final cleared = <CacheCategory>[];
  final pending = <Completer<CacheSizes>>[];
  bool deferMeasure = false;

  @override
  Future<CacheSizes> measure() {
    if (deferMeasure) {
      final completer = Completer<CacheSizes>();
      pending.add(completer);
      return completer.future;
    }
    return Future<CacheSizes>.value(sizes);
  }

  @override
  Future<void> clear(CacheCategory category) async {
    cleared.add(category);
    sizes = sizes.without(category);
  }

  @override
  Future<void> clearAll() async {
    for (final category in const [
      CacheCategory.images,
      CacheCategory.temp,
      CacheCategory.logs,
    ]) {
      cleared.add(category);
      sizes = sizes.without(category);
    }
  }
}

/// 不碰文件系统的日志中心：widget 测试的 FakeAsync 下真实异步文件 IO 不会完成，
/// 而 CachePage 的「清理全部」会等待 `AppLog.clear()`。
class _InMemoryAppLogger extends AppLogger {
  _InMemoryAppLogger() : super(logDirectory: Directory('unused'));

  @override
  Future<void> clear() async {}
}

const _sizes = CacheSizes({
  CacheCategory.images: 2048,
  CacheCategory.temp: 1024,
  CacheCategory.network: 0,
  CacheCategory.downloads: 5 * 1024 * 1024,
  CacheCategory.localMusic: 4 * 1024 * 1024,
  CacheCategory.logs: 512,
});

Future<void> _pump(WidgetTester tester, _FakeCacheInspector inspector) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  addTearDown(dismissGlassToastForTesting);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [cacheInspectorProvider.overrideWithValue(inspector)],
      child: MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: const CachePage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  late Directory logDir;

  setUp(() {
    // 避免 CachePage 清日志时在 widget 测试里等待真实文件 IO / path_provider。
    logDir = Directory.systemTemp.createTempSync('glass_cache_page_logs');
    AppLogger.instance = _InMemoryAppLogger();
  });

  tearDown(() {
    AppLogger.instance = AppLogger();
    if (logDir.existsSync()) logDir.deleteSync(recursive: true);
  });

  testWidgets(
    'shows total, every category with its size and the clear actions',
    (tester) async {
      final inspector = _FakeCacheInspector(_sizes);
      await _pump(tester, inspector);

      // 页面标题 + 总数卡片标题。
      expect(find.text('分类缓存统计'), findsNWidgets(2));
      for (final title in ['图片缓存', '临时文件', '网络缓存', '下载文件', '本地音乐库', '日志']) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
      expect(find.text('2.0 KB'), findsOneWidget);
      expect(find.text('1.0 KB'), findsOneWidget);
      expect(find.text('0 KB'), findsOneWidget);
      expect(find.text('5.0 MB'), findsOneWidget);
      expect(find.text('4.0 MB'), findsOneWidget);
      expect(find.text('512 B'), findsOneWidget);
      expect(find.text('9.0 MB'), findsOneWidget);

      expect(find.text('清理全部'), findsOneWidget);
      // 提示：「清理全部」只清这三类。
      expect(find.text('图片缓存 · 临时文件 · 日志'), findsOneWidget);
      expect(find.byKey(const ValueKey('cache-clear-images')), findsOneWidget);
      expect(find.byKey(const ValueKey('cache-clear-network')), findsOneWidget);
    },
  );

  testWidgets('per-category clear asks for confirmation and refreshes sizes', (
    tester,
  ) async {
    final inspector = _FakeCacheInspector(_sizes);
    await _pump(tester, inspector);

    await tester.tap(find.byKey(const ValueKey('cache-clear-images')));
    await _settle(tester);
    // 确认弹窗：标题「清理缓存」+ 分类名 + 取消 / 确定。
    expect(find.text('清理缓存'), findsWidgets);
    expect(find.text('取消'), findsOneWidget);
    expect(find.text('确定'), findsOneWidget);
    // 取消不清理。
    await tester.tap(find.text('取消'));
    await _settle(tester);
    expect(inspector.cleared, isEmpty);
    expect(find.text('2.0 KB'), findsOneWidget);

    // 再点一次并确认。
    await tester.tap(find.byKey(const ValueKey('cache-clear-images')));
    await _settle(tester);
    await tester.tap(find.text('确定'));
    await _settle(tester);

    expect(inspector.cleared, [CacheCategory.images]);
    expect(find.text('2.0 KB'), findsNothing);
    // 图片缓存 + 网络缓存两行都显示 0 KB。
    expect(find.text('0 KB'), findsNWidgets(2));
    expect(find.text('缓存已清理'), findsOneWidget);
    // 其余分类保持不变。
    expect(find.text('5.0 MB'), findsOneWidget);
    expect(find.text('4.0 MB'), findsOneWidget);
  });

  testWidgets('clear all only clears images, temp and logs', (tester) async {
    final inspector = _FakeCacheInspector(_sizes);
    await _pump(tester, inspector);

    await tester.tap(find.byKey(const ValueKey('cache-clear-all')));
    await _settle(tester);
    // 弹窗标题 + 页面按钮都叫「清理全部」；提示文案列出会清的三类。
    expect(find.text('清理全部'), findsNWidgets(2));
    expect(find.text('图片缓存 · 临时文件 · 日志'), findsNWidgets(2));
    expect(find.text('确定'), findsOneWidget);

    await tester.tap(find.text('确定'));
    await _settle(tester);

    expect(inspector.cleared, [
      CacheCategory.images,
      CacheCategory.temp,
      CacheCategory.logs,
    ]);
    // 下载文件 / 本地音乐保留。
    expect(find.text('5.0 MB'), findsOneWidget);
    expect(find.text('4.0 MB'), findsOneWidget);
    expect(find.text('2.0 KB'), findsNothing);
    expect(find.text('512 B'), findsNothing);
    expect(find.text('缓存已清理'), findsOneWidget);
  });

  testWidgets('stale measure results are ignored (generation guard)', (
    tester,
  ) async {
    final inspector = _FakeCacheInspector(const CacheSizes.empty())
      ..deferMeasure = true;
    await _pump(tester, inspector);
    expect(inspector.pending, hasLength(1));

    // 刷新：第二次统计（代号更大）。
    await tester.tap(find.byIcon(Icons.refresh_rounded));
    await tester.pump();
    expect(inspector.pending, hasLength(2));

    // 后发起的统计先返回：采用它。
    inspector.pending[1].complete(
      const CacheSizes({CacheCategory.images: 4096}),
    );
    await _settle(tester);
    expect(find.text('4.0 KB'), findsWidgets);

    // 先发起的统计现在才返回（过期）：必须被丢弃。
    inspector.pending[0].complete(
      const CacheSizes({CacheCategory.images: 7 * 1024 * 1024}),
    );
    await _settle(tester);
    expect(find.text('4.0 KB'), findsWidgets);
    expect(find.text('7.0 MB'), findsNothing);
  });
}
