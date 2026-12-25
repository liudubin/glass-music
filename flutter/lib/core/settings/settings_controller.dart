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
  static const language = 'glass.language';
  static const autoResumeLast = 'glass.playback.autoResumeLast';
  static const autoSkipOnFailure = 'glass.playback.autoSkipOnFailure';
}

class SettingsState {
  const SettingsState({
    this.themeMode = ThemeMode.dark,
    this.accent = GlassAccent.amber,
    this.language = 'zh-Hans',
    this.audioQuality = AudioQuality.hires,
    this.autoSkipOnFailure = true,
    this.autoResumeLast = true,
  });

  final ThemeMode themeMode;
  final GlassAccent accent;

  /// iOS AppLanguage rawValue：`zh-Hans` 或 `en`
  final String language;
  final AudioQuality audioQuality;
  final bool autoSkipOnFailure;
  final bool autoResumeLast;

  bool get isEnglish => language == 'en';

  Locale get locale => Locale(isEnglish ? 'en' : 'zh');

  SettingsState copyWith({
    ThemeMode? themeMode,
    GlassAccent? accent,
    String? language,
    AudioQuality? audioQuality,
    bool? autoSkipOnFailure,
    bool? autoResumeLast,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      accent: accent ?? this.accent,
      language: language ?? this.language,
      audioQuality: audioQuality ?? this.audioQuality,
      autoSkipOnFailure: autoSkipOnFailure ?? this.autoSkipOnFailure,
      autoResumeLast: autoResumeLast ?? this.autoResumeLast,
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
      language: _parseLanguage(prefs.getString(GlassPrefKeys.language)),
      audioQuality: AudioQuality.fromStorage(
        prefs.getString(AudioQuality.storageKey),
      ),
      autoSkipOnFailure: prefs.getBool(GlassPrefKeys.autoSkipOnFailure) ?? true,
      autoResumeLast: prefs.getBool(GlassPrefKeys.autoResumeLast) ?? true,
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

  static ThemeMode _parseThemeMode(String? raw) {
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      default:
        // 方向 A「浮光」以深色玻璃为旗舰体验；新安装默认深色，仍可在设置中切换。
        return ThemeMode.dark;
    }
  }

  static String _parseLanguage(String? raw) => raw == 'en' ? 'en' : 'zh-Hans';
}
