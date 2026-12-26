import 'package:material_ui/material_ui.dart';

import 'glass_theme_colors.dart';
import 'glass_type.dart';

Color _rgb(double r, double g, double b) =>
    Color.fromRGBO((r * 255).round(), (g * 255).round(), (b * 255).round(), 1);

/// Glass 品牌主题色。存储值与 iOS 端 `glass.accent` 的 rawValue 保持一致，
/// 便于未来备份 / 同步时互通。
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

/// iOS 观感主题：systemBackground 底色、黑 / 白主文字、灰色注释、强调色着色。
class GlassTheme {
  const GlassTheme._();

  static ThemeData light(GlassAccent accent) =>
      _build(accent, Brightness.light);
  static ThemeData dark(GlassAccent accent) => _build(accent, Brightness.dark);

  static ThemeData _build(GlassAccent accent, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final tokens = GlassThemeColors.forBrightness(brightness, accent: accent);
    final primary = tokens.accent;
    final onPrimary = dark ? const Color(0xFF1B1409) : Colors.white;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent.highlight,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: onPrimary,
          secondary: accent.gradientColors[1],
          surface: tokens.background,
          onSurface: tokens.label,
          onSurfaceVariant: tokens.secondary,
          surfaceContainer: dark
              ? const Color(0xFF1C1C1E)
              : const Color(0xFFF2F2F7),
          surfaceContainerHigh: dark
              ? const Color(0xFF2C2C2E)
              : const Color(0xFFFFFFFF),
          surfaceContainerHighest: dark
              ? const Color(0xFF3A3A3C)
              : const Color(0xFFFFFFFF),
          surfaceTint: Colors.transparent,
          outline: tokens.secondary,
          outlineVariant: tokens.hairline,
          error: tokens.danger,
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: tokens.background,
    );

    final textTheme = base.textTheme
        .apply(bodyColor: tokens.label, displayColor: tokens.label)
        .copyWith(
          headlineLarge: GlassFont.style(32, GlassFontWeight.bold),
          headlineMedium: GlassFont.style(28, GlassFontWeight.bold),
          headlineSmall: GlassFont.style(26, GlassFontWeight.bold),
          titleLarge: GlassFont.style(21, GlassFontWeight.bold),
          titleMedium: GlassFont.style(17, GlassFontWeight.semibold),
          titleSmall: GlassFont.style(15, GlassFontWeight.semibold),
          bodyLarge: GlassFont.style(16, GlassFontWeight.regular, height: 1.3),
          bodyMedium: GlassFont.style(14, GlassFontWeight.regular, height: 1.3),
          bodySmall: GlassFont.style(12, GlassFontWeight.regular, height: 1.3),
          labelLarge: GlassFont.style(14, GlassFontWeight.medium),
          labelMedium: GlassFont.style(12, GlassFontWeight.medium),
          labelSmall: GlassFont.style(10, GlassFontWeight.semibold),
        );

    return base.copyWith(
      textTheme: textTheme,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: tokens.label,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: GlassFont.style(19, GlassFontWeight.bold),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.hairline,
        thickness: 0.7,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.paneFill,
        selectedColor: primary.withValues(alpha: 0.24),
        disabledColor: tokens.paneFill.withValues(alpha: 0.4),
        side: BorderSide(color: tokens.paneStroke),
        shape: const StadiumBorder(),
        labelStyle: GlassFont.style(13, GlassFontWeight.medium),
        secondaryLabelStyle: GlassFont.style(
          13,
          GlassFontWeight.medium,
          color: tokens.secondary,
        ),
        checkmarkColor: primary,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        deleteIconColor: tokens.secondary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: false,
        hintStyle: GlassFont.style(
          15,
          GlassFontWeight.regular,
          color: tokens.secondary,
        ),
        labelStyle: GlassFont.style(
          15,
          GlassFontWeight.regular,
          color: tokens.secondary,
        ),
        prefixIconColor: tokens.secondary,
        suffixIconColor: tokens.secondary,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: primary,
        inactiveTrackColor: tokens.paneStroke,
        thumbColor: tokens.label,
        overlayColor: primary.withValues(alpha: 0.16),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        trackShape: const RoundedRectSliderTrackShape(),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.card,
        modalBackgroundColor: tokens.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        dragHandleColor: tokens.secondary.withValues(alpha: 0.45),
        dragHandleSize: const Size(36, 5),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
        titleTextStyle: GlassFont.style(17, GlassFontWeight.semibold),
        contentTextStyle: GlassFont.style(13, GlassFontWeight.regular),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: tokens.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
        textStyle: GlassFont.style(15, GlassFontWeight.regular),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: tokens.card,
        contentTextStyle: GlassFont.style(14, GlassFontWeight.medium),
        shape: const StadiumBorder(),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          backgroundColor: primary,
          foregroundColor: onPrimary,
          shape: const StadiumBorder(),
          textStyle: GlassFont.style(15, GlassFontWeight.semibold),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          foregroundColor: tokens.label,
          side: BorderSide(color: tokens.paneStroke),
          shape: const StadiumBorder(),
          textStyle: GlassFont.style(15, GlassFontWeight.semibold),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: GlassFont.style(15, GlassFontWeight.medium),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(tokens.background),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? tokens.label
              : tokens.secondary.withValues(alpha: 0.24),
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: tokens.card,
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: GlassFont.style(12, GlassFontWeight.regular),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          // 推入 / 返回的 iOS 观感转场由 GlassPageTransition 负责；Material 默认页用预测性返回
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        },
      ),
    );
  }
}
