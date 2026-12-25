import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    return Scaffold(
      appBar: AppBar(title: Text(widget.reference.name)),
      body: FutureBuilder<List<Song>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n.loadFailed, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text(
                      snapshot.error.toString(),
                      textAlign: TextAlign.center,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    FilledButton.tonal(
                      onPressed: _reload,
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
            );
          }
          final songs = snapshot.data ?? const <Song>[];
          if (songs.isEmpty) {
            return Center(
              child: Text(
                l10n.searchNotFound,
                style: theme.textTheme.bodyMedium,
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GlassCover(
                        url: widget.reference.coverUrl ?? songs.first.coverUrl,
                        size: 104,
                        radius: 16,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.reference.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${songs.length}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: () async {
                                if (mounted) {
                                  await ref
                                      .read(audioHandlerProvider)
                                      .playQueue(songs);
                                }
                              },
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 18,
                              ),
                              label: Text(l10n.playAll),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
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
          );
        },
      ),
    );
  }
}
