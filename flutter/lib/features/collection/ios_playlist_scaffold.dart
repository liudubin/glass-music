import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../common/song_tile.dart';

/// iOS 歌单页布局：完成 / 居中标题 / 更多，搜索框，播放全部 / 随机播放，卡片式歌曲行。
class IosPlaylistScaffold extends ConsumerStatefulWidget {
  const IosPlaylistScaffold({
    super.key,
    required this.title,
    required this.songs,
    this.coverUrl,
    this.onRefresh,
    this.onRemove,
  });

  final String title;
  final List<Song> songs;
  final String? coverUrl;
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
    final theme = Theme.of(context);
    final tokens = context.glass;
    final songs = _filtered;
    final cover =
        widget.coverUrl ??
        (widget.songs.isEmpty ? null : widget.songs.first.coverUrl);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          AmbientBackground(coverUrl: cover),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 2),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        child: Text(l10n.done),
                      ),
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (widget.onRefresh != null)
                        GlassIconButton(
                          tooltip: l10n.refresh,
                          icon: Icons.more_horiz_rounded,
                          onPressed: () => widget.onRefresh?.call(),
                          size: 36,
                          iconSize: 20,
                        )
                      else
                        const SizedBox(width: 36),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: GlassSurface(
                    borderRadius: BorderRadius.circular(18),
                    blurSigma: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    child: Row(
                      children: [
                        Icon(
                          Icons.search_rounded,
                          size: 20,
                          color: tokens.inkSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            onChanged: (value) =>
                                setState(() => _query = value),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 15,
                              color: tokens.ink,
                            ),
                            decoration: InputDecoration(
                              hintText: l10n.searchInPlaylist,
                              hintStyle: TextStyle(
                                color: tokens.inkSecondary,
                                fontSize: 15,
                              ),
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 13,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(
                    children: [
                      FilledButton.icon(
                        onPressed: _playAll,
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: Text(l10n.playAll),
                      ),
                      const SizedBox(width: 10),
                      GlassSurface(
                        borderRadius: BorderRadius.circular(999),
                        blurSigma: 0,
                        boxShadow: const [],
                        fill: tokens.panelFill,
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: _shuffle,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 15,
                                vertical: 10,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.shuffle_rounded,
                                    size: 17,
                                    color: tokens.ink,
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    l10n.modeShuffle,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: tokens.ink,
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
                ),
                Expanded(
                  child: songs.isEmpty
                      ? Center(
                          child: Text(
                            l10n.searchNotFound,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: tokens.inkSecondary,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          itemCount: songs.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final song = songs[index];
                            return GlassSurface(
                              borderRadius: BorderRadius.circular(18),
                              blurSigma: 0,
                              fill: tokens.panelFill,
                              padding: const EdgeInsets.symmetric(vertical: 2),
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
