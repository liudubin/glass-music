import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/custom_font_store.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/core/theme/glass_theme.dart';
import 'package:glass_music/core/theme/glass_theme_colors.dart';
import 'package:glass_music/core/widgets/glass_avatar.dart';
import 'package:glass_music/core/widgets/glass_kit.dart';
import 'package:glass_music/features/settings/custom_accent_page.dart';
import 'package:glass_music/features/settings/custom_avatar_page.dart';
import 'package:glass_music/features/settings/custom_font_page.dart';
import 'package:glass_music/features/settings/personalization_widgets.dart';
import 'package:glass_music/features/settings/tab_order_page.dart';
import 'package:glass_music/features/settings/wallpaper_settings_page.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<({ProviderContainer container, SharedPreferences prefs})> _pumpPage(
  WidgetTester tester,
  Widget page, {
  Map<String, Object> values = const {},
  bool emptyFonts = false,
}) async {
  SharedPreferences.setMockInitialValues(values);
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      if (emptyFonts)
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
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (container: container, prefs: prefs);
}

void main() {
  setUp(() {
    GlassThemeColors.customAccentOverride = null;
  });

  tearDown(() {
    GlassThemeColors.customAccentOverride = null;
  });

  testWidgets('custom accent page: preset palette, hex input and reset', (
    tester,
  ) async {
    final result = await _pumpPage(tester, const CustomAccentPage());
    final container = result.container;
    final prefs = result.prefs;

    expect(find.text('自定义强调色'), findsWidgets);
    // 圣诞预设用 christmasTheme 文案（ARB 没有 accentChristmas）。
    expect(find.text('圣诞主题'), findsOneWidget);
    expect(find.text('强调色'), findsOneWidget);

    await tester.ensureVisible(find.text('圣诞主题'));
    await tester.tap(find.text('圣诞主题'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).accent, GlassAccent.christmas);
    expect(prefs.getString(GlassPrefKeys.accent), '圣诞');
    expect(container.read(settingsProvider).customAccent, isNull);

    // 十六进制输入。
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '#336699');
    await tester.ensureVisible(find.text('保存'));
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).customAccent, 0x336699);
    expect(prefs.getString(GlassPrefKeys.customAccent), '336699');
    expect(GlassThemeColors.customAccentOverride, const Color(0xFF336699));

    // 恢复默认（清除自定义强调色）。
    await tester.ensureVisible(find.text('恢复默认'));
    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).customAccent, isNull);
    expect(GlassThemeColors.customAccentOverride, isNull);

    // 非法 hex 不提交、不崩溃。
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '#12');
    await tester.ensureVisible(find.text('保存'));
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).customAccent, isNull);
  });

  testWidgets('tab order page moves tabs and resets', (tester) async {
    final result = await _pumpPage(tester, const TabOrderPage());
    final container = result.container;
    final prefs = result.prefs;

    expect(find.text('底部标签排序'), findsOneWidget);
    expect(find.text('使用上下箭头调整底部标签顺序'), findsOneWidget);
    for (final label in ['主页', '搜索', '音乐库', '我的']) {
      expect(find.text(label), findsOneWidget);
    }

    // 第一行的下移按钮：主页 → 搜索 之后。
    await tester.tap(find.byIcon(Icons.arrow_downward_rounded).first);
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).tabOrder, [
      'search',
      'discover',
      'library',
      'profile',
    ]);
    expect(prefs.getString(GlassPrefKeys.tabOrder), '搜索,主页,音乐库,我的');

    // 上移恢复。
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded).at(1));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).tabOrder, [
      'discover',
      'search',
      'library',
      'profile',
    ]);

    // 再打乱后恢复默认。
    await tester.tap(find.byIcon(Icons.arrow_downward_rounded).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('恢复默认顺序'));
    await tester.tap(find.text('恢复默认顺序'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).tabOrder, [
      'discover',
      'search',
      'library',
      'profile',
    ]);
    expect(prefs.getString(GlassPrefKeys.tabOrder), '主页,搜索,音乐库,我的');
  });

  testWidgets('custom font page renders current font, list and size', (
    tester,
  ) async {
    // 字体列表 provider 读 path_provider；测试里直接 override 成空列表，
    // 避免平台调用未完成时 GlassLoader 一直转导致 pumpAndSettle 超时。
    final result = await _pumpPage(
      tester,
      const CustomFontPage(),
      emptyFonts: true,
    );
    final container = result.container;

    expect(find.text('自定义字体'), findsOneWidget);
    expect(find.text('当前字体'), findsOneWidget);
    expect(find.text('示例：液态玻璃里的音乐 Glass Music 123'), findsOneWidget);
    expect(find.text('已安装字体'), findsOneWidget);
    expect(find.text('导入字体文件'), findsOneWidget);
    expect(find.text('恢复默认'), findsOneWidget);
    expect(find.text('字体大小'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('还没有导入字体，点击下方按钮导入 ttf / otf / ttc 字体文件。'), findsOneWidget);

    container.read(settingsProvider.notifier).setFontScale(1.2);
    await tester.pumpAndSettle();
    expect(find.text('120%'), findsOneWidget);
    expect(container.read(settingsProvider).fontScale, 1.2);
  });

  testWidgets('wallpaper page: blur switch, background swatch and hex', (
    tester,
  ) async {
    final result = await _pumpPage(tester, const WallpaperSettingsPage());
    final container = result.container;
    final prefs = result.prefs;

    expect(find.text('壁纸'), findsWidgets);
    expect(find.text('选择壁纸'), findsOneWidget);
    expect(find.text('无壁纸'), findsWidgets);
    expect(find.text('壁纸模糊'), findsOneWidget);
    expect(find.text('背景色'), findsOneWidget);

    await tester.tap(find.byType(GlassSwitch));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).wallpaperBlur, true);
    expect(prefs.getBool(GlassPrefKeys.wallpaperBlur), true);

    // 点一个预设色块。
    await tester.tap(find.byType(ColorSwatchDot).first);
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).backgroundHex, 0xF2F2F7);
    expect(prefs.getString(GlassPrefKeys.backgroundHex), 'F2F2F7');

    // hex 输入覆盖预设。
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '112233');
    await tester.ensureVisible(find.text('保存'));
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).backgroundHex, 0x112233);

    // 恢复默认背景。
    await tester.ensureVisible(find.text('恢复默认'));
    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).backgroundHex, isNull);
  });

  testWidgets('avatar page shows picker and reset entries', (tester) async {
    await _pumpPage(tester, const CustomAvatarPage());
    expect(find.text('自定义头像'), findsOneWidget);
    expect(find.text('选择头像'), findsOneWidget);
    expect(find.text('恢复默认头像'), findsOneWidget);
    expect(find.byType(GlassAvatarImage), findsOneWidget);
  });
}
