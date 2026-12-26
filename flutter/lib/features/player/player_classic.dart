import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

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
import 'player_layout.dart';
import 'player_layout_editors.dart';
import 'player_lyrics.dart';
import 'player_prefs.dart';
import 'player_progress_bar.dart';
import 'player_sheets.dart';

/// 经典封面播放器（iOS 默认 `glass.coverPlayerStyle = classic`）：
/// 封面主色渐变 + 模糊封面背景、38pt 玻璃圆键顶栏、圆形旋转封面 + 玻璃托盘、
/// 22pt 粗体歌名 / 14pt 歌手、5 行歌词预览、可切换样式进度条 + ±15 秒、控制行 + 底部指示线。
class ClassicPlayer extends ConsumerStatefulWidget {
  const ClassicPlayer({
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
  ConsumerState<ClassicPlayer> createState() => _ClassicPlayerState();
}

class _ClassicPlayerState extends ConsumerState<ClassicPlayer> {
  double _swipeOffset = 0;

  Future<void> _showLyrics() {
    return showPlayerLyricsSheet(
      context,
      song: widget.song,
      palette: widget.palette,
    );
  }

  Future<void> _showMoreActions() {
    return showPlayerMoreActions(
      context,
      ref,
      playback: widget.playback,
      palette: widget.palette,
    );
  }

  Duration get _totalDuration {
    final position = ref.read(playerPositionProvider).asData?.value;
    return (position?.duration ?? Duration.zero) > Duration.zero
        ? position!.duration
        : widget.playback.duration;
  }

  void _seekToRatio(double ratio) {
    final total = _totalDuration.inMilliseconds;
    if (total <= 0) return;
    unawaited(
      ref
          .read(audioHandlerProvider)
          .seek(Duration(milliseconds: (ratio * total).round())),
    );
  }

  void _seekBy(Duration delta) {
    final current =
        ref
            .read(playerPositionProvider)
            .asData
            ?.value
            .position
            .inMilliseconds ??
        0;
    unawaited(
      ref
          .read(audioHandlerProvider)
          .seek(Duration(milliseconds: current + delta.inMilliseconds)),
    );
  }

  String _headerSubtitle(AppLocalizations l10n, Song song) {
    final album = song.album.trim();
    return album.isEmpty
        ? (song.name.isEmpty ? l10n.appTitle : song.name)
        : album;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final prefs = ref.watch(playerPrefsProvider);
    final lyricPrefs = ref.watch(lyricPrefsProvider);
    final tokens = context.glass;
    final palette = widget.palette;
    final controls = PlayerControlColors.resolve(
      palette: palette,
      tokens: tokens,
      prefs: prefs,
    );
    final lightStatusBar = palette.text.computeLuminance() > 0.5;
    final overlay = lightStatusBar
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    final song = widget.song;
    final syncedLyricBackground =
        lyricPrefs.syncCoverBackground &&
        lyricPrefs.backgroundMode != LyricBackgroundMode.cover;

    Widget albumPanel = _ClassicAlbumPanel(
      song: song,
      palette: palette,
      coverSize: 100,
      bottomInset: 102,
      playing: widget.playback.playing,
      loading: widget.playback.loading,
      onLyrics: _showLyrics,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (syncedLyricBackground)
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
                  const deckInset = 102.0;
                  final previewHeight = prefs.lyricPreview
                      ? playerMiniLyricsHeight(lyricPrefs)
                      : 0.0;
                  // 大字号 / 大行距时预览歌词变高：按剩余高度收缩封面，避免溢出。
                  final availableForCover =
                      constraints.maxHeight -
                      42 /* header */ -
                      deckInset -
                      MediaQuery.paddingOf(context).bottom -
                      12 -
                      70 /* title + meta */ -
                      12 -
                      previewHeight -
                      16;
                  final coverSize = math
                      .min(
                        280,
                        math.min(
                          constraints.maxWidth * 0.60,
                          math.min(
                            constraints.maxHeight * 0.44,
                            availableForCover,
                          ),
                        ),
                      )
                      .clamp(110.0, 280.0)
                      .toDouble();
                  albumPanel = _ClassicAlbumPanel(
                    song: song,
                    palette: palette,
                    coverSize: coverSize,
                    bottomInset:
                        deckInset + MediaQuery.paddingOf(context).bottom,
                    playing: widget.playback.playing,
                    loading: widget.playback.loading,
                    onLyrics: _showLyrics,
                  );
                  final swipeEnabled = prefs.swipeToSwitch && !prefs.layoutMode;
                  return Stack(
                    children: [
                      Column(
                        children: [
                          _ClassicHeaderBar(
                            palette: palette,
                            controls: controls,
                            playback: widget.playback,
                            subtitle: _headerSubtitle(l10n, song),
                            favorite: widget.favorite,
                            onBack: widget.onBack,
                            onFavorite: () => ref
                                .read(libraryProvider.notifier)
                                .toggleFavorite(song),
                            onMore: _showMoreActions,
                          ),
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              onHorizontalDragUpdate: swipeEnabled
                                  ? (details) {
                                      if (details.delta.dx.abs() >
                                          details.delta.dy.abs()) {
                                        setState(() {
                                          _swipeOffset =
                                              (_swipeOffset + details.delta.dx)
                                                  .clamp(-140.0, 140.0);
                                        });
                                      }
                                    }
                                  : null,
                              onHorizontalDragEnd: swipeEnabled
                                  ? (details) {
                                      final offset = _swipeOffset;
                                      setState(() => _swipeOffset = 0);
                                      if (offset < -56) {
                                        unawaited(
                                          ref
                                              .read(audioHandlerProvider)
                                              .skipToNext(),
                                        );
                                      } else if (offset > 56) {
                                        unawaited(
                                          ref
                                              .read(audioHandlerProvider)
                                              .skipToPrevious(),
                                        );
                                      }
                                    }
                                  : null,
                              child: Transform.translate(
                                offset: Offset(_swipeOffset, 0),
                                child: Opacity(
                                  opacity:
                                      1 -
                                      math.min(_swipeOffset.abs() / 260, 0.35),
                                  child: albumPanel,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _ClassicControlDeck(
                          controls: controls,
                          playback: widget.playback,
                          onSeek: _seekToRatio,
                          onSeekBy: _seekBy,
                          onMode: () =>
                              ref.read(audioHandlerProvider).cycleMode(),
                          onQueue: () =>
                              unawaited(showPlayerQueueSheet(context)),
                          onPrev: () => unawaited(
                            ref.read(audioHandlerProvider).skipToPrevious(),
                          ),
                          onNext: () => unawaited(
                            ref.read(audioHandlerProvider).skipToNext(),
                          ),
                          onTogglePlay: () {
                            if (widget.playback.playing) {
                              unawaited(ref.read(audioHandlerProvider).pause());
                            } else {
                              unawaited(ref.read(audioHandlerProvider).play());
                            }
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (prefs.layoutMode) ...[
              const Positioned.fill(child: PlayerLayoutGrid()),
              Positioned(
                left: 12,
                right: 12,
                top: MediaQuery.paddingOf(context).top + 8,
                child: const SingleChildScrollView(
                  child: ClassicLayoutEditor(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 顶栏：返回 / 居中状态 + 副标题 / 收藏 / 更多，每个可编辑组件分别应用布局。
class _ClassicHeaderBar extends StatelessWidget {
  const _ClassicHeaderBar({
    required this.palette,
    required this.controls,
    required this.playback,
    required this.subtitle,
    required this.favorite,
    required this.onBack,
    required this.onFavorite,
    required this.onMore,
  });

  final CoverPalette palette;
  final PlayerControlColors controls;
  final PlaybackSnapshot playback;
  final String subtitle;
  final bool favorite;
  final VoidCallback onBack;
  final VoidCallback onFavorite;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = controls.text;
    Widget button(
      IconData icon,
      VoidCallback onTap,
      String tooltip, {
      Color? color,
      bool active = false,
    }) {
      return GlassIconButton(
        tooltip: tooltip,
        icon: icon,
        iconSize: 15,
        size: 38,
        liquid: true,
        active: active,
        foreground: color ?? text,
        activeFill: controls.accent.withValues(alpha: 0.12),
        onPressed: onTap,
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 1),
      child: Row(
        children: [
          PlayerLayoutable(
            part: PlayerLayoutPart.topBack,
            child: button(Icons.chevron_left_rounded, onBack, l10n.close),
          ),
          const Spacer(),
          PlayerLayoutable(
            part: PlayerLayoutPart.topTitle,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onMore,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 118, maxWidth: 190),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (playback.loading) ...[
                          GlassLoader(
                            size: GlassLoaderSize.mini,
                            color: controls.secondary,
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          playback.loading
                              ? l10n.loading
                              : (playback.playing
                                    ? l10n.nowPlaying
                                    : l10n.paused),
                          maxLines: 1,
                          style: GlassFont.of(
                            context,
                            12,
                            GlassFontWeight.semibold,
                            color: controls.secondary,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: GlassFont.of(
                        context,
                        10,
                        GlassFontWeight.regular,
                        color: controls.secondary.withValues(alpha: 0.85),
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          PlayerLayoutable(
            part: PlayerLayoutPart.topFavorite,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                button(
                  favorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  onFavorite,
                  favorite ? l10n.unfavorite : l10n.favorite,
                  color: favorite ? const Color(0xFFF2546B) : text,
                  active: favorite,
                ),
                const SizedBox(width: 12),
                button(Icons.more_horiz_rounded, onMore, l10n.moreActions),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 中部内容：玻璃托盘封面（可圆 / 可方、可旋转）+ 歌名 / 歌手 + 歌词预览。
class _ClassicAlbumPanel extends ConsumerStatefulWidget {
  const _ClassicAlbumPanel({
    required this.song,
    required this.palette,
    required this.coverSize,
    required this.bottomInset,
    required this.playing,
    required this.loading,
    required this.onLyrics,
  });

  final Song song;
  final CoverPalette palette;
  final double coverSize;
  final double bottomInset;
  final bool playing;
  final bool loading;
  final VoidCallback onLyrics;

  @override
  ConsumerState<_ClassicAlbumPanel> createState() => _ClassicAlbumPanelState();
}

class _ClassicAlbumPanelState extends ConsumerState<_ClassicAlbumPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 22),
  );
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncSpin();
  }

  @override
  void didUpdateWidget(covariant _ClassicAlbumPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSpin();
  }

  void _syncSpin() {
    final prefs = ref.read(playerPrefsProvider);
    final shouldSpin =
        widget.playing &&
        prefs.circularCover &&
        prefs.circularCoverSpin &&
        !_reduceMotion;
    if (shouldSpin && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!shouldSpin && _spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final prefs = ref.watch(playerPrefsProvider);
    final lyricPrefs = ref.watch(lyricPrefsProvider);
    final palette = widget.palette;
    final song = widget.song;
    final size = widget.coverSize;
    final tray = size * 1.10;
    final round = prefs.circularCover;
    final coverRadius = round ? size / 2 : math.min(24.0, size * 0.08);
    final trayRadius = tray / 2 < 30 ? tray / 2 : 30.0;
    final shouldSpin =
        widget.playing &&
        prefs.circularCover &&
        prefs.circularCoverSpin &&
        !_reduceMotion;
    if (shouldSpin != _spin.isAnimating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncSpin();
      });
    }
    final colors = CoverTextColors.resolve(prefs: lyricPrefs, palette: palette);
    final gradient = lyricPrefs.coverTextGradient;
    final meta = [
      song.artists,
      song.album,
    ].where((text) => text.isNotEmpty).join(' · ');

    final cover = SizedBox(
      width: tray,
      height: tray,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 主色 / 次色光晕
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 46, sigmaY: 46),
            child: Container(
              width: size * 1.38,
              height: size * 1.38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.accent.withValues(
                  alpha: 0.24 * prefs.breath.clamp(0.0, 1.0),
                ),
              ),
            ),
          ),
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 40, sigmaY: 40),
            child: Container(
              width: size * 1.10,
              height: size * 1.10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.secondary.withValues(
                  alpha: 0.15 * prefs.breath.clamp(0.0, 1.0),
                ),
              ),
            ),
          ),
          // 液态玻璃托盘（圆形模式下为圆形托盘）
          Container(
            width: tray,
            height: tray,
            decoration: BoxDecoration(
              shape: round ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: round ? null : BorderRadius.circular(trayRadius),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 26,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                round ? tray / 2 : trayRadius,
              ),
              child: GlassPane(
                borderRadius: BorderRadius.circular(
                  round ? tray / 2 : trayRadius,
                ),
                blurSigma: 20,
                fill: Colors.white.withValues(alpha: 0.10),
                stroke: Colors.white.withValues(alpha: 0.18),
                strokeWidth: 0.8,
                shadows: const [],
                child: const SizedBox.expand(),
              ),
            ),
          ),
          // 封面（圆形默认旋转；关闭圆形封面时显示圆角方图）
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: round ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: round ? null : BorderRadius.circular(coverRadius),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.38),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(coverRadius),
              child: AnimatedBuilder(
                animation: _spin,
                builder: (context, child) => Transform.rotate(
                  angle: _spin.value * 2 * math.pi,
                  child: child,
                ),
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      GlassCover(
                        url: song.coverUrl,
                        size: size,
                        radius: coverRadius,
                        emptyHint: widget.loading ? l10n.waitForPlayback : null,
                      ),
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(coverRadius),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.28),
                            ),
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.center,
                              colors: [
                                Color(0x47FFFFFF),
                                Color(0x08FFFFFF),
                                Color(0x00FFFFFF),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomInset),
      child: Column(
        children: [
          const Spacer(),
          PlayerLayoutable(
            part: PlayerLayoutPart.cover,
            child: GlassPressable(
              scale: 0.96,
              onTap: widget.onLyrics,
              semanticsLabel: l10n.lyrics,
              child: cover,
            ),
          ),
          const SizedBox(height: 12),
          PlayerLayoutable(
            part: PlayerLayoutPart.title,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        child: PlayerStyledText(
                          song.name.isEmpty ? '—' : song.name,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          gradient: gradient
                              ? [colors.title, colors.previewLyric]
                              : null,
                          style:
                              GlassFont.of(
                                context,
                                22,
                                GlassFontWeight.bold,
                                color: gradient ? Colors.white : colors.title,
                                height: 1.15,
                                letterSpacing: -0.4,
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
                        const SizedBox(width: 8),
                        const Padding(
                          padding: EdgeInsets.only(top: 3),
                          child: VipBadge(),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  PlayerStyledText(
                    meta.isEmpty ? l10n.nowPlaying : meta,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    gradient: gradient ? [colors.artist, colors.title] : null,
                    style:
                        GlassFont.of(
                          context,
                          14,
                          GlassFontWeight.medium,
                          color: gradient ? Colors.white : colors.artist,
                          letterSpacing: -0.2,
                        ).copyWith(
                          shadows: colors.glow(
                            lyricPrefs,
                            color: colors.artist,
                          ),
                        ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (prefs.lyricPreview)
            PlayerLayoutable(
              part: PlayerLayoutPart.previewLyric,
              child: PlayerMiniLyrics(
                lyricKey: lyricKeyForSong(song),
                palette: palette,
                lyricPrefs: lyricPrefs,
                emptyText: l10n.noLyricsTapCover,
                alignmentCenter: lyricPrefs.alignment == LyricAlignMode.center,
                onTap: widget.onLyrics,
              ),
            ),
          const Spacer(),
        ],
      ),
    );
  }
}

/// 底部控制栏：进度条（可切换样式） / 时间 / ±15 秒 / 控制行 / 底部指示线。
class _ClassicControlDeck extends ConsumerWidget {
  const _ClassicControlDeck({
    required this.controls,
    required this.playback,
    required this.onSeek,
    required this.onSeekBy,
    required this.onMode,
    required this.onQueue,
    required this.onPrev,
    required this.onNext,
    required this.onTogglePlay,
  });

  final PlayerControlColors controls;
  final PlaybackSnapshot playback;
  final ValueChanged<double> onSeek;
  final ValueChanged<Duration> onSeekBy;
  final VoidCallback onMode;
  final VoidCallback onQueue;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onTogglePlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final prefs = ref.watch(playerPrefsProvider);
    final position = ref.watch(playerPositionProvider).asData?.value;
    final duration = (position?.duration ?? Duration.zero) > Duration.zero
        ? position!.duration
        : playback.duration;
    final progress = position?.position ?? Duration.zero;
    final appleStyle = prefs.buttonStyle == PlayerButtonStyle.appleMusic;
    // iOS：Apple Music 按钮样式下进度条固定为流光 + 白色强调，并隐藏 ±15 秒键。
    final style = appleStyle ? PlayerProgressStyle.flow : prefs.progressStyle;
    final accent = appleStyle
        ? Colors.white.withValues(alpha: 0.92)
        : controls.progressColor(prefs);
    final text = appleStyle ? Colors.white : controls.text;
    final secondary = appleStyle
        ? Colors.white.withValues(alpha: 0.88)
        : controls.secondary;
    final timeColor = appleStyle
        ? Colors.white.withValues(alpha: 0.58)
        : controls.secondary;
    final track = appleStyle
        ? Colors.white.withValues(alpha: 0.18)
        : controls.secondary.withValues(alpha: 0.26);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final centerSpacing = appleStyle ? 18.0 : 16.0;
    final modeIcon = Icon(
      switch (playback.mode) {
        PlayMode.sequential => Icons.repeat_rounded,
        PlayMode.repeatOne => Icons.repeat_one_rounded,
        PlayMode.shuffle => Icons.shuffle_rounded,
      },
      size: appleStyle ? 17 : 12,
      color: playback.mode == PlayMode.shuffle ? controls.accent : secondary,
      weight: 600,
    );
    final queueIcon = Icon(
      Icons.format_list_bulleted_rounded,
      size: appleStyle ? 17 : 14,
      color: secondary,
      weight: 600,
    );
    final playIcon = playback.loading
        ? GlassLoader(
            size: GlassLoaderSize.mini,
            color: appleStyle ? Colors.black : text,
          )
        : PlayPauseMorphIcon(
            isPlaying: playback.playing,
            color: appleStyle ? Colors.black : text,
            size: 22,
          );

    final progressBlock = Column(
      children: [
        GlassSeekBar(
          progress: progress,
          duration: duration,
          accent: accent,
          track: track,
          style: style,
          playing: playback.playing,
          onSeek: onSeek,
        ),
        const SizedBox(height: 1),
        Row(
          children: [
            if (!appleStyle) ...[
              SeekPillButton(
                forward: false,
                color: controls.secondary,
                onTap: () => onSeekBy(const Duration(seconds: -15)),
              ),
              const SizedBox(width: 6),
            ],
            SizedBox(
              width: 34,
              child: Text(
                formatClock(progress),
                style: GlassFont.of(
                  context,
                  10,
                  GlassFontWeight.regular,
                  color: timeColor,
                  letterSpacing: 0,
                  monospaced: true,
                ),
              ),
            ),
            const Spacer(),
            SizedBox(
              width: 34,
              child: Text(
                formatClock(duration),
                textAlign: TextAlign.right,
                style: GlassFont.of(
                  context,
                  10,
                  GlassFontWeight.regular,
                  color: timeColor,
                  letterSpacing: 0,
                  monospaced: true,
                ),
              ),
            ),
            if (!appleStyle) ...[
              const SizedBox(width: 6),
              SeekPillButton(
                forward: true,
                color: controls.secondary,
                onTap: () => onSeekBy(const Duration(seconds: 15)),
              ),
            ],
          ],
        ),
      ],
    );

    Widget deckButton({
      required double size,
      required String tooltip,
      required VoidCallback? onTap,
      required Widget child,
      required bool circle,
      Color? appleFill,
    }) {
      final content = SizedBox(
        width: size,
        height: size,
        child: Center(child: child),
      );
      final Widget surface;
      if (circle) {
        surface = GlassPane(
          width: size,
          height: size,
          borderRadius: BorderRadius.circular(size / 2),
          blurSigma: 14,
          fill: Colors.white.withValues(alpha: 0.10),
          stroke: Colors.white.withValues(alpha: 0.22),
          strokeWidth: 0.8,
          shadows: const [],
          child: Center(child: child),
        );
      } else if (appleFill != null) {
        surface = Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: appleFill, shape: BoxShape.circle),
          child: Center(child: child),
        );
      } else {
        surface = content;
      }
      return Tooltip(
        message: tooltip,
        child: GlassPressable(
          scale: 0.9,
          semanticsLabel: tooltip,
          onTap: onTap,
          child: surface,
        ),
      );
    }

    final deck = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              PlayerLayoutable(
                part: PlayerLayoutPart.loop,
                child: deckButton(
                  size: appleStyle ? 42 : 40,
                  tooltip: switch (playback.mode) {
                    PlayMode.sequential => l10n.modeSequential,
                    PlayMode.repeatOne => l10n.modeRepeatOne,
                    PlayMode.shuffle => l10n.modeShuffle,
                  },
                  onTap: onMode,
                  circle: !appleStyle,
                  child: modeIcon,
                ),
              ),
              const Spacer(),
              PlayerLayoutable(
                part: PlayerLayoutPart.queue,
                child: deckButton(
                  size: appleStyle ? 42 : 40,
                  tooltip: l10n.queue,
                  onTap: onQueue,
                  circle: !appleStyle,
                  child: queueIcon,
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PlayerLayoutable(
                part: PlayerLayoutPart.previous,
                child: deckButton(
                  size: appleStyle ? 46 : 40,
                  tooltip: l10n.previous,
                  onTap: onPrev,
                  circle: !appleStyle,
                  child: SkipFillIcon(
                    forward: false,
                    size: appleStyle ? 20 : 15,
                    color: text,
                  ),
                ),
              ),
              SizedBox(width: centerSpacing),
              PlayerLayoutable(
                part: PlayerLayoutPart.playPause,
                child: deckButton(
                  size: appleStyle ? 58 : 64,
                  tooltip: playback.playing ? l10n.pause : l10n.play,
                  onTap: playback.loading ? null : onTogglePlay,
                  circle: !appleStyle,
                  appleFill: appleStyle ? Colors.white : null,
                  child: playIcon,
                ),
              ),
              SizedBox(width: centerSpacing),
              PlayerLayoutable(
                part: PlayerLayoutPart.next,
                child: deckButton(
                  size: appleStyle ? 46 : 40,
                  tooltip: l10n.next,
                  onTap: onNext,
                  circle: !appleStyle,
                  child: SkipFillIcon(
                    forward: true,
                    size: appleStyle ? 20 : 15,
                    color: text,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 10, 24, math.max(12, bottomInset + 4)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PlayerLayoutable(
            part: PlayerLayoutPart.progress,
            child: progressBlock,
          ),
          PlayerLayoutable(part: PlayerLayoutPart.controls, child: deck),
          if (prefs.showBottomIndicator)
            PlayerLayoutable(
              part: PlayerLayoutPart.grabber,
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 8),
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: controls.secondary.withValues(alpha: 0.5),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                      width: 0.5,
                    ),
                  ),
                ),
              ),
            )
          else
            const SizedBox(height: 8),
        ],
      ),
    );
  }
}
