import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/glass_kit.dart';
import '../../data/library/library_store.dart';
import '../../l10n/gen/app_localizations.dart';
import '../collection/ios_playlist_scaffold.dart';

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
    if (playlist.songs.isEmpty) {
      return GlassPageScaffold(
        title: playlist.name,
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
    return IosPlaylistScaffold(
      title: playlist.name,
      songs: playlist.songs,
      onRemove: (song) => ref
          .read(libraryProvider.notifier)
          .removeFromPlaylist(playlistId, song),
    );
  }
}
