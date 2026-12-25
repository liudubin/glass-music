import 'package:material_ui/material_ui.dart';

/// 液态玻璃（方向 A · 浮光）的设计令牌。明暗两套各自成系统，
/// Material 组件仍可使用 colorScheme，自绘玻璃组件从这里取色。
@immutable
class GlassThemeColors extends ThemeExtension<GlassThemeColors> {
  const GlassThemeColors({
    required this.isDark,
    required this.ink,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.glassTint,
    required this.glassTintStrong,
    required this.glassBorder,
    required this.glassHighlight,
    required this.panelFill,
    required this.dockFill,
    required this.activeTabFill,
    required this.chipFill,
    required this.chipBorder,
    required this.ambientStart,
    required this.ambientMid,
    required this.ambientEnd,
    required this.ambientScrim,
    required this.tealGlow,
    required this.shadow,
  });

  final bool isDark;
  final Color ink;
  final Color inkSecondary;
  final Color inkTertiary;
  final Color glassTint;
  final Color glassTintStrong;
  final Color glassBorder;
  final Color glassHighlight;
  final Color panelFill;
  final Color dockFill;
  final Color activeTabFill;
  final Color chipFill;
  final Color chipBorder;
  final Color ambientStart;
  final Color ambientMid;
  final Color ambientEnd;
  final Color ambientScrim;
  final Color tealGlow;
  final Color shadow;

  static GlassThemeColors forBrightness(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const GlassThemeColors(
        isDark: true,
        ink: Color(0xFFF2F6F6),
        inkSecondary: Color(0xB8EBF3F4),
        inkTertiary: Color(0x70E6F1F3),
        glassTint: Color(0x26FFFFFF),
        glassTintStrong: Color(0x3DFFFFFF),
        glassBorder: Color(0x42FFFFFF),
        glassHighlight: Color(0x8CFFFFFF),
        panelFill: Color(0x14FFFFFF),
        dockFill: Color(0x1FFFFFFF),
        activeTabFill: Color(0x26FFFFFF),
        chipFill: Color(0x12FFFFFF),
        chipBorder: Color(0x30FFFFFF),
        ambientStart: Color(0xFF061015),
        ambientMid: Color(0xFF0A171C),
        ambientEnd: Color(0xFF090F11),
        ambientScrim: Color(0xCC040C0F),
        tealGlow: Color(0xFF2C8792),
        shadow: Color(0x99000000),
      );
    }
    return const GlassThemeColors(
      isDark: false,
      ink: Color(0xFF102024),
      inkSecondary: Color(0x9E102024),
      inkTertiary: Color(0x61102024),
      glassTint: Color(0x99FFFFFF),
      glassTintStrong: Color(0xCCFFFFFF),
      glassBorder: Color(0xD9FFFFFF),
      glassHighlight: Color(0xFFFFFFFF),
      panelFill: Color(0x80FFFFFF),
      dockFill: Color(0xB8FFFFFF),
      activeTabFill: Color(0xD9FFFFFF),
      chipFill: Color(0x66FFFFFF),
      chipBorder: Color(0x99FFFFFF),
      ambientStart: Color(0xFFE4EFEF),
      ambientMid: Color(0xFFF5F1E8),
      ambientEnd: Color(0xFFEDF4F3),
      ambientScrim: Color(0xB8F5F2EA),
      tealGlow: Color(0xFF8FC7CC),
      shadow: Color(0x26122028),
    );
  }

  @override
  GlassThemeColors copyWith({
    bool? isDark,
    Color? ink,
    Color? inkSecondary,
    Color? inkTertiary,
    Color? glassTint,
    Color? glassTintStrong,
    Color? glassBorder,
    Color? glassHighlight,
    Color? panelFill,
    Color? dockFill,
    Color? activeTabFill,
    Color? chipFill,
    Color? chipBorder,
    Color? ambientStart,
    Color? ambientMid,
    Color? ambientEnd,
    Color? ambientScrim,
    Color? tealGlow,
    Color? shadow,
  }) {
    return GlassThemeColors(
      isDark: isDark ?? this.isDark,
      ink: ink ?? this.ink,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkTertiary: inkTertiary ?? this.inkTertiary,
      glassTint: glassTint ?? this.glassTint,
      glassTintStrong: glassTintStrong ?? this.glassTintStrong,
      glassBorder: glassBorder ?? this.glassBorder,
      glassHighlight: glassHighlight ?? this.glassHighlight,
      panelFill: panelFill ?? this.panelFill,
      dockFill: dockFill ?? this.dockFill,
      activeTabFill: activeTabFill ?? this.activeTabFill,
      chipFill: chipFill ?? this.chipFill,
      chipBorder: chipBorder ?? this.chipBorder,
      ambientStart: ambientStart ?? this.ambientStart,
      ambientMid: ambientMid ?? this.ambientMid,
      ambientEnd: ambientEnd ?? this.ambientEnd,
      ambientScrim: ambientScrim ?? this.ambientScrim,
      tealGlow: tealGlow ?? this.tealGlow,
      shadow: shadow ?? this.shadow,
    );
  }

  @override
  GlassThemeColors lerp(ThemeExtension<GlassThemeColors>? other, double t) {
    if (other is! GlassThemeColors) return this;
    return t < 0.5 ? this : other;
  }
}

extension GlassThemeX on BuildContext {
  GlassThemeColors get glass {
    final theme = Theme.of(this);
    return theme.extension<GlassThemeColors>() ??
        GlassThemeColors.forBrightness(theme.brightness);
  }
}
