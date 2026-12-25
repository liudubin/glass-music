import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../common/song_tile.dart';
import 'lyric_provider.dart';

LyricKey _lyricKeyFor(Song song) => (
  source: song.source,
  id: song.id,
  qqMid: song.qqMid,
  kugouHash: song.kugouHash,
  duration: song.duration,
);

/// iOS 版底栏迷你播放器：封面、歌名 / 当前歌词、上一首 / 播放暂停 / 下一首。
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = context.glass;
    final state = ref.watch(playerStateProvider).asData?.value;
    final song = state?.currentSong;
    if (state == null || song == null) return const SizedBox.shrink();
    final handler = ref.read(audioHandlerProvider);
    final lyricAsync = ref.watch(lyricProvider(_lyricKeyFor(song)));
    final position = ref.watch(playerPositionProvider).asData?.value;
    String secondary = song.artists;
    final lyric = lyricAsync.asData?.value;
    if (lyric != null) {
      final lines = LyricParser.parse(
        lyric.lrc,
        translationRaw: lyric.translationLrc,
      );
      if (lines.isNotEmpty) {
        final index =
            (LyricParser.lineIndex(
                      lines,
                      (position?.position.inMilliseconds ?? 0) / 1000.0,
                    ) ??
                    0)
                .clamp(0, lines.length - 1)
                .toInt();
        final line = lines[index].text.trim();
        if (line.isNotEmpty) secondary = line;
      }
    }
    if (secondary.isEmpty) secondary = l10n.nowPlaying;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassSurface(
        borderRadius: BorderRadius.circular(18),
        blurSigma: 26,
        padding: const EdgeInsets.fromLTRB(9, 5, 3, 5),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => context.push('/player'),
            child: Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.32,
                        ),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: GlassCover(
                    url: song.coverUrl,
                    size: 36,
                    radius: 8,
                    iconSize: 16,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              song.name.isEmpty ? '—' : song.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: tokens.ink,
                              ),
                            ),
                          ),
                          if (song.isVip) ...[
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFED4038),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                l10n.vip,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        secondary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: tokens.inkSecondary,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 32,
                  height: 36,
                  child: IconButton(
                    tooltip: l10n.previous,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => unawaited(handler.skipToPrevious()),
                    icon: Icon(
                      Icons.skip_previous_rounded,
                      size: 20,
                      color: tokens.ink,
                    ),
                  ),
                ),
                SizedBox(
                  width: 34,
                  height: 36,
                  child: IconButton(
                    tooltip: state.playing ? l10n.pause : l10n.play,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      if (state.playing) {
                        unawaited(handler.pause());
                      } else {
                        unawaited(handler.play());
                      }
                    },
                    icon: state.loading
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: tokens.ink,
                            ),
                          )
                        : Icon(
                            state.playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 24,
                            color: tokens.ink,
                          ),
                  ),
                ),
                SizedBox(
                  width: 34,
                  height: 36,
                  child: IconButton(
                    tooltip: l10n.next,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => unawaited(handler.skipToNext()),
                    icon: Icon(
                      Icons.skip_next_rounded,
                      size: 20,
                      color: tokens.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
