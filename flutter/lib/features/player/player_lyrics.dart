import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/glass_kit.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import 'lyric_provider.dart';
import 'player_prefs.dart';

/// 歌曲 → 歌词缓存 key。
LyricKey lyricKeyForSong(Song song) => (
  source: song.source,
  id: song.id,
  qqMid: song.qqMid,
  kugouHash: song.kugouHash,
  duration: song.duration,
);

/// 深色歌词背景上的调色板（非「跟随封面」背景时强制浅色文字，保证对比度）。
CoverPalette playerDarkLyricPalette(CoverPalette palette) {
  return CoverPalette(
    backgroundTop: palette.backgroundTop,
    backgroundBottom: palette.backgroundBottom,
    accent: palette.accent,
    text: Colors.white,
    secondary: Colors.white.withValues(alpha: 0.66),
    blurTop: palette.blurTop,
    blurBottom: palette.blurBottom,
  );
}

/// 歌词界面实际使用的调色板：背景跟随封面时沿用封面取色，其余预设背景用浅色文字。
CoverPalette paletteForLyricBackground(
  CoverPalette palette,
  LyricBackgroundMode mode,
) {
  return mode == LyricBackgroundMode.cover
      ? palette
      : playerDarkLyricPalette(palette);
}

/// 解析后的整页歌词视觉样式（字体 / 行距 / 对齐 / 颜色 / 发光 / 偏移 / 翻译）。
class LyricVisualStyle {
  const LyricVisualStyle({
    required this.fontSize,
    required this.lineSpacing,
    required this.alignLeft,
    required this.offsetSeconds,
    required this.showTranslation,
    required this.currentColor,
    required this.dimColor,
    required this.currentGradient,
    required this.glowColor,
    required this.glowLevel,
    this.dimOpacity = 1.0,
    this.translationOnlyForCurrent = false,
  });

  final double fontSize;
  final double lineSpacing;
  final bool alignLeft;

  /// 正数提前、负数延后（秒）。
  final double offsetSeconds;
  final bool showTranslation;
  final Color currentColor;
  final Color dimColor;
  final List<Color> currentGradient;
  final Color glowColor;
  final int glowLevel;

  /// 未播放行不透明度（Apple Music 实时歌词 0.36；其余 1）。
  final double dimOpacity;
  final bool translationOnlyForCurrent;

  bool get hasGradient =>
      currentGradient.length > 1 && currentGradient[0] != currentGradient[1];

  factory LyricVisualStyle.standard({
    required LyricPrefs prefs,
    required CoverPalette palette,
  }) {
    final current = prefs.keepCustomColors
        ? (playerColorFromHex(prefs.currentColorRaw) ?? palette.accent)
        : palette.accent;
    final dim = prefs.keepCustomColors
        ? (playerColorFromHex(prefs.dimColorRaw) ?? palette.secondary)
        : palette.secondary;
    final start = prefs.keepCustomColors
        ? (playerColorFromHex(prefs.gradStartRaw) ?? current)
        : current;
    final end = prefs.keepCustomColors
        ? (playerColorFromHex(prefs.gradEndRaw) ??
              Color.lerp(current, Colors.white, 0.45)!)
        : Color.lerp(current, Colors.white, 0.45)!;
    final glow = prefs.keepCustomColors
        ? (playerColorFromHex(prefs.glowColorRaw) ?? current)
        : current;
    return LyricVisualStyle(
      fontSize: prefs.fontSize.toDouble(),
      lineSpacing: prefs.lineSpacing.toDouble(),
      alignLeft: prefs.alignment == LyricAlignMode.left,
      offsetSeconds: prefs.offset,
      showTranslation: prefs.translation,
      currentColor: current,
      dimColor: dim,
      currentGradient: [start, end],
      glowColor: glow,
      glowLevel: prefs.glowLevel,
    );
  }

  LyricVisualStyle copyWith({
    double? fontSize,
    double? lineSpacing,
    bool? alignLeft,
    double? offsetSeconds,
    bool? showTranslation,
    Color? currentColor,
    Color? dimColor,
    List<Color>? currentGradient,
    Color? glowColor,
    int? glowLevel,
    double? dimOpacity,
    bool? translationOnlyForCurrent,
  }) {
    return LyricVisualStyle(
      fontSize: fontSize ?? this.fontSize,
      lineSpacing: lineSpacing ?? this.lineSpacing,
      alignLeft: alignLeft ?? this.alignLeft,
      offsetSeconds: offsetSeconds ?? this.offsetSeconds,
      showTranslation: showTranslation ?? this.showTranslation,
      currentColor: currentColor ?? this.currentColor,
      dimColor: dimColor ?? this.dimColor,
      currentGradient: currentGradient ?? this.currentGradient,
      glowColor: glowColor ?? this.glowColor,
      glowLevel: glowLevel ?? this.glowLevel,
      dimOpacity: dimOpacity ?? this.dimOpacity,
      translationOnlyForCurrent:
          translationOnlyForCurrent ?? this.translationOnlyForCurrent,
    );
  }

  List<Shadow> get glowShadows {
    final radius = switch (glowLevel) {
      0 => 0.0,
      1 => 6.0,
      2 => 12.0,
      3 => 18.0,
      4 => 25.0,
      _ => 32.0,
    };
    if (radius <= 0) return const [];
    return [
      Shadow(color: glowColor.withValues(alpha: 0.55), blurRadius: radius),
    ];
  }

  /// 固定行高（ListView itemExtent）：当前行 +2pt，翻译行单独预留。
  double get rowExtent {
    final text = (fontSize + 2) * 1.3 + lineSpacing;
    final translation = showTranslation ? (fontSize * 0.72 * 1.3 + 6) : 0.0;
    return text + translation;
  }
}

/// 带渐变填充的文字（渐变时用 [ShaderMask]，否则普通 Text）。
class PlayerStyledText extends StatelessWidget {
  const PlayerStyledText(
    this.text, {
    super.key,
    required this.style,
    this.gradient,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle style;
  final List<Color>? gradient;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final child = Text(
      text,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
    final colors = gradient;
    if (colors == null || colors.length < 2 || colors[0] == colors[1]) {
      return child;
    }
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ).createShader(bounds),
      child: child,
    );
  }
}

/// 歌词界面背景层（跟随封面 / 默认配色 / 默认渐变 / 纯色 / 自定义图片 + 模糊）。
/// 只负责背景本身；文字与遮罩由调用方叠加。
class LyricBackgroundView extends StatelessWidget {
  const LyricBackgroundView({
    super.key,
    required this.prefs,
    required this.palette,
    required this.coverUrl,
  });

  final LyricPrefs prefs;
  final CoverPalette palette;
  final String? coverUrl;

  @override
  Widget build(BuildContext context) {
    final mode = prefs.backgroundMode;
    Widget background;
    switch (mode) {
      case LyricBackgroundMode.cover:
        background = CoverBlurBackdrop(coverUrl: coverUrl, palette: palette);
      case LyricBackgroundMode.defaultColors:
        background = const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF141A2E), Color(0xFF06070D)],
            ),
          ),
        );
      case LyricBackgroundMode.gradient:
        background = const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0F2027), Color(0xFF203A43), Color(0xFF2C5364)],
            ),
          ),
        );
      case LyricBackgroundMode.solid:
        background = ColoredBox(
          color:
              playerColorFromHex(prefs.backgroundColorHex) ??
              const Color(0xFF101014),
        );
      case LyricBackgroundMode.image:
        final path = prefs.backgroundImagePath;
        background = path.isEmpty
            ? CoverBlurBackdrop(coverUrl: coverUrl, palette: palette)
            : _LyricImageBackground(path: path, blur: prefs.backgroundBlur);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        background,
        // 可读性遮罩：上浅下深。
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x33000000), Color(0x66000000)],
            ),
          ),
        ),
      ],
    );
  }
}

class _LyricImageBackground extends StatelessWidget {
  const _LyricImageBackground({required this.path, required this.blur});

  final String path;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final image = Image.file(
      File(path),
      fit: BoxFit.cover,
      errorBuilder: (context, error, stack) =>
          const ColoredBox(color: Color(0xFF101014)),
    );
    if (blur <= 0.05) {
      return SizedBox.expand(child: image);
    }
    return ClipRect(
      child: ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Transform.scale(scale: 1.12, child: image),
      ),
    );
  }
}

/// 整页歌词：自动定位当前行、点击跳转、字号 / 行距 / 对齐 / 颜色 / 发光 / 偏移 / 翻译
/// 全部取自 [LyricPrefs]（通过 [style] 传入）。
class PlayerLyricsView extends ConsumerStatefulWidget {
  const PlayerLyricsView({
    super.key,
    required this.lyricKey,
    required this.style,
    this.emptyText,
    this.emptyHint,
    this.onEmptyTap,
  });

  final LyricKey lyricKey;
  final LyricVisualStyle style;
  final String? emptyText;
  final String? emptyHint;
  final VoidCallback? onEmptyTap;

  @override
  ConsumerState<PlayerLyricsView> createState() => _PlayerLyricsViewState();
}

class _PlayerLyricsViewState extends ConsumerState<PlayerLyricsView> {
  final ScrollController _controller = ScrollController();
  int? _lastIndex;

  @override
  void didUpdateWidget(covariant PlayerLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lyricKey != widget.lyricKey) {
      _lastIndex = null;
      if (_controller.hasClients) _controller.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scheduleScroll(int index) {
    if (_lastIndex == index) return;
    final first = _lastIndex == null;
    _lastIndex = index;
    final target = index * widget.style.rowExtent;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_controller.hasClients) {
        _lastIndex = null;
        return;
      }
      final position = _controller.position;
      final clamped = target.clamp(0.0, position.maxScrollExtent);
      if (first) {
        _controller.jumpTo(clamped);
      } else {
        _controller.animateTo(
          clamped,
          duration: const Duration(milliseconds: 380),
          curve: const Cubic(0.22, 1, 0.36, 1),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final lyricAsync = ref.watch(lyricProvider(widget.lyricKey));
    final position = ref.watch(playerPositionProvider).asData?.value;
    return lyricAsync.when(
      loading: () => const Center(child: GlassLoader(color: Colors.white)),
      error: (error, stack) => _empty(context),
      data: (lyric) {
        final lines = LyricParser.parse(
          lyric.lrc,
          translationRaw: lyric.translationLrc,
        );
        if (lines.isEmpty) return _empty(context);
        final seconds =
            (position?.position.inMilliseconds ?? 0) / 1000.0 +
            widget.style.offsetSeconds;
        final currentIndex = LyricParser.lineIndex(lines, seconds);
        _scheduleScroll((currentIndex ?? 0).clamp(0, lines.length - 1));
        final extent = widget.style.rowExtent;
        return LayoutBuilder(
          builder: (context, constraints) {
            final padding = math.max(
              0.0,
              constraints.maxHeight / 2 - extent / 2,
            );
            return ListView.builder(
              controller: _controller,
              padding: EdgeInsets.only(top: padding, bottom: padding),
              itemExtent: extent,
              physics: const BouncingScrollPhysics(),
              itemCount: lines.length,
              itemBuilder: (context, index) => _LyricRow(
                line: lines[index],
                active: index == currentIndex,
                style: widget.style,
                onTap: () {
                  final targetMs =
                      ((lines[index].time - widget.style.offsetSeconds) * 1000)
                          .round();
                  ref
                      .read(audioHandlerProvider)
                      .seek(
                        Duration(milliseconds: targetMs < 0 ? 0 : targetMs),
                      );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _empty(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = widget.emptyText ?? l10n.noLyrics;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.format_quote_rounded,
          size: 38,
          color: Colors.white.withValues(alpha: 0.42),
        ),
        const SizedBox(height: 10),
        Text(
          text,
          textAlign: TextAlign.center,
          style: GlassFont.of(
            context,
            15,
            GlassFontWeight.semibold,
            color: Colors.white.withValues(alpha: 0.86),
            letterSpacing: 0,
          ),
        ),
        if (widget.emptyHint != null) ...[
          const SizedBox(height: 6),
          Text(
            widget.emptyHint!,
            textAlign: TextAlign.center,
            style: GlassFont.of(
              context,
              12,
              GlassFontWeight.regular,
              color: Colors.white.withValues(alpha: 0.46),
              letterSpacing: 0,
            ),
          ),
        ],
      ],
    );
    return Center(
      child: widget.onEmptyTap == null
          ? content
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onEmptyTap,
              child: SizedBox.expand(child: Center(child: content)),
            ),
    );
  }
}

class _LyricRow extends StatelessWidget {
  const _LyricRow({
    required this.line,
    required this.active,
    required this.style,
    required this.onTap,
  });

  final LyricLine line;
  final bool active;
  final LyricVisualStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final alignLeft = style.alignLeft;
    final textAlign = alignLeft ? TextAlign.left : TextAlign.center;
    final dimAlpha = (style.dimColor.a * style.dimOpacity).clamp(0.0, 1.0);
    final dim = style.dimColor.withValues(alpha: dimAlpha);
    final baseStyle = GlassFont.of(
      context,
      active ? style.fontSize + 2 : style.fontSize,
      active ? GlassFontWeight.semibold : GlassFontWeight.regular,
      color: active
          ? (style.hasGradient ? Colors.white : style.currentColor)
          : dim,
      height: 1.3,
      letterSpacing: -0.2,
    ).copyWith(shadows: active ? style.glowShadows : null);
    final translation = line.translation?.trim() ?? '';
    final showTranslation =
        style.showTranslation &&
        translation.isNotEmpty &&
        (!style.translationOnlyForCurrent || active);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: alignLeft
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: double.infinity,
              child: PlayerStyledText(
                line.text.isEmpty ? '♪' : line.text,
                textAlign: textAlign,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: baseStyle,
                gradient: active && style.hasGradient
                    ? style.currentGradient
                    : null,
              ),
            ),
            if (showTranslation) ...[
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: Text(
                  translation,
                  textAlign: textAlign,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GlassFont.of(
                    context,
                    style.fontSize * 0.72,
                    GlassFontWeight.regular,
                    color: dim,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 小歌词预览的预留高度（含当前行译文的最坏情况），供播放器在小屏 / 大字号时收缩封面。
double playerMiniLyricsHeight(LyricPrefs prefs) {
  final fontSize = (prefs.fontSize * 0.72).clamp(10.0, 18.0);
  final rowHeight = fontSize * 1.5 + (prefs.lineSpacing - 24) * 0.3;
  final clamped = rowHeight.clamp(15.0, 36.0);
  return 5 * clamped + 4 * 3 + clamped + 3;
}

/// 封面下的小歌词预览（经典 / 黑胶）：最多 5 行（当前行前后各 2 行），
/// 应用封面文字颜色 / 渐变 / 高光、歌词字号 / 行距 / 对齐 / 翻译 / 偏移。
class PlayerMiniLyrics extends ConsumerWidget {
  const PlayerMiniLyrics({
    super.key,
    required this.lyricKey,
    required this.palette,
    required this.lyricPrefs,
    required this.emptyText,
    required this.onTap,
    this.alignmentCenter = true,
  });

  final LyricKey lyricKey;
  final CoverPalette palette;
  final LyricPrefs lyricPrefs;
  final String emptyText;
  final VoidCallback onTap;
  final bool alignmentCenter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lyricAsync = ref.watch(lyricProvider(lyricKey));
    final position = ref.watch(playerPositionProvider).asData?.value;
    const rowCount = 5;
    final fontSize = (lyricPrefs.fontSize * 0.72).clamp(10.0, 18.0);
    final rowHeight = (fontSize * 1.5 + (lyricPrefs.lineSpacing - 24) * 0.3)
        .clamp(15.0, 36.0);
    const spacing = 3.0;
    final lines = lyricAsync.asData == null
        ? const <LyricLine>[]
        : LyricParser.parse(
            lyricAsync.asData!.value.lrc,
            translationRaw: lyricAsync.asData!.value.translationLrc,
          );
    final rows = <({String text, bool current})>[];
    var translation = '';
    if (lines.isNotEmpty) {
      final seconds =
          (position?.position.inMilliseconds ?? 0) / 1000.0 + lyricPrefs.offset;
      final index = (LyricParser.lineIndex(lines, seconds) ?? 0).clamp(
        0,
        lines.length - 1,
      );
      final start = math.max(0, index - 2);
      for (var i = start; i < math.min(lines.length, start + rowCount); i++) {
        final text = lines[i].text.trim();
        rows.add((text: text.isEmpty ? ' ' : text, current: i == index));
      }
      if (lyricPrefs.translation) {
        translation = lines[index].translation?.trim() ?? '';
      }
    }
    final colors = CoverTextColors.resolve(prefs: lyricPrefs, palette: palette);
    final gradient = lyricPrefs.coverTextGradient;
    final alignLeft = !alignmentCenter;
    final extraTranslation = translation.isEmpty ? 0.0 : rowHeight + spacing;
    final totalHeight =
        rowCount * rowHeight + (rowCount - 1) * spacing + extraTranslation;

    Widget textRow({required String text, required bool current}) {
      final color = current ? colors.previewLyric : colors.previewDim;
      final textStyle =
          GlassFont.of(
            context,
            fontSize,
            current ? GlassFontWeight.semibold : GlassFontWeight.regular,
            color: color,
            letterSpacing: 0,
            height: 1.2,
          ).copyWith(
            shadows: colors.glow(
              lyricPrefs,
              color: current ? color : colors.previewDim,
              strong: current,
            ),
          );
      final gradientColors = current
          ? [colors.previewLyric, colors.title]
          : [
              colors.previewDim.withValues(alpha: 0.72),
              colors.artist.withValues(alpha: 0.62),
            ];
      return Row(
        mainAxisAlignment: alignmentCenter
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: [
          SizedBox(
            width: 12,
            child: Text(
              current ? '●' : '·',
              textAlign: TextAlign.center,
              style: GlassFont.of(
                context,
                8,
                GlassFontWeight.bold,
                color: current
                    ? colors.previewLyric
                    : colors.previewDim.withValues(alpha: 0.5),
                letterSpacing: 0,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: PlayerStyledText(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: alignLeft ? TextAlign.left : TextAlign.center,
              style: textStyle,
              gradient: gradient ? gradientColors : null,
            ),
          ),
        ],
      );
    }

    return GlassPressable(
      scale: 0.99,
      onTap: onTap,
      child: SizedBox(
        height: totalHeight,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: alignLeft ? 24 : 40),
          child: rows.isEmpty
              ? Center(
                  child: Text(
                    emptyText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: GlassFont.of(
                      context,
                      12,
                      GlassFontWeight.regular,
                      color: colors.previewDim,
                      letterSpacing: 0,
                    ),
                  ),
                )
              : Column(
                  spacing: spacing,
                  children: [
                    for (final row in rows)
                      SizedBox(
                        height: rowHeight,
                        child: textRow(text: row.text, current: row.current),
                      ),
                    if (translation.isNotEmpty)
                      SizedBox(
                        height: rowHeight,
                        child: Text(
                          translation,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: alignLeft
                              ? TextAlign.left
                              : TextAlign.center,
                          style: GlassFont.of(
                            context,
                            fontSize * 0.8,
                            GlassFontWeight.regular,
                            color: colors.previewDim,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
