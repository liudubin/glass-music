import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../common/platform_picker_sheet.dart';
import '../common/song_tile.dart';
import 'local_playlist_page.dart';

/// 与 iOS 端一致的「音乐库」：大标题 + 平台切换、我的歌单、最近播放、本地音乐库。
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  SongSource _platform = SongSource.netease;

  Future<void> _pickPlatform() async {
    final selected = await showPlatformPickerSheet(context, current: _platform);
    if (!mounted || selected == null || selected == _platform) return;
    setState(() => _platform = selected);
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

  Future<void> _showHistorySheet() async {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.74,
        child: Consumer(
          builder: (context, innerRef, _) {
            final history = innerRef.watch(libraryProvider).history;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.history,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (history.isNotEmpty)
                        TextButton(
                          onPressed: () => innerRef
                              .read(libraryProvider.notifier)
                              .clearHistory(),
                          child: Text(l10n.clearAll),
                        ),
                      IconButton(
                        tooltip: l10n.close,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: history.isEmpty
                      ? Center(child: Text(l10n.emptyHistory))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
                          itemCount: history.length,
                          itemBuilder: (context, index) {
                            final song = history[index];
                            return SongTile(
                              song: song,
                              showSource: true,
                              onTap: () => innerRef
                                  .read(audioHandlerProvider)
                                  .playQueue(history, startIndex: index),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = context.glass;
    final library = ref.watch(libraryProvider);
    final favorites = library.favorites[_platform] ?? const <Song>[];
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, kGlassDockReserve + 28),
          children: [
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _pickPlatform,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            l10n.tabLibrary,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.9,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 24,
                            color: tokens.inkTertiary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${l10n.platformName(_platform)} · ${l10n.localMusicLibrary}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            _SectionHeader(
              title: l10n.localPlaylists,
              action: TextButton(
                onPressed: _createPlaylist,
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(l10n.create),
              ),
            ),
            if (library.playlists.isEmpty)
              _EmptySection(
                icon: Icons.queue_music_rounded,
                message: l10n.emptyPlaylists,
              )
            else
              GlassSurface(
                borderRadius: BorderRadius.circular(24),
                blurSigma: 0,
                fill: tokens.panelFill,
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  children: [
                    for (final playlist in library.playlists)
                      _PlaylistRow(
                        playlist: playlist,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                LocalPlaylistPage(playlistId: playlist.id),
                          ),
                        ),
                        onRename: () => _renamePlaylist(playlist),
                        onDelete: () => _deletePlaylist(playlist),
                      ),
                    _NewPlaylistRow(onTap: _createPlaylist),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            _SectionHeader(
              title: l10n.recentlyPlayed,
              action: TextButton(
                onPressed: _showHistorySheet,
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(l10n.viewAll),
              ),
            ),
            if (library.history.isEmpty)
              _EmptySection(
                icon: Icons.history_rounded,
                message: l10n.emptyHistory,
              )
            else
              GlassSurface(
                borderRadius: BorderRadius.circular(24),
                blurSigma: 0,
                fill: tokens.panelFill,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < library.history.length && i < 5; i++)
                      SongTile(
                        song: library.history[i],
                        showSource: true,
                        onTap: () => ref
                            .read(audioHandlerProvider)
                            .playQueue(library.history, startIndex: i),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            _SectionHeader(title: l10n.localMusicLibrary),
            if (favorites.isEmpty)
              _EmptySection(
                icon: Icons.favorite_border_rounded,
                message: l10n.emptyFavorites,
              )
            else
              GlassSurface(
                borderRadius: BorderRadius.circular(24),
                blurSigma: 0,
                fill: tokens.panelFill,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < favorites.length; i++)
                      SongTile(
                        song: favorites[i],
                        showSource: true,
                        onTap: () => ref
                            .read(audioHandlerProvider)
                            .playQueue(favorites, startIndex: i),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class _EmptySection extends StatelessWidget {
  const _EmptySection({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 26),
      child: Column(
        children: [
          Icon(icon, size: 42, color: tokens.ink.withValues(alpha: 0.45)),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(fontSize: 14, color: tokens.inkSecondary),
          ),
        ],
      ),
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      theme.colorScheme.primary.withValues(alpha: 0.42),
                      tokens.glassTintStrong,
                      tokens.chipFill,
                    ],
                  ),
                ),
                child: Icon(
                  Icons.queue_music_rounded,
                  size: 27,
                  color: tokens.ink.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${playlist.songs.length} ${l10n.songs}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 12,
                        color: tokens.inkTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: tokens.inkTertiary,
              ),
              PopupMenuButton<String>(
                tooltip: '',
                padding: EdgeInsets.zero,
                iconSize: 18,
                iconColor: tokens.inkTertiary,
                onSelected: (action) {
                  if (action == 'rename') onRename();
                  if (action == 'delete') onDelete();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'rename', child: Text(l10n.rename)),
                  PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewPlaylistRow extends StatelessWidget {
  const _NewPlaylistRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: tokens.inkTertiary.withValues(alpha: 0.6),
                  ),
                ),
                child: Icon(
                  Icons.add_rounded,
                  size: 22,
                  color: tokens.inkSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                l10n.createPlaylist,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: tokens.inkSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
