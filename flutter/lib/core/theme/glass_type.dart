import 'package:material_ui/material_ui.dart';

import 'glass_theme_colors.dart';

/// 全局字体入口，对应 iOS `GlassFont.appFont(size, weight)`。
///
/// iOS 使用系统字体（SF Pro）；Android 上使用系统默认无衬线字体（Roboto / 厂商字体），
/// 字号 / 字重与 iOS 一致（pt == dp），大字号按 iOS 习惯收紧字距。
class GlassFont {
  const GlassFont._();

  /// 字号缩放（0.85 ~ 1.3），对应 iOS `glass.fontScale`，默认 1。
  static double scale = 1;

  /// 全局自定义字体家族（由设置控制器在字体注册成功后写入；null 表示系统字体）。
  ///
  /// 与 iOS `FontManager.installedFontName` 对应：所有 `GlassFont.style/of` 都优先使用该家族，
  /// 文件丢失 / 注册失败时控制器会把它清回 null，于是自动回退系统字体。
  static String? family;

  static double clampScale(double value) => value.clamp(0.85, 1.3).toDouble();

  static FontWeight weight(GlassFontWeight weight) => switch (weight) {
    GlassFontWeight.regular => FontWeight.w400,
    GlassFontWeight.medium => FontWeight.w500,
    GlassFontWeight.semibold => FontWeight.w600,
    GlassFontWeight.bold => FontWeight.w700,
    GlassFontWeight.heavy => FontWeight.w800,
    GlassFontWeight.light => FontWeight.w300,
  };

  /// iOS 大标题的字距：≥ 22 收紧 0.4，≥ 16 收紧 0.2，其余 0。
  static double letterSpacingFor(double size) {
    if (size >= 30) return -0.6;
    if (size >= 22) return -0.4;
    if (size >= 16) return -0.2;
    return 0;
  }

  /// 与 `GlassFont.appFont` 等价的 TextStyle（颜色默认主文字）。
  static TextStyle style(
    double size,
    GlassFontWeight weight, {
    Color? color,
    double? letterSpacing,
    double? height,
    bool monospaced = false,
    bool tabular = false,
  }) {
    final scaled = size * scale;
    return TextStyle(
      fontFamily: family,
      fontSize: scaled,
      fontWeight: GlassFont.weight(weight),
      color: color,
      letterSpacing: letterSpacing ?? letterSpacingFor(scaled),
      height: height,
      fontFeatures: [
        if (monospaced || tabular) const FontFeature.tabularFigures(),
      ],
    );
  }

  /// 直接从 context 取主文字色的便捷方法。
  static TextStyle of(
    BuildContext context,
    double size,
    GlassFontWeight weight, {
    Color? color,
    double? letterSpacing,
    double? height,
    bool monospaced = false,
    bool tabular = false,
  }) {
    return style(
      size,
      weight,
      color: color ?? context.glass.label,
      letterSpacing: letterSpacing,
      height: height,
      monospaced: monospaced,
      tabular: tabular,
    );
  }
}

enum GlassFontWeight { light, regular, medium, semibold, bold, heavy }

/// iOS 常用字号档位（取自各页面的 `GlassFont.appFont` 调用）。
abstract final class GlassTextSize {
  static const double badgeMini = 8;
  static const double badge = 9;
  static const double caption = 10;
  static const double captionLarge = 10.5;
  static const double footnote = 11;
  static const double footnoteLarge = 11.5;
  static const double subheadline = 12;
  static const double subheadlineLarge = 12.5;
  static const double body = 13;
  static const double bodyLarge = 14;
  static const double bodyXL = 14.5;
  static const double rowTitle = 15;
  static const double title3 = 16;
  static const double title2 = 18;
  static const double title1 = 19;
  static const double cardTitle = 21;
  static const double playerTitle = 22;
  static const double sectionHeader = 26;
  static const double pageTitle = 34;
}

/// 常用圆角（取自 iOS 组件）。
abstract final class GlassRadius {
  static const double cover = 10;
  static const double coverLarge = 16;
  static const double chip = 999;
  static const double pane = 22;
  static const double card = 24;
  static const double profileCard = 28;
  static const double heroCard = 22;
  static const double halfCard = 18;
  static const double sheet = 24;
  static const double dialog = 24;
}
