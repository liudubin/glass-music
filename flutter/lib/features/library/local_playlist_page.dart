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
          child: GlassEmptyState(
            icon: Icons.queue_music_rounded,
            text: l10n.emptyPlaylists,
          ),
        ),
      );
    }
    return GlassPageScaffold(
      title: playlist.name,
      body: IosPlaylistScaffold(
        title: playlist.name,
        songs: playlist.songs,
        creatorName: l10n.localMusicLibrary,
        onRemove: (song) => ref
            .read(libraryProvider.notifier)
            .removeFromPlaylist(playlistId, song),
      ),
    );
  }
}
