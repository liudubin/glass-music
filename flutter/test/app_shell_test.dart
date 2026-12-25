import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/app.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/core/theme/glass_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpApp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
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

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('主页'), findsWidgets);
    expect(find.text('搜索'), findsOneWidget);
    expect(find.text('音乐库'), findsOneWidget);
    expect(find.text('我的'), findsOneWidget);

    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(find.text('搜索'), findsNWidgets(2));
    expect(find.text('搜索网易云 / QQ 音乐 / 酷狗的歌曲与歌单'), findsOneWidget);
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

    expect(prefs.getString(GlassPrefKeys.language), 'en');
    expect(prefs.getString(GlassPrefKeys.themeMode), 'dark');
    expect(prefs.getString(GlassPrefKeys.accent), '青碧湖绿');

    final restored = container.read(settingsProvider);
    expect(restored.language, 'en');
    expect(restored.themeMode, ThemeMode.dark);
    expect(restored.accent, GlassAccent.mint);
  });
}
