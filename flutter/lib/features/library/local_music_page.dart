import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/library/local_music_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../common/song_tile.dart';

/// 本地音乐（导入到本机的音频文件）：播放全部 / 随机播放 / 单曲播放 / 移除。
class LocalMusicPage extends ConsumerStatefulWidget {
  const LocalMusicPage({super.key});

  @override
  ConsumerState<LocalMusicPage> createState() => _LocalMusicPageState();
}

class _LocalMusicPageState extends ConsumerState<LocalMusicPage> {
  bool _importing = false;

  Future<void> _import() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final count = await ref
          .read(localMusicProvider.notifier)
          .importFromPicker();
      if (!mounted) return;
      if (count > 0) {
        showGlassToast(
          context,
          AppLocalizations.of(context).importedSongs(count),
        );
      }
    } catch (_) {
      if (mounted) {
        showGlassToast(context, AppLocalizations.of(context).importFailed);
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _removeSong(Song song) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showGlassConfirm(
      context,
      title: l10n.removeSong,
      message: song.name,
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref.read(localMusicProvider.notifier).removeSong(song);
    if (!mounted) return;
    showGlassToast(context, l10n.removeSong);
  }

  void _playAll(List<Song> songs) {
    if (songs.isEmpty) return;
    unawaited(ref.read(audioHandlerProvider).playQueue(songs));
  }

  void _shuffle(List<Song> songs) {
    if (songs.isEmpty) return;
    final shuffled = [...songs]..shuffle();
    unawaited(ref.read(audioHandlerProvider).playQueue(shuffled));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final songsAsync = ref.watch(localMusicProvider);
    return GlassPageScaffold(
      title: l10n.localMusicImport,
      actions: [
        GlassIconButton(
          tooltip: l10n.importFromFile,
          icon: Icons.add_rounded,
          size: 34,
          iconSize: 19,
          foreground: tokens.accent,
          onPressed: _importing ? null : () => unawaited(_import()),
        ),
      ],
      body: songsAsync.when(
        loading: () => GlassLoadingState(label: l10n.loading),
        error: (error, _) => GlassErrorState(
          message: '$error',
          onRetry: () => ref.invalidate(localMusicProvider),
        ),
        data: (songs) => songs.isEmpty
            ? _EmptyLocalMusic(
                importing: _importing,
                onImport: () => unawaited(_import()),
              )
            : _LocalMusicList(
                songs: songs,
                importing: _importing,
                onImport: () => unawaited(_import()),
                onPlayAll: () => _playAll(songs),
                onShuffle: () => _shuffle(songs),
                onPlay: (index) => unawaited(
                  ref
                      .read(audioHandlerProvider)
                      .playQueue(songs, startIndex: index),
                ),
                onRemove: (song) => unawaited(_removeSong(song)),
              ),
      ),
    );
  }
}

class _EmptyLocalMusic extends StatelessWidget {
  const _EmptyLocalMusic({required this.importing, required this.onImport});

  final bool importing;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlassEmptyState(
              icon: Icons.library_music_rounded,
              text: l10n.noLocalMusic,
            ),
            const SizedBox(height: 6),
            Text(
              l10n.importMusicHint,
              textAlign: TextAlign.center,
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.regular,
                color: tokens.secondary,
                letterSpacing: 0,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            GlassButton(
              title: l10n.importFromFile,
              icon: Icons.library_add_rounded,
              prominent: true,
              busy: importing,
              onPressed: importing ? null : onImport,
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalMusicList extends StatelessWidget {
  const _LocalMusicList({
    required this.songs,
    required this.importing,
    required this.onImport,
    required this.onPlayAll,
    required this.onShuffle,
    required this.onPlay,
    required this.onRemove,
  });

  final List<Song> songs;
  final bool importing;
  final VoidCallback onImport;
  final VoidCallback onPlayAll;
  final VoidCallback onShuffle;
  final ValueChanged<int> onPlay;
  final ValueChanged<Song> onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.importedSongs(songs.length),
                  style: GlassFont.of(
                    context,
                    12,
                    GlassFontWeight.medium,
                    color: tokens.secondary,
                    letterSpacing: 0,
                  ),
                ),
              ),
              GlassButton(
                title: l10n.importFromFile,
                icon: Icons.library_add_rounded,
                busy: importing,
                onPressed: importing ? null : onImport,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Row(
            children: [
              GlassButton(
                title: l10n.playAll,
                icon: Icons.play_arrow_rounded,
                prominent: true,
                onPressed: onPlayAll,
              ),
              const SizedBox(width: 10),
              GlassButton(
                title: l10n.modeShuffle,
                icon: Icons.shuffle_rounded,
                onPressed: onShuffle,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 24),
            itemCount: songs.length,
            itemBuilder: (context, index) {
              final song = songs[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SongTile(
                  song: song,
                  showSource: true,
                  onTap: () => onPlay(index),
                  onRemove: () => onRemove(song),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
