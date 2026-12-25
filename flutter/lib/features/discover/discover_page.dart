import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../data/api/api_providers.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../collection/collection_ref.dart';
import '../common/song_tile.dart';

class DiscoverData {
  const DiscoverData({
    required this.charts,
    required this.playlists,
    required this.daily,
  });

  final List<GlassTopList> charts;
  final List<Playlist> playlists;
  final List<Song> daily;
}

class DiscoverPage extends ConsumerStatefulWidget {
  const DiscoverPage({super.key});

  @override
  ConsumerState<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends ConsumerState<DiscoverPage> {
  SongSource _platform = SongSource.netease;
  late Future<DiscoverData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<DiscoverData> _load() async {
    final charts = <GlassTopList>[];
    final playlists = <Playlist>[];
    final daily = <Song>[];
    Object? firstError;
    var succeeded = 0;

    Future<void> attempt(Future<void> Function() action) async {
      try {
        await action();
        succeeded += 1;
      } catch (error) {
        firstError ??= error;
      }
    }

    switch (_platform) {
      case SongSource.netease:
        final api = ref.read(netEaseApiProvider);
        await attempt(() async => charts.addAll(await api.topLists()));
        await attempt(() async {
          playlists.addAll(
            await api.recommendedPlaylists(loggedIn: api.isLoggedIn),
          );
        });
        await attempt(() async => daily.addAll(await api.dailyRecommend()));
      case SongSource.qq:
        final api = ref.read(qqMusicApiProvider);
        await attempt(() async => charts.addAll(await api.topLists()));
        await attempt(
          () async => playlists.addAll(await api.recommendPlaylists()),
        );
      case SongSource.kugou:
        final api = ref.read(kugouMusicApiProvider);
        await attempt(() async => charts.addAll(await api.topLists()));
        await attempt(
          () async => playlists.addAll(await api.recommendPlaylists()),
        );
      case SongSource.plugin:
        break;
    }

    if (succeeded == 0 && firstError != null) {
      throw firstError!;
    }
    return DiscoverData(charts: charts, playlists: playlists, daily: daily);
  }

  Future<void> _reload() async {
    final future = _load();
    setState(() => _future = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder shows the error.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tabDiscover),
        actions: [
          IconButton(
            tooltip: l10n.refresh,
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final platform in const [
                  SongSource.netease,
                  SongSource.qq,
                  SongSource.kugou,
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(l10n.platformName(platform)),
                      selected: _platform == platform,
                      onSelected: (_) {
                        if (_platform == platform) return;
                        setState(() {
                          _platform = platform;
                          _future = _load();
                        });
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<DiscoverData>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _ErrorView(
                    message: snapshot.error.toString(),
                    onRetry: _reload,
                  );
                }
                final data = snapshot.data;
                if (data == null) {
                  return const SizedBox.shrink();
                }
                return RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      if (data.daily.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                          child: _DailyCard(
                            songs: data.daily,
                            onPlayAll: () => ref
                                .read(audioHandlerProvider)
                                .playQueue(data.daily),
                          ),
                        ),
                      ],
                      if (data.charts.isNotEmpty) ...[
                        _SectionTitle(title: l10n.charts),
                        SizedBox(
                          height: 190,
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            scrollDirection: Axis.horizontal,
                            itemCount: data.charts.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, index) {
                              final chart = data.charts[index];
                              return _ChartCard(
                                chart: chart,
                                onTap: () => context.push(
                                  '/collection',
                                  extra: CollectionRef(
                                    source: chart.source,
                                    id: chart.id,
                                    name: chart.name,
                                    coverUrl: chart.coverUrl,
                                    isChart: true,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                      if (data.playlists.isNotEmpty) ...[
                        _SectionTitle(title: l10n.recommendedPlaylists),
                        SizedBox(
                          height: 190,
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            scrollDirection: Axis.horizontal,
                            itemCount: data.playlists.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, index) =>
                                PlaylistCard(playlist: data.playlists[index]),
                          ),
                        ),
                      ],
                      if (data.daily.isEmpty &&
                          data.charts.isEmpty &&
                          data.playlists.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(
                            child: Text(
                              l10n.searchNotFound,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _DailyCard extends StatelessWidget {
  const _DailyCard({required this.songs, required this.onPlayAll});

  final List<Song> songs;
  final VoidCallback onPlayAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final firstCover = songs.isNotEmpty ? songs.first.coverUrl : null;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: [
            theme.colorScheme.primary.withValues(alpha: 0.22),
            theme.colorScheme.surfaceContainerHighest,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          GlassCover(url: firstCover, size: 72, radius: 14),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.dailyRecommend,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${songs.length}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: onPlayAll,
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: Text(l10n.playAll),
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.chart, required this.onTap});

  final GlassTopList chart;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: SizedBox(
        width: 132,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GlassCover(url: chart.coverUrl, size: 132, radius: 14),
            const SizedBox(height: 7),
            Text(
              chart.name,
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

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(l10n.loadFailed, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(onPressed: onRetry, child: Text(l10n.retry)),
          ],
        ),
      ),
    );
  }
}
