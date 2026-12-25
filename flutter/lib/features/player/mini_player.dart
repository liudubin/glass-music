import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../common/song_tile.dart';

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
    final position = ref.watch(playerPositionProvider).asData?.value;
    var progress = 0.0;
    if (position != null && position.duration.inMilliseconds > 0) {
      progress =
          (position.position.inMilliseconds / position.duration.inMilliseconds)
              .clamp(0.0, 1.0);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassSurface(
        borderRadius: BorderRadius.circular(22),
        blurSigma: 28,
        padding: const EdgeInsets.fromLTRB(8, 7, 4, 7),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => context.push('/player'),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    GlassCover(url: song.coverUrl, size: 40, radius: 12),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            song.name.isEmpty ? '—' : song.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.ink,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            song.artists.isEmpty
                                ? l10n.nowPlaying
                                : song.artists,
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
                    _MiniWave(playing: state.playing),
                    const SizedBox(width: 4),
                    GlassIconButton(
                      tooltip: state.playing ? l10n.pause : l10n.play,
                      onPressed: () {
                        if (state.playing) {
                          unawaited(handler.pause());
                        } else {
                          unawaited(handler.play());
                        }
                      },
                      icon: state.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 34,
                      iconSize: 19,
                      blurSigma: 0,
                    ),
                    SizedBox(
                      width: 32,
                      height: 34,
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
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    height: 3,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(
                          color: tokens.glassBorder.withValues(alpha: 0.35),
                        ),
                        FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: progress,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  theme.colorScheme.primary.withValues(
                                    alpha: 0.85,
                                  ),
                                  theme.colorScheme.primary,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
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

class _MiniWave extends StatefulWidget {
  const _MiniWave({required this.playing});

  final bool playing;

  @override
  State<_MiniWave> createState() => _MiniWaveState();
}

class _MiniWaveState extends State<_MiniWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.playing) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _MiniWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.playing && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: 18,
      height: 18,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: Container(
                    width: 2,
                    height: widget.playing
                        ? 5 +
                              12 *
                                  (0.55 +
                                      0.45 *
                                          math
                                              .sin(
                                                (_controller.value *
                                                        math.pi *
                                                        2) +
                                                    i * 0.9,
                                              )
                                              .abs())
                        : [6.0, 12.0, 9.0, 14.0][i],
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
