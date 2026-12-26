import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/custom_font_store.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/core/theme/glass_theme.dart';
import 'package:glass_music/core/widgets/glass_kit.dart';
import 'package:glass_music/features/settings/custom_accent_page.dart';
import 'package:glass_music/features/settings/custom_avatar_page.dart';
import 'package:glass_music/features/settings/custom_font_page.dart';
import 'package:glass_music/features/settings/settings_page.dart';
import 'package:glass_music/features/settings/tab_order_page.dart';
import 'package:glass_music/features/settings/wallpaper_settings_page.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:glass_music/services/plugin/plugin_manager.dart';
import 'package:glass_music/services/plugin/plugin_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 设置页只读 pluginManagerProvider 里的 sources / enabledSources；避免真实读盘与 JS 运行时。
class _FakePluginManager extends PluginManager {
  @override
  Future<PluginManagerState> build() async => const PluginManagerState();
}

Future<ProviderContainer> _pumpSettings(
  WidgetTester tester, {
  Map<String, Object> values = const {},
}) async {
  SharedPreferences.setMockInitialValues(values);
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      pluginManagerProvider.overrideWith(_FakePluginManager.new),
      customFontsProvider.overrideWith(
        (ref) async => const <CustomFontEntry>[],
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: GlassTheme.light(GlassAccent.amber),
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: const SettingsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _openAndPop(
  WidgetTester tester, {
  required String rowTitle,
  required Type pageType,
}) async {
  final row = find.text(rowTitle);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(find.byType(pageType), findsOneWidget);
  Navigator.of(tester.element(find.byType(pageType))).pop();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('settings page wires personalization rows to their pages', (
    tester,
  ) async {
    await _pumpSettings(tester);

    // 外观分组。
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('主题模式'), findsOneWidget);
    expect(find.text('语言'), findsOneWidget);
    expect(find.text('自定义强调色'), findsOneWidget);
    expect(find.text('图标风格'), findsOneWidget);
    await tester.ensureVisible(find.text('自定义字体'));
    await tester.pumpAndSettle();
    expect(find.text('自定义字体'), findsOneWidget);
    expect(find.text('自定义头像'), findsOneWidget);

    await _openAndPop(tester, rowTitle: '自定义强调色', pageType: CustomAccentPage);
    await _openAndPop(tester, rowTitle: '壁纸', pageType: WallpaperSettingsPage);
    await _openAndPop(tester, rowTitle: '自定义字体', pageType: CustomFontPage);
    await _openAndPop(tester, rowTitle: '自定义头像', pageType: CustomAvatarPage);

    // 界面分组：底部标签排序 + 圣诞飘雪。
    await tester.ensureVisible(find.text('底部标签排序'));
    await tester.pumpAndSettle();
    expect(find.text('圣诞飘雪'), findsOneWidget);
    await _openAndPop(tester, rowTitle: '底部标签排序', pageType: TabOrderPage);

    // 圣诞飘雪开关 → settings.snowfall + prefs。
    await tester.ensureVisible(find.text('圣诞飘雪'));
    await tester.pumpAndSettle();
    final containers = find.byType(GlassSwitch);
    expect(containers, findsWidgets);
    await tester.tap(containers.first);
    await tester.pump();
    final element = tester.element(find.byType(SettingsPage));
    final container = ProviderScope.containerOf(element, listen: false);
    expect(container.read(settingsProvider).snowfall, true);
  });

  testWidgets(
    'settings page keeps playback rows and replaces cache with stats',
    (tester) async {
      await _pumpSettings(tester);

      // 播放与音效分组：第三方音源 / 均衡器 / 下载管理仍存在。
      for (final title in ['第三方音源', '均衡器', '下载管理']) {
        await tester.scrollUntilVisible(
          find.text(title),
          120,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text(title), findsOneWidget);
      }

      // 数据分组：日志 / 运行环境信息 / 分类缓存统计；旧的「清理缓存」行已移除。
      for (final title in ['日志', '运行环境信息', '分类缓存统计', '匿名使用统计']) {
        await tester.scrollUntilVisible(
          find.text(title),
          120,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text(title), findsOneWidget);
      }
      expect(find.text('清理缓存'), findsNothing);
    },
  );
}
