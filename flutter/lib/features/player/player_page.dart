import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/format.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../../services/playback/playback_service.dart';
import '../common/song_tile.dart';
import 'lyric_provider.dart';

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

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: stateAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text('$error')),
        data: (playback) {
          final song = playback.currentSong;
          if (song == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.music_note_rounded,
                    size: 56,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 10),
                  Text(l10n.nothingPlaying),
                ],
              ),
            );
          }
          final settings = ref.watch(
            libraryProvider.select(
              (library) => (library.favorites[song.source] ?? const <Song>[])
                  .any((item) => item.identityKey == song.identityKey),
            ),
          );
          final accent = theme.colorScheme.primary;
          final coverSize = (MediaQuery.sizeOf(context).width - 96).clamp(
            160.0,
            360.0,
          );

          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  accent.withValues(alpha: 0.24),
                  theme.colorScheme.surface,
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
                children: [
                  if (playback.errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        playback.errorMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                  Center(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: GlassCover(
                        url: song.coverUrl,
                        size: coverSize,
                        radius: 24,
                        iconSize: 72,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    song.name.isEmpty ? '—' : song.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.w800),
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
                                      color: accent.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      l10n.vip,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: accent,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                song.artists,
                                song.album,
                              ].where((text) => text.isNotEmpty).join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: settings ? l10n.unfavorite : l10n.favorite,
                        onPressed: () => ref
                            .read(libraryProvider.notifier)
                            .toggleFavorite(song),
                        icon: Icon(
                          settings
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: settings ? accent : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _ProgressSection(fallbackDuration: playback.duration),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: l10n.modeSequential,
                        onPressed: () =>
                            ref.read(audioHandlerProvider).cycleMode(),
                        icon: Icon(switch (playback.mode) {
                          PlayMode.sequential => Icons.repeat_rounded,
                          PlayMode.repeatOne => Icons.repeat_one_rounded,
                          PlayMode.shuffle => Icons.shuffle_rounded,
                        }),
                      ),
                      IconButton(
                        tooltip: l10n.previous,
                        iconSize: 34,
                        onPressed: () =>
                            ref.read(audioHandlerProvider).skipToPrevious(),
                        icon: const Icon(Icons.skip_previous_rounded),
                      ),
                      IconButton.filled(
                        onPressed: () {
                          final handler = ref.read(audioHandlerProvider);
                          if (playback.playing) {
                            unawaited(handler.pause());
                          } else {
                            unawaited(handler.play());
                          }
                        },
                        iconSize: 40,
                        padding: const EdgeInsets.all(14),
                        icon: playback.loading
                            ? const SizedBox(
                                width: 32,
                                height: 32,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                ),
                              )
                            : Icon(
                                playback.playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                              ),
                      ),
                      IconButton(
                        tooltip: l10n.next,
                        iconSize: 34,
                        onPressed: () =>
                            ref.read(audioHandlerProvider).skipToNext(),
                        icon: const Icon(Icons.skip_next_rounded),
                      ),
                      IconButton(
                        tooltip: l10n.addToPlaylist,
                        onPressed: () =>
                            showAddToPlaylistSheet(context, ref, song),
                        icon: const Icon(Icons.playlist_add_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      TextButton.icon(
                        onPressed: () => _showLyrics(context, song),
                        icon: const Icon(Icons.lyrics_rounded, size: 18),
                        label: Text(l10n.lyrics),
                      ),
                      TextButton.icon(
                        onPressed: () => _showSpeed(context, playback.speed),
                        icon: const Icon(Icons.speed_rounded, size: 18),
                        label: Text('${playback.speed}x'),
                      ),
                      TextButton.icon(
                        onPressed: () => _showSleepTimer(context, playback),
                        icon: const Icon(Icons.timer_outlined, size: 18),
                        label: Text(l10n.sleepTimer),
                      ),
                      TextButton.icon(
                        onPressed: () => _showQueue(context),
                        icon: const Icon(Icons.queue_music_rounded, size: 18),
                        label: Text(l10n.queue),
                      ),
                    ],
                  ),
                  if (playback.sleepRemaining != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Center(
                        child: Text(
                          '${l10n.sleepTimer} · ${formatClock(playback.sleepRemaining!)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showLyrics(BuildContext context, Song song) async {
    final key = (
      source: song.source,
      id: song.id,
      qqMid: song.qqMid,
      kugouHash: song.kugouHash,
      duration: song.duration,
    );
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.74,
        child: _LyricsSheet(lyricKey: key, songName: song.name),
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
    return Column(
      children: [
        Slider(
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
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formatClock(Duration(milliseconds: currentMs.round())),
                style: Theme.of(context).textTheme.labelSmall,
              ),
              Text(
                formatClock(duration),
                style: Theme.of(context).textTheme.labelSmall,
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
            loading: () => const Center(child: CircularProgressIndicator()),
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
