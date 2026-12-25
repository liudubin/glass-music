import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/utils/format.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../collection/collection_ref.dart';

class GlassCover extends StatelessWidget {
  const GlassCover({
    super.key,
    this.url,
    this.size = 48,
    this.radius = 10,
    this.iconSize,
  });

  final String? url;
  final double size;
  final double radius;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: size,
      height: size,
      color: colors.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.music_note_rounded,
        size: iconSize ?? size * 0.45,
        color: colors.onSurfaceVariant,
      ),
    );
    final target = (size * 3 * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url == null || url!.isEmpty
          ? placeholder
          : CachedNetworkImage(
              imageUrl: url!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              memCacheWidth: target,
              memCacheHeight: target,
              placeholder: (context, child) => placeholder,
              errorWidget: (context, child, error) => placeholder,
            ),
    );
  }
}

class SongTile extends ConsumerWidget {
  const SongTile({
    super.key,
    required this.song,
    this.onTap,
    this.showIndex,
    this.index,
    this.showSource = false,
    this.dense = false,
    this.onRemove,
  });

  final Song song;
  final VoidCallback? onTap;
  final bool? showIndex;
  final int? index;
  final bool showSource;
  final bool dense;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final favorite = ref.watch(
      libraryProvider.select(
        (state) => (state.favorites[song.source] ?? const <Song>[]).any(
          (item) => item.identityKey == song.identityKey,
        ),
      ),
    );
    final subtitle = showSource && song.artists.isNotEmpty
        ? '${l10n.platformName(song.source)} · ${song.artists}'
        : [
            song.artists,
            song.album,
          ].where((text) => text.isNotEmpty).join(' · ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: dense ? 6 : 7),
        child: Row(
          children: [
            if (showIndex == true)
              SizedBox(
                width: 26,
                child: Text(
                  '${(index ?? 0) + 1}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            GlassCover(url: song.coverUrl, size: 48),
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
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (song.isVip) ...[
                        const SizedBox(width: 6),
                        _VipBadge(label: l10n.vip),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle.isEmpty ? '—' : subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (song.duration > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  formatSongDuration(song.duration),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: favorite ? l10n.unfavorite : l10n.favorite,
              onPressed: () =>
                  ref.read(libraryProvider.notifier).toggleFavorite(song),
              icon: Icon(
                favorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                size: 20,
                color: favorite
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            PopupMenuButton<String>(
              tooltip: '',
              padding: EdgeInsets.zero,
              iconSize: 20,
              onSelected: (action) async {
                final handler = ref.read(audioHandlerProvider);
                switch (action) {
                  case 'next':
                    await handler.enqueue([song], next: true);
                  case 'queue':
                    await handler.enqueue([song]);
                  case 'playlist':
                    if (context.mounted) {
                      await showAddToPlaylistSheet(context, ref, song);
                    }
                  case 'remove':
                    onRemove?.call();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(value: 'next', child: Text(l10n.playNext)),
                PopupMenuItem(value: 'queue', child: Text(l10n.addToQueue)),
                PopupMenuItem(
                  value: 'playlist',
                  child: Text(l10n.addToPlaylist),
                ),
                if (onRemove != null)
                  PopupMenuItem(value: 'remove', child: Text(l10n.delete)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VipBadge extends StatelessWidget {
  const _VipBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

Future<void> showAddToPlaylistSheet(
  BuildContext context,
  WidgetRef ref,
  Song song,
) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => Consumer(
      builder: (context, innerRef, _) {
        final l10n = AppLocalizations.of(context);
        final playlists = innerRef.watch(
          libraryProvider.select((state) => state.playlists),
        );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.addToPlaylist,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (playlists.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      l10n.emptyPlaylists,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  )
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final playlist in playlists)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.queue_music_rounded),
                            title: Text(playlist.name),
                            subtitle: Text('${playlist.songs.length}'),
                            onTap: () async {
                              await innerRef
                                  .read(libraryProvider.notifier)
                                  .addToPlaylist(playlist.id, song);
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(l10n.addedToPlaylist)),
                                );
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
                FilledButton.tonalIcon(
                  onPressed: () async {
                    final created = await _createLocalPlaylist(
                      context,
                      innerRef,
                    );
                    if (created != null) {
                      await innerRef
                          .read(libraryProvider.notifier)
                          .addToPlaylist(created.id, song);
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.addedToPlaylist)),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l10n.createPlaylist),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Future<LocalPlaylist?> _createLocalPlaylist(
  BuildContext context,
  WidgetRef ref,
) async {
  final l10n = AppLocalizations.of(context);
  final controller = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.createPlaylist),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(hintText: l10n.playlistName),
        onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(controller.text),
          child: Text(l10n.create),
        ),
      ],
    ),
  );
  if (name == null || name.trim().isEmpty) return null;
  return ref.read(libraryProvider.notifier).createPlaylist(name);
}

class PlaylistCard extends StatelessWidget {
  const PlaylistCard({super.key, required this.playlist, this.onTap});

  final Playlist playlist;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap:
          onTap ??
          () => context.push(
            '/collection',
            extra: CollectionRef(
              source: playlist.source,
              id: playlist.id,
              name: playlist.name,
              coverUrl: playlist.coverUrl,
            ),
          ),
      child: SizedBox(
        width: 132,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GlassCover(url: playlist.coverUrl, size: 132, radius: 14),
            const SizedBox(height: 7),
            Text(
              playlist.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PlaylistListTile extends StatelessWidget {
  const PlaylistListTile({super.key, required this.playlist, this.onTap});

  final Playlist playlist;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: GlassCover(url: playlist.coverUrl, size: 52),
      title: Text(
        playlist.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        [
          if (playlist.trackCount > 0) '${playlist.trackCount}',
          playlist.creatorName,
        ].where((text) => text.isNotEmpty).join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap:
          onTap ??
          () => context.push(
            '/collection',
            extra: CollectionRef(
              source: playlist.source,
              id: playlist.id,
              name: playlist.name,
              coverUrl: playlist.coverUrl,
            ),
          ),
    );
  }
}
