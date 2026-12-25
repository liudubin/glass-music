import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/library/library_store.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../common/song_tile.dart';

class LocalPlaylistPage extends ConsumerWidget {
  const LocalPlaylistPage({super.key, required this.playlistId});

  final String playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = context.glass;
    final library = ref.watch(libraryProvider);
    LocalPlaylist? playlist;
    for (final item in library.playlists) {
      if (item.id == playlistId) {
        playlist = item;
        break;
      }
    }
    if (playlist == null) {
      return GlassPageScaffold(
        title: l10n.emptyPlaylists,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: GlassNotice(
              icon: Icons.queue_music_rounded,
              message: l10n.emptyPlaylists,
            ),
          ),
        ),
      );
    }
    final songs = playlist.songs;

    return GlassPageScaffold(
      title: playlist.name,
      body: songs.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: GlassNotice(
                  icon: Icons.queue_music_rounded,
                  message: l10n.emptyPlaylists,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                GlassSurface(
                  borderRadius: BorderRadius.circular(24),
                  blurSigma: 22,
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              l10n.myPlaylistsCount,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.4,
                                color: tokens.inkTertiary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              playlist.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                height: 1.24,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${songs.length} ${l10n.songs}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10.5,
                                color: tokens.inkTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () async {
                          await ref.read(audioHandlerProvider).playQueue(songs);
                        },
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 16),
                        label: Text(l10n.playAll),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GlassSurface(
                  borderRadius: BorderRadius.circular(24),
                  blurSigma: 0,
                  fill: tokens.panelFill,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0; i < songs.length; i++)
                        SongTile(
                          song: songs[i],
                          showIndex: true,
                          index: i,
                          showSource: true,
                          onTap: () => ref
                              .read(audioHandlerProvider)
                              .playQueue(songs, startIndex: i),
                          onRemove: () => ref
                              .read(libraryProvider.notifier)
                              .removeFromPlaylist(playlistId, songs[i]),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
