import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/models.dart';
import '../navigation/glass_tab.dart';
import '../theme/glass_theme.dart';
import '../theme/glass_theme_colors.dart';
import '../theme/glass_type.dart';
import 'color_hex.dart';
import 'custom_font_store.dart';
import 'profile_avatar_store.dart';
import 'wallpaper_store.dart';

/// 必须在 `main()` 中 override 为真实的 SharedPreferences 实例。
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw StateError(
    'sharedPreferencesProvider must be overridden in main()',
  ),
);

/// 持久化键沿用 iOS 的 `glass.*` 命名空间，默认值与行为尽量保持一致。
///
/// 个别平台差异（iOS 没有对应概念 / 任务约定的键）在注释里标注。
class GlassPrefKeys {
  static const themeMode = 'glass.themeMode';
  static const accent = 'glass.accent';
  static const iconStyle = 'glass.iconStyle';
  static const language = 'glass.language';
  static const autoResumeLast = 'glass.playback.autoResumeLast';
  static const autoSkipOnFailure = 'glass.playback.autoSkipOnFailure';

  /// 匿名使用统计（在线 / 听歌时长心跳），与 iOS 同键名，默认开启。
  static const usageStatsEnabled = 'glass.stats.enabled';

  // ---- 个性化（与 iOS `Theme.swift` / 设置页同名键）-------------------------

  /// 当前壁纸文件路径（iOS `ThemeStore.backgroundImageKey`；Android 只有一套）。
  static const wallpaperPath = 'glass.background.image';
  static const wallpaperPathLight = 'glass.background.image.light';
  static const wallpaperPathDark = 'glass.background.image.dark';

  /// 壁纸模糊开关。iOS 没有布尔值（只有主页 `glass.homeWallpaperBlur` 0~30），
  /// 这是 Android 侧新增的键；读取时会回退参考 `glass.homeWallpaperBlur`。
  static const wallpaperBlur = 'glass.wallpaperBlur';
  static const homeWallpaperBlur = 'glass.homeWallpaperBlur';

  /// 自定义背景色（iOS 以 `RRGGBB` 字符串保存；Android 状态里是 0xRRGGBB 整数）。
  static const backgroundHex = 'glass.background.custom';
  static const backgroundHexLight = 'glass.background.custom.light';
  static const backgroundHexDark = 'glass.background.custom.dark';

  /// 当前自定义字体展示名。iOS 同键存 PostScript 名；Android 存展示名，
  /// 真正的字体文件路径另存 [customFontPath]。
  static const customFontName = 'glass.globalFont';

  /// 当前自定义字体文件绝对路径（Android 新增；文件不存在时回退系统字体）。
  static const customFontPath = 'glass.fontPath';

  /// 全局字号缩放（0.85 ~ 1.3），与 iOS `GlassFont.scaleKey` 同键。
  static const fontScale = 'glass.fontScale';

  /// 自定义头像文件路径（Android 新增；iOS 用固定 Documents/ProfileAvatar/avatar.png）。
  static const avatarPath = 'glass.avatarPath';

  /// 底部标签顺序（与 iOS `TabOrderStore.rawKey` 同键）。值按 iOS 格式存中文标题，
  /// 读取时同时接受规范枚举名。
  static const tabOrder = 'glass.tabOrder.raw';

  /// 圣诞飘雪开关。任务约定键为 `glass.snowfall`；iOS 实际用
  /// `glass.snowfall.enabled`，读取时兼容旧键。
  static const snowfall = 'glass.snowfall';
  static const snowfallIos = 'glass.snowfall.enabled';

  /// 自定义强调色（iOS `ThemeStore.customAccentKey`，`RRGGBB` 字符串）。
  static const customAccent = 'glass.accent.custom';
}

/// 应用内图标风格（iOS `AppIconStyle`）。
///
/// - `ktClay`：默认「KT猫·黏土」贴纸（有 PNG 资源）。
/// - `system`：系统符号。
/// - `christmas`：圣诞主题的节日符号（iOS 用 SF Symbols；Android 用 Material 图标映射，
///   iOS 资源目录里没有对应的 Christmas PNG）。
enum GlassIconStyle {
  ktClay('ktClay', 'KT猫·黏土'),
  system('system', '系统符号'),
  christmas('christmas', '圣诞');

  const GlassIconStyle(this.storageValue, this.title);

  final String storageValue;
  final String title;

  static GlassIconStyle fromStorage(String? raw) {
    for (final style in GlassIconStyle.values) {
      if (style.storageValue == raw || style.name == raw) return style;
    }
    return GlassIconStyle.ktClay;
  }

  /// 某个图标位的贴纸资源；非贴纸风格返回 null（调用方回退到 Material 图标）。
  String? assetFor(String assetName) => this == ktClay
      ? 'assets/icons/${assetName.startsWith('tab_') || assetName.startsWith('theme_') ? assetName : 'sticker_kt_clay_$assetName'}.png'
      : null;
}

class SettingsState {
  const SettingsState({
    this.themeMode = ThemeMode.system,
    this.accent = GlassAccent.amber,
    this.iconStyle = GlassIconStyle.ktClay,
    this.language = 'zh-Hans',
    this.audioQuality = AudioQuality.hires,
    this.autoSkipOnFailure = true,
    this.autoResumeLast = true,
    this.usageStatsEnabled = true,
    this.wallpaperPath,
    this.wallpaperBlur = false,
    this.backgroundHex,
    this.customFontPath,
    this.customFontName,
    this.fontScale = 1.0,
    this.avatarPath,
    this.tabOrder = defaultTabOrder,
    this.snowfall = false,
    this.customAccent,
  });

  /// 默认顺序：规范 `GlassTab` 枚举名。
  static const List<String> defaultTabOrder = [
    'discover',
    'search',
    'library',
    'profile',
  ];

  static const Object _unset = Object();

  final ThemeMode themeMode;
  final GlassAccent accent;
  final GlassIconStyle iconStyle;

  /// iOS AppLanguage rawValue：`zh-Hans` 或 `en`
  final String language;
  final AudioQuality audioQuality;
  final bool autoSkipOnFailure;
  final bool autoResumeLast;

  /// 是否上报匿名在线 / 听歌时长（`OnlineStatsReporter`）。
  final bool usageStatsEnabled;

  /// 当前壁纸条目的绝对路径；null 表示不用壁纸。
  final String? wallpaperPath;
  final bool wallpaperBlur;

  /// 自定义背景色 0xRRGGBB；null 表示使用默认 systemBackground。
  final int? backgroundHex;

  /// 当前自定义字体文件路径 / 展示名；null 表示系统字体。
  final String? customFontPath;
  final String? customFontName;

  /// 全局字号缩放（0.85 ~ 1.3）。
  final double fontScale;

  /// 自定义头像文件路径；null 表示使用账号头像 / 占位。
  final String? avatarPath;

  /// 底部标签顺序，值为规范 `GlassTab` 名称。
  final List<String> tabOrder;

  /// 圣诞飘雪开关。
  final bool snowfall;

  /// 自定义强调色 0xRRGGBB；null 表示使用预设主题色。
  final int? customAccent;

  bool get isEnglish => language == 'en';

  Locale get locale => Locale(isEnglish ? 'en' : 'zh');

  SettingsState copyWith({
    ThemeMode? themeMode,
    GlassAccent? accent,
    GlassIconStyle? iconStyle,
    String? language,
    AudioQuality? audioQuality,
    bool? autoSkipOnFailure,
    bool? autoResumeLast,
    bool? usageStatsEnabled,
    Object? wallpaperPath = _unset,
    bool? wallpaperBlur,
    Object? backgroundHex = _unset,
    Object? customFontPath = _unset,
    Object? customFontName = _unset,
    double? fontScale,
    Object? avatarPath = _unset,
    List<String>? tabOrder,
    bool? snowfall,
    Object? customAccent = _unset,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      accent: accent ?? this.accent,
      iconStyle: iconStyle ?? this.iconStyle,
      language: language ?? this.language,
      audioQuality: audioQuality ?? this.audioQuality,
      autoSkipOnFailure: autoSkipOnFailure ?? this.autoSkipOnFailure,
      autoResumeLast: autoResumeLast ?? this.autoResumeLast,
      usageStatsEnabled: usageStatsEnabled ?? this.usageStatsEnabled,
      wallpaperPath: identical(wallpaperPath, _unset)
          ? this.wallpaperPath
          : wallpaperPath as String?,
      wallpaperBlur: wallpaperBlur ?? this.wallpaperBlur,
      backgroundHex: identical(backgroundHex, _unset)
          ? this.backgroundHex
          : backgroundHex as int?,
      customFontPath: identical(customFontPath, _unset)
          ? this.customFontPath
          : customFontPath as String?,
      customFontName: identical(customFontName, _unset)
          ? this.customFontName
          : customFontName as String?,
      fontScale: fontScale ?? this.fontScale,
      avatarPath: identical(avatarPath, _unset)
          ? this.avatarPath
          : avatarPath as String?,
      tabOrder: tabOrder ?? this.tabOrder,
      snowfall: snowfall ?? this.snowfall,
      customAccent: identical(customAccent, _unset)
          ? this.customAccent
          : customAccent as int?,
    );
  }

  /// 纯解析（无副作用、无 IO），便于单元测试默认值 / 兼容旧值。
  factory SettingsState.fromPrefs(SharedPreferences prefs) {
    final rawScale = prefs.get(GlassPrefKeys.fontScale);
    final scaleValue = rawScale is num && rawScale > 0
        ? rawScale.toDouble()
        : 1.0;
    final fontPath = _nonEmpty(
      _readString(prefs, GlassPrefKeys.customFontPath),
    );
    // 没有字体文件路径时名字不生效（只恢复了 prefs 时回退系统字体）。
    var fontName = fontPath == null
        ? null
        : _nonEmpty(_readString(prefs, GlassPrefKeys.customFontName));
    if (fontPath != null && fontName == null) {
      fontName = CustomFontStore.displayNameForPath(fontPath);
    }
    final rawBlur = prefs.get(GlassPrefKeys.homeWallpaperBlur);
    final legacyBlur = rawBlur is num && rawBlur > 0;
    final orderRaw = _readString(prefs, GlassPrefKeys.tabOrder);
    final tabOrder = orderRaw == null || orderRaw.trim().isEmpty
        ? defaultTabOrder
        : GlassTab.parseOrder(orderRaw)
              .map((tab) => tab.name)
              .toList(growable: false);
    return SettingsState(
      themeMode: _parseThemeMode(_readString(prefs, GlassPrefKeys.themeMode)),
      accent: GlassAccent.fromStorage(_readString(prefs, GlassPrefKeys.accent)),
      iconStyle: GlassIconStyle.fromStorage(
        _readString(prefs, GlassPrefKeys.iconStyle),
      ),
      language: _parseLanguage(_readString(prefs, GlassPrefKeys.language)),
      audioQuality: AudioQuality.fromStorage(
        _readString(prefs, AudioQuality.storageKey),
      ),
      autoSkipOnFailure:
          _readBool(prefs, GlassPrefKeys.autoSkipOnFailure) ?? true,
      autoResumeLast: _readBool(prefs, GlassPrefKeys.autoResumeLast) ?? true,
      usageStatsEnabled:
          _readBool(prefs, GlassPrefKeys.usageStatsEnabled) ?? true,
      wallpaperPath: _firstNonEmpty([
        _readString(prefs, GlassPrefKeys.wallpaperPath),
        _readString(prefs, GlassPrefKeys.wallpaperPathLight),
        _readString(prefs, GlassPrefKeys.wallpaperPathDark),
      ]),
      wallpaperBlur:
          _readBool(prefs, GlassPrefKeys.wallpaperBlur) ?? legacyBlur,
      backgroundHex: _readHexPref(prefs, [
        GlassPrefKeys.backgroundHex,
        GlassPrefKeys.backgroundHexLight,
        GlassPrefKeys.backgroundHexDark,
      ]),
      customFontPath: fontPath,
      customFontName: fontName,
      fontScale: GlassFont.clampScale(scaleValue),
      avatarPath: _nonEmpty(_readString(prefs, GlassPrefKeys.avatarPath)),
      tabOrder: tabOrder,
      snowfall:
          _readBool(prefs, GlassPrefKeys.snowfall) ??
          _readBool(prefs, GlassPrefKeys.snowfallIos) ??
          false,
      customAccent: _readHexPref(prefs, [GlassPrefKeys.customAccent]),
    );
  }

  /// 容忍旧数据 / 手工改坏的 prefs 类型（避免 `getBool` / `getString` 强转抛异常）。
  static String? _readString(SharedPreferences prefs, String key) {
    final value = prefs.get(key);
    return value is String ? value : null;
  }

  static bool? _readBool(SharedPreferences prefs, String key) {
    final value = prefs.get(key);
    return value is bool ? value : null;
  }

  static String? _nonEmpty(String? value) =>
      value == null || value.isEmpty ? null : value;

  static String? _firstNonEmpty(List<String?> values) {
    for (final value in values) {
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  static int? _readHexPref(SharedPreferences prefs, List<String> keys) {
    for (final key in keys) {
      final parsed = parseGlassHexPref(prefs.get(key));
      if (parsed != null) return parsed;
    }
    return null;
  }

  static ThemeMode _parseThemeMode(String? raw) {
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      default:
        // 与 iOS 端一致：默认跟随系统外观。
        return ThemeMode.system;
    }
  }

  static String _parseLanguage(String? raw) => raw == 'en' ? 'en' : 'zh-Hans';
}

final settingsProvider = NotifierProvider<SettingsController, SettingsState>(
  SettingsController.new,
);

/// 当前自定义头像文件路径（设置页 / 「我的」页头像可直接 watch）。
final customAvatarPathProvider = Provider<String?>(
  (ref) => ref.watch(settingsProvider.select((state) => state.avatarPath)),
);

/// 已导入的自定义字体列表（扫描 app support `fonts/`）。
final customFontsProvider = FutureProvider<List<CustomFontEntry>>(
  (ref) => CustomFontStore.listFonts(),
);

class SettingsController extends Notifier<SettingsState> {
  @override
  SettingsState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    var loaded = SettingsState.fromPrefs(prefs);
    // 文件丢失 → 回退系统字体 / 账号头像，并清理过期记录。
    final fontPath = loaded.customFontPath;
    if (fontPath != null && !File(fontPath).existsSync()) {
      loaded = loaded.copyWith(customFontPath: null, customFontName: null);
      prefs.remove(GlassPrefKeys.customFontPath);
      prefs.remove(GlassPrefKeys.customFontName);
    }
    final avatarPath = loaded.avatarPath;
    if (avatarPath != null && !File(avatarPath).existsSync()) {
      loaded = loaded.copyWith(avatarPath: null);
      prefs.remove(GlassPrefKeys.avatarPath);
    }
    _applyGlobals(loaded, restoreFont: true);
    final activePath = loaded.customFontPath;
    if (activePath != null) {
      // 异步注册字体字节；完成后设置 GlassFont.family。失败时回退系统字体。
      unawaited(_loadActiveFont(activePath, loaded.customFontName));
    }
    return loaded;
  }

  // ---- 外观 -----------------------------------------------------------------

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
    ref
        .read(sharedPreferencesProvider)
        .setString(GlassPrefKeys.themeMode, mode.name);
  }

  void setAccent(GlassAccent accent) {
    state = state.copyWith(accent: accent);
    // 与 iOS 相同的存储值（中文名称）
    ref
        .read(sharedPreferencesProvider)
        .setString(GlassPrefKeys.accent, accent.storageValue);
  }

  /// 选择预设主题色：同时清除自定义强调色（对应 iOS 设置页的行为）。
  void selectPresetAccent(GlassAccent accent) {
    final prefs = ref.read(sharedPreferencesProvider);
    state = state.copyWith(accent: accent, customAccent: null);
    prefs.setString(GlassPrefKeys.accent, accent.storageValue);
    prefs.setString(GlassPrefKeys.customAccent, '');
    _applyGlobals(state);
  }

  void setCustomAccent(int? rgb) {
    if (rgb == null) {
      clearCustomAccent();
      return;
    }
    final normalized = rgb & 0xFFFFFF;
    state = state.copyWith(customAccent: normalized);
    ref
        .read(sharedPreferencesProvider)
        .setString(GlassPrefKeys.customAccent, formatGlassHexColor(normalized));
    _applyGlobals(state);
  }

  void clearCustomAccent() {
    state = state.copyWith(customAccent: null);
    // iOS `setCustomAccent(nil)` 写入空字符串。
    ref
        .read(sharedPreferencesProvider)
        .setString(GlassPrefKeys.customAccent, '');
    _applyGlobals(state);
  }

  void setIconStyle(GlassIconStyle style) {
    state = state.copyWith(iconStyle: style);
    ref
        .read(sharedPreferencesProvider)
        .setString(GlassPrefKeys.iconStyle, style.storageValue);
  }

  void setLanguage(String language) {
    final normalized = language == 'en' ? 'en' : 'zh-Hans';
    state = state.copyWith(language: normalized);
    ref
        .read(sharedPreferencesProvider)
        .setString(GlassPrefKeys.language, normalized);
  }

  void setAudioQuality(AudioQuality quality) {
    state = state.copyWith(audioQuality: quality);
    ref
        .read(sharedPreferencesProvider)
        .setString(AudioQuality.storageKey, quality.name);
  }

  void setAutoSkipOnFailure(bool value) {
    state = state.copyWith(autoSkipOnFailure: value);
    ref
        .read(sharedPreferencesProvider)
        .setBool(GlassPrefKeys.autoSkipOnFailure, value);
  }

  void setAutoResumeLast(bool value) {
    state = state.copyWith(autoResumeLast: value);
    ref
        .read(sharedPreferencesProvider)
        .setBool(GlassPrefKeys.autoResumeLast, value);
  }

  void setUsageStatsEnabled(bool value) {
    state = state.copyWith(usageStatsEnabled: value);
    ref
        .read(sharedPreferencesProvider)
        .setBool(GlassPrefKeys.usageStatsEnabled, value);
  }

  // ---- 壁纸 / 背景 ----------------------------------------------------------

  /// 设置壁纸路径；传 null / 空字符串表示不使用壁纸（保留文件，可再次选择）。
  void setWallpaper(String? path) {
    final normalized = path == null || path.isEmpty ? null : path;
    state = state.copyWith(wallpaperPath: normalized);
    final prefs = ref.read(sharedPreferencesProvider);
    // 同步写 light / dark / 旧键，与 iOS 的存储格式保持一致。
    for (final key in const [
      GlassPrefKeys.wallpaperPath,
      GlassPrefKeys.wallpaperPathLight,
      GlassPrefKeys.wallpaperPathDark,
    ]) {
      prefs.setString(key, normalized ?? '');
    }
  }

  void clearWallpaper() => setWallpaper(null);

  /// 选择相册图片作为壁纸：复制到 app support `wallpapers/` 再应用。
  Future<bool> chooseWallpaper(
    Uint8List bytes, {
    String? extension,
    String? sourceName,
  }) async {
    final path = await WallpaperStore.save(
      bytes,
      extension: extension,
      sourceName: sourceName,
    );
    if (path == null) return false;
    if (!ref.mounted) return false;
    setWallpaper(path);
    return true;
  }

  void setWallpaperBlur(bool value) {
    state = state.copyWith(wallpaperBlur: value);
    ref
        .read(sharedPreferencesProvider)
        .setBool(GlassPrefKeys.wallpaperBlur, value);
  }

  /// 设置自定义背景色（0xRRGGBB）；null 表示恢复默认背景。
  void setBackgroundHex(int? rgb) {
    final prefs = ref.read(sharedPreferencesProvider);
    final normalized = rgb == null ? null : rgb & 0xFFFFFF;
    state = state.copyWith(backgroundHex: normalized);
    final hex = normalized == null ? '' : formatGlassHexColor(normalized);
    for (final key in const [
      GlassPrefKeys.backgroundHex,
      GlassPrefKeys.backgroundHexLight,
      GlassPrefKeys.backgroundHexDark,
    ]) {
      prefs.setString(key, hex);
    }
  }

  // ---- 字体 -----------------------------------------------------------------

  void setFontScale(double value) {
    final clamped = GlassFont.clampScale(value);
    state = state.copyWith(fontScale: clamped);
    GlassFont.scale = clamped;
    ref
        .read(sharedPreferencesProvider)
        .setDouble(GlassPrefKeys.fontScale, clamped);
  }

  /// 应用一个已导入字体：先注册字体字节，成功后才切换全局字体。
  Future<bool> applyCustomFont(CustomFontEntry entry) async {
    final loaded = await CustomFontStore.load(entry);
    if (!loaded) return false;
    if (!ref.mounted) return false;
    GlassFont.family = entry.family;
    _storeActiveFont(entry.path, entry.displayName);
    return true;
  }

  /// 从文件选择器导入字体并立即应用（对应 iOS `FontManager.install`）。
  Future<bool> importCustomFont(String originalName, Uint8List bytes) async {
    final entry = await CustomFontStore.importFont(
      originalName: originalName,
      bytes: bytes,
    );
    if (entry == null) return false;
    return applyCustomFont(entry);
  }

  /// 切换回系统字体（保留已导入的字体文件）。
  void clearCustomFont() {
    GlassFont.family = null;
    _storeActiveFont(null, null);
  }

  /// 删除一个已导入字体；若正在使用则回退系统字体。
  Future<void> deleteCustomFont(CustomFontEntry entry) async {
    final active = state.customFontPath == entry.path;
    await CustomFontStore.delete(entry);
    if (!ref.mounted) return;
    if (active) clearCustomFont();
  }

  /// 删除全部导入字体并恢复系统字体（对应 iOS `FontManager.clear`）。
  Future<void> clearAllCustomFonts() async {
    await CustomFontStore.clear();
    if (!ref.mounted) return;
    clearCustomFont();
  }

  /// 供「我的」页 / 设置页选择头像后调用。
  Future<bool> chooseAvatar(
    Uint8List bytes, {
    String? extension,
    String? sourceName,
  }) async {
    final path = await ProfileAvatarStore.save(
      bytes,
      extension: extension,
      sourceName: sourceName,
    );
    if (path == null) return false;
    if (!ref.mounted) return false;
    state = state.copyWith(avatarPath: path);
    ref
        .read(sharedPreferencesProvider)
        .setString(GlassPrefKeys.avatarPath, path);
    return true;
  }

  /// 恢复账号头像 / 占位：删除本地自定义头像并清空路径。
  Future<void> resetAvatar() async {
    await ProfileAvatarStore.clear();
    if (!ref.mounted) return;
    state = state.copyWith(avatarPath: null);
    ref.read(sharedPreferencesProvider).remove(GlassPrefKeys.avatarPath);
  }

  // ---- 底部标签排序 ----------------------------------------------------------

  void moveTabUp(GlassTab tab) => _moveTab(tab, -1);
  void moveTabDown(GlassTab tab) => _moveTab(tab, 1);

  void _moveTab(GlassTab tab, int delta) {
    final order = GlassTab.orderedFrom(state.tabOrder).toList();
    final index = order.indexOf(tab);
    if (index < 0) return;
    final target = index + delta;
    if (target < 0 || target >= order.length) return;
    final moved = order.removeAt(index);
    order.insert(target, moved);
    _storeTabOrder(order);
  }

  void resetTabOrder() {
    _storeTabOrder([...GlassTab.defaultOrder]);
  }

  void _storeTabOrder(List<GlassTab> order) {
    final normalized = GlassTab.orderedFrom(order.map((tab) => tab.name));
    state = state.copyWith(
      tabOrder: normalized.map((tab) => tab.name).toList(growable: false),
    );
    // 存储值与 iOS 完全一致：逗号分隔的中文标题。
    ref
        .read(sharedPreferencesProvider)
        .setString(
          GlassPrefKeys.tabOrder,
          normalized.map((tab) => tab.title).join(','),
        );
  }

  // ---- 圣诞飘雪 --------------------------------------------------------------

  void setSnowfall(bool value) {
    state = state.copyWith(snowfall: value);
    final prefs = ref.read(sharedPreferencesProvider);
    prefs.setBool(GlassPrefKeys.snowfall, value);
    // 同步 iOS 键，便于配置互通。
    prefs.setBool(GlassPrefKeys.snowfallIos, value);
  }

  // ---- 内部 -----------------------------------------------------------------

  void _applyGlobals(SettingsState next, {bool restoreFont = false}) {
    GlassFont.scale = GlassFont.clampScale(next.fontScale);
    final custom = next.customAccent;
    GlassThemeColors.customAccentOverride = custom == null
        ? null
        : Color(opaqueColorValue(custom));
    if (restoreFont) {
      final path = next.customFontPath;
      if (path == null) {
        GlassFont.family = null;
      } else {
        final family = CustomFontStore.familyForPath(path);
        GlassFont.family = CustomFontStore.isLoadedFamily(family)
            ? family
            : null;
      }
    }
  }

  void _storeActiveFont(String? path, String? name) {
    state = state.copyWith(customFontPath: path, customFontName: name);
    final prefs = ref.read(sharedPreferencesProvider);
    if (path == null) {
      prefs.remove(GlassPrefKeys.customFontPath);
      prefs.remove(GlassPrefKeys.customFontName);
    } else {
      prefs.setString(GlassPrefKeys.customFontPath, path);
      prefs.setString(GlassPrefKeys.customFontName, name ?? '');
    }
  }

  Future<void> _loadActiveFont(String path, String? displayName) async {
    final entry = CustomFontEntry.fromPath(path, displayName: displayName);
    try {
      final loaded = await CustomFontStore.load(entry);
      if (!ref.mounted) return;
      if (!loaded) {
        // 字体无效（或文件刚被移除）→ 回退系统字体。
        clearCustomFont();
        return;
      }
      GlassFont.family = entry.family;
      // 字体字节是异步注册的：触发一次重建，让已构建的页面用上新字体。
      state = state.copyWith();
    } catch (_) {
      if (ref.mounted) clearCustomFont();
    }
  }
}
