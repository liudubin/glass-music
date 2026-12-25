import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
}

class SettingsState {
  const SettingsState({
    this.themeMode = ThemeMode.system,
    this.accent = GlassAccent.amber,
    this.language = 'zh-Hans',
  });

  final ThemeMode themeMode;
  final GlassAccent accent;

  /// iOS AppLanguage rawValue：`zh-Hans` 或 `en`
  final String language;

  bool get isEnglish => language == 'en';

  Locale get locale => Locale(isEnglish ? 'en' : 'zh');

  SettingsState copyWith({
    ThemeMode? themeMode,
    GlassAccent? accent,
    String? language,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      accent: accent ?? this.accent,
      language: language ?? this.language,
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

  static ThemeMode _parseThemeMode(String? raw) {
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  static String _parseLanguage(String? raw) => raw == 'en' ? 'en' : 'zh-Hans';
}
