import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../../services/playback/playback_service.dart';
import '../common/song_tile.dart';
import 'lyric_provider.dart';
import 'player_ambience.dart';
import 'player_layout.dart';
import 'player_layout_editors.dart';
import 'player_lyrics.dart';
import 'player_prefs.dart';
import 'player_sheets.dart';

/// Apple Music 皮肤（iOS `ReferencePlaybackView`）：
/// 全屏模糊封面 + 压暗遮罩、方形大封面、三行预览歌词、细进度条 + 圆形播放控制 +
/// 三个 58pt 玻璃操作键；点封面 / 预览歌词进入整页歌词（左对齐大字号 + 当前行译文）。
/// `glass.playerLayoutMode` 开启时在顶部显示悬浮实时布局编辑器。
class AppleMusicPlayer extends ConsumerStatefulWidget {
  const AppleMusicPlayer({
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
  ConsumerState<AppleMusicPlayer> createState() => _AppleMusicPlayerState();
}

class _AppleMusicPlayerState extends ConsumerState<AppleMusicPlayer> {
  bool _showLyrics = false;
  double _swipeOffset = 0;

  Future<void> _showMore() {
    return showPlayerMoreActions(
      context,
      ref,
      playback: widget.playback,
      palette: widget.palette,
    );
  }

  void _toggleFavorite() {
    unawaited(ref.read(libraryProvider.notifier).toggleFavorite(widget.song));
  }

  void _seekRatio(double ratio) {
    final position = ref.read(playerPositionProvider).asData?.value;
    final duration = (position?.duration ?? Duration.zero) > Duration.zero
        ? position!.duration
        : widget.playback.duration;
    if (duration.inMilliseconds <= 0) return;
    unawaited(
      ref
          .read(audioHandlerProvider)
          .seek(
            Duration(milliseconds: (ratio * duration.inMilliseconds).round()),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final prefs = ref.watch(playerPrefsProvider);
    final lyricPrefs = ref.watch(lyricPrefsProvider);
    final colors = AppleMusicColors.resolve(prefs);
    final palette = widget.palette;
    final song = widget.song;
    // 歌词背景同步到封面页（`contract`: 开启后 Apple Music 背景也使用歌词界面背景）。
    final useLyricBackground =
        lyricPrefs.syncCoverBackground &&
        lyricPrefs.backgroundMode != LyricBackgroundMode.cover;
    // 「同步主页壁纸」（glass.appleMusic.syncWallpaper）：读取设置页当前壁纸 / 背景色。
    final wallpaperPath = prefs.appleSyncWallpaper
        ? ref.watch(settingsProvider.select((state) => state.wallpaperPath))
        : null;
    final backgroundHex = prefs.appleSyncWallpaper
        ? ref.watch(settingsProvider.select((state) => state.backgroundHex))
        : null;
    final hasWallpaper =
        wallpaperPath != null &&
        wallpaperPath.isNotEmpty &&
        File(wallpaperPath).existsSync();
    final lightStatusBar = colors.primary.computeLuminance() > 0.5;
    final overlayStyle = lightStatusBar
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;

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
            if (prefs.appleSyncWallpaper && hasWallpaper)
              _AppleWallpaperBackground(
                path: wallpaperPath,
                blur: prefs.appleWallpaperBlur,
              )
            else if (prefs.appleSyncWallpaper && backgroundHex != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF000000 | backgroundHex).withValues(alpha: 0.92),
                      Color(0xFF000000 | backgroundHex).withValues(alpha: 0.58),
                      Colors.black.withValues(alpha: 0.88),
                    ],
                  ),
                ),
              )
            else if (useLyricBackground)
              LyricBackgroundView(
                prefs: lyricPrefs,
                palette: palette,
                coverUrl: song.coverUrl,
              )
            else
              CoverBlurBackdrop(coverUrl: song.coverUrl, palette: palette),
            // iOS ReferencePlaybackView：封面模糊背景 + 48% 黑遮罩。
            ColoredBox(color: Colors.black.withValues(alpha: 0.48)),
            PlayerAtmosphere(
              accent: colors.accent,
              secondary: colors.primary.withValues(alpha: 0.5),
              playing: widget.playback.playing,
              prefs: prefs,
            ),
            SafeArea(
              child: Stack(
                children: [
                  Column(
                    children: [
                      const SizedBox(height: 20),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeInOut,
                          switchOutCurve: Curves.easeInOut,
                          child: _showLyrics
                              ? KeyedSubtree(
                                  key: const ValueKey('apple-lyrics'),
                                  child: _buildLyricsPage(
                                    context,
                                    l10n,
                                    prefs,
                                    lyricPrefs,
                                    colors,
                                  ),
                                )
                              : KeyedSubtree(
                                  key: const ValueKey('apple-cover'),
                                  child: _buildCoverPage(
                                    context,
                                    l10n,
                                    prefs,
                                    lyricPrefs,
                                    colors,
                                  ),
                                ),
                        ),
                      ),
                      _buildControls(
                        context,
                        l10n,
                        prefs,
                        colors,
                        MediaQuery.paddingOf(context).bottom,
                      ),
                    ],
                  ),
                  // 返回按钮（Android 端关闭播放页）。
                  Positioned(
                    top: 4,
                    left: 8,
                    child: GlassIconButton(
                      tooltip: l10n.close,
                      icon: Icons.keyboard_arrow_down_rounded,
                      iconSize: 22,
                      size: 40,
                      liquid: true,
                      foreground: colors.primary,
                      activeFill: colors.accent.withValues(alpha: 0.16),
                      onPressed: widget.onBack,
                    ),
                  ),
                  // 收藏 / 更多操作（始终可点，避免显示歌词预览时无法进入播放器设置）。
                  Positioned(
                    top: 4,
                    right: 8,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GlassIconButton(
                          tooltip: widget.favorite
                              ? l10n.unfavorite
                              : l10n.favorite,
                          icon: widget.favorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          iconSize: 18,
                          size: 40,
                          liquid: true,
                          foreground: colors.primary,
                          activeFill: colors.accent.withValues(alpha: 0.16),
                          onPressed: _toggleFavorite,
                        ),
                        const SizedBox(width: 4),
                        GlassIconButton(
                          tooltip: l10n.moreActions,
                          icon: Icons.more_horiz_rounded,
                          iconSize: 18,
                          size: 40,
                          liquid: true,
                          foreground: colors.primary,
                          activeFill: colors.accent.withValues(alpha: 0.16),
                          onPressed: _showMore,
                        ),
                      ],
                    ),
                  ),
                  // 顶部指示线（Apple Music 布局组件 `.top`；编辑模式下显示）。
                  Positioned(
                    top: 4,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      ignoring: !prefs.layoutMode,
                      child: Center(
                        child: AppleMusicLayoutable(
                          part: AppleMusicLayoutPart.top,
                          child: Opacity(
                            opacity: prefs.layoutMode ? 1 : 0,
                            child: Container(
                              width: 40,
                              height: 5,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (prefs.layoutMode)
                    Positioned(
                      top: 50,
                      left: 12,
                      right: 12,
                      child: const SingleChildScrollView(
                        child: AppleMusicLayoutEditor(),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // MARK: - 封面页

  /// Apple Music 实时布局：组件是否可见（`glass.appleMusic.hiddenParts`）。
  bool _partVisible(PlayerPrefs prefs, AppleMusicLayoutPart part) =>
      !prefs.appleHiddenParts.contains(part.storageKey);

  /// 三行预览歌词（留出译文行）的预留高度，用于小屏收缩封面。
  double _appleMiniLyricsHeight(LyricPrefs prefs) {
    final fontSize = (prefs.fontSize * 0.9).clamp(13.0, 20.0);
    final rowHeight = (fontSize * 1.45 + (prefs.lineSpacing - 24) * 0.3).clamp(
      18.0,
      36.0,
    );
    return 3 * rowHeight + 16 + (prefs.translation ? 8 + rowHeight * 0.8 : 0);
  }

  Widget _buildCoverPage(
    BuildContext context,
    AppLocalizations l10n,
    PlayerPrefs prefs,
    LyricPrefs lyricPrefs,
    AppleMusicColors colors,
  ) {
    final song = widget.song;
    final meta = [
      song.artists,
      song.album,
    ].where((text) => text.isNotEmpty).join(' · ');
    final swipeEnabled = prefs.swipeToSwitch && !prefs.layoutMode;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: swipeEnabled
          ? (details) {
              if (details.delta.dx.abs() > details.delta.dy.abs()) {
                setState(() {
                  _swipeOffset = (_swipeOffset + details.delta.dx).clamp(
                    -140.0,
                    140.0,
                  );
                });
              }
            }
          : null,
      onHorizontalDragEnd: swipeEnabled
          ? (details) {
              final offset = _swipeOffset;
              setState(() => _swipeOffset = 0);
              if (offset < -56) {
                unawaited(ref.read(audioHandlerProvider).skipToNext());
              } else if (offset > 56) {
                unawaited(ref.read(audioHandlerProvider).skipToPrevious());
              }
            }
          : null,
      child: Transform.translate(
        offset: Offset(_swipeOffset, 0),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final titleVisible = _partVisible(
              prefs,
              AppleMusicLayoutPart.title,
            );
            final previewVisible =
                prefs.lyricPreview &&
                _partVisible(prefs, AppleMusicLayoutPart.previewLyric);
            final titleBlockHeight = !titleVisible
                ? 0.0
                : (prefs.lyricPreview ? 22 + 70 : 22 + 56);
            final previewBlockHeight = previewVisible
                ? 18 + _appleMiniLyricsHeight(lyricPrefs)
                : 0.0;
            final reserved = 20 + titleBlockHeight + previewBlockHeight + 16;
            final artworkSize = math.max(
              0.0,
              math.min(
                constraints.maxWidth - 64,
                math.min(constraints.maxHeight - reserved, 390.0),
              ),
            );
            return Column(
              children: [
                const Spacer(),
                if (_partVisible(prefs, AppleMusicLayoutPart.cover))
                  AppleMusicLayoutable(
                    part: AppleMusicLayoutPart.cover,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _showLyrics = true),
                      child: AnimatedScale(
                        scale: widget.playback.playing ? 1 : 0.965,
                        duration: const Duration(milliseconds: 360),
                        curve: Curves.easeOutBack,
                        child: Container(
                          width: artworkSize,
                          height: artworkSize,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.46),
                                blurRadius: 36,
                                offset: const Offset(0, 18),
                              ),
                            ],
                          ),
                          child: GlassCover(
                            url: song.coverUrl,
                            size: artworkSize,
                            radius: 18,
                            emptyHint: widget.playback.loading
                                ? l10n.waitForPlayback
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (prefs.lyricPreview) ...[
                  if (_partVisible(prefs, AppleMusicLayoutPart.title))
                    AppleMusicLayoutable(
                      part: AppleMusicLayoutPart.title,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 22),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      song.name.isEmpty ? '—' : song.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GlassFont.of(
                                        context,
                                        22,
                                        GlassFontWeight.bold,
                                        color: colors.primary,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                  ),
                                  if (prefs.showVipBadge && song.isVip) ...[
                                    const SizedBox(width: 7),
                                    const VipBadge(),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                meta.isEmpty ? l10n.nowPlaying : meta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GlassFont.of(
                                  context,
                                  13.5,
                                  GlassFontWeight.medium,
                                  color: colors.secondary,
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_partVisible(prefs, AppleMusicLayoutPart.previewLyric))
                    AppleMusicLayoutable(
                      part: AppleMusicLayoutPart.previewLyric,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: _AppleMiniLyrics(
                          lyricKey: lyricKeyForSong(song),
                          colors: colors,
                          prefs: lyricPrefs,
                          emptyText: l10n.tapCoverForLyrics,
                          onTap: () => setState(() => _showLyrics = true),
                        ),
                      ),
                    ),
                ] else ...[
                  const SizedBox(height: 22),
                  if (_partVisible(prefs, AppleMusicLayoutPart.title))
                    AppleMusicLayoutable(
                      part: AppleMusicLayoutPart.title,
                      child: _buildCompactTrackHeader(
                        context,
                        l10n,
                        prefs,
                        colors,
                        meta,
                      ),
                    ),
                ],
                const Spacer(),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildCompactTrackHeader(
    BuildContext context,
    AppLocalizations l10n,
    PlayerPrefs prefs,
    AppleMusicColors colors,
    String meta,
  ) {
    final song = widget.song;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.name.isEmpty ? '—' : song.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      16,
                      GlassFontWeight.semibold,
                      color: colors.primary,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    meta.isEmpty ? l10n.nowPlaying : meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      12,
                      GlassFontWeight.medium,
                      color: colors.secondary,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
            _compactButton(
              icon: widget.favorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              active: widget.favorite,
              colors: colors,
              tooltip: widget.favorite ? l10n.unfavorite : l10n.favorite,
              onTap: _toggleFavorite,
            ),
            _compactButton(
              icon: Icons.more_horiz_rounded,
              colors: colors,
              tooltip: l10n.moreActions,
              onTap: _showMore,
            ),
          ],
        ),
      ),
    );
  }

  Widget _compactButton({
    required IconData icon,
    required AppleMusicColors colors,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: GlassPressable(
        scale: 0.92,
        semanticsLabel: tooltip,
        onTap: onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(
            icon,
            size: 19,
            color: active
                ? colors.accent
                : colors.primary.withValues(alpha: 0.78),
          ),
        ),
      ),
    );
  }

  // MARK: - 歌词页

  Widget _buildLyricsPage(
    BuildContext context,
    AppLocalizations l10n,
    PlayerPrefs prefs,
    LyricPrefs lyricPrefs,
    AppleMusicColors colors,
  ) {
    final song = widget.song;
    final meta = [
      song.artists,
      song.album,
    ].where((text) => text.isNotEmpty).join(' · ');
    final base = LyricVisualStyle.standard(
      prefs: lyricPrefs,
      palette: playerDarkLyricPalette(widget.palette),
    );
    // Apple Music 实时歌词：左对齐大字号、当前行主色、未聚焦行 36% 不透明度、仅当前行译文。
    final style = base.copyWith(
      fontSize: (lyricPrefs.fontSize + 6).toDouble(),
      lineSpacing: (lyricPrefs.lineSpacing + 2).toDouble(),
      currentColor: colors.primary,
      dimColor: colors.primary,
      currentGradient: [colors.primary, colors.primary],
      glowColor: colors.primary,
      glowLevel: 0,
      dimOpacity: 0.36,
      translationOnlyForCurrent: true,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(52, 6, 16, 10),
          child: Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _showLyrics = false),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.26),
                        blurRadius: 9,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: GlassCover(url: song.coverUrl, size: 48, radius: 10),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.name.isEmpty ? '—' : song.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(
                        context,
                        15,
                        GlassFontWeight.semibold,
                        color: colors.primary,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      meta.isEmpty ? l10n.nowPlaying : meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(
                        context,
                        12,
                        GlassFontWeight.medium,
                        color: colors.secondary,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              _compactButton(
                icon: widget.favorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                active: widget.favorite,
                colors: colors,
                tooltip: widget.favorite ? l10n.unfavorite : l10n.favorite,
                onTap: _toggleFavorite,
              ),
              _compactButton(
                icon: Icons.more_horiz_rounded,
                colors: colors,
                tooltip: l10n.moreActions,
                onTap: _showMore,
              ),
            ],
          ),
        ),
        Expanded(
          child: PlayerLyricsView(
            lyricKey: lyricKeyForSong(song),
            style: style,
            emptyText: l10n.noLyrics,
            emptyHint: l10n.tapCoverToReturn,
            onEmptyTap: () => setState(() => _showLyrics = false),
          ),
        ),
      ],
    );
  }

  // MARK: - 底部控制区

  Widget _buildControls(
    BuildContext context,
    AppLocalizations l10n,
    PlayerPrefs prefs,
    AppleMusicColors colors,
    double bottomInset,
  ) {
    final l10nMode = switch (widget.playback.mode) {
      PlayMode.sequential => l10n.modeSequential,
      PlayMode.repeatOne => l10n.modeRepeatOne,
      PlayMode.shuffle => l10n.modeShuffle,
    };
    final modeIcon = switch (widget.playback.mode) {
      PlayMode.sequential => Icons.repeat_rounded,
      PlayMode.repeatOne => Icons.repeat_one_rounded,
      PlayMode.shuffle => Icons.shuffle_rounded,
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 10, 24, math.max(14, bottomInset + 4)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_partVisible(prefs, AppleMusicLayoutPart.progress))
            AppleMusicLayoutable(
              part: AppleMusicLayoutPart.progress,
              child: _AppleMusicScrubber(
                accent: Colors.white.withValues(alpha: 0.88),
                track: Colors.white.withValues(alpha: 0.18),
                secondary: Colors.white.withValues(alpha: 0.52),
                playing: widget.playback.playing,
                onSeek: _seekRatio,
              ),
            ),
          const SizedBox(height: 15),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_partVisible(prefs, AppleMusicLayoutPart.previous))
                  AppleMusicLayoutable(
                    part: AppleMusicLayoutPart.previous,
                    child: GlassPressable(
                      scale: 0.9,
                      semanticsLabel: l10n.previous,
                      onTap: () => unawaited(
                        ref.read(audioHandlerProvider).skipToPrevious(),
                      ),
                      child: SizedBox(
                        width: 50,
                        height: 50,
                        child: Center(
                          child: SkipFillIcon(
                            forward: false,
                            size: 25,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 28),
                if (_partVisible(prefs, AppleMusicLayoutPart.play))
                  AppleMusicLayoutable(
                    part: AppleMusicLayoutPart.play,
                    child: GlassPressable(
                      scale: 0.92,
                      semanticsLabel: widget.playback.playing
                          ? l10n.pause
                          : l10n.play,
                      onTap: widget.playback.loading
                          ? null
                          : () {
                              if (widget.playback.playing) {
                                unawaited(
                                  ref.read(audioHandlerProvider).pause(),
                                );
                              } else {
                                unawaited(
                                  ref.read(audioHandlerProvider).play(),
                                );
                              }
                            },
                      child: SizedBox(
                        width: 66,
                        height: 66,
                        child: Center(
                          child: widget.playback.loading
                              ? GlassLoader(
                                  size: GlassLoaderSize.mini,
                                  color: colors.primary,
                                )
                              : PlayPauseMorphIcon(
                                  isPlaying: widget.playback.playing,
                                  color: colors.primary,
                                  size: 24,
                                ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 28),
                if (_partVisible(prefs, AppleMusicLayoutPart.next))
                  AppleMusicLayoutable(
                    part: AppleMusicLayoutPart.next,
                    child: GlassPressable(
                      scale: 0.9,
                      semanticsLabel: l10n.next,
                      onTap: () => unawaited(
                        ref.read(audioHandlerProvider).skipToNext(),
                      ),
                      child: SizedBox(
                        width: 50,
                        height: 50,
                        child: Center(
                          child: SkipFillIcon(
                            forward: true,
                            size: 25,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (prefs.showVolumeBar &&
              _partVisible(prefs, AppleMusicLayoutPart.volume)) ...[
            const SizedBox(height: 12),
            AppleMusicLayoutable(
              part: AppleMusicLayoutPart.volume,
              child: _AppleVolumeBar(
                colors: colors,
                volume: widget.playback.volume,
              ),
            ),
          ],
          const SizedBox(height: 15),
          if (_partVisible(prefs, AppleMusicLayoutPart.actions))
            AppleMusicLayoutable(
              part: AppleMusicLayoutPart.actions,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _actionButton(
                    icon: Icons.format_quote_rounded,
                    tooltip: l10n.lyrics,
                    colors: colors,
                    active: _showLyrics,
                    onTap: () => setState(() => _showLyrics = !_showLyrics),
                  ),
                  const SizedBox(width: 48),
                  _actionButton(
                    icon: modeIcon,
                    tooltip: l10nMode,
                    colors: colors,
                    active: widget.playback.mode == PlayMode.shuffle,
                    onTap: () =>
                        unawaited(ref.read(audioHandlerProvider).cycleMode()),
                  ),
                  const SizedBox(width: 48),
                  _actionButton(
                    icon: Icons.format_list_bulleted_rounded,
                    tooltip: l10n.queue,
                    colors: colors,
                    onTap: () => unawaited(showPlayerQueueSheet(context)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String tooltip,
    required AppleMusicColors colors,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: GlassPressable(
        scale: 0.92,
        semanticsLabel: tooltip,
        onTap: onTap,
        child: GlassPane(
          width: 58,
          height: 58,
          borderRadius: BorderRadius.circular(29),
          blurSigma: 14,
          fill: Colors.white.withValues(alpha: 0.08),
          stroke: Colors.white.withValues(alpha: 0.18),
          strokeWidth: 0.8,
          shadows: const [],
          child: Center(
            child: Icon(
              icon,
              size: 18,
              color: active
                  ? colors.accent
                  : colors.primary.withValues(alpha: 0.78),
            ),
          ),
        ),
      ),
    );
  }
}

/// 设置页主页壁纸（iOS `WallpaperImage(image).blur(radius:)` 近似）。
class _AppleWallpaperBackground extends StatelessWidget {
  const _AppleWallpaperBackground({required this.path, required this.blur});

  final String path;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final image = Image.file(
      File(path),
      fit: BoxFit.cover,
      errorBuilder: (context, error, stack) =>
          const ColoredBox(color: Colors.black),
    );
    if (blur <= 0.05) return SizedBox.expand(child: image);
    return ClipRect(
      child: ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Transform.scale(scale: 1.08, child: image),
      ),
    );
  }
}

/// Apple Music 封面页三行预览歌词（当前行居中，前后各一行）。
class _AppleMiniLyrics extends ConsumerWidget {
  const _AppleMiniLyrics({
    required this.lyricKey,
    required this.colors,
    required this.prefs,
    required this.emptyText,
    required this.onTap,
  });

  final LyricKey lyricKey;
  final AppleMusicColors colors;
  final LyricPrefs prefs;
  final String emptyText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lyricAsync = ref.watch(lyricProvider(lyricKey));
    final position = ref.watch(playerPositionProvider).asData?.value;
    final lines = lyricAsync.asData == null
        ? const <LyricLine>[]
        : LyricParser.parse(
            lyricAsync.asData!.value.lrc,
            translationRaw: lyricAsync.asData!.value.translationLrc,
          );
    final alignLeft = prefs.alignment == LyricAlignMode.left;
    final fontSize = (prefs.fontSize * 0.9).clamp(13.0, 20.0);
    final rowHeight = (fontSize * 1.45 + (prefs.lineSpacing - 24) * 0.3).clamp(
      18.0,
      36.0,
    );
    final rows = <({String text, bool current})>[];
    var translation = '';
    if (lines.isNotEmpty) {
      final seconds =
          (position?.position.inMilliseconds ?? 0) / 1000.0 + prefs.offset;
      final index = (LyricParser.lineIndex(lines, seconds) ?? 0).clamp(
        0,
        lines.length - 1,
      );
      final start = math.max(0, index - 1);
      for (var i = start; i < math.min(lines.length, start + 3); i++) {
        final text = lines[i].text.trim();
        rows.add((text: text.isEmpty ? ' ' : text, current: i == index));
      }
      if (prefs.translation) {
        translation = lines[index].translation?.trim() ?? '';
      }
    }
    final totalHeight =
        3 * rowHeight + 2 * 8 + (translation.isEmpty ? 0 : 8 + rowHeight * 0.8);
    final content = SizedBox(
      height: totalHeight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 92, maxWidth: 420),
        child: rows.isEmpty
            ? Center(
                child: Text(
                  emptyText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GlassFont.of(
                    context,
                    fontSize,
                    GlassFontWeight.semibold,
                    color: colors.secondary.withValues(alpha: 0.54),
                    letterSpacing: 0,
                  ),
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    SizedBox(
                      height: rowHeight,
                      child: Center(
                        child: Text(
                          rows[i].text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: alignLeft
                              ? TextAlign.left
                              : TextAlign.center,
                          style: GlassFont.of(
                            context,
                            rows[i].current ? fontSize + 2 : fontSize,
                            rows[i].current
                                ? GlassFontWeight.semibold
                                : GlassFontWeight.medium,
                            color:
                                (rows[i].current
                                        ? colors.primary
                                        : colors.secondary)
                                    .withValues(
                                      alpha: rows[i].current ? 0.86 : 0.5,
                                    ),
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                    if (i != rows.length - 1) const SizedBox(height: 8),
                  ],
                  if (translation.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: rowHeight * 0.8,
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
                          GlassFontWeight.medium,
                          color: colors.secondary.withValues(alpha: 0.72),
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: rows.isEmpty ? null : onTap,
      child: content,
    );
  }
}

/// Apple Music 细进度条（iOS `ReferenceScrubber`）：4pt 轨道 + 白色已播放段 + 发光圆点滑块，
/// 拖动时滑块放大并显示时间气泡，下方为当前 / 总时长。
class _AppleMusicScrubber extends ConsumerStatefulWidget {
  const _AppleMusicScrubber({
    required this.accent,
    required this.track,
    required this.secondary,
    required this.playing,
    required this.onSeek,
  });

  final Color accent;
  final Color track;
  final Color secondary;
  final bool playing;
  final ValueChanged<double> onSeek;

  @override
  ConsumerState<_AppleMusicScrubber> createState() =>
      _AppleMusicScrubberState();
}

class _AppleMusicScrubberState extends ConsumerState<_AppleMusicScrubber> {
  double? _dragRatio;

  double _ratio(Duration position, Duration duration) {
    if (_dragRatio != null) return _dragRatio!;
    final total = duration.inMilliseconds;
    if (total <= 0) return 0;
    final value = position.inMilliseconds / total;
    return value.isFinite ? value.clamp(0.0, 1.0) : 0;
  }

  @override
  Widget build(BuildContext context) {
    final position = ref.watch(playerPositionProvider).asData?.value;
    final playbackDuration = ref.watch(
      playerStateProvider.select((state) => state.asData?.value.duration),
    );
    final duration = (position?.duration ?? Duration.zero) > Duration.zero
        ? position!.duration
        : (playbackDuration ?? Duration.zero);
    final progress = position?.position ?? Duration.zero;
    final ratio = _ratio(progress, duration);
    final shown = _dragRatio == null
        ? progress
        : Duration(
            milliseconds: (duration.inMilliseconds * _dragRatio!).round(),
          );
    return Column(
      children: [
        SizedBox(
          height: 30,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) => widget.onSeek(
                  (details.localPosition.dx / width).clamp(0, 1),
                ),
                onHorizontalDragStart: (_) =>
                    setState(() => _dragRatio = ratio),
                onHorizontalDragUpdate: (details) => setState(
                  () => _dragRatio = (details.localPosition.dx / width).clamp(
                    0.0,
                    1.0,
                  ),
                ),
                onHorizontalDragEnd: (_) {
                  final value = _dragRatio;
                  setState(() => _dragRatio = null);
                  if (value != null) widget.onSeek(value);
                },
                onHorizontalDragCancel: () => setState(() => _dragRatio = null),
                child: CustomPaint(
                  painter: _AppleScrubberPainter(
                    ratio: ratio,
                    accent: widget.accent,
                    track: widget.track,
                    dragging: _dragRatio != null,
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(
              formatClock(shown),
              style: GlassFont.of(
                context,
                11,
                GlassFontWeight.regular,
                color: widget.secondary,
                letterSpacing: 0,
                monospaced: true,
              ),
            ),
            const Spacer(),
            Text(
              formatClock(duration),
              style: GlassFont.of(
                context,
                11,
                GlassFontWeight.regular,
                color: widget.secondary,
                letterSpacing: 0,
                monospaced: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AppleScrubberPainter extends CustomPainter {
  const _AppleScrubberPainter({
    required this.ratio,
    required this.accent,
    required this.track,
    required this.dragging,
  });

  final double ratio;
  final Color accent;
  final Color track;
  final bool dragging;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final centerY = size.height / 2;
    final thumbRadius = dragging ? 9.0 : 6.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, centerY - 2, width, 4),
        const Radius.circular(2),
      ),
      Paint()..color = track,
    );
    final played = width * ratio;
    if (played > 0.5) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, centerY - 2, played, 4),
          const Radius.circular(2),
        ),
        Paint()
          ..shader = LinearGradient(
            colors: [Colors.white.withValues(alpha: 0.92), accent],
          ).createShader(Rect.fromLTWH(0, centerY - 2, width, 4)),
      );
    }
    final thumbX = (played)
        .clamp(thumbRadius, math.max(width - thumbRadius, thumbRadius))
        .toDouble();
    canvas.drawCircle(
      Offset(thumbX, centerY),
      thumbRadius,
      Paint()
        ..color = Colors.white.withValues(alpha: dragging ? 0.55 : 0.28)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, dragging ? 10 : 3),
    );
    canvas.drawCircle(
      Offset(thumbX, centerY),
      thumbRadius,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _AppleScrubberPainter old) {
    return old.ratio != ratio ||
        old.accent != accent ||
        old.track != track ||
        old.dragging != dragging;
  }
}

/// Apple Music 应用内音量条（Android 没有 MPVolumeView，近似为播放器音量）。
class _AppleVolumeBar extends ConsumerWidget {
  const _AppleVolumeBar({required this.colors, required this.volume});

  final AppleMusicColors colors;
  final double volume;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          Icon(
            Icons.volume_down_rounded,
            size: 16,
            color: colors.secondary.withValues(alpha: 0.84),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                value: volume.clamp(0.0, 1.0),
                min: 0,
                max: 1,
                activeColor: colors.volume,
                inactiveColor: colors.secondary.withValues(alpha: 0.32),
                onChanged: (value) {
                  unawaited(ref.read(audioHandlerProvider).setVolume(value));
                },
              ),
            ),
          ),
          Icon(
            Icons.volume_up_rounded,
            size: 17,
            color: colors.secondary.withValues(alpha: 0.84),
          ),
        ],
      ),
    );
  }
}
