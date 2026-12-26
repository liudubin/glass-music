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
import '../comments/comments_sheet.dart';
import '../common/song_tile.dart';
import '../downloads/download_actions.dart';
import '../equalizer/equalizer_page.dart';
import 'lyric_provider.dart';

LyricKey _lyricKeyFor(Song song) => (
  source: song.source,
  id: song.id,
  qqMid: song.qqMid,
  kugouHash: song.kugouHash,
  duration: song.duration,
);

/// iOS 默认播放器风格 `glass.coverPlayerStyle = classic`（经典封面）+ `playerButtonStyle = glass`
/// （经典圆形玻璃按钮）：封面主色渐变 + 模糊封面背景，38pt 玻璃圆键顶栏，圆形旋转封面 + 玻璃托盘，
/// 22pt 粗体歌名 / 14pt 歌手，5 行歌词预览，波浪进度条 + ±15 秒，40/64/40pt 圆形控制键 + 40pt 循环 / 队列键。
class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final stateAsync = ref.watch(playerStateProvider);
    return Scaffold(
      backgroundColor: Colors.black,
      body: stateAsync.when(
        loading: () => const Center(child: GlassLoader(color: Colors.white)),
        error: (error, stack) => _PlayerMessage(
          message: '$error',
          onBack: () => Navigator.of(context).maybePop(),
        ),
        data: (playback) {
          final song = playback.currentSong;
          if (song == null) {
            return _PlayerMessage(
              message: l10n.nothingPlaying,
              onBack: () => Navigator.of(context).maybePop(),
            );
          }
          final favorite = ref.watch(
            libraryProvider.select(
              (library) => (library.favorites[song.source] ?? const <Song>[])
                  .any((item) => item.identityKey == song.identityKey),
            ),
          );
          return CoverPaletteBuilder(
            coverUrl: song.coverUrl,
            builder: (context, palette) => _ClassicPlayer(
              playback: playback,
              song: song,
              favorite: favorite,
              palette: palette,
              onBack: () => Navigator.of(context).maybePop(),
            ),
          );
        },
      ),
    );
  }
}

class _ClassicPlayer extends ConsumerStatefulWidget {
  const _ClassicPlayer({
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
  ConsumerState<_ClassicPlayer> createState() => _ClassicPlayerState();
}

class _ClassicPlayerState extends ConsumerState<_ClassicPlayer> {
  @override
  Widget build(BuildContext context) {
    // 文字色为浅色（深色背景）时状态栏用浅色图标
    final lightStatusBar = widget.palette.text.computeLuminance() > 0.5;
    final overlay = lightStatusBar
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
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
            CoverBlurBackdrop(
              coverUrl: widget.song.coverUrl,
              palette: widget.palette,
            ),
            // 封面缺失时也保持可读底色
            if (widget.song.coverUrl == null || widget.song.coverUrl!.isEmpty)
              ColoredBox(
                color: Color.lerp(
                  widget.palette.backgroundTop,
                  widget.palette.backgroundBottom,
                  0.5,
                )!,
                child: const SizedBox.expand(),
              ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final coverSize = math
                      .min(
                        280,
                        math.min(
                          constraints.maxWidth * 0.60,
                          constraints.maxHeight * 0.44,
                        ),
                      )
                      .toDouble();
                  const deckInset = 102.0;
                  return Stack(
                    children: [
                      Column(
                        children: [
                          _HeaderBar(
                            palette: widget.palette,
                            playing: widget.playback.playing,
                            buffering: widget.playback.loading,
                            subtitle: _headerSubtitle(widget.song),
                            favorite: widget.favorite,
                            onBack: widget.onBack,
                            onFavorite: () => ref
                                .read(libraryProvider.notifier)
                                .toggleFavorite(widget.song),
                            onMore: _showMoreActions,
                          ),
                          Expanded(
                            child: _AlbumPanel(
                              song: widget.song,
                              palette: widget.palette,
                              coverSize: coverSize,
                              playing: widget.playback.playing,
                              bottomInset:
                                  deckInset +
                                  MediaQuery.paddingOf(context).bottom,
                              onLyrics: _showLyrics,
                            ),
                          ),
                        ],
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _ControlDeck(
                          palette: widget.palette,
                          playback: widget.playback,
                          onSeek: (ratio) => ref
                              .read(audioHandlerProvider)
                              .seek(
                                Duration(
                                  milliseconds: (ratio * _totalMs).round(),
                                ),
                              ),
                          onSeekBy: (delta) => ref
                              .read(audioHandlerProvider)
                              .seek(
                                Duration(
                                  milliseconds:
                                      (ref
                                              .read(playerPositionProvider)
                                              .asData
                                              ?.value
                                              .position
                                              .inMilliseconds ??
                                          0) +
                                      delta.inMilliseconds,
                                ),
                              ),
                          onMode: () =>
                              ref.read(audioHandlerProvider).cycleMode(),
                          onQueue: _showQueue,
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
          ],
        ),
      ),
    );
  }

  int get _totalMs =>
      (ref.read(playerPositionProvider).asData?.value.duration ??
              widget.playback.duration)
          .inMilliseconds;

  String _headerSubtitle(Song song) {
    final l10n = AppLocalizations.of(context);
    final album = song.album.trim();
    return album.isEmpty
        ? (song.name.isEmpty ? l10n.appTitle : song.name)
        : album;
  }

  Future<void> _showLyrics() async {
    await showGlassSheet<void>(
      context,
      isScrollControlled: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.86,
        child: _LyricsSheet(
          lyricKey: _lyricKeyFor(widget.song),
          songName: widget.song.name,
        ),
      ),
    );
  }

  /// 更多操作面板（iOS `playerMoreActionsPanel`）：倍速网格 + 评论 / 下载 / 歌词 / 播放队列 /
  /// 定时关闭 / 添加到歌单 / 均衡器；弹层关闭后复用本页已有的弹层函数。
  Future<void> _showMoreActions() async {
    final action = await showGlassSheet<String>(
      context,
      isScrollControlled: true,
      builder: (sheetContext) => SingleChildScrollView(
        child: _MoreActionsPanel(
          playback: widget.playback,
          palette: widget.palette,
        ),
      ),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'rate':
        await _showSpeed(widget.playback.speed);
      case 'sleep':
        await _showSleepTimer(widget.playback);
      case 'playlist':
        if (mounted) await showAddToPlaylistSheet(context, ref, widget.song);
      case 'comments':
        await showCommentsSheet(context, widget.song);
      case 'download':
        await showDownloadQualityPicker(context, ref, widget.song);
      case 'lyrics':
        await _showLyrics();
      case 'queue':
        await _showQueue();
      case 'equalizer':
        await showEqualizerPage(context, ref);
    }
  }

  Future<void> _showSpeed(double currentSpeed) async {
    const rates = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    await showGlassSheet<void>(
      context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Text(
                  AppLocalizations.of(sheetContext).speed,
                  style: GlassFont.of(sheetContext, 19, GlassFontWeight.bold),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final rate in rates)
                    GlassPressable(
                      scale: 0.96,
                      onTap: () {
                        ref.read(audioHandlerProvider).setSpeed(rate);
                        Navigator.of(sheetContext).pop();
                      },
                      child: GlassPane(
                        borderRadius: BorderRadius.circular(999),
                        fill: (currentSpeed - rate).abs() < 0.001
                            ? sheetContext.glass.accent
                            : sheetContext.glass.label.withValues(alpha: 0.06),
                        stroke: Colors.transparent,
                        shadows: const [],
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Text(
                          _rateLabel(rate),
                          style: GlassFont.of(
                            sheetContext,
                            13,
                            GlassFontWeight.semibold,
                            color: (currentSpeed - rate).abs() < 0.001
                                ? Theme.of(sheetContext).colorScheme.onPrimary
                                : sheetContext.glass.label,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _rateLabel(double value) {
    var text = value.toStringAsFixed(2);
    while (text.endsWith('0')) {
      text = text.substring(0, text.length - 1);
    }
    if (text.endsWith('.')) text = text.substring(0, text.length - 1);
    return '${text}x';
  }

  Future<void> _showSleepTimer(PlaybackSnapshot playback) async {
    final l10n = AppLocalizations.of(context);
    await showGlassSheet<void>(
      context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Text(
                  l10n.sleepTimer,
                  style: GlassFont.of(sheetContext, 19, GlassFontWeight.bold),
                ),
              ),
              for (final option in [
                (l10n.sleepOff, null),
                (l10n.sleep15, const Duration(minutes: 15)),
                (l10n.sleep30, const Duration(minutes: 30)),
                (l10n.sleep60, const Duration(minutes: 60)),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GlassPressable(
                    scale: 0.985,
                    onTap: () {
                      ref.read(audioHandlerProvider).setSleepTimer(option.$2);
                      Navigator.of(sheetContext).pop();
                    },
                    child: GlassPane(
                      borderRadius: BorderRadius.circular(16),
                      shadows: const [],
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Text(
                            option.$1,
                            style: GlassFont.of(
                              sheetContext,
                              15,
                              GlassFontWeight.medium,
                            ),
                          ),
                          const Spacer(),
                          if (option.$2 == null &&
                              playback.sleepRemaining == null)
                            Icon(
                              Icons.check_rounded,
                              size: 18,
                              color: sheetContext.glass.accent,
                              weight: 700,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showQueue() async {
    await showGlassSheet<void>(
      context,
      isScrollControlled: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.68,
        child: Consumer(
          builder: (context, innerRef, _) {
            final l10n = AppLocalizations.of(context);
            final state = innerRef.watch(playerStateProvider).asData?.value;
            if (state == null || state.queue.isEmpty) {
              return Center(
                child: GlassEmptyState(
                  icon: Icons.queue_music_rounded,
                  text: l10n.queue,
                ),
              );
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(
                    l10n.queue,
                    style: GlassFont.of(context, 19, GlassFontWeight.bold),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                    itemCount: state.queue.length,
                    itemBuilder: (context, index) => SongTile(
                      song: state.queue[index],
                      showSource: true,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        innerRef
                            .read(audioHandlerProvider)
                            .playQueue(state.queue, startIndex: index);
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 顶栏：38pt 玻璃圆键（返回 / 收藏 / 更多）+ 居中状态 12pt 半粗 / 副标题 10pt（宽 118–190）。
class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.palette,
    required this.playing,
    required this.buffering,
    required this.subtitle,
    required this.favorite,
    required this.onBack,
    required this.onFavorite,
    required this.onMore,
  });

  final CoverPalette palette;
  final bool playing;
  final bool buffering;
  final String subtitle;
  final bool favorite;
  final VoidCallback onBack;
  final VoidCallback onFavorite;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = palette.text;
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
        activeFill: palette.accent.withValues(alpha: 0.12),
        onPressed: onTap,
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 1),
      child: Row(
        children: [
          button(Icons.chevron_left_rounded, onBack, l10n.close),
          const Spacer(),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 118, maxWidth: 190),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (buffering) ...[
                      GlassLoader(
                        size: GlassLoaderSize.mini,
                        color: palette.secondary,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      buffering
                          ? l10n.loading
                          : (playing ? l10n.nowPlaying : l10n.paused),
                      maxLines: 1,
                      style: GlassFont.of(
                        context,
                        12,
                        GlassFontWeight.semibold,
                        color: palette.secondary,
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
                    color: palette.secondary.withValues(alpha: 0.85),
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          button(
            favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            onFavorite,
            favorite ? l10n.unfavorite : l10n.favorite,
            color: favorite ? const Color(0xFFF2546B) : text,
            active: favorite,
          ),
          const SizedBox(width: 12),
          button(Icons.more_horiz_rounded, onMore, l10n.moreActions),
        ],
      ),
    );
  }
}

/// 中部内容：玻璃托盘圆形封面（随播放旋转）+ 22pt 粗体歌名 / 14pt 歌手 + 5 行歌词预览。
class _AlbumPanel extends ConsumerStatefulWidget {
  const _AlbumPanel({
    required this.song,
    required this.palette,
    required this.coverSize,
    required this.playing,
    required this.bottomInset,
    required this.onLyrics,
  });

  final Song song;
  final CoverPalette palette;
  final double coverSize;
  final bool playing;
  final double bottomInset;
  final VoidCallback onLyrics;

  @override
  ConsumerState<_AlbumPanel> createState() => _AlbumPanelState();
}

class _AlbumPanelState extends ConsumerState<_AlbumPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 22),
  );

  @override
  void initState() {
    super.initState();
    if (widget.playing) _spin.repeat();
  }

  @override
  void didUpdateWidget(covariant _AlbumPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!widget.playing && _spin.isAnimating) {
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
    final palette = widget.palette;
    final song = widget.song;
    final size = widget.coverSize;
    final tray = size * 1.10;
    final meta = [
      song.artists,
      song.album,
    ].where((text) => text.isNotEmpty).join(' · ');
    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomInset),
      child: Column(
        children: [
          const Spacer(),
          GlassPressable(
            scale: 0.96,
            onTap: widget.onLyrics,
            semanticsLabel: l10n.lyrics,
            child: SizedBox(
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
                        color: palette.accent.withValues(alpha: 0.24),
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
                        color: palette.secondary.withValues(alpha: 0.15),
                      ),
                    ),
                  ),
                  // 液态玻璃托盘
                  Container(
                    width: tray,
                    height: tray,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.28),
                          blurRadius: 26,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: GlassPane(
                        borderRadius: BorderRadius.circular(tray / 2),
                        blurSigma: 20,
                        fill: Colors.white.withValues(alpha: 0.10),
                        stroke: Colors.white.withValues(alpha: 0.18),
                        strokeWidth: 0.8,
                        shadows: const [],
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                  // 封面（圆形，默认随播放旋转）
                  Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.38),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: AnimatedBuilder(
                        animation: _spin,
                        builder: (context, _) => Transform.rotate(
                          angle: _spin.value * 2 * math.pi,
                          child: SizedBox(
                            width: size,
                            height: size,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                GlassCover(
                                  url: song.coverUrl,
                                  size: size,
                                  radius: size / 2,
                                  emptyHint: widget.playing
                                      ? null
                                      : l10n.waitForPlayback,
                                ),
                                IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.28,
                                        ),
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
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 36),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: Text(
                        song.name.isEmpty ? '—' : song.name,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: GlassFont.of(
                          context,
                          22,
                          GlassFontWeight.bold,
                          color: palette.text,
                          height: 1.15,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    if (song.isVip) ...[
                      const SizedBox(width: 8),
                      const Padding(
                        padding: EdgeInsets.only(top: 3),
                        child: VipBadge(),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  meta.isEmpty ? l10n.nowPlaying : meta,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: GlassFont.of(
                    context,
                    14,
                    GlassFontWeight.medium,
                    color: palette.secondary,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _LyricPreview(
            lyricKey: _lyricKeyFor(song),
            palette: palette,
            onTap: widget.onLyrics,
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

/// 封面下歌词预览：最多 5 行（当前行前后各 2 行），行高 18、间距 3，固定高度避免跳动。
class _LyricPreview extends ConsumerWidget {
  const _LyricPreview({
    required this.lyricKey,
    required this.palette,
    required this.onTap,
  });

  final LyricKey lyricKey;
  final CoverPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lyricAsync = ref.watch(lyricProvider(lyricKey));
    final position = ref.watch(playerPositionProvider).asData?.value;
    final lines = lyricAsync.asData == null
        ? const <LyricLine>[]
        : LyricParser.parse(
            lyricAsync.asData!.value.lrc,
            translationRaw: lyricAsync.asData!.value.translationLrc,
          );
    final rows = <({String text, bool current})>[];
    if (lines.isNotEmpty) {
      final index =
          (LyricParser.lineIndex(
                    lines,
                    (position?.position.inMilliseconds ?? 0) / 1000.0,
                  ) ??
                  0)
              .clamp(0, lines.length - 1);
      final start = math.max(0, index - 2);
      for (var i = start; i < math.min(lines.length, start + 5); i++) {
        final text = lines[i].text.trim();
        rows.add((text: text.isEmpty ? ' ' : text, current: i == index));
      }
    }
    return GlassPressable(
      scale: 0.99,
      onTap: onTap,
      child: SizedBox(
        height: 5 * 18 + 4 * 3,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: rows.isEmpty
              ? Center(
                  child: Text(
                    l10n.noLyricsTapCover,
                    maxLines: 1,
                    style: GlassFont.of(
                      context,
                      12,
                      GlassFontWeight.regular,
                      color: palette.secondary,
                      letterSpacing: 0,
                    ),
                  ),
                )
              : Column(
                  spacing: 3,
                  children: [
                    for (final row in rows)
                      SizedBox(
                        height: 18,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              row.current ? '●' : '·',
                              style: GlassFont.of(
                                context,
                                8,
                                GlassFontWeight.bold,
                                color: row.current
                                    ? palette.accent
                                    : palette.secondary.withValues(alpha: 0.5),
                                letterSpacing: 0,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                row.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GlassFont.of(
                                  context,
                                  12,
                                  row.current
                                      ? GlassFontWeight.semibold
                                      : GlassFontWeight.regular,
                                  color: row.current
                                      ? palette.text
                                      : palette.secondary,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// 底部控制栏：波浪进度条 + 时间（±15 秒）/ 40·64·40 圆形控制键 / 40pt 循环与队列 / 底部指示线。
class _ControlDeck extends ConsumerWidget {
  const _ControlDeck({
    required this.palette,
    required this.playback,
    required this.onSeek,
    required this.onSeekBy,
    required this.onMode,
    required this.onQueue,
    required this.onPrev,
    required this.onNext,
    required this.onTogglePlay,
  });

  final CoverPalette palette;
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
    final position = ref.watch(playerPositionProvider).asData?.value;
    final duration = (position?.duration ?? Duration.zero) > Duration.zero
        ? position!.duration
        : playback.duration;
    final progress = position?.position ?? Duration.zero;
    final text = palette.text;
    final secondary = palette.secondary;
    final accent = palette.accent;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 10, 24, math.max(12, bottomInset + 4)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 进度区块（iOS 默认布局偏移 y +17）
          Transform.translate(
            offset: const Offset(0, 17),
            child: Column(
              children: [
                WaveSeekBar(
                  progress: progress,
                  duration: duration,
                  accent: accent,
                  track: secondary.withValues(alpha: 0.26),
                  playing: playback.playing,
                  onSeek: onSeek,
                ),
                const SizedBox(height: 1),
                Row(
                  children: [
                    SeekPillButton(
                      forward: false,
                      color: secondary,
                      onTap: () => onSeekBy(const Duration(seconds: -15)),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 34,
                      child: Text(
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
                          color: secondary,
                          letterSpacing: 0,
                          monospaced: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SeekPillButton(
                      forward: true,
                      color: secondary,
                      onTap: () => onSeekBy(const Duration(seconds: 15)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // 控制行（iOS 默认布局偏移 y +14、缩放 1.05）
          Transform.translate(
            offset: const Offset(0, 14),
            child: Transform.scale(
              scale: 1.05,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Row(
                      children: [
                        _CircleButton(
                          size: 40,
                          tooltip: switch (playback.mode) {
                            PlayMode.sequential => l10n.modeSequential,
                            PlayMode.repeatOne => l10n.modeRepeatOne,
                            PlayMode.shuffle => l10n.modeShuffle,
                          },
                          active: playback.mode == PlayMode.shuffle,
                          activeColor: accent,
                          onTap: onMode,
                          palette: palette,
                          child: Icon(
                            switch (playback.mode) {
                              PlayMode.sequential => Icons.repeat_rounded,
                              PlayMode.repeatOne => Icons.repeat_one_rounded,
                              PlayMode.shuffle => Icons.shuffle_rounded,
                            },
                            size: 12,
                            color: playback.mode == PlayMode.shuffle
                                ? accent
                                : secondary,
                            weight: 600,
                          ),
                        ),
                        const Spacer(),
                        _CircleButton(
                          size: 40,
                          tooltip: l10n.queue,
                          onTap: onQueue,
                          palette: palette,
                          child: Icon(
                            Icons.format_list_bulleted_rounded,
                            size: 14,
                            color: secondary,
                            weight: 600,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _CircleButton(
                          size: 40,
                          tooltip: l10n.previous,
                          onTap: onPrev,
                          palette: palette,
                          child: SkipFillIcon(
                            forward: false,
                            size: 15,
                            color: text,
                          ),
                        ),
                        const SizedBox(width: 16),
                        _CircleButton(
                          size: 64,
                          tooltip: playback.playing ? l10n.pause : l10n.play,
                          onTap: playback.loading ? null : onTogglePlay,
                          palette: palette,
                          child: playback.loading
                              ? GlassLoader(
                                  size: GlassLoaderSize.mini,
                                  color: text,
                                )
                              : PlayPauseMorphIcon(
                                  isPlaying: playback.playing,
                                  color: text,
                                  size: 22,
                                ),
                        ),
                        const SizedBox(width: 16),
                        _CircleButton(
                          size: 40,
                          tooltip: l10n.next,
                          onTap: onNext,
                          palette: palette,
                          child: SkipFillIcon(
                            forward: true,
                            size: 15,
                            color: text,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          // 底部指示线
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Transform.scale(
              scale: 0.7,
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: secondary.withValues(alpha: 0.5),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                    width: 0.5,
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

/// 经典圆形玻璃按钮（`playerButtonSurface`：GlassPane 圆 + 0.8pt 白描边）。
class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.size,
    required this.tooltip,
    required this.onTap,
    required this.palette,
    required this.child,
    this.active = false,
    this.activeColor,
  });

  final double size;
  final String tooltip;
  final VoidCallback? onTap;
  final CoverPalette palette;
  final Widget child;
  final bool active;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final stroke = active
        ? (activeColor ?? palette.accent).withValues(alpha: 0.52)
        : Colors.white.withValues(alpha: 0.22);
    return Tooltip(
      message: tooltip,
      child: GlassPressable(
        scale: 0.9,
        semanticsLabel: tooltip,
        onTap: onTap,
        child: GlassPane(
          width: size,
          height: size,
          borderRadius: BorderRadius.circular(size / 2),
          blurSigma: 14,
          fill: Colors.white.withValues(alpha: 0.10),
          stroke: stroke,
          strokeWidth: 0.8,
          shadows: const [],
          child: Center(child: child),
        ),
      ),
    );
  }
}

/// iOS `playerMoreActionsPanel`：26pt 圆角玻璃卡，倍速胶囊网格 + 评论 / 下载 / 歌词 /
/// 播放队列 / 定时 / 加入歌单 / 均衡器 操作行（36pt 胶囊，13pt 半粗）。
class _MoreActionsPanel extends ConsumerWidget {
  const _MoreActionsPanel({required this.playback, required this.palette});

  final PlaybackSnapshot playback;
  final CoverPalette palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    const rates = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    Widget row(String title, IconData icon, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassPressable(
        scale: 0.98,
        onTap: () => Navigator.of(context).pop(value),
        child: GlassPane(
          borderRadius: BorderRadius.circular(999),
          fill: tokens.label.withValues(alpha: 0.05),
          stroke: Colors.transparent,
          shadows: const [],
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: SizedBox(
            height: 36,
            child: Row(
              children: [
                Icon(icon, size: 13, color: tokens.label, weight: 600),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: GlassFont.of(
                    context,
                    13,
                    GlassFontWeight.semibold,
                    letterSpacing: 0,
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: GlassPane(
          borderRadius: BorderRadius.circular(26),
          blurSigma: 20,
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.speed_rounded,
                    size: 13,
                    color: tokens.label,
                    weight: 600,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    l10n.speed,
                    style: GlassFont.of(
                      context,
                      13,
                      GlassFontWeight.semibold,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final rate in rates)
                    GlassPressable(
                      scale: 0.96,
                      onTap: () {
                        ref.read(audioHandlerProvider).setSpeed(rate);
                        Navigator.of(context).pop();
                      },
                      child: GlassPane(
                        borderRadius: BorderRadius.circular(999),
                        fill: (playback.speed - rate).abs() < 0.01
                            ? tokens.accent
                            : Colors.white.withValues(alpha: 0.08),
                        stroke: Colors.transparent,
                        shadows: const [],
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: SizedBox(
                          height: 32,
                          child: Center(
                            child: Text(
                              _ClassicPlayerState._rateLabel(rate),
                              style: GlassFont.of(
                                context,
                                11,
                                GlassFontWeight.semibold,
                                color: (playback.speed - rate).abs() < 0.01
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : tokens.label,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                height: 0.7,
                color: Colors.white.withValues(alpha: 0.12),
              ),
              const SizedBox(height: 12),
              if (playback.currentSong case final song?
                  when canViewComments(song))
                row(
                  l10n.comments,
                  Icons.chat_bubble_outline_rounded,
                  'comments',
                ),
              row(l10n.downloadSong, Icons.download_rounded, 'download'),
              row(l10n.lyrics, Icons.lyrics_outlined, 'lyrics'),
              row(l10n.queue, Icons.queue_music_rounded, 'queue'),
              row(l10n.sleepTimer, Icons.bedtime_outlined, 'sleep'),
              row(l10n.addToPlaylist, Icons.playlist_add_rounded, 'playlist'),
              row(l10n.equalizer, Icons.equalizer_rounded, 'equalizer'),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayerMessage extends StatelessWidget {
  const _PlayerMessage({required this.message, required this.onBack});

  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return GlassBackdrop(
      immersive: true,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: GlassIconButton(
                  tooltip: AppLocalizations.of(context).close,
                  icon: Icons.keyboard_arrow_down_rounded,
                  iconSize: 22,
                  liquid: true,
                  foreground: Colors.white,
                  onPressed: onBack,
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.music_note_rounded,
                        size: 44,
                        weight: 300,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: GlassFont.of(
                          context,
                          14,
                          GlassFontWeight.regular,
                          color: Colors.white.withValues(alpha: 0.72),
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 歌词页（底部弹层）：17pt 居中歌词，当前行强调色半粗 + 柔光，翻译 12pt 次要色。
class _LyricsSheet extends ConsumerWidget {
  const _LyricsSheet({required this.lyricKey, required this.songName});

  final LyricKey lyricKey;
  final String songName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final lyricAsync = ref.watch(lyricProvider(lyricKey));
    final position = ref.watch(playerPositionProvider).asData?.value;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(
            songName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GlassFont.of(context, 17, GlassFontWeight.semibold),
          ),
        ),
        Expanded(
          child: lyricAsync.when(
            loading: () => const Center(child: GlassLoadingState(label: '')),
            error: (error, stack) => Center(
              child: GlassEmptyState(
                icon: Icons.lyrics_outlined,
                text: l10n.noLyrics,
              ),
            ),
            data: (lyric) {
              final lines = LyricParser.parse(
                lyric.lrc,
                translationRaw: lyric.translationLrc,
              );
              if (lines.isEmpty) {
                return Center(
                  child: GlassEmptyState(
                    icon: Icons.lyrics_outlined,
                    text: l10n.noLyrics,
                  ),
                );
              }
              final currentIndex = LyricParser.lineIndex(
                lines,
                (position?.position.inMilliseconds ?? 0) / 1000.0,
              );
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                itemCount: lines.length,
                itemBuilder: (context, index) {
                  final line = lines[index];
                  final active = index == currentIndex;
                  final translation = line.translation?.trim() ?? '';
                  return GlassPressable(
                    scale: 0.985,
                    onTap: () => ref
                        .read(audioHandlerProvider)
                        .seek(
                          Duration(milliseconds: (line.time * 1000).round()),
                        ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        children: [
                          Text(
                            line.text.isEmpty ? '♪' : line.text,
                            textAlign: TextAlign.center,
                            style: GlassFont.of(
                              context,
                              active ? 19 : 17,
                              active
                                  ? GlassFontWeight.semibold
                                  : GlassFontWeight.regular,
                              color: active ? tokens.accent : tokens.secondary,
                              height: 1.3,
                              letterSpacing: -0.2,
                            ),
                          ),
                          if (translation.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              translation,
                              textAlign: TextAlign.center,
                              style: GlassFont.of(
                                context,
                                12,
                                GlassFontWeight.regular,
                                color: tokens.commentDim,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
