import 'dart:async';
import 'dart:ui' as ui;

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

/// iOS `MiniPlayerView`（dock）：封面 36（圆角 7 + 强调色光晕）、歌名 12 半粗、
/// 歌词行 10、上一首 13 / 播放 16 / 下一首 13，容器圆角 18。
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key, this.onOpen});

  /// 自定义打开播放页（默认 push `/player`）。
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final state = ref.watch(playerStateProvider).asData?.value;
    final song = state?.currentSong;
    if (state == null || song == null) return const SizedBox.shrink();
    final handler = ref.read(audioHandlerProvider);
    final lyricAsync = ref.watch(lyricProvider(_lyricKeyFor(song)));
    final position = ref.watch(playerPositionProvider).asData?.value;
    var secondary = song.artists;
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
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: GlassPressable(
        onTap: onOpen ?? () => context.push('/player'),
        semanticsLabel: l10n.nowPlaying,
        child: GlassPane(
          borderRadius: BorderRadius.circular(18),
          blurSigma: 20,
          sheen: true,
          fill: tokens.paneFill,
          strokeGradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: 0.45),
              Colors.white.withValues(alpha: 0.08),
            ],
          ),
          strokeWidth: 0.8,
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
          padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
          child: Row(
            children: [
              // 封面 36 + 42pt 强调色光晕
              SizedBox(
                width: 42,
                height: 42,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tokens.highlight.withValues(alpha: 0.32),
                        ),
                      ),
                    ),
                    GlassCover(
                      url: song.coverUrl,
                      size: 36,
                      radius: 7,
                      iconSize: 16,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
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
                            style: GlassFont.of(
                              context,
                              12,
                              GlassFontWeight.semibold,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                        if (song.isVip) ...[
                          const SizedBox(width: 5),
                          const VipBadge(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Text(
                        secondary,
                        key: ValueKey(secondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GlassFont.of(
                          context,
                          10,
                          GlassFontWeight.regular,
                          color: tokens.secondary,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _MiniControl(
                tooltip: l10n.previous,
                onTap: () => unawaited(handler.skipToPrevious()),
                child: SkipFillIcon(
                  forward: false,
                  size: 13,
                  color: tokens.label,
                ),
              ),
              _MiniControl(
                tooltip: state.playing ? l10n.pause : l10n.play,
                onTap: () {
                  if (state.playing) {
                    unawaited(handler.pause());
                  } else {
                    unawaited(handler.play());
                  }
                },
                child: state.loading
                    ? GlassLoader(
                        size: GlassLoaderSize.mini,
                        color: tokens.label,
                      )
                    : PlayPauseMorphIcon(
                        isPlaying: state.playing,
                        color: tokens.label,
                        size: 16,
                      ),
              ),
              _MiniControl(
                tooltip: l10n.next,
                onTap: () => unawaited(handler.skipToNext()),
                child: SkipFillIcon(
                  forward: true,
                  size: 13,
                  color: tokens.label,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniControl extends StatelessWidget {
  const _MiniControl({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GlassPressable(
        semanticsLabel: tooltip,
        onTap: onTap,
        child: SizedBox(width: 32, height: 32, child: Center(child: child)),
      ),
    );
  }
}
