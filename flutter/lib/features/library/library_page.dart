import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../common/song_tile.dart';
import 'local_playlist_page.dart';

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _createPlaylist() async {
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
    if (name == null || name.trim().isEmpty) return;
    await ref.read(libraryProvider.notifier).createPlaylist(name);
  }

  Future<void> _renamePlaylist(LocalPlaylist playlist) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController(text: playlist.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.rename),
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
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    await ref.read(libraryProvider.notifier).renamePlaylist(playlist.id, name);
  }

  Future<void> _deletePlaylist(LocalPlaylist playlist) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.delete),
        content: Text(playlist.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(libraryProvider.notifier).deletePlaylist(playlist.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = context.glass;
    final library = ref.watch(libraryProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.libraryEyebrow,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                            color: tokens.inkTertiary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.tabLibrary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontSize: 29,
                            fontWeight: FontWeight.w700,
                            height: 1.08,
                            letterSpacing: -0.9,
                            color: tokens.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GlassIconButton(
                    tooltip: l10n.createPlaylist,
                    icon: Icons.add_rounded,
                    onPressed: _createPlaylist,
                    size: 38,
                    iconSize: 20,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: AnimatedBuilder(
                animation: _tabs,
                builder: (context, _) => GlassSegmentedControl(
                  labels: [l10n.localPlaylists, l10n.favorites, l10n.history],
                  selectedIndex: _tabs.index,
                  onChanged: _tabs.animateTo,
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _PlaylistsTab(
                    playlists: library.playlists,
                    onCreate: _createPlaylist,
                    onRename: _renamePlaylist,
                    onDelete: _deletePlaylist,
                  ),
                  _FavoritesTab(favorites: library.favorites),
                  _HistoryTab(history: library.history),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaylistsTab extends StatelessWidget {
  const _PlaylistsTab({
    required this.playlists,
    required this.onCreate,
    required this.onRename,
    required this.onDelete,
  });

  final List<LocalPlaylist> playlists;
  final VoidCallback onCreate;
  final ValueChanged<LocalPlaylist> onRename;
  final ValueChanged<LocalPlaylist> onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (playlists.isEmpty) {
      return _LibraryNotice(
        icon: Icons.queue_music_rounded,
        message: l10n.emptyPlaylists,
        action: FilledButton.icon(
          onPressed: onCreate,
          icon: const Icon(Icons.add_rounded, size: 17),
          label: Text(l10n.createPlaylist),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, kGlassDockReserve + 28),
      children: [
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 11,
            childAspectRatio: 1.04,
          ),
          itemCount: playlists.length,
          itemBuilder: (context, index) {
            final playlist = playlists[index];
            return _PlaylistGridCard(
              playlist: playlist,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LocalPlaylistPage(playlistId: playlist.id),
                ),
              ),
              onRename: () => onRename(playlist),
              onDelete: () => onDelete(playlist),
            );
          },
        ),
      ],
    );
  }
}

class _PlaylistGridCard extends StatelessWidget {
  const _PlaylistGridCard({
    required this.playlist,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  final LocalPlaylist playlist;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = context.glass;
    final primary = theme.colorScheme.primary;
    return GlassSurface(
      borderRadius: BorderRadius.circular(24),
      blurSigma: 0,
      padding: const EdgeInsets.all(10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            primary.withValues(alpha: 0.42),
                            tokens.glassTintStrong,
                            tokens.chipFill,
                          ],
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          Icons.queue_music_rounded,
                          size: 44,
                          color: tokens.ink.withValues(alpha: 0.72),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: PopupMenuButton<String>(
                        tooltip: '',
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHigh,
                        onSelected: (action) {
                          if (action == 'rename') onRename();
                          if (action == 'delete') onDelete();
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'rename',
                            child: Text(l10n.rename),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(l10n.delete),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                playlist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${playlist.songs.length} ${l10n.songs}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: tokens.inkTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FavoritesTab extends ConsumerWidget {
  const _FavoritesTab({required this.favorites});

  final Map<SongSource, List<Song>> favorites;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final songs = <Song>[
      for (final platform in const [
        SongSource.netease,
        SongSource.qq,
        SongSource.kugou,
      ])
        ...?favorites[platform],
    ];
    if (songs.isEmpty) {
      return _LibraryNotice(
        icon: Icons.favorite_border_rounded,
        message: l10n.emptyFavorites,
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, kGlassDockReserve + 28),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
          child: Text(
            l10n.favorites,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700, color: tokens.ink),
          ),
        ),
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
                  showSource: true,
                  onTap: () => ref
                      .read(audioHandlerProvider)
                      .playQueue(songs, startIndex: i),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab({required this.history});

  final List<Song> history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final theme = Theme.of(context);
    if (history.isEmpty) {
      return _LibraryNotice(
        icon: Icons.history_rounded,
        message: l10n.emptyHistory,
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, kGlassDockReserve + 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${history.length} ${l10n.songs}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
            ),
            TextButton(
              onPressed: () =>
                  ref.read(libraryProvider.notifier).clearHistory(),
              child: Text(l10n.clearAll),
            ),
          ],
        ),
        const SizedBox(height: 4),
        GlassSurface(
          borderRadius: BorderRadius.circular(24),
          blurSigma: 0,
          fill: tokens.panelFill,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < history.length; i++)
                SongTile(
                  song: history[i],
                  showSource: true,
                  onTap: () => ref
                      .read(audioHandlerProvider)
                      .playQueue(history, startIndex: i),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LibraryNotice extends StatelessWidget {
  const _LibraryNotice({
    required this.icon,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 30, 16, kGlassDockReserve + 28),
      children: [
        GlassSurface(
          borderRadius: BorderRadius.circular(24),
          blurSigma: 0,
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 34, color: tokens.inkTertiary),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: tokens.inkSecondary,
                  ),
                ),
                if (action != null) ...[const SizedBox(height: 14), action!],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
