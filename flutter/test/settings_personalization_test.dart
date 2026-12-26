import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/navigation/glass_tab.dart';
import 'package:glass_music/core/settings/color_hex.dart';
import 'package:glass_music/core/settings/custom_font_store.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/core/theme/glass_theme.dart';
import 'package:glass_music/core/theme/glass_theme_colors.dart';
import 'package:glass_music/core/theme/glass_type.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  return container;
}

void main() {
  setUp(() {
    GlassFont.scale = 1;
    GlassFont.family = null;
    GlassThemeColors.customAccentOverride = null;
  });

  tearDown(() {
    GlassFont.scale = 1;
    GlassFont.family = null;
    GlassThemeColors.customAccentOverride = null;
  });

  group('SettingsState defaults', () {
    test('new state matches iOS defaults', () {
      const state = SettingsState();
      expect(state.themeMode, ThemeMode.system);
      expect(state.accent, GlassAccent.amber);
      expect(state.iconStyle, GlassIconStyle.ktClay);
      expect(state.language, 'zh-Hans');
      expect(state.audioQuality, AudioQuality.hires);
      expect(state.autoSkipOnFailure, true);
      expect(state.autoResumeLast, true);
      expect(state.usageStatsEnabled, true);
      expect(state.wallpaperPath, isNull);
      expect(state.wallpaperBlur, false);
      expect(state.backgroundHex, isNull);
      expect(state.customFontPath, isNull);
      expect(state.customFontName, isNull);
      expect(state.fontScale, 1.0);
      expect(state.avatarPath, isNull);
      expect(state.tabOrder, ['discover', 'search', 'library', 'profile']);
      expect(state.snowfall, false);
      expect(state.customAccent, isNull);
    });

    test('fromPrefs on a fresh install keeps defaults', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = SettingsState.fromPrefs(prefs);
      expect(state.themeMode, ThemeMode.system);
      expect(state.accent, GlassAccent.amber);
      expect(state.iconStyle, GlassIconStyle.ktClay);
      expect(state.language, 'zh-Hans');
      expect(state.wallpaperPath, isNull);
      expect(state.wallpaperBlur, false);
      expect(state.backgroundHex, isNull);
      expect(state.fontScale, 1.0);
      expect(state.tabOrder, ['discover', 'search', 'library', 'profile']);
      expect(state.snowfall, false);
      expect(state.customAccent, isNull);
    });

    test('fromPrefs tolerates unknown / out-of-range values', () async {
      SharedPreferences.setMockInitialValues({
        GlassPrefKeys.themeMode: 'neon',
        GlassPrefKeys.accent: 'not-an-accent',
        GlassPrefKeys.iconStyle: 'clay3D', // iOS 另一套贴纸，Android 回退默认
        GlassPrefKeys.language: 'fr',
        GlassPrefKeys.fontScale: 9.0,
        GlassPrefKeys.tabOrder: '不存在,也不存在',
        GlassPrefKeys.wallpaperBlur: 'oops',
        GlassPrefKeys.backgroundHex: 'zzzzzz',
        GlassPrefKeys.customAccent: 'FFF',
      });
      final prefs = await SharedPreferences.getInstance();
      final state = SettingsState.fromPrefs(prefs);
      expect(state.themeMode, ThemeMode.system);
      expect(state.accent, GlassAccent.amber);
      expect(state.iconStyle, GlassIconStyle.ktClay);
      expect(state.language, 'zh-Hans');
      expect(state.fontScale, 1.3);
      expect(state.tabOrder, ['discover', 'search', 'library', 'profile']);
      expect(state.snowfall, false);
      expect(state.backgroundHex, isNull);
      expect(state.customAccent, isNull);
    });
  });

  group('SettingsState parsing (iOS-compatible keys)', () {
    test('reads wallpaper, background, font, avatar, snow, accent', () async {
      SharedPreferences.setMockInitialValues({
        GlassPrefKeys.wallpaperPath: '/data/wallpapers/a.jpg',
        GlassPrefKeys.homeWallpaperBlur: 6.0,
        GlassPrefKeys.backgroundHex: '0A84FF',
        GlassPrefKeys.customFontPath: '/data/fonts/MyFont.ttf',
        GlassPrefKeys.customFontName: 'My Font',
        GlassPrefKeys.fontScale: 1.15,
        GlassPrefKeys.avatarPath: '/data/avatar.png',
        GlassPrefKeys.tabOrder: '音乐库,我的,未知项,主页',
        GlassPrefKeys.snowfallIos: true,
        GlassPrefKeys.customAccent: '#FF8800',
        GlassPrefKeys.iconStyle: 'christmas',
        GlassPrefKeys.accent: '圣诞',
      });
      final prefs = await SharedPreferences.getInstance();
      final state = SettingsState.fromPrefs(prefs);
      expect(state.wallpaperPath, '/data/wallpapers/a.jpg');
      expect(state.wallpaperBlur, true); // 回退参考 iOS 的 homeWallpaperBlur > 0
      expect(state.backgroundHex, 0x0A84FF);
      expect(state.customFontPath, '/data/fonts/MyFont.ttf');
      expect(state.customFontName, 'My Font');
      expect(state.fontScale, 1.15);
      expect(state.avatarPath, '/data/avatar.png');
      // 未知项剔除、重复项去重、缺失项补全。
      expect(state.tabOrder, ['library', 'profile', 'discover', 'search']);
      expect(state.snowfall, true);
      expect(state.customAccent, 0xFF8800);
      expect(state.iconStyle, GlassIconStyle.christmas);
      expect(state.accent, GlassAccent.christmas);
    });

    test(
      'falls back to iOS split light/dark keys when legacy key absent',
      () async {
        SharedPreferences.setMockInitialValues({
          GlassPrefKeys.wallpaperPathLight: '/data/wallpapers/light.jpg',
          GlassPrefKeys.backgroundHexDark: 'E8F5EC',
        });
        final prefs = await SharedPreferences.getInstance();
        final state = SettingsState.fromPrefs(prefs);
        expect(state.wallpaperPath, '/data/wallpapers/light.jpg');
        expect(state.backgroundHex, 0xE8F5EC);
      },
    );

    test('primary snow key wins over the legacy iOS key', () async {
      SharedPreferences.setMockInitialValues({
        GlassPrefKeys.snowfallIos: true,
        GlassPrefKeys.snowfall: false,
      });
      final prefs = await SharedPreferences.getInstance();
      expect(SettingsState.fromPrefs(prefs).snowfall, false);
    });

    test('font name is derived from path when missing', () async {
      SharedPreferences.setMockInitialValues({
        GlassPrefKeys.customFontPath: '/data/fonts/Lobster.ttf',
      });
      final prefs = await SharedPreferences.getInstance();
      final state = SettingsState.fromPrefs(prefs);
      expect(state.customFontName, 'Lobster');
    });

    test(
      'zero font scale falls back to 1.0; tiny scale clamps to 0.85',
      () async {
        SharedPreferences.setMockInitialValues({GlassPrefKeys.fontScale: 0.0});
        var prefs = await SharedPreferences.getInstance();
        expect(SettingsState.fromPrefs(prefs).fontScale, 1.0);

        SharedPreferences.setMockInitialValues({GlassPrefKeys.fontScale: 0.2});
        prefs = await SharedPreferences.getInstance();
        expect(SettingsState.fromPrefs(prefs).fontScale, 0.85);
      },
    );
  });

  group('SettingsController persistence', () {
    test('wallpaper / background / blur write iOS-compatible keys', () async {
      final container = await _container({});
      addTearDown(container.dispose);
      final prefs = await SharedPreferences.getInstance();
      final notifier = container.read(settingsProvider.notifier);

      notifier.setWallpaper('/data/w.jpg');
      expect(prefs.getString(GlassPrefKeys.wallpaperPath), '/data/w.jpg');
      expect(prefs.getString(GlassPrefKeys.wallpaperPathLight), '/data/w.jpg');
      expect(prefs.getString(GlassPrefKeys.wallpaperPathDark), '/data/w.jpg');
      expect(container.read(settingsProvider).wallpaperPath, '/data/w.jpg');

      notifier.clearWallpaper();
      expect(prefs.getString(GlassPrefKeys.wallpaperPath), '');
      expect(container.read(settingsProvider).wallpaperPath, isNull);

      notifier.setWallpaperBlur(true);
      expect(prefs.getBool(GlassPrefKeys.wallpaperBlur), true);
      expect(container.read(settingsProvider).wallpaperBlur, true);

      notifier.setBackgroundHex(0x123456);
      expect(prefs.getString(GlassPrefKeys.backgroundHex), '123456');
      expect(prefs.getString(GlassPrefKeys.backgroundHexLight), '123456');
      expect(prefs.getString(GlassPrefKeys.backgroundHexDark), '123456');
      expect(container.read(settingsProvider).backgroundHex, 0x123456);

      notifier.setBackgroundHex(null);
      expect(prefs.getString(GlassPrefKeys.backgroundHex), '');
      expect(container.read(settingsProvider).backgroundHex, isNull);
    });

    test('icon style christmas persists and parses back', () async {
      final container = await _container({});
      addTearDown(container.dispose);
      final prefs = await SharedPreferences.getInstance();
      container
          .read(settingsProvider.notifier)
          .setIconStyle(GlassIconStyle.christmas);
      expect(prefs.getString(GlassPrefKeys.iconStyle), 'christmas');
      expect(
        container.read(settingsProvider).iconStyle,
        GlassIconStyle.christmas,
      );
      expect(GlassIconStyle.fromStorage('christmas'), GlassIconStyle.christmas);
      expect(GlassIconStyle.fromStorage('unknown'), GlassIconStyle.ktClay);
      expect(GlassIconStyle.christmas.assetFor('home'), isNull);
      expect(
        GlassIconStyle.ktClay.assetFor('home'),
        'assets/icons/sticker_kt_clay_home.png',
      );
    });

    test(
      'custom accent persists + restores presets; static override applied',
      () async {
        final container = await _container({});
        addTearDown(container.dispose);
        final prefs = await SharedPreferences.getInstance();
        final notifier = container.read(settingsProvider.notifier);

        notifier.setCustomAccent(0xABCDEF);
        expect(prefs.getString(GlassPrefKeys.customAccent), 'ABCDEF');
        expect(container.read(settingsProvider).customAccent, 0xABCDEF);
        expect(GlassThemeColors.customAccentOverride, const Color(0xFFABCDEF));

        notifier.selectPresetAccent(GlassAccent.christmas);
        expect(prefs.getString(GlassPrefKeys.accent), '圣诞');
        expect(prefs.getString(GlassPrefKeys.customAccent), '');
        expect(container.read(settingsProvider).accent, GlassAccent.christmas);
        expect(container.read(settingsProvider).customAccent, isNull);
        expect(GlassThemeColors.customAccentOverride, isNull);

        notifier.setCustomAccent(0x112233);
        notifier.clearCustomAccent();
        expect(container.read(settingsProvider).customAccent, isNull);
        expect(GlassThemeColors.customAccentOverride, isNull);
        expect(prefs.getString(GlassPrefKeys.customAccent), '');
      },
    );

    test('custom accent prefs are applied on build', () async {
      final container = await _container({
        GlassPrefKeys.customAccent: 'FF8800',
        GlassPrefKeys.themeMode: 'dark',
        GlassPrefKeys.accent: '圣诞',
      });
      addTearDown(container.dispose);
      final state = container.read(settingsProvider);
      expect(state.customAccent, 0xFF8800);
      expect(state.accent, GlassAccent.christmas);
      expect(GlassThemeColors.customAccentOverride, const Color(0xFFFF8800));
    });

    test('font scale clamps, persists and updates GlassFont.scale', () async {
      final container = await _container({});
      addTearDown(container.dispose);
      final prefs = await SharedPreferences.getInstance();
      final notifier = container.read(settingsProvider.notifier);

      notifier.setFontScale(2.0);
      expect(container.read(settingsProvider).fontScale, 1.3);
      expect(prefs.getDouble(GlassPrefKeys.fontScale), 1.3);
      expect(GlassFont.scale, 1.3);

      notifier.setFontScale(0.1);
      expect(container.read(settingsProvider).fontScale, 0.85);
      expect(GlassFont.scale, 0.85);
    });

    test('snowfall writes task key and mirrors the iOS key', () async {
      final container = await _container({});
      addTearDown(container.dispose);
      final prefs = await SharedPreferences.getInstance();
      final notifier = container.read(settingsProvider.notifier);
      notifier.setSnowfall(true);
      expect(prefs.getBool(GlassPrefKeys.snowfall), true);
      expect(prefs.getBool(GlassPrefKeys.snowfallIos), true);
      expect(container.read(settingsProvider).snowfall, true);
      notifier.setSnowfall(false);
      expect(prefs.getBool(GlassPrefKeys.snowfall), false);
      expect(prefs.getBool(GlassPrefKeys.snowfallIos), false);
    });

    test(
      'avatar path survives build only when the file exists; reset works',
      () async {
        final container = await _container({
          GlassPrefKeys.avatarPath: '/definitely/missing/avatar.png',
        });
        addTearDown(container.dispose);
        final prefs = await SharedPreferences.getInstance();
        final state = container.read(settingsProvider);
        // 文件不存在 → 清理过期记录并回退账号头像。
        expect(state.avatarPath, isNull);
        expect(prefs.getString(GlassPrefKeys.avatarPath), isNull);

        await container.read(settingsProvider.notifier).resetAvatar();
        expect(container.read(settingsProvider).avatarPath, isNull);
      },
    );
  });

  group('Tab order mapping', () {
    test(
      'parseOrder handles canonical names, iOS titles, duplicates, gaps',
      () {
        expect(GlassTab.parseOrder(null), [
          GlassTab.discover,
          GlassTab.search,
          GlassTab.library,
          GlassTab.profile,
        ]);
        expect(GlassTab.parseOrder('library,主页,library,unknown,我的'), [
          GlassTab.library,
          GlassTab.discover,
          GlassTab.profile,
          GlassTab.search,
        ]);
        expect(GlassTab.parseOrder('音乐库,我的,主页'), [
          GlassTab.library,
          GlassTab.profile,
          GlassTab.discover,
          GlassTab.search,
        ]);
        expect(GlassTab.parseOrder('discover,search,library,profile'), [
          GlassTab.discover,
          GlassTab.search,
          GlassTab.library,
          GlassTab.profile,
        ]);
      },
    );

    test('normalizeOrder / orderedFrom / encodeOrder / fromToken', () {
      expect(GlassTab.normalizeOrder(['profile', 'search']), [
        'profile',
        'search',
        'discover',
        'library',
      ]);
      expect(GlassTab.orderedFrom(['profile', 'unknown', 'discover']), [
        GlassTab.profile,
        GlassTab.discover,
        GlassTab.search,
        GlassTab.library,
      ]);
      expect(
        GlassTab.encodeOrder([
          GlassTab.profile,
          GlassTab.discover,
          GlassTab.search,
          GlassTab.library,
        ]),
        '我的,主页,搜索,音乐库',
      );
      expect(GlassTab.fromToken('主页'), GlassTab.discover);
      expect(GlassTab.fromToken('discover'), GlassTab.discover);
      expect(GlassTab.fromToken('nope'), isNull);
      expect(GlassTab.fromToken(''), isNull);
    });

    test(
      'controller moveUp / moveDown / reset persist iOS-format titles',
      () async {
        final container = await _container({});
        addTearDown(container.dispose);
        final prefs = await SharedPreferences.getInstance();
        final notifier = container.read(settingsProvider.notifier);

        notifier.moveTabUp(GlassTab.profile);
        expect(container.read(settingsProvider).tabOrder, [
          'discover',
          'search',
          'profile',
          'library',
        ]);
        expect(prefs.getString(GlassPrefKeys.tabOrder), '主页,搜索,我的,音乐库');

        notifier.moveTabDown(GlassTab.discover);
        expect(container.read(settingsProvider).tabOrder, [
          'search',
          'discover',
          'profile',
          'library',
        ]);
        // 边界移动不改变顺序。
        notifier.moveTabUp(GlassTab.search);
        expect(container.read(settingsProvider).tabOrder, [
          'search',
          'discover',
          'profile',
          'library',
        ]);
        notifier.moveTabDown(GlassTab.library);
        expect(container.read(settingsProvider).tabOrder, [
          'search',
          'discover',
          'profile',
          'library',
        ]);

        notifier.resetTabOrder();
        expect(container.read(settingsProvider).tabOrder, [
          'discover',
          'search',
          'library',
          'profile',
        ]);
        expect(prefs.getString(GlassPrefKeys.tabOrder), '主页,搜索,音乐库,我的');
      },
    );

    test('unknown stored tab order falls back to defaults on build', () async {
      final container = await _container({GlassPrefKeys.tabOrder: 'foo,bar'});
      addTearDown(container.dispose);
      expect(container.read(settingsProvider).tabOrder, [
        'discover',
        'search',
        'library',
        'profile',
      ]);
    });

    test('iOS titles stored by iOS parse into canonical state', () async {
      final container = await _container({
        GlassPrefKeys.tabOrder: '我的,主页,音乐库,搜索',
      });
      addTearDown(container.dispose);
      expect(container.read(settingsProvider).tabOrder, [
        'profile',
        'discover',
        'library',
        'search',
      ]);
    });
  });

  group('GlassFont scale / family', () {
    test('clamp range', () {
      expect(GlassFont.clampScale(0), 0.85);
      expect(GlassFont.clampScale(0.84), 0.85);
      expect(GlassFont.clampScale(1.0), 1.0);
      expect(GlassFont.clampScale(1.3), 1.3);
      expect(GlassFont.clampScale(5), 1.3);
    });

    test('style applies scale and global family', () {
      GlassFont.scale = 1.2;
      GlassFont.family = 'GlassCustom_test';
      final style = GlassFont.style(20, GlassFontWeight.bold);
      expect(style.fontSize, closeTo(24, 0.001));
      expect(style.fontFamily, 'GlassCustom_test');
      expect(style.fontWeight, FontWeight.w700);

      GlassFont.family = null;
      GlassFont.scale = 1;
      final fallback = GlassFont.style(20, GlassFontWeight.regular);
      expect(fallback.fontSize, 20);
      expect(fallback.fontFamily, isNull);
    });

    test(
      'controller setFontScale updates the global scale immediately',
      () async {
        final container = await _container({GlassPrefKeys.fontScale: 1.2});
        addTearDown(container.dispose);
        expect(container.read(settingsProvider).fontScale, 1.2);
        expect(GlassFont.scale, 1.2);

        container.read(settingsProvider.notifier).setFontScale(0.95);
        expect(GlassFont.scale, closeTo(0.95, 0.0001));
        expect(
          GlassFont.style(10, GlassFontWeight.regular).fontSize,
          closeTo(9.5, 0.0001),
        );
      },
    );
  });

  group('Custom accent / color parsing', () {
    test('parseGlassHexColor accepts 6/8 digit, #, whitespace', () {
      expect(parseGlassHexColor('#FF8800'), 0xFF8800);
      expect(parseGlassHexColor('ff8800'), 0xFF8800);
      expect(parseGlassHexColor('CCFF8800'), 0xFF8800); // iOS AARRGGBB
      expect(parseGlassHexColor('FF880080'), 0x880080); // alpha 忽略
      expect(parseGlassHexColor('  #00ff00  '), 0x00FF00);
      expect(parseGlassHexColor('FFF'), isNull);
      expect(parseGlassHexColor('ZZZZZZ'), isNull);
      expect(parseGlassHexColor(''), isNull);
      expect(parseGlassHexColor(null), isNull);
    });

    test('format / pref parsing', () {
      expect(formatGlassHexColor(0x00FF00), '00FF00');
      expect(formatGlassHexColor(0xABCDEF), 'ABCDEF');
      expect(parseGlassHexPref(0x123456), 0x123456);
      expect(parseGlassHexPref('ABC123'), 0xABC123);
      expect(parseGlassHexPref('#abc123'), 0xABC123);
      expect(parseGlassHexPref(3.14), isNull);
      expect(parseGlassHexPref(null), isNull);
      expect(opaqueColorValue(0x123456), 0xFF123456);
    });

    test('custom accent produces light/dark tint, highlight and gradient', () {
      GlassThemeColors.customAccentOverride = const Color(0xFFFF8800);
      final light = GlassThemeColors.forBrightness(
        Brightness.light,
        accent: GlassAccent.amber,
      );
      final dark = GlassThemeColors.forBrightness(
        Brightness.dark,
        accent: GlassAccent.amber,
      );
      // 浅色：原色压暗 25%（shaded(0.25)）；深色：原色。
      expect(light.accent.r, closeTo(0.75, 0.001));
      expect(light.accent.g, closeTo(0x88 / 255 * 0.75, 0.001));
      expect(dark.accent, const Color(0xFFFF8800));
      expect(light.highlight, const Color(0xFFFF8800));
      expect(dark.highlight, const Color(0xFFFF8800));
      expect(light.accentGradient.first, const Color(0xFFFF8800));
      expect(dark.accentGradient.first, const Color(0xFFFF8800));
      expect(light.accentGradient.last, isNot(light.accentGradient.first));

      // 清除覆盖后回到预设主题色。
      GlassThemeColors.customAccentOverride = null;
      final preset = GlassThemeColors.forBrightness(
        Brightness.light,
        accent: GlassAccent.amber,
      );
      expect(preset.accent, GlassAccent.amber.tintLight);
      expect(preset.accentGradient, GlassAccent.amber.gradientColors);
    });
  });

  group('Christmas accent', () {
    test('gradient / highlight / tints match iOS Theme.swift', () {
      expect(GlassAccent.christmas.storageValue, '圣诞');
      expect(GlassAccent.fromStorage('圣诞'), GlassAccent.christmas);
      expect(GlassAccent.fromStorage('christmas'), GlassAccent.christmas);
      expect(GlassAccent.christmas.isSeasonal, true);
      expect(GlassAccent.amber.isSeasonal, false);
      expect(GlassAccent.christmas.gradientColors, const [
        Color(0xFF218C5C),
        Color(0xFFCC2138),
      ]);
      expect(GlassAccent.christmas.highlight, const Color(0xFFFFCC5C));
      expect(GlassAccent.christmas.tintLight, const Color(0xFF0F6B45));
      expect(GlassAccent.christmas.tintDark, const Color(0xFFFA6B75));
    });

    test('christmas tokens appear in theme tokens', () {
      final tokens = GlassThemeColors.forBrightness(
        Brightness.dark,
        accent: GlassAccent.christmas,
      );
      expect(tokens.accent, GlassAccent.christmas.tintDark);
      expect(tokens.highlight, GlassAccent.christmas.highlight);
      expect(tokens.accentGradient, GlassAccent.christmas.gradientColors);
    });
  });

  group('CustomFontStore helpers', () {
    test(
      'family is deterministic per file name and display name strips ext',
      () {
        final a = CustomFontStore.familyForFileName('Lobster.ttf');
        final b = CustomFontStore.familyForFileName('Lobster.ttf');
        final c = CustomFontStore.familyForFileName('Other.ttf');
        expect(a, b);
        expect(a, isNot(c));
        expect(a, startsWith('GlassCustom_'));
        // 同名不同扩展名是两个不同文件，家族名必须不同。
        expect(
          CustomFontStore.familyForFileName('Lobster.ttf'),
          isNot(CustomFontStore.familyForFileName('Lobster.otf')),
        );
        expect(CustomFontStore.displayNameForFile('Lobster.ttf'), 'Lobster');
        expect(
          CustomFontStore.displayNameForPath('C:\\\\fonts\\\\Lobster.otf'),
          'Lobster',
        );
        expect(CustomFontStore.extensionFor('/x/Lobster.TTC'), 'ttc');
        expect(
          CustomFontEntry.fromPath('/x/Lobster.ttf').displayName,
          'Lobster',
        );
      },
    );
  });
}
