import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../../services/playback/playback_service.dart';
import '../common/song_tile.dart';
import 'lyric_provider.dart';

LyricKey _lyricKeyFor(Song song) => (
  source: song.source,
  id: song.id,
  qqMid: song.qqMid,
  kugouHash: song.kugouHash,
  duration: song.duration,
);

class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final stateAsync = ref.watch(playerStateProvider);
    // 播放器始终是沉浸深色：即使应用处于浅色主题，也保持白色文字与深色玻璃。
    final playerTheme = theme.copyWith(
      extensions: [GlassThemeColors.forBrightness(Brightness.dark)],
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Theme(
        data: playerTheme,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: stateAsync.when(
            loading: () => const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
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
                  (library) =>
                      (library.favorites[song.source] ?? const <Song>[]).any(
                        (item) => item.identityKey == song.identityKey,
                      ),
                ),
              );
              return _buildPlayer(
                context,
                playback,
                song,
                favorite,
                l10n,
                theme,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildPlayer(
    BuildContext context,
    PlaybackSnapshot playback,
    Song song,
    bool favorite,
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final accent = theme.colorScheme.primary;
    final onAccent = theme.colorScheme.onPrimary;
    final handler = ref.read(audioHandlerProvider);
    final contextLabel = song.album.isNotEmpty && song.album != song.name
        ? song.album
        : l10n.platformName(song.source);
    final meta = [
      song.artists,
      if (song.album.isNotEmpty) song.album,
    ].where((text) => text.isNotEmpty).join(' · ');

    return Stack(
      fit: StackFit.expand,
      children: [
        AmbientBackground(coverUrl: song.coverUrl, immersive: true),
        SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final coverSize = math
                  .min(constraints.maxWidth - 112, constraints.maxHeight * 0.31)
                  .clamp(190.0, 310.0)
                  .toDouble();
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: SizedBox(
                  height: (constraints.maxHeight - 16).clamp(0.0, 4000.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _PlayerTopBar(
                        contextLabel: contextLabel,
                        playing: playback.playing,
                        favorite: favorite,
                        onBack: () => Navigator.of(context).maybePop(),
                        onFavorite: () => ref
                            .read(libraryProvider.notifier)
                            .toggleFavorite(song),
                        onAdd: () => showAddToPlaylistSheet(context, ref, song),
                      ),
                      if (playback.errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: GlassSurface(
                            borderRadius: BorderRadius.circular(14),
                            blurSigma: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            child: Text(
                              playback.errorMessage!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.error,
                              ),
                            ),
                          ),
                        ),
                      const Spacer(),
                      Center(
                        child: _PlayerArtwork(
                          coverUrl: song.coverUrl,
                          size: coverSize,
                          accent: accent,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  meta.isEmpty ? l10n.nowPlaying : meta,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.7,
                                    color: Colors.white.withValues(alpha: 0.58),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        song.name.isEmpty ? '—' : song.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleLarge
                                            ?.copyWith(
                                              fontSize: 23,
                                              fontWeight: FontWeight.w700,
                                              height: 1.16,
                                              letterSpacing: -0.6,
                                              color: Colors.white,
                                            ),
                                      ),
                                    ),
                                    if (song.isVip) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                          border: Border.all(
                                            color: accent.withValues(
                                              alpha: 0.35,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          l10n.vip,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: accent,
                                                fontSize: 9,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _LyricPreview(
                        lyricKey: _lyricKeyFor(song),
                        onTap: () => _showLyrics(context, song),
                      ),
                      const SizedBox(height: 2),
                      _ProgressSection(fallbackDuration: playback.duration),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            tooltip: switch (playback.mode) {
                              PlayMode.sequential => l10n.modeSequential,
                              PlayMode.repeatOne => l10n.modeRepeatOne,
                              PlayMode.shuffle => l10n.modeShuffle,
                            },
                            color: Colors.white.withValues(alpha: 0.72),
                            onPressed: () => handler.cycleMode(),
                            icon: Icon(switch (playback.mode) {
                              PlayMode.sequential => Icons.repeat_rounded,
                              PlayMode.repeatOne => Icons.repeat_one_rounded,
                              PlayMode.shuffle => Icons.shuffle_rounded,
                            }, size: 20),
                          ),
                          IconButton(
                            tooltip: l10n.previous,
                            color: Colors.white,
                            iconSize: 34,
                            onPressed: () => handler.skipToPrevious(),
                            icon: const Icon(Icons.skip_previous_rounded),
                          ),
                          _LensPlayButton(
                            playing: playback.playing,
                            loading: playback.loading,
                            accent: accent,
                            foreground: onAccent,
                            tooltip: playback.playing ? l10n.pause : l10n.play,
                            onPressed: () {
                              if (playback.playing) {
                                unawaited(handler.pause());
                              } else {
                                unawaited(handler.play());
                              }
                            },
                          ),
                          IconButton(
                            tooltip: l10n.next,
                            color: Colors.white,
                            iconSize: 34,
                            onPressed: () => handler.skipToNext(),
                            icon: const Icon(Icons.skip_next_rounded),
                          ),
                          IconButton(
                            tooltip: l10n.addToPlaylist,
                            color: Colors.white.withValues(alpha: 0.72),
                            onPressed: () =>
                                showAddToPlaylistSheet(context, ref, song),
                            icon: const Icon(
                              Icons.playlist_add_rounded,
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      GlassSurface(
                        borderRadius: BorderRadius.circular(22),
                        blurSigma: 20,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.32),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                        child: Row(
                          children: [
                            Expanded(
                              child: _PlayerToolButton(
                                icon: Icons.lyrics_rounded,
                                label: l10n.lyrics,
                                onTap: () => _showLyrics(context, song),
                              ),
                            ),
                            Expanded(
                              child: _PlayerToolButton(
                                leadingText: '${playback.speed}x',
                                label: l10n.speed,
                                onTap: () =>
                                    _showSpeed(context, playback.speed),
                              ),
                            ),
                            Expanded(
                              child: _PlayerToolButton(
                                icon: Icons.timer_outlined,
                                label: l10n.sleepTimer,
                                onTap: () => _showSleepTimer(context, playback),
                              ),
                            ),
                            Expanded(
                              child: _PlayerToolButton(
                                icon: Icons.queue_music_rounded,
                                label: l10n.queue,
                                onTap: () => _showQueue(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (playback.sleepRemaining != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Center(
                            child: Text(
                              '${l10n.sleepTimer} · ${formatClock(playback.sleepRemaining!)}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.55),
                              ),
                            ),
                          ),
                        ),
                      const Spacer(),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _showLyrics(BuildContext context, Song song) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.74,
        child: _LyricsSheet(lyricKey: _lyricKeyFor(song), songName: song.name),
      ),
    );
  }

  Future<void> _showSpeed(BuildContext context, double currentSpeed) async {
    const rates = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final l10n = AppLocalizations.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.speed,
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final rate in rates)
                      ChoiceChip(
                        label: Text('${rate}x'),
                        selected: (currentSpeed - rate).abs() < 0.001,
                        onSelected: (_) {
                          ref.read(audioHandlerProvider).setSpeed(rate);
                          Navigator.of(sheetContext).pop();
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showSleepTimer(
    BuildContext context,
    PlaybackSnapshot playback,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final l10n = AppLocalizations.of(sheetContext);
        final handler = ref.read(audioHandlerProvider);
        Widget option(String label, Duration? duration) => ListTile(
          title: Text(label),
          trailing: duration == null
              ? (playback.sleepRemaining == null
                    ? const Icon(Icons.check_rounded)
                    : null)
              : null,
          onTap: () {
            handler.setSleepTimer(duration);
            Navigator.of(sheetContext).pop();
          },
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  l10n.sleepTimer,
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              option(l10n.sleepOff, null),
              option(l10n.sleep15, const Duration(minutes: 15)),
              option(l10n.sleep30, const Duration(minutes: 30)),
              option(l10n.sleep60, const Duration(minutes: 60)),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showQueue(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.68,
        child: Consumer(
          builder: (context, innerRef, _) {
            final l10n = AppLocalizations.of(context);
            final state = innerRef.watch(playerStateProvider).asData?.value;
            if (state == null || state.queue.isEmpty) {
              return Center(child: Text(l10n.queue));
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    l10n.queue,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: state.queue.length,
                    itemBuilder: (context, index) {
                      final song = state.queue[index];
                      final current = index == state.index;
                      return ListTile(
                        leading: GlassCover(url: song.coverUrl, size: 42),
                        title: Text(
                          song.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: current ? FontWeight.w700 : null,
                            color: current
                                ? Theme.of(context).colorScheme.primary
                                : null,
                          ),
                        ),
                        subtitle: Text(
                          song.artists,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: current
                            ? const Icon(Icons.volume_up_rounded)
                            : null,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          innerRef
                              .read(audioHandlerProvider)
                              .playQueue(state.queue, startIndex: index);
                        },
                      );
                    },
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

class _PlayerTopBar extends StatelessWidget {
  const _PlayerTopBar({
    required this.contextLabel,
    required this.playing,
    required this.favorite,
    required this.onBack,
    required this.onFavorite,
    required this.onAdd,
  });

  final String contextLabel;
  final bool playing;
  final bool favorite;
  final VoidCallback onBack;
  final VoidCallback onFavorite;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        GlassIconButton(
          tooltip: l10n.close,
          icon: Icons.chevron_left_rounded,
          onPressed: onBack,
          size: 38,
          iconSize: 24,
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                playing ? l10n.nowPlaying : l10n.paused,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.86),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                contextLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.55),
                  fontSize: 10,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
        GlassIconButton(
          tooltip: favorite ? l10n.unfavorite : l10n.favorite,
          icon: favorite
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          foreground: favorite ? accent : Colors.white.withValues(alpha: 0.8),
          onPressed: onFavorite,
          size: 38,
          iconSize: 18,
        ),
        const SizedBox(width: 6),
        GlassIconButton(
          tooltip: l10n.addToPlaylist,
          icon: Icons.playlist_add_rounded,
          onPressed: onAdd,
          size: 38,
          iconSize: 19,
        ),
      ],
    );
  }
}

class _PlayerArtwork extends StatelessWidget {
  const _PlayerArtwork({
    required this.coverUrl,
    required this.size,
    required this.accent,
  });

  final String? coverUrl;
  final double size;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(27),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 42,
                  offset: const Offset(0, 24),
                ),
                BoxShadow(
                  color: accent.withValues(alpha: 0.22),
                  blurRadius: 60,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),
          Transform.rotate(
            angle: -0.018,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GlassCover(
                  url: coverUrl,
                  size: size,
                  radius: 26,
                  iconSize: size * 0.28,
                ),
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0x42FFFFFF),
                          Colors.transparent,
                          Color(0x14FFFFFF),
                        ],
                        stops: [0, 0.34, 1],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LensPlayButton extends StatelessWidget {
  const _LensPlayButton({
    required this.playing,
    required this.loading,
    required this.accent,
    required this.foreground,
    required this.tooltip,
    required this.onPressed,
  });

  final bool playing;
  final bool loading;
  final Color accent;
  final Color foreground;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          onTap: loading ? null : onPressed,
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-0.4, -0.45),
                radius: 1.05,
                colors: [
                  Color.lerp(accent, Colors.white, 0.4)!,
                  accent,
                  Color.lerp(accent, Colors.black, 0.24)!,
                ],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.42)),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.4),
                  blurRadius: 30,
                  offset: const Offset(0, 14),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  top: 7,
                  left: 12,
                  child: Container(
                    width: 26,
                    height: 11,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.45),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                if (loading)
                  const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                else
                  Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 32,
                    color: foreground,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerToolButton extends StatelessWidget {
  const _PlayerToolButton({
    this.icon,
    this.leadingText,
    required this.label,
    required this.onTap,
  });

  final IconData? icon;
  final String? leadingText;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 18,
                child: Center(
                  child: leadingText != null
                      ? Text(
                          leadingText!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      : Icon(
                          icon,
                          size: 17,
                          color: Colors.white.withValues(alpha: 0.86),
                        ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.68),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LyricPreview extends ConsumerWidget {
  const _LyricPreview({required this.lyricKey, required this.onTap});

  final LyricKey lyricKey;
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
    if (lines.isEmpty) return const SizedBox.shrink();
    final index =
        (LyricParser.lineIndex(
                  lines,
                  (position?.position.inMilliseconds ?? 0) / 1000.0,
                ) ??
                0)
            .clamp(0, lines.length - 1)
            .toInt();
    var currentIndex = index;
    if (lines[currentIndex].text.trim().isEmpty) {
      for (var i = currentIndex; i >= 0; i--) {
        if (lines[i].text.trim().isNotEmpty) {
          currentIndex = i;
          break;
        }
      }
      if (lines[currentIndex].text.trim().isEmpty) {
        for (var i = index; i < lines.length; i++) {
          if (lines[i].text.trim().isNotEmpty) {
            currentIndex = i;
            break;
          }
        }
      }
    }
    if (lines[currentIndex].text.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final current = lines[currentIndex];
    final previous = currentIndex > 0 ? lines[currentIndex - 1] : null;
    final translation = current.translation?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: GlassSurface(
        borderRadius: BorderRadius.circular(18),
        blurSigma: 18,
        padding: EdgeInsets.zero,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(13, 10, 13, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (previous != null && previous.text.trim().isNotEmpty)
                    Text(
                      previous.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.42),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w400,
                        height: 1.3,
                      ),
                    ),
                  Text(
                    current.text.isEmpty ? l10n.lyrics : current.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      height: 1.32,
                      letterSpacing: -0.1,
                    ),
                  ),
                  if (translation.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      translation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.68),
                        fontSize: 10.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressSection extends ConsumerStatefulWidget {
  const _ProgressSection({required this.fallbackDuration});

  final Duration fallbackDuration;

  @override
  ConsumerState<_ProgressSection> createState() => _ProgressSectionState();
}

class _ProgressSectionState extends ConsumerState<_ProgressSection> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final position = ref.watch(playerPositionProvider).asData?.value;
    final duration = (position?.duration ?? Duration.zero) > Duration.zero
        ? position!.duration
        : widget.fallbackDuration;
    final maxMs = duration.inMilliseconds > 0 ? duration.inMilliseconds : 1;
    final currentMs =
        _dragValue ??
        (position?.position.inMilliseconds ?? 0).clamp(0, maxMs).toDouble();
    final accent = Theme.of(context).colorScheme.primary;
    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: accent,
            inactiveTrackColor: Colors.white.withValues(alpha: 0.18),
            thumbColor: Colors.white,
            overlayColor: accent.withValues(alpha: 0.22),
            thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 6,
              elevation: 0,
            ),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            trackShape: const RoundedRectSliderTrackShape(),
          ),
          child: Slider(
            value: currentMs,
            max: maxMs.toDouble(),
            onChanged: (value) => setState(() => _dragValue = value),
            onChangeEnd: (value) {
              setState(() => _dragValue = null);
              ref
                  .read(audioHandlerProvider)
                  .seek(Duration(milliseconds: value.round()));
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formatClock(Duration(milliseconds: currentMs.round())),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.48),
                  fontSize: 9.5,
                ),
              ),
              Text(
                formatClock(duration),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.48),
                  fontSize: 9.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlayerMessage extends StatelessWidget {
  const _PlayerMessage({required this.message, required this.onBack});

  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const AmbientBackground(immersive: true),
        SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: GlassIconButton(
                    tooltip: AppLocalizations.of(context).close,
                    icon: Icons.keyboard_arrow_down_rounded,
                    onPressed: onBack,
                    size: 36,
                    iconSize: 22,
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: GlassSurface(
                    borderRadius: BorderRadius.circular(24),
                    blurSigma: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 26,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.music_note_rounded,
                          size: 44,
                          color: Colors.white.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 13,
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
      ],
    );
  }
}

class _LyricsSheet extends ConsumerWidget {
  const _LyricsSheet({required this.lyricKey, required this.songName});

  final LyricKey lyricKey;
  final String songName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final lyricAsync = ref.watch(lyricProvider(lyricKey));
    final position = ref.watch(playerPositionProvider).asData?.value;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
          child: Text(
            songName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(
          child: lyricAsync.when(
            loading: () => Center(
              child: CircularProgressIndicator(
                color: theme.colorScheme.primary,
              ),
            ),
            error: (error, stack) => Center(child: Text(l10n.noLyrics)),
            data: (lyric) {
              final lines = LyricParser.parse(
                lyric.lrc,
                translationRaw: lyric.translationLrc,
              );
              if (lines.isEmpty) {
                return Center(child: Text(l10n.noLyrics));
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
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.text,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: active
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: active ? FontWeight.w700 : null,
                          ),
                        ),
                        if (line.translation != null &&
                            line.translation!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              line.translation!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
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
