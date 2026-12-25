import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    final library = ref.watch(libraryProvider);
    LocalPlaylist? playlist;
    for (final item in library.playlists) {
      if (item.id == playlistId) {
        playlist = item;
        break;
      }
    }
    if (playlist == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l10n.emptyPlaylists)),
      );
    }
    final songs = playlist.songs;

    return Scaffold(
      appBar: AppBar(title: Text(playlist.name)),
      body: songs.isEmpty
          ? Center(child: Text(l10n.emptyPlaylists))
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${songs.length} ${l10n.songs}',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () async {
                          await ref.read(audioHandlerProvider).playQueue(songs);
                        },
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: Text(l10n.playAll),
                      ),
                    ],
                  ),
                ),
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
    );
  }
}
