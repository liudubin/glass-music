import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/models.dart';
import '../theme/glass_theme.dart';

/// 必须在 `main()` 中 override 为真实的 SharedPreferences 实例。
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw StateError(
    'sharedPreferencesProvider must be overridden in main()',
  ),
);

/// 持久化键沿用 iOS 的 `glass.*` 命名空间，默认值与行为尽量保持一致。
class GlassPrefKeys {
  static const themeMode = 'glass.themeMode';
  static const accent = 'glass.accent';
  static const iconStyle = 'glass.iconStyle';
  static const language = 'glass.language';
  static const autoResumeLast = 'glass.playback.autoResumeLast';
  static const autoSkipOnFailure = 'glass.playback.autoSkipOnFailure';

  /// 匿名使用统计（在线 / 听歌时长心跳），与 iOS 同键名，默认开启。
  static const usageStatsEnabled = 'glass.stats.enabled';
}

/// 应用内图标风格（iOS `AppIconStyle`）：默认「KT猫·黏土」贴纸，或「系统符号」。
enum GlassIconStyle {
  ktClay('ktClay', 'KT猫·黏土'),
  system('system', '系统符号');

  const GlassIconStyle(this.storageValue, this.title);

  final String storageValue;
  final String title;

  static GlassIconStyle fromStorage(String? raw) {
    for (final style in GlassIconStyle.values) {
      if (style.storageValue == raw || style.name == raw) return style;
    }
    return GlassIconStyle.ktClay;
  }

  /// 某个图标位的贴纸资源；「系统符号」风格返回 null（调用方回退到 Material 图标）。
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
  });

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
    );
  }
}

final settingsProvider = NotifierProvider<SettingsController, SettingsState>(
  SettingsController.new,
);

class SettingsController extends Notifier<SettingsState> {
  @override
  SettingsState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return SettingsState(
      themeMode: _parseThemeMode(prefs.getString(GlassPrefKeys.themeMode)),
      accent: GlassAccent.fromStorage(prefs.getString(GlassPrefKeys.accent)),
      iconStyle: GlassIconStyle.fromStorage(
        prefs.getString(GlassPrefKeys.iconStyle),
      ),
      language: _parseLanguage(prefs.getString(GlassPrefKeys.language)),
      audioQuality: AudioQuality.fromStorage(
        prefs.getString(AudioQuality.storageKey),
      ),
      autoSkipOnFailure: prefs.getBool(GlassPrefKeys.autoSkipOnFailure) ?? true,
      autoResumeLast: prefs.getBool(GlassPrefKeys.autoResumeLast) ?? true,
      usageStatsEnabled: prefs.getBool(GlassPrefKeys.usageStatsEnabled) ?? true,
    );
  }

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
