import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../common/song_tile.dart';

/// iOS `PlaylistView` 布局：24pt 圆角头部卡（96pt 封面 + 18pt 粗体名称 + 创作者 / 首数、
/// 播放全部 / 随机播放玻璃按钮、圆角 14 搜索框），下方为玻璃歌曲行（左右 16 / 上下 4）。
class IosPlaylistScaffold extends ConsumerStatefulWidget {
  const IosPlaylistScaffold({
    super.key,
    required this.title,
    required this.songs,
    this.coverUrl,
    this.creatorName = '',
    this.onRefresh,
    this.onRemove,
  });

  final String title;
  final List<Song> songs;
  final String? coverUrl;
  final String creatorName;
  final Future<void> Function()? onRefresh;
  final ValueChanged<Song>? onRemove;

  @override
  ConsumerState<IosPlaylistScaffold> createState() =>
      _IosPlaylistScaffoldState();
}

class _IosPlaylistScaffoldState extends ConsumerState<IosPlaylistScaffold> {
  String _query = '';

  List<Song> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return widget.songs;
    return widget.songs
        .where((song) {
          return song.name.toLowerCase().contains(query) ||
              song.artists.toLowerCase().contains(query) ||
              song.album.toLowerCase().contains(query);
        })
        .toList(growable: false);
  }

  Future<void> _playAll() async {
    if (widget.songs.isEmpty) return;
    await ref.read(audioHandlerProvider).playQueue(widget.songs);
  }

  Future<void> _shuffle() async {
    if (widget.songs.isEmpty) return;
    final shuffled = [...widget.songs]..shuffle();
    await ref.read(audioHandlerProvider).playQueue(shuffled);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final songs = _filtered;
    final cover =
        widget.coverUrl ??
        (widget.songs.isEmpty ? null : widget.songs.first.coverUrl);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        GlassPane(
          borderRadius: BorderRadius.circular(GlassRadius.card),
          blurSigma: 14,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GlassCover(
                    url: cover,
                    size: 96,
                    radius: GlassRadius.coverLarge,
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GlassFont.of(
                            context,
                            18,
                            GlassFontWeight.bold,
                            height: 1.2,
                            letterSpacing: -0.3,
                          ),
                        ),
                        if (widget.creatorName.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            widget.creatorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GlassFont.of(
                              context,
                              12,
                              GlassFontWeight.regular,
                              color: tokens.secondary,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          l10n.songCount(widget.songs.length),
                          style: GlassFont.of(
                            context,
                            12,
                            GlassFontWeight.regular,
                            color: tokens.secondary,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: GlassButton(
                      title: l10n.playAll,
                      icon: Icons.play_arrow_rounded,
                      prominent: true,
                      onPressed: _playAll,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GlassButton(
                      title: l10n.modeShuffle,
                      icon: Icons.shuffle_rounded,
                      onPressed: _shuffle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: GlassPane(
                      borderRadius: BorderRadius.circular(14),
                      shadows: const [],
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.search_rounded,
                            size: 13,
                            color: tokens.secondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              onChanged: (value) =>
                                  setState(() => _query = value),
                              cursorColor: tokens.accent,
                              style: GlassFont.of(
                                context,
                                14,
                                GlassFontWeight.regular,
                                letterSpacing: 0,
                              ),
                              decoration: InputDecoration(
                                hintText: l10n.searchInPlaylist,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                                hintStyle: GlassFont.of(
                                  context,
                                  14,
                                  GlassFontWeight.regular,
                                  color: tokens.secondary,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                          ),
                          if (_query.isNotEmpty)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(() => _query = ''),
                              child: Icon(
                                Icons.cancel_rounded,
                                size: 13,
                                color: tokens.secondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (widget.onRefresh != null) ...[
                    const SizedBox(width: 10),
                    GlassIconButton(
                      tooltip: l10n.refresh,
                      icon: Icons.refresh_rounded,
                      iconSize: 16,
                      liquid: true,
                      foreground: tokens.accent,
                      onPressed: () => widget.onRefresh?.call(),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (songs.isEmpty)
          GlassEmptyState(
            icon: widget.songs.isEmpty
                ? Icons.queue_music_rounded
                : Icons.search_off_rounded,
            text: widget.songs.isEmpty
                ? l10n.searchNotFound
                : l10n.searchNotFound,
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: songs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 4),
            itemBuilder: (context, index) {
              final song = songs[index];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: SongTile(
                  song: song,
                  showSource: true,
                  onTap: () => ref
                      .read(audioHandlerProvider)
                      .playQueue(songs, startIndex: index),
                  onRemove: widget.onRemove == null
                      ? null
                      : () => widget.onRemove!(song),
                ),
              );
            },
          ),
      ],
    );
  }
}
