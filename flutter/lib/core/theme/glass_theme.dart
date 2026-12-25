import 'package:material_ui/material_ui.dart';

import 'glass_theme_colors.dart';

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

/// 方向 A「浮光 Tidal Glass」：深色玻璃为主，浅色为奶雾玻璃。
class GlassTheme {
  const GlassTheme._();

  static ThemeData light(GlassAccent accent) =>
      _build(accent, Brightness.light);
  static ThemeData dark(GlassAccent accent) => _build(accent, Brightness.dark);

  static ThemeData _build(GlassAccent accent, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final tokens = GlassThemeColors.forBrightness(brightness);
    final primary = accent.tint(brightness);
    final onPrimary = dark ? const Color(0xFF1B1409) : Colors.white;
    final surface = dark ? const Color(0xFF0A1418) : const Color(0xFFF4F7F5);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent.highlight,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: onPrimary,
          secondary: accent.gradientColors[1],
          surface: surface,
          onSurface: tokens.ink,
          onSurfaceVariant: tokens.inkSecondary,
          surfaceContainer: dark
              ? const Color(0xFF0D1A1F)
              : const Color(0xFFECF2F0),
          surfaceContainerHigh: dark
              ? const Color(0xFF102026)
              : const Color(0xFFF7FAF8),
          surfaceContainerHighest: dark
              ? const Color(0xFF14272E)
              : const Color(0xFFFFFFFF),
          surfaceTint: Colors.transparent,
          outline: tokens.inkTertiary,
          outlineVariant: tokens.glassBorder.withValues(alpha: 0.55),
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: surface,
    );
    final textTheme = base.textTheme
        .apply(bodyColor: tokens.ink, displayColor: tokens.ink)
        .copyWith(
          headlineLarge: base.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.35,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          titleSmall: base.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.35),
          bodySmall: base.textTheme.bodySmall?.copyWith(height: 1.35),
        );

    return base.copyWith(
      textTheme: textTheme,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: tokens.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      dividerTheme: DividerThemeData(
        color: tokens.glassBorder.withValues(alpha: 0.45),
        thickness: 0.7,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.chipFill,
        selectedColor: primary.withValues(alpha: 0.24),
        disabledColor: tokens.chipFill.withValues(alpha: 0.4),
        side: BorderSide(color: tokens.chipBorder),
        shape: const StadiumBorder(),
        labelStyle: TextStyle(
          color: tokens.ink,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: TextStyle(
          color: tokens.inkSecondary,
          fontSize: 12,
        ),
        checkmarkColor: primary,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        deleteIconColor: tokens.inkSecondary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.panelFill,
        hintStyle: TextStyle(color: tokens.inkTertiary, fontSize: 13.5),
        labelStyle: TextStyle(color: tokens.inkSecondary),
        prefixIconColor: tokens.inkSecondary,
        suffixIconColor: tokens.inkSecondary,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: tokens.glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: tokens.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: primary, width: 1.2),
        ),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: primary,
        inactiveTrackColor: tokens.glassBorder,
        thumbColor: tokens.ink,
        overlayColor: primary.withValues(alpha: 0.16),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        trackShape: const RoundedRectSliderTrackShape(),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        modalBackgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        dragHandleColor: tokens.inkTertiary,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.surfaceContainerHighest,
        contentTextStyle: TextStyle(color: tokens.ink),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 44),
          backgroundColor: primary,
          foregroundColor: onPrimary,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: TextStyle(color: tokens.ink, fontSize: 12),
      ),
    );
  }
}
