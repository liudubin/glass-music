import 'package:material_ui/material_ui.dart';

Color _rgb(double r, double g, double b) =>
    Color.fromRGBO((r * 255).round(), (g * 255).round(), (b * 255).round(), 1);

/// Glass 品牌主题色。存储值与 iOS 端 `glass.accent` 的 rawValue 保持一致，
/// 便于未来备份 / 同步时互通。MVP 选择器只展示非季节性主题色。
enum GlassAccent {
  amber('琥珀暖金'),
  mint('青碧湖绿'),
  pink('樱粉'),
  sky('星蓝'),
  violet('罗兰紫'),
  cyber('赛博青'),
  peach('蜜桃粉'),
  gold('鎏金黑'),
  emerald('翡翠绿'),
  christmas('圣诞');

  const GlassAccent(this.storageValue);

  /// 与 iOS 端一致的持久化值（中文名称）
  final String storageValue;

  /// 稳定标识，用于 ARB 文案键 / 测试
  String get id => name;

  bool get isSeasonal => this == christmas;

  static GlassAccent fromStorage(String? raw) {
    for (final accent in GlassAccent.values) {
      if (accent.storageValue == raw || accent.name == raw) return accent;
    }
    return GlassAccent.amber;
  }

  /// 渐变强调色（对应 iOS GlassAccent.gradientColors）
  List<Color> get gradientColors {
    switch (this) {
      case GlassAccent.amber:
        return [_rgb(0.949, 0.639, 0.235), _rgb(0.753, 0.478, 0.039)];
      case GlassAccent.mint:
        return [_rgb(0.42, 0.78, 0.62), _rgb(0.16, 0.55, 0.42)];
      case GlassAccent.pink:
        return [_rgb(0.96, 0.56, 0.70), _rgb(0.82, 0.37, 0.56)];
      case GlassAccent.sky:
        return [_rgb(0.39, 0.71, 0.96), _rgb(0.23, 0.48, 0.84)];
      case GlassAccent.violet:
        return [_rgb(0.70, 0.62, 0.86), _rgb(0.49, 0.34, 0.76)];
      case GlassAccent.cyber:
        return [_rgb(0.25, 0.90, 0.85), _rgb(0.05, 0.55, 0.65)];
      case GlassAccent.peach:
        return [_rgb(1.00, 0.62, 0.52), _rgb(0.95, 0.38, 0.55)];
      case GlassAccent.gold:
        return [_rgb(0.92, 0.75, 0.35), _rgb(0.45, 0.33, 0.10)];
      case GlassAccent.emerald:
        return [_rgb(0.30, 0.85, 0.55), _rgb(0.05, 0.50, 0.35)];
      case GlassAccent.christmas:
        return [_rgb(0.13, 0.55, 0.36), _rgb(0.80, 0.13, 0.22)];
    }
  }

  Color get highlight => this == GlassAccent.christmas
      ? _rgb(1.00, 0.80, 0.36)
      : gradientColors.first;

  /// 浅色模式下的常规着色（深色调，保证对比度；对应 iOS tintLight）
  Color get tintLight {
    switch (this) {
      case GlassAccent.amber:
        return _rgb(0.72, 0.44, 0.03);
      case GlassAccent.mint:
        return _rgb(0.15, 0.53, 0.39);
      case GlassAccent.pink:
        return _rgb(0.78, 0.33, 0.53);
      case GlassAccent.sky:
        return _rgb(0.20, 0.48, 0.84);
      case GlassAccent.violet:
        return _rgb(0.46, 0.34, 0.77);
      case GlassAccent.cyber:
        return _rgb(0.05, 0.48, 0.55);
      case GlassAccent.peach:
        return _rgb(0.82, 0.32, 0.45);
      case GlassAccent.gold:
        return _rgb(0.55, 0.40, 0.08);
      case GlassAccent.emerald:
        return _rgb(0.08, 0.45, 0.30);
      case GlassAccent.christmas:
        return _rgb(0.06, 0.42, 0.27);
    }
  }

  /// 深色模式下的常规着色（亮色调；对应 iOS tintDark）
  Color get tintDark {
    switch (this) {
      case GlassAccent.amber:
        return _rgb(0.96, 0.70, 0.35);
      case GlassAccent.mint:
        return _rgb(0.45, 0.80, 0.64);
      case GlassAccent.pink:
        return _rgb(0.97, 0.60, 0.74);
      case GlassAccent.sky:
        return _rgb(0.45, 0.72, 0.98);
      case GlassAccent.violet:
        return _rgb(0.71, 0.62, 0.92);
      case GlassAccent.cyber:
        return _rgb(0.35, 0.95, 0.88);
      case GlassAccent.peach:
        return _rgb(1.00, 0.68, 0.58);
      case GlassAccent.gold:
        return _rgb(0.94, 0.80, 0.45);
      case GlassAccent.emerald:
        return _rgb(0.42, 0.92, 0.62);
      case GlassAccent.christmas:
        return _rgb(0.98, 0.42, 0.46);
    }
  }

  Color tint(Brightness brightness) =>
      brightness == Brightness.dark ? tintDark : tintLight;
}

/// Material 3 + Glass 品牌配色。
class GlassTheme {
  const GlassTheme._();

  static ThemeData light(GlassAccent accent) =>
      _build(accent, Brightness.light);
  static ThemeData dark(GlassAccent accent) => _build(accent, Brightness.dark);

  static ThemeData _build(GlassAccent accent, Brightness brightness) {
    final primary = accent.tint(brightness);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent.highlight,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: brightness == Brightness.dark
              ? Colors.black
              : Colors.white,
          secondary: accent.gradientColors[1],
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
    );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: primary.withValues(alpha: 0.16),
        elevation: 0,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
