import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../../services/playback/playback_service.dart';
import '../common/song_tile.dart';
import 'player_ambience.dart';
import 'player_lyrics.dart';
import 'player_prefs.dart';
import 'player_progress_bar.dart';
import 'player_sheets.dart';

/// 黑胶皮肤（iOS `VinylPlayerView`）：紧凑顶栏 + 黑胶唱盘（唱片纹路 / 专辑封面标签 / 唱臂）+
/// 旋转（播放中 24°/s）+ 左右滑动切歌 + 5 行歌词预览 + 可切换样式进度条 + 黑胶控制行。
class VinylPlayer extends ConsumerStatefulWidget {
  const VinylPlayer({
    super.key,
    required this.playback,
    required this.song,
    required this.favorite,
    required this.palette,
    required this.onBack,
  });

  final PlaybackSnapshot playback;
  final Song song;
  final bool favorite;
  final CoverPalette palette;
  final VoidCallback onBack;

  @override
  ConsumerState<VinylPlayer> createState() => _VinylPlayerState();
}

class _VinylPlayerState extends ConsumerState<VinylPlayer> {
  bool _showLyrics = false;

  void _toggleLyrics() => setState(() => _showLyrics = !_showLyrics);

  void _toggleFavorite() {
    unawaited(ref.read(libraryProvider.notifier).toggleFavorite(widget.song));
  }

  Future<void> _showMore() {
    return showPlayerMoreActions(
      context,
      ref,
      playback: widget.playback,
      palette: widget.palette,
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(playerPrefsProvider);
    final lyricPrefs = ref.watch(lyricPrefsProvider);
    final tokens = context.glass;
    final palette = widget.palette;
    final controls = PlayerControlColors.resolve(
      palette: palette,
      tokens: tokens,
      prefs: prefs,
    );
    final useLyricBackground =
        lyricPrefs.backgroundMode != LyricBackgroundMode.cover &&
        (_showLyrics || lyricPrefs.syncCoverBackground);
    final effectivePalette = useLyricBackground
        ? paletteForLyricBackground(palette, lyricPrefs.backgroundMode)
        : palette;
    final lightStatusBar = effectivePalette.text.computeLuminance() > 0.5;
    final overlayStyle = lightStatusBar
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    final song = widget.song;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (useLyricBackground)
              LyricBackgroundView(
                prefs: lyricPrefs,
                palette: palette,
                coverUrl: song.coverUrl,
              )
            else ...[
              CoverBlurBackdrop(coverUrl: song.coverUrl, palette: palette),
              if (song.coverUrl == null || song.coverUrl!.isEmpty)
                ColoredBox(
                  color: Color.lerp(
                    palette.backgroundTop,
                    palette.backgroundBottom,
                    0.5,
                  )!,
                  child: const SizedBox.expand(),
                ),
            ],
            PlayerAtmosphere(
              accent: controls.accent,
              secondary: controls.secondary,
              playing: widget.playback.playing,
              prefs: prefs,
            ),
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(
                        alpha: tokens.isDark ? 0.22 : 0.04,
                      ),
                      Colors.transparent,
                      Colors.black.withValues(
                        alpha: tokens.isDark ? 0.34 : 0.16,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final deckInset =
                      102.0 + MediaQuery.paddingOf(context).bottom;
                  final previewHeight = prefs.lyricPreview && !_showLyrics
                      ? playerMiniLyricsHeight(lyricPrefs)
                      : 0.0;
                  // 转盘舞台高约为唱片直径的 1.26 倍：按剩余高度收缩，避免小屏溢出。
                  final availableForStage =
                      constraints.maxHeight -
                      58 /* header */ -
                      deckInset -
                      12 -
                      previewHeight -
                      20;
                  final discSize = math
                      .min(
                        304,
                        math.min(
                          constraints.maxWidth * 0.72,
                          availableForStage / 1.26,
                        ),
                      )
                      .clamp(140.0, 304.0)
                      .toDouble();
                  return Stack(
                    children: [
                      Column(
                        children: [
                          _VinylHeader(
                            song: song,
                            palette: effectivePalette,
                            lyricPrefs: lyricPrefs,
                            prefs: prefs,
                            coverTextColors: CoverTextColors.resolve(
                              prefs: lyricPrefs,
                              palette: effectivePalette,
                            ),
                            favorite: widget.favorite,
                            showLyrics: _showLyrics,
                            onBack: widget.onBack,
                            onCoverTap: _toggleLyrics,
                            onFavorite: _toggleFavorite,
                            onMore: _showMore,
                          ),
                          Expanded(
                            child: _showLyrics
                                ? _vinylLyricsPanel(
                                    lyricPrefs,
                                    effectivePalette,
                                    deckInset,
                                  )
                                : _vinylAlbumPanel(
                                    discSize: discSize,
                                    deckInset: deckInset,
                                    palette: effectivePalette,
                                    lyricPrefs: lyricPrefs,
                                    prefs: prefs,
                                  ),
                          ),
                        ],
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _VinylControlDeck(
                          controls: controls,
                          playback: widget.playback,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _vinylAlbumPanel({
    required double discSize,
    required double deckInset,
    required CoverPalette palette,
    required LyricPrefs lyricPrefs,
    required PlayerPrefs prefs,
  }) {
    final l10n = AppLocalizations.of(context);
    final song = widget.song;
    return Padding(
      padding: EdgeInsets.only(bottom: deckInset, left: 12, right: 12),
      child: Column(
        children: [
          const Spacer(),
          VinylTurntable(
            coverUrl: song.coverUrl,
            playing: widget.playback.playing,
            size: discSize,
            onTap: _toggleLyrics,
            onNext: () =>
                unawaited(ref.read(audioHandlerProvider).skipToNext()),
            onPrevious: () =>
                unawaited(ref.read(audioHandlerProvider).skipToPrevious()),
            swipeEnabled: prefs.swipeToSwitch,
          ),
          const SizedBox(height: 12),
          if (prefs.lyricPreview)
            PlayerMiniLyrics(
              lyricKey: lyricKeyForSong(song),
              palette: palette,
              lyricPrefs: lyricPrefs,
              emptyText: l10n.tapVinylForLyrics,
              alignmentCenter: lyricPrefs.alignment == LyricAlignMode.center,
              onTap: _toggleLyrics,
            ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _vinylLyricsPanel(
    LyricPrefs lyricPrefs,
    CoverPalette palette,
    double deckInset,
  ) {
    final l10n = AppLocalizations.of(context);
    final style = LyricVisualStyle.standard(
      prefs: lyricPrefs,
      palette: palette,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: deckInset, left: 8, right: 8),
      child: Transform.translate(
        offset: Offset(lyricPrefs.offsetX, -lyricPrefs.anchorY),
        child: Transform.scale(
          scale: lyricPrefs.scale,
          child: PlayerLyricsView(
            lyricKey: lyricKeyForSong(widget.song),
            style: style,
            emptyText: l10n.noLyrics,
            emptyHint: l10n.tapVinylForLyrics,
            onEmptyTap: _toggleLyrics,
          ),
        ),
      ),
    );
  }
}

/// 黑胶顶栏：返回 + 48pt 封面（点击切换歌词）+ 歌名 / 歌手 + 收藏 + 更多。
class _VinylHeader extends StatelessWidget {
  const _VinylHeader({
    required this.song,
    required this.palette,
    required this.lyricPrefs,
    required this.prefs,
    required this.coverTextColors,
    required this.favorite,
    required this.showLyrics,
    required this.onBack,
    required this.onCoverTap,
    required this.onFavorite,
    required this.onMore,
  });

  final Song song;
  final CoverPalette palette;
  final LyricPrefs lyricPrefs;
  final PlayerPrefs prefs;
  final CoverTextColors coverTextColors;
  final bool favorite;
  final bool showLyrics;
  final VoidCallback onBack;
  final VoidCallback onCoverTap;
  final VoidCallback onFavorite;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = coverTextColors;
    final gradient = lyricPrefs.coverTextGradient;
    final meta = [
      song.artists,
      song.album,
    ].where((text) => text.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 14, 6),
      child: Row(
        children: [
          GlassIconButton(
            tooltip: l10n.close,
            icon: Icons.keyboard_arrow_down_rounded,
            iconSize: 20,
            size: 38,
            liquid: true,
            foreground: colors.title,
            activeFill: palette.accent.withValues(alpha: 0.12),
            onPressed: onBack,
          ),
          const SizedBox(width: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onCoverTap,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.26),
                    blurRadius: 9,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: GlassCover(url: song.coverUrl, size: 48, radius: 12),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: PlayerStyledText(
                        song.name.isEmpty ? '—' : song.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        gradient: gradient
                            ? [colors.title, colors.previewLyric]
                            : null,
                        style:
                            GlassFont.of(
                              context,
                              15,
                              GlassFontWeight.semibold,
                              color: gradient ? Colors.white : colors.title,
                              letterSpacing: 0,
                            ).copyWith(
                              shadows: colors.glow(
                                lyricPrefs,
                                color: colors.title,
                                strong: true,
                              ),
                            ),
                      ),
                    ),
                    if (prefs.showVipBadge && song.isVip) ...[
                      const SizedBox(width: 7),
                      const VipBadge(),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                PlayerStyledText(
                  meta.isEmpty ? l10n.nowPlaying : meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  gradient: gradient ? [colors.artist, colors.title] : null,
                  style:
                      GlassFont.of(
                        context,
                        12,
                        GlassFontWeight.medium,
                        color: gradient ? Colors.white : colors.artist,
                        letterSpacing: 0,
                      ).copyWith(
                        shadows: colors.glow(lyricPrefs, color: colors.artist),
                      ),
                ),
              ],
            ),
          ),
          Tooltip(
            message: favorite ? l10n.unfavorite : l10n.favorite,
            child: GlassPressable(
              scale: 0.9,
              semanticsLabel: favorite ? l10n.unfavorite : l10n.favorite,
              onTap: onFavorite,
              child: SizedBox(
                width: 38,
                height: 38,
                child: Icon(
                  favorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 19,
                  color: favorite ? const Color(0xFFF2546B) : colors.title,
                ),
              ),
            ),
          ),
          Tooltip(
            message: l10n.moreActions,
            child: GlassPressable(
              scale: 0.9,
              semanticsLabel: l10n.moreActions,
              onTap: onMore,
              child: SizedBox(
                width: 38,
                height: 38,
                child: Icon(
                  Icons.more_horiz_rounded,
                  size: 21,
                  color: colors.title.withValues(alpha: 0.82),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 黑胶转盘：唱片 + 专辑封面标签 + 唱臂；播放中匀速旋转（24°/s），暂停停在当前角度。
class VinylTurntable extends StatefulWidget {
  const VinylTurntable({
    super.key,
    required this.coverUrl,
    required this.playing,
    required this.size,
    required this.onTap,
    required this.onNext,
    required this.onPrevious,
    this.swipeEnabled = true,
  });

  final String? coverUrl;
  final bool playing;
  final double size;
  final VoidCallback onTap;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final bool swipeEnabled;

  @override
  State<VinylTurntable> createState() => _VinylTurntableState();
}

class _VinylTurntableState extends State<VinylTurntable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 15),
  );
  bool _reduceMotion = false;
  double _dragOffset = 0;
  bool _dragging = false;

  bool get _shouldSpin => widget.playing && !_reduceMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncSpin();
  }

  @override
  void didUpdateWidget(covariant VinylTurntable oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSpin();
  }

  void _syncSpin() {
    if (_shouldSpin) {
      if (!_spin.isAnimating) _startSpin();
    } else if (_spin.isAnimating) {
      _spin.stop();
    }
  }

  void _startSpin() {
    if (_spin.isAnimating) return;
    _spin.forward().whenComplete(() {
      if (!mounted) return;
      if (_shouldSpin) _startSpin();
    });
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disc = widget.size;
    final armHeight = disc * 0.68;
    final armWidth = armHeight * 0.58;
    final stageWidth = disc + 48;
    final stageHeight = disc + armHeight * 0.38;
    final label = disc * 0.64;
    final spindle = math.max(7.0, disc * 0.032);

    final record = Container(
      width: disc,
      height: disc,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: math.max(16, disc * 0.08),
            offset: Offset(0, disc * 0.04),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: AnimatedBuilder(
          animation: _spin,
          builder: (context, child) =>
              Transform.rotate(angle: _spin.value * 2 * math.pi, child: child),
          child: SizedBox(
            width: disc,
            height: disc,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(painter: const _VinylRecordPainter()),
                Center(
                  child: Container(
                    width: label + 6,
                    height: label + 6,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF292929), Color(0xFF0F0F0F)],
                      ),
                    ),
                    child: Container(
                      width: label,
                      height: label,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.black.withValues(alpha: 0.45),
                          width: 1.5,
                        ),
                      ),
                      child: ClipOval(
                        child: GlassCover(
                          url: widget.coverUrl,
                          size: label,
                          radius: label / 2,
                        ),
                      ),
                    ),
                  ),
                ),
                Center(
                  child: Container(
                    width: spindle * 1.8,
                    height: spindle * 1.8,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFFF2F2F2),
                          Color(0xFFA6A6A6),
                          Color(0xFFE6E6E6),
                          Color(0xFF666666),
                        ],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: spindle,
                      height: spindle,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return SizedBox(
      width: stageWidth,
      height: stageHeight,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Padding(
            padding: EdgeInsets.only(top: armHeight * 0.36),
            child: Transform.translate(
              offset: Offset(_dragOffset, 0),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTap,
                onHorizontalDragStart: widget.swipeEnabled
                    ? (_) => setState(() => _dragging = true)
                    : null,
                onHorizontalDragUpdate: widget.swipeEnabled
                    ? (details) => setState(() {
                        _dragOffset = (_dragOffset + details.delta.dx).clamp(
                          -disc * 0.6,
                          disc * 0.6,
                        );
                      })
                    : null,
                onHorizontalDragEnd: widget.swipeEnabled
                    ? (details) {
                        final offset = _dragOffset;
                        setState(() {
                          _dragOffset = 0;
                          _dragging = false;
                        });
                        if (offset < -45) {
                          widget.onNext();
                        } else if (offset > 45) {
                          widget.onPrevious();
                        }
                      }
                    : null,
                onHorizontalDragCancel: widget.swipeEnabled
                    ? () => setState(() {
                        _dragOffset = 0;
                        _dragging = false;
                      })
                    : null,
                child: record,
              ),
            ),
          ),
          Positioned(
            top: -armHeight * 0.08,
            left: stageWidth / 2 + disc * 0.12 - armWidth / 2,
            child: _Tonearm(
              height: armHeight,
              playing: widget.playing && !_dragging,
              reduceMotion: _reduceMotion,
            ),
          ),
        ],
      ),
    );
  }
}

/// 唱片本体：径向渐变黑胶、Sweep 高光、18 圈纹路（每 4 圈一条主纹路）、内外描边。
class _VinylRecordPainter extends CustomPainter {
  const _VinylRecordPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2;
    if (radius <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0xFF121212),
            Color(0xFF141414),
            Color(0xFF0D0D0D),
            Color(0xFF050505),
          ],
          stops: [0.25, 0.5, 0.75, 1.0],
        ).createShader(rect),
    );

    // 斜向扫光高光（对应 iOS AngularGradient + screen 混合）。
    final sheen = SweepGradient(
      colors: [
        Colors.transparent,
        Colors.white.withValues(alpha: 0.02),
        Colors.white.withValues(alpha: 0.18),
        const Color(0xFFD9F2FF).withValues(alpha: 0.24),
        Colors.white.withValues(alpha: 0.18),
        Colors.white.withValues(alpha: 0.02),
        Colors.transparent,
        Colors.transparent,
        Colors.white.withValues(alpha: 0.02),
        Colors.white.withValues(alpha: 0.18),
        const Color(0xFFD9F2FF).withValues(alpha: 0.24),
        Colors.white.withValues(alpha: 0.18),
        Colors.white.withValues(alpha: 0.02),
        Colors.transparent,
        Colors.transparent,
      ],
      stops: const [
        0.0,
        0.08,
        0.14,
        0.17,
        0.20,
        0.26,
        0.34,
        0.50,
        0.58,
        0.64,
        0.67,
        0.70,
        0.76,
        0.84,
        1.0,
      ],
      transform: const GradientRotation(35 * math.pi / 180),
    ).createShader(rect);
    canvas.drawCircle(
      center,
      radius - 1,
      Paint()
        ..shader = sheen
        ..blendMode = BlendMode.screen,
    );

    // 18 圈唱片纹路（越靠外越密）。
    for (var i = 0; i < 18; i++) {
      final factor = 0.68 + (i / 17.0) * 0.29;
      final major = i % 4 == 0;
      canvas.drawCircle(
        center,
        radius * factor,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = major ? 0.8 : 0.45
          ..color = Colors.white.withValues(alpha: major ? 0.14 : 0.06),
      );
    }
    canvas.drawCircle(
      center,
      radius * 0.98,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withValues(alpha: 0.18),
    );
    canvas.drawCircle(
      center,
      radius * 0.665,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.20),
    );
    // 左上到右下的透明高光弧。
    canvas.drawCircle(
      center,
      radius * 0.92,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.16
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white.withValues(alpha: 0.12), Colors.transparent],
        ).createShader(rect)
        ..blendMode = BlendMode.screen,
    );
  }

  @override
  bool shouldRepaint(covariant _VinylRecordPainter oldDelegate) => false;
}

/// 唱臂：播放时落针（0°），暂停抬起（-32°），切换带弹簧过渡。
class _Tonearm extends StatelessWidget {
  const _Tonearm({
    required this.height,
    required this.playing,
    required this.reduceMotion,
  });

  final double height;
  final bool playing;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final width = height * 0.58;
    final pivotSize = width * 0.46;
    final arm = CustomPaint(
      size: Size(width, height),
      painter: _TonearmPainter(
        width: width,
        height: height,
        pivotSize: pivotSize,
      ),
    );
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.topCenter,
        clipBehavior: Clip.none,
        children: [
          AnimatedRotation(
            turns: playing ? 0 : -32 / 360,
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 480),
            curve: Curves.easeOutBack,
            alignment: Alignment.topCenter,
            child: arm,
          ),
          Positioned(
            top: 0,
            left: (width - pivotSize) / 2,
            child: Container(
              width: pivotSize,
              height: pivotSize,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFD1D1D1),
                    Color(0xFF595959),
                    Color(0xFFBFBFBF),
                  ],
                ),
                border: Border.fromBorderSide(
                  BorderSide(color: Color(0x80FFFFFF), width: 0.8),
                ),
              ),
              alignment: Alignment.center,
              child: Container(
                width: pivotSize * 0.8,
                height: pivotSize * 0.8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color(0xFF3D3D3D), Color(0xFF141414)],
                  ),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: pivotSize * 0.4,
                  height: pivotSize * 0.4,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFFF2F2F2),
                        Color(0xFF8C8C8C),
                        Color(0xFFD9D9D9),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TonearmPainter extends CustomPainter {
  const _TonearmPainter({
    required this.width,
    required this.height,
    required this.pivotSize,
  });

  final double width;
  final double height;
  final double pivotSize;

  Path _armPath() {
    final path = Path();
    final start = Offset(width * 0.5, pivotSize * 0.5);
    final mid1 = Offset(width * 0.58, height * 0.28);
    final mid2 = Offset(width * 0.42, height * 0.55);
    final end = Offset(width * 0.31, height * 0.74);
    path.moveTo(start.dx, start.dy);
    path.cubicTo(
      width * 0.52,
      height * 0.10,
      width * 0.58,
      height * 0.20,
      mid1.dx,
      mid1.dy,
    );
    path.cubicTo(
      width * 0.58,
      height * 0.38,
      width * 0.45,
      height * 0.48,
      mid2.dx,
      mid2.dy,
    );
    path.cubicTo(
      width * 0.38,
      height * 0.62,
      width * 0.33,
      height * 0.70,
      end.dx,
      end.dy,
    );
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final tube = math.max(3.5, width * 0.058);
    final path = _armPath();
    // 阴影
    canvas.drawPath(
      path.shift(const Offset(2, 3)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = tube * 1.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    // 唱臂管
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = tube
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = const LinearGradient(
          colors: [
            Color(0xFFFAFAFA),
            Color(0xFF8C8C8C),
            Color(0xFFEBEBEB),
            Color(0xFF666666),
          ],
        ).createShader(Rect.fromLTWH(0, 0, width, height)),
    );
    // 尾端配重
    final counter = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(width * 0.5, pivotSize * 0.5),
        width: tube * 2.6,
        height: height * 0.15,
      ),
      Radius.circular(tube),
    );
    canvas.drawRRect(
      counter,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFBFBFBF), Color(0xFF404040), Color(0xFFA6A6A6)],
        ).createShader(counter.outerRect),
    );

    // 唱头（headshell + cartridge），位于唱臂末端。
    final headWidth = width * 0.24;
    final headHeight = height * 0.22;
    final headCenter = Offset(width * 0.31, height * 0.74);
    canvas.save();
    canvas.translate(headCenter.dx, headCenter.dy);
    canvas.rotate(24 * math.pi / 180);
    final headRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset.zero,
        width: headWidth,
        height: headHeight,
      ),
      const Radius.circular(2.5),
    );
    canvas.drawRRect(
      headRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF525252), Color(0xFF1A1A1A)],
        ).createShader(headRect.outerRect),
    );
    canvas.drawRRect(
      headRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.white.withValues(alpha: 0.35),
    );
    // 红色唱针
    final needle = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, headHeight * 0.32),
        width: headWidth * 0.65,
        height: 4.5,
      ),
      const Radius.circular(1),
    );
    canvas.drawRRect(
      needle,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFEB3838), Color(0xFF8C1414)],
        ).createShader(needle.outerRect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TonearmPainter oldDelegate) {
    return oldDelegate.width != width ||
        oldDelegate.height != height ||
        oldDelegate.pivotSize != pivotSize;
  }
}

/// 黑胶底部控制区：可切换样式的进度条 + 时间 + 循环 / 上一首 | 播放 | 下一首 / 队列。
class _VinylControlDeck extends ConsumerWidget {
  const _VinylControlDeck({required this.controls, required this.playback});

  final PlayerControlColors controls;
  final PlaybackSnapshot playback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final prefs = ref.watch(playerPrefsProvider);
    final position = ref.watch(playerPositionProvider).asData?.value;
    final duration = (position?.duration ?? Duration.zero) > Duration.zero
        ? position!.duration
        : playback.duration;
    final progress = position?.position ?? Duration.zero;
    final text = controls.text;
    final secondary = controls.secondary;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final playIcon = playback.loading
        ? GlassLoader(size: GlassLoaderSize.mini, color: text)
        : PlayPauseMorphIcon(
            isPlaying: playback.playing,
            color: text,
            size: 34,
          );

    Widget sideIcon(IconData icon, String tooltip, VoidCallback onTap) {
      return Tooltip(
        message: tooltip,
        child: GlassPressable(
          scale: 0.9,
          semanticsLabel: tooltip,
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 19, color: secondary, weight: 600),
          ),
        ),
      );
    }

    Widget transport(bool forward) {
      return Tooltip(
        message: forward ? l10n.next : l10n.previous,
        child: GlassPressable(
          scale: 0.9,
          semanticsLabel: forward ? l10n.next : l10n.previous,
          onTap: () => unawaited(
            forward
                ? ref.read(audioHandlerProvider).skipToNext()
                : ref.read(audioHandlerProvider).skipToPrevious(),
          ),
          child: SizedBox(
            width: 44,
            height: 58,
            child: Center(
              child: SkipFillIcon(forward: forward, size: 25, color: text),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 10, 24, math.max(12, bottomInset + 4)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassSeekBar(
            progress: progress,
            duration: duration,
            accent: controls.progressColor(prefs),
            track: secondary.withValues(alpha: 0.26),
            style: prefs.progressStyle,
            playing: playback.playing,
            onSeek: (ratio) {
              final total = duration.inMilliseconds;
              if (total <= 0) return;
              unawaited(
                ref
                    .read(audioHandlerProvider)
                    .seek(Duration(milliseconds: (ratio * total).round())),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                Text(
                  formatClock(progress),
                  style: GlassFont.of(
                    context,
                    10,
                    GlassFontWeight.regular,
                    color: secondary,
                    letterSpacing: 0,
                    monospaced: true,
                  ),
                ),
                const Spacer(),
                Text(
                  formatClock(duration),
                  style: GlassFont.of(
                    context,
                    10,
                    GlassFontWeight.regular,
                    color: secondary,
                    letterSpacing: 0,
                    monospaced: true,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    sideIcon(
                      switch (playback.mode) {
                        PlayMode.sequential => Icons.repeat_rounded,
                        PlayMode.repeatOne => Icons.repeat_one_rounded,
                        PlayMode.shuffle => Icons.shuffle_rounded,
                      },
                      switch (playback.mode) {
                        PlayMode.sequential => l10n.modeSequential,
                        PlayMode.repeatOne => l10n.modeRepeatOne,
                        PlayMode.shuffle => l10n.modeShuffle,
                      },
                      () =>
                          unawaited(ref.read(audioHandlerProvider).cycleMode()),
                    ),
                    const SizedBox(width: 6),
                    transport(false),
                  ],
                ),
              ),
              GlassPressable(
                scale: 0.9,
                semanticsLabel: playback.playing ? l10n.pause : l10n.play,
                onTap: playback.loading
                    ? null
                    : () {
                        if (playback.playing) {
                          unawaited(ref.read(audioHandlerProvider).pause());
                        } else {
                          unawaited(ref.read(audioHandlerProvider).play());
                        }
                      },
                child: SizedBox(
                  width: 76,
                  height: 64,
                  child: Center(child: playIcon),
                ),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    transport(true),
                    const SizedBox(width: 6),
                    sideIcon(
                      Icons.format_list_bulleted_rounded,
                      l10n.queue,
                      () => unawaited(showPlayerQueueSheet(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
