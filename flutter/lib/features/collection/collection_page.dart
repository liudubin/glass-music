import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/api/api_providers.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../common/song_tile.dart';
import 'collection_ref.dart';

class CollectionPage extends ConsumerStatefulWidget {
  const CollectionPage({super.key, required this.reference});

  final CollectionRef reference;

  @override
  ConsumerState<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends ConsumerState<CollectionPage> {
  late Future<List<Song>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Song>> _load() {
    final target = widget.reference;
    switch (target.source) {
      case SongSource.netease:
        return ref.read(netEaseApiProvider).playlistTracks(target.id);
      case SongSource.qq:
        final api = ref.read(qqMusicApiProvider);
        return target.isChart
            ? api.topListSongs(target.id)
            : api.playlistSongs(target.id);
      case SongSource.kugou:
        final api = ref.read(kugouMusicApiProvider);
        return target.isChart
            ? api.rankSongs(target.id)
            : api.playlistSongs(target.id);
      case SongSource.plugin:
        return Future.value(const []);
    }
  }

  Future<void> _reload() async {
    final future = _load();
    setState(() => _future = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder renders the error.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = context.glass;
    return GlassPageScaffold(
      title: widget.reference.name,
      coverUrl: widget.reference.coverUrl,
      actions: [
        GlassIconButton(
          tooltip: l10n.refresh,
          icon: Icons.refresh_rounded,
          size: 36,
          iconSize: 18,
          onPressed: _reload,
        ),
      ],
      body: FutureBuilder<List<Song>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: CircularProgressIndicator(
                color: theme.colorScheme.primary,
              ),
            );
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: GlassNotice(
                  icon: Icons.cloud_off_rounded,
                  title: l10n.loadFailed,
                  message: snapshot.error.toString(),
                  action: FilledButton(
                    onPressed: _reload,
                    child: Text(l10n.retry),
                  ),
                ),
              ),
            );
          }
          final songs = snapshot.data ?? const <Song>[];
          if (songs.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: GlassNotice(
                  icon: Icons.music_off_rounded,
                  message: l10n.searchNotFound,
                ),
              ),
            );
          }
          final coverUrl = widget.reference.coverUrl ?? songs.first.coverUrl;
          return RefreshIndicator(
            color: theme.colorScheme.primary,
            backgroundColor: theme.colorScheme.surfaceContainerHigh,
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                GlassSurface(
                  borderRadius: BorderRadius.circular(28),
                  blurSigma: 24,
                  padding: const EdgeInsets.all(13),
                  child: Row(
                    children: [
                      GlassCover(
                        url: coverUrl,
                        size: 104,
                        radius: 20,
                        iconSize: 38,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.reference.isChart
                                  ? l10n.charts
                                  : l10n.playlists,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.4,
                                color: tokens.inkTertiary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              widget.reference.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                height: 1.24,
                                letterSpacing: -0.3,
                                color: tokens.ink,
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
                            const SizedBox(height: 11),
                            FilledButton.icon(
                              onPressed: () async {
                                if (mounted) {
                                  await ref
                                      .read(audioHandlerProvider)
                                      .playQueue(songs);
                                }
                              },
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                                textStyle: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 16,
                              ),
                              label: Text(l10n.playAll),
                            ),
                          ],
                        ),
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
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
