import 'package:material_ui/material_ui.dart';

import 'glass_theme.dart';

/// iOS 设计令牌（默认「Apple 简洁 / nativeClean」外观，pt == dp）。
///
/// 颜色全部取自 iOS `Theme.swift`：
/// - `glassBackground`  → `systemBackground`（浅色纯白 / 深色纯黑）
/// - `glassLabel`       → 黑 / 白
/// - `glassSecondary`   → #6C6C70 / #98989F（同时作为 `glassComment` 默认值）
/// - `glassGlassFill`   → 玻璃基底填充（浅色白 0.55 / 深色白 0.07 @ 0.55）
/// - `glassAmber`       → 跟随配色主题的 `tintLight` / `tintDark`
/// - `glassSage`        → 成功提示色
@immutable
class GlassThemeColors extends ThemeExtension<GlassThemeColors> {
  const GlassThemeColors({
    required this.isDark,
    required this.background,
    required this.card,
    required this.label,
    required this.secondary,
    required this.accent,
    required this.highlight,
    required this.sage,
    required this.danger,
    required this.paneFill,
    required this.paneFillStrong,
    required this.paneStroke,
    required this.tabBarFill,
    required this.tabBarStroke,
    required this.pillFill,
    required this.chipFill,
    required this.separator,
    required this.hairline,
    required this.shadow,
    required this.shadowStrong,
    required this.accentGradient,
  });

  final bool isDark;

  /// 页面底色（iOS systemBackground）。
  final Color background;

  /// 抬升表面：弹层 / 对话框底色（iOS 深色下弹层为 #1C1C1E）。
  final Color card;

  /// 主文字（glassLabel）。
  final Color label;

  /// 次要 / 注释文字（glassSecondary == glassComment 默认）。
  final Color secondary;

  /// 全局着色（glassAmber：浅色深调 / 深色亮调）。
  final Color accent;

  /// 当前配色主题的高亮色（渐变首色，播放器进度点 / 光斑）。
  final Color highlight;

  /// 成功 / 已同步提示（glassSage）。
  final Color sage;

  /// 收藏红心 / 错误（iOS heart.fill 用 (0.95, 0.33, 0.42)）。
  final Color danger;

  /// 玻璃面板基底（GlassPane → ultraThinMaterial 观感）。
  final Color paneFill;

  /// 更实的面板（列表容器 / 卡片）。
  final Color paneFillStrong;

  /// 玻璃面板细描边（0.5–0.8pt 白色高光）。
  final Color paneStroke;

  /// 底栏胶囊材质（regularMaterial）。
  final Color tabBarFill;
  final Color tabBarStroke;

  /// 底栏选中胶囊：深色白 0.10 / 浅色黑 0.075。
  final Color pillFill;

  /// 小胶囊 / 标签底色（glassLabel.opacity(0.06)）。
  final Color chipFill;

  /// 1pt 分隔线（glassLabel.opacity(0.10)）。
  final Color separator;

  /// 0.5–0.7pt 发丝线（glassComment.opacity(0.14)）。
  final Color hairline;

  /// 卡片阴影：浅色黑 0.07 / 深色黑 0.30。
  final Color shadow;

  /// 浮层阴影（底栏 / 迷你播放器）。
  final Color shadowStrong;

  /// 强调色渐变（播放键 / 进度条 / 光晕）。
  final List<Color> accentGradient;

  /// 自定义强调色覆盖。
  ///
  /// iOS 的 `ThemeStore.customAccentHex` 是全局单例；Android 的 MaterialApp 由 `app.dart`
  /// 只传 `settings.accent` 构建主题，这里用同样的静态覆盖让现有强调色机制生效
  /// （设置控制器在加载 / 修改自定义色时同步写入）。null 表示使用预设主题色。
  static Color? customAccentOverride;

  /// iOS `UIColor.shaded(_:)`：各通道乘以 (1 - amount)。
  static Color _shade(Color color, double amount) {
    final k = (1 - amount).clamp(0.0, 1.0);
    return Color.from(
      alpha: color.a,
      red: color.r * k,
      green: color.g * k,
      blue: color.b * k,
    );
  }

  /// iOS `GlassThemeColors.forBrightness`：按明暗 + 配色主题生成令牌。
  ///
  /// 设置自定义强调色时：浅色着色用 75% 暗调、深色用原色（对应 iOS
  /// `glassAmber` 的 `c.shaded(0.25)` / `c`），高亮用原色，渐变 = 原色 → 35% 暗调。
  static GlassThemeColors forBrightness(
    Brightness brightness, {
    GlassAccent accent = GlassAccent.amber,
  }) {
    final dark = brightness == Brightness.dark;
    final custom = customAccentOverride;
    final tint = custom == null
        ? accent.tint(brightness)
        : (dark ? custom : _shade(custom, 0.25));
    final highlight = custom ?? accent.highlight;
    final gradient = custom == null
        ? accent.gradientColors
        : <Color>[custom, _shade(custom, 0.35)];
    if (dark) {
      return GlassThemeColors(
        isDark: true,
        background: const Color(0xFF000000),
        card: const Color(0xFF1C1C1E),
        label: const Color(0xFFFFFFFF),
        secondary: const Color(0xFF98989F),
        accent: tint,
        highlight: highlight,
        sage: const Color(0xFF8FA67A),
        danger: const Color(0xFFF2546B),
        paneFill: const Color(0x1AFFFFFF),
        paneFillStrong: const Color(0x24FFFFFF),
        paneStroke: const Color(0x1FFFFFFF),
        tabBarFill: const Color(0x1AFFFFFF),
        tabBarStroke: const Color(0x14FFFFFF),
        pillFill: const Color(0x1AFFFFFF),
        chipFill: const Color(0x0FFFFFFF),
        separator: const Color(0x1AFFFFFF),
        hairline: const Color(0x2498989F),
        shadow: const Color(0x4D000000),
        shadowStrong: const Color(0x42000000),
        accentGradient: gradient,
      );
    }
    return GlassThemeColors(
      isDark: false,
      background: const Color(0xFFFFFFFF),
      card: const Color(0xFFFFFFFF),
      label: const Color(0xFF000000),
      secondary: const Color(0xFF6C6C70),
      accent: tint,
      highlight: highlight,
      sage: const Color(0xFF627B4F),
      danger: const Color(0xFFF2546B),
      paneFill: const Color(0xB8FFFFFF),
      paneFillStrong: const Color(0xD9FFFFFF),
      paneStroke: const Color(0x99FFFFFF),
      tabBarFill: const Color(0xD9FFFFFF),
      tabBarStroke: const Color(0x99FFFFFF),
      pillFill: const Color(0x14000000),
      chipFill: const Color(0x0F000000),
      separator: const Color(0x1A000000),
      hairline: const Color(0x246C6C70),
      shadow: const Color(0x12000000),
      shadowStrong: const Color(0x1F000000),
      accentGradient: gradient,
    );
  }

  // ---- 语义别名（便于页面按用途取色）--------------------------------------

  Color get comment => secondary;

  Color get commentFaint => secondary.withValues(alpha: 0.7);

  Color get commentDim => secondary.withValues(alpha: 0.5);

  /// 1×1 播放中指示条颜色。
  Color get nowPlaying => accent;

  @override
  GlassThemeColors copyWith({
    bool? isDark,
    Color? background,
    Color? card,
    Color? label,
    Color? secondary,
    Color? accent,
    Color? highlight,
    Color? sage,
    Color? danger,
    Color? paneFill,
    Color? paneFillStrong,
    Color? paneStroke,
    Color? tabBarFill,
    Color? tabBarStroke,
    Color? pillFill,
    Color? chipFill,
    Color? separator,
    Color? hairline,
    Color? shadow,
    Color? shadowStrong,
    List<Color>? accentGradient,
  }) {
    return GlassThemeColors(
      isDark: isDark ?? this.isDark,
      background: background ?? this.background,
      card: card ?? this.card,
      label: label ?? this.label,
      secondary: secondary ?? this.secondary,
      accent: accent ?? this.accent,
      highlight: highlight ?? this.highlight,
      sage: sage ?? this.sage,
      danger: danger ?? this.danger,
      paneFill: paneFill ?? this.paneFill,
      paneFillStrong: paneFillStrong ?? this.paneFillStrong,
      paneStroke: paneStroke ?? this.paneStroke,
      tabBarFill: tabBarFill ?? this.tabBarFill,
      tabBarStroke: tabBarStroke ?? this.tabBarStroke,
      pillFill: pillFill ?? this.pillFill,
      chipFill: chipFill ?? this.chipFill,
      separator: separator ?? this.separator,
      hairline: hairline ?? this.hairline,
      shadow: shadow ?? this.shadow,
      shadowStrong: shadowStrong ?? this.shadowStrong,
      accentGradient: accentGradient ?? this.accentGradient,
    );
  }

  @override
  GlassThemeColors lerp(ThemeExtension<GlassThemeColors>? other, double t) {
    if (other is! GlassThemeColors) return this;
    if (t < 0.5) return this;
    return other;
  }
}

extension GlassThemeX on BuildContext {
  GlassThemeColors get glass {
    final theme = Theme.of(this);
    return theme.extension<GlassThemeColors>() ??
        GlassThemeColors.forBrightness(theme.brightness);
  }
}
