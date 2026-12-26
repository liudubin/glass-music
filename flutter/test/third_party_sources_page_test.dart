import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/theme/glass_theme.dart';
import 'package:glass_music/core/widgets/glass_kit.dart';
import 'package:glass_music/features/sources/source_editor_sheet.dart';
import 'package:glass_music/features/sources/third_party_sources_page.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:glass_music/services/plugin/plugin_manager.dart';
import 'package:glass_music/services/plugin/plugin_models.dart';
import 'package:glass_music/services/plugin/plugin_providers.dart';
import 'package:glass_music/services/plugin/source_import_parser.dart';
import 'package:material_ui/material_ui.dart';

/// 内存版 PluginManager：跳过 SharedPreferences / 目录 / 内置脚本安装；
/// `importText` 按真实解析器识别（空内容 → 抛错；合法 JSON 配置 → 导入 1 个）。
class _FakePluginManager extends PluginManager {
  _FakePluginManager(this._initial);

  final PluginManagerState _initial;

  @override
  Future<PluginManagerState> build() async => _initial;

  @override
  Future<int> importText(String text, {String? fallbackName}) async {
    final sources = await SourceImportParser.parseOrFetchSubscription(
      text,
      fallbackName: fallbackName ?? '粘贴导入',
    );
    if (sources.isEmpty) {
      throw const SourceImportException(SourceImportErrorKind.noValidSource);
    }
    final normalized = sources
        .map((source) => source.copyWith(id: newPluginId(), builtIn: false))
        .toList();
    state = AsyncData(
      current.copyWith(sources: _upsertAll(current.sources, normalized)),
    );
    return normalized.length;
  }

  @override
  Future<int> importUrl(String url) async {
    final sources = await SourceImportParser.fetch(url);
    state = AsyncData(
      current.copyWith(sources: [...current.sources, ...sources]),
    );
    return sources.length;
  }

  @override
  Future<void> setEnabled(String id, bool enabled) async {
    state = AsyncData(
      current.copyWith(
        sources: [
          for (final source in current.sources)
            if (source.id == id) source.copyWith(enabled: enabled) else source,
        ],
      ),
    );
  }

  @override
  Future<void> move(String id, int offset) async {
    final existing = List<PluginSource>.from(current.sources);
    final index = existing.indexWhere((source) => source.id == id);
    if (index < 0) return;
    final target = (index + offset).clamp(0, existing.length - 1);
    if (target == index) return;
    final item = existing.removeAt(index);
    existing.insert(target, item);
    state = AsyncData(current.copyWith(sources: existing));
  }

  @override
  Future<bool> remove(String id) async {
    final before = current.sources.length;
    final next = current.sources.where((source) => source.id != id).toList();
    state = AsyncData(current.copyWith(sources: next));
    return next.length != before;
  }

  @override
  Future<void> upsert(PluginSource source) async {
    state = AsyncData(current.copyWith(sources: [...current.sources, source]));
  }

  @override
  List<ThirdPartyAudioQuality> availableThirdPartyQualities() =>
      ThirdPartyAudioQuality.values;
}

/// `PluginStore.upsertAll` 的本地复刻（避免测试依赖 dart:io 的 store 文件）。
List<PluginSource> _upsertAll(
  List<PluginSource> existing,
  List<PluginSource> incoming,
) {
  final result = List<PluginSource>.from(existing);
  for (final source in incoming) {
    final index = result.indexWhere((s) => s.id == source.id);
    if (index >= 0) {
      result[index] = source;
    } else {
      result.add(source);
    }
  }
  return result;
}

/// 测试用手机尺寸（页面内容较长；默认 800×600 下列表卡片在折叠线以下）。
Future<void> _pumpPage(
  WidgetTester tester, {
  PluginManagerState initial = const PluginManagerState(),
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _wrap(const ThirdPartySourcesPage(), initial: initial),
  );
  await tester.pumpAndSettle();
}

/// 点击可能折叠线以下的目标：先滚动到可见再点击。
///
/// 触发 toast 的动作用 _pumpToast 过渡：`_ToastHost` 的入场曲线 Cubic(0.34, 1.2, 0.64, 1)
/// 会过冲到 >1.0，`pumpAndSettle` 的大步长恰好落在过冲帧时 Opacity 断言失败（仅测试环境）。
Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await _pumpToast(tester);
}

/// 以 16ms 细步推进入场动画，然后立刻用 kit 提供的测试钩子移除 toast
/// （toast 自带 2200ms Timer，留在树上会让 pumpAndSettle 报 timersPending）。
Future<void> _pumpToast(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  dismissGlassToastForTesting();
  await tester.pumpAndSettle();
}

const _validConfig = '''
[
  {
    "name": "测试接口音源",
    "kind": "keyword",
    "template": "https://example.com/url?source={source}&songId={id}&quality={quality}",
    "urlPath": "url",
    "quality": "320k",
    "source": "wy"
  }
]
''';

const _initialSource = PluginSource(
  id: 'src-1',
  name: '聆澜音源',
  kind: PluginKind.script,
  rawKind: 'script',
  script: 'const a = 1;',
  enabled: true,
  quality: '320k',
  headers: {'source': 'wy', 'version': '1.2.0'},
);

Widget _wrap(
  Widget child, {
  PluginManagerState initial = const PluginManagerState(),
}) {
  return ProviderScope(
    overrides: [
      pluginManagerProvider.overrideWith(() => _FakePluginManager(initial)),
    ],
    child: MaterialApp(
      theme: GlassTheme.light(GlassAccent.amber),
      darkTheme: GlassTheme.dark(GlassAccent.amber),
      locale: const Locale('zh'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('音源列表为空时显示 noSources 空态', (tester) async {
    await _pumpPage(tester);

    expect(find.text('自定义音源'), findsOneWidget);
    expect(find.text('音源列表'), findsOneWidget);
    expect(find.text('还没有音源，先导入一个吧。'), findsOneWidget);
    expect(find.byType(GlassSwitch), findsNothing);
  });

  testWidgets('粘贴无效内容导入失败 → importFailed 弹窗', (tester) async {
    await _pumpPage(tester);

    // 粘贴文本框是卡片内唯一的 TextField（默认「文本」分段）
    await tester.enterText(find.byType(TextField).first, '这不是任何音源格式');
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('识别并导入'));

    expect(find.text('导入失败'), findsOneWidget);
    // SourceImportException.unsupported 文案
    expect(find.text('无法识别该音源格式'), findsOneWidget);
    await tester.tap(find.text('好'));
    await tester.pumpAndSettle();
    expect(find.text('导入失败'), findsNothing);
  });

  testWidgets('粘贴合法 JSON 配置导入成功 → importedSources(1)', (tester) async {
    await _pumpPage(tester);

    await tester.enterText(find.byType(TextField).first, _validConfig);
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('识别并导入'));

    // 导入成功后卡片内状态行显示「已导入 1 个音源」（toast 另有一份，故 findsWidgets）
    expect(find.text('已导入 1 个音源'), findsWidgets);
    expect(find.text('测试接口音源'), findsOneWidget);
    expect(find.byType(GlassSwitch), findsOneWidget);
    expect(find.text('还没有音源，先导入一个吧。'), findsNothing);
  });

  testWidgets('音源行：开关 / 上移下移 / 删除确认', (tester) async {
    final initial = PluginManagerState(
      sources: const [
        _initialSource,
        PluginSource(
          id: 'src-2',
          name: '第二音源',
          kind: PluginKind.http,
          template: 'https://x.example/url',
          enabled: false,
        ),
      ],
    );
    await _pumpPage(tester, initial: initial);

    expect(find.text('聆澜音源'), findsOneWidget);
    expect(find.text('第二音源'), findsOneWidget);

    // 开关：关闭第一个
    await _tapVisible(tester, find.byType(GlassSwitch).first);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThirdPartySourcesPage)),
    );
    final state1 = container.read(pluginManagerProvider).asData!.value;
    expect(state1.sources.first.enabled, isFalse);

    // 下移第一个 → 顺序对调
    await _tapVisible(
      tester,
      find.byIcon(Icons.keyboard_arrow_down_rounded).first,
    );
    final state2 = container.read(pluginManagerProvider).asData!.value;
    expect(state2.sources.map((s) => s.id).toList(), ['src-2', 'src-1']);

    // 删除（需确认）
    await _tapVisible(tester, find.byIcon(Icons.delete_outline_rounded).first);
    expect(find.text('删除'), findsWidgets);
    await tester.tap(find.text('删除').last);
    await _pumpToast(tester);
    final state3 = container.read(pluginManagerProvider).asData!.value;
    expect(state3.sources.map((s) => s.id).toList(), ['src-1']);
    expect(find.text('已删除音源：第二音源'), findsWidgets);
  });

  testWidgets('编辑音源：保存后调用 upsert 并关闭', (tester) async {
    final initial = const PluginManagerState(sources: [_initialSource]);
    await _pumpPage(tester, initial: initial);

    await _tapVisible(tester, find.text('编辑音源').first);
    expect(find.byType(SourceEditorSheet), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '改名后的音源');
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SourceEditorSheet), findsNothing);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThirdPartySourcesPage)),
    );
    final state = container.read(pluginManagerProvider).asData!.value;
    // fake upsert 追加而非按 id 覆盖，这里只验证保存动作发生（列表里出现新名字）
    expect(state.sources.any((s) => s.name == '改名后的音源'), isTrue);
  });
}
