import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/glass_kit.dart';
import '../../data/api/api_providers.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import 'collection_ref.dart';
import 'ios_playlist_scaffold.dart';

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
    final title = widget.reference.name;
    return FutureBuilder<List<Song>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return GlassPageScaffold(
            title: title,
            loading: true,
            loadingLabel: l10n.loading,
            body: const SizedBox.shrink(),
          );
        }
        if (snapshot.hasError) {
          return GlassPageScaffold(
            title: title,
            actions: [
              GlassIconButton(
                tooltip: l10n.refresh,
                icon: Icons.refresh_rounded,
                iconSize: 16,
                liquid: true,
                onPressed: _reload,
              ),
            ],
            body: Center(
              child: GlassErrorState(
                message: snapshot.error.toString(),
                onRetry: _reload,
              ),
            ),
          );
        }
        final songs = snapshot.data ?? const <Song>[];
        if (songs.isEmpty) {
          return GlassPageScaffold(
            title: title,
            actions: [
              GlassIconButton(
                tooltip: l10n.refresh,
                icon: Icons.refresh_rounded,
                iconSize: 16,
                liquid: true,
                onPressed: _reload,
              ),
            ],
            body: Center(
              child: GlassEmptyState(
                icon: Icons.music_off_rounded,
                text: l10n.searchNotFound,
              ),
            ),
          );
        }
        return GlassPageScaffold(
          title: title,
          actions: [
            GlassIconButton(
              tooltip: l10n.refresh,
              icon: Icons.refresh_rounded,
              iconSize: 16,
              liquid: true,
              onPressed: _reload,
            ),
          ],
          body: IosPlaylistScaffold(
            title: title,
            songs: songs,
            coverUrl: widget.reference.coverUrl,
            onRefresh: _reload,
          ),
        );
      },
    );
  }
}
