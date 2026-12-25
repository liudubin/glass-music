import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/navigation/glass_tab.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/api/api_providers.dart';
import '../../data/library/library_store.dart';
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

  Future<void> _playLoaded(Future<List<Song>> Function() loader) async {
    final l10n = AppLocalizations.of(context);
    try {
      final songs = await loader();
      if (!mounted || songs.isEmpty) return;
      await ref.read(audioHandlerProvider).playQueue(songs);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.loadFailed)));
    }
  }

  Future<void> _playPlaylist(Playlist playlist) async {
    await _playLoaded(() async {
      switch (playlist.source) {
        case SongSource.netease:
          return ref.read(netEaseApiProvider).playlistTracks(playlist.id);
        case SongSource.qq:
          return ref.read(qqMusicApiProvider).playlistSongs(playlist.id);
        case SongSource.kugou:
          return ref.read(kugouMusicApiProvider).playlistSongs(playlist.id);
        case SongSource.plugin:
          return const <Song>[];
      }
    });
  }

  Future<void> _playChart(GlassTopList chart) async {
    await _playLoaded(() async {
      switch (chart.source) {
        case SongSource.netease:
          return ref.read(netEaseApiProvider).playlistTracks(chart.id);
        case SongSource.qq:
          return ref.read(qqMusicApiProvider).topListSongs(chart.id);
        case SongSource.kugou:
          return ref.read(kugouMusicApiProvider).rankSongs(chart.id);
        case SongSource.plugin:
          return const <Song>[];
      }
    });
  }

  _HeroModel? _heroFor(DiscoverData data, AppLocalizations l10n) {
    if (data.daily.isNotEmpty) {
      final songs = data.daily;
      final caption = songs
          .map((song) => song.artists.isNotEmpty ? song.artists : song.album)
          .where((text) => text.isNotEmpty)
          .toSet()
          .take(3)
          .join(' · ');
      return _HeroModel(
        coverUrl: songs.first.coverUrl,
        eyebrow: l10n.dailyRecommend,
        title:
            '${l10n.dailyHeroTitle(songs.length)}\n${l10n.dailyHeroSubtitle}',
        caption: caption,
        song: songs.first,
        onPlayAll: () =>
            unawaited(ref.read(audioHandlerProvider).playQueue(songs)),
      );
    }
    if (data.playlists.isNotEmpty) {
      final playlist = data.playlists.first;
      final detail = [
        if (playlist.trackCount > 0) '${playlist.trackCount} ${l10n.songs}',
        playlist.creatorName,
      ].where((text) => text.isNotEmpty).join(' · ');
      return _HeroModel(
        coverUrl: playlist.coverUrl,
        eyebrow: l10n.recommendedPlaylists,
        title: playlist.name,
        caption: detail,
        onPlayAll: () => unawaited(_playPlaylist(playlist)),
      );
    }
    if (data.charts.isNotEmpty) {
      final chart = data.charts.first;
      return _HeroModel(
        coverUrl: chart.coverUrl,
        eyebrow: l10n.charts,
        title: chart.name,
        caption: chart.updateFrequency,
        onPlayAll: () => unawaited(_playChart(chart)),
      );
    }
    return null;
  }

  String _greeting(AppLocalizations l10n) {
    final hour = DateTime.now().hour;
    if (hour >= 18 || hour < 5) return l10n.homeGreetingEvening;
    if (hour >= 12) return l10n.homeGreetingAfternoon;
    return l10n.homeGreetingMorning;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 10, 6),
              child: _HomeHeader(
                greeting: _greeting(l10n),
                onRefresh: _reload,
                onProfile: () => context.go(GlassTab.profile.path),
              ),
            ),
            _PlatformPills(
              platform: _platform,
              onChanged: (platform) {
                if (_platform == platform) return;
                setState(() {
                  _platform = platform;
                  _future = _load();
                });
              },
            ),
            Expanded(
              child: FutureBuilder<DiscoverData>(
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
                    return _ErrorView(
                      message: snapshot.error.toString(),
                      onRetry: _reload,
                    );
                  }
                  final data = snapshot.data;
                  if (data == null) return const SizedBox.shrink();
                  final hero = _heroFor(data, l10n);
                  if (hero == null &&
                      data.charts.isEmpty &&
                      data.playlists.isEmpty) {
                    return _EmptyView(message: l10n.searchNotFound);
                  }
                  return RefreshIndicator(
                    color: theme.colorScheme.primary,
                    backgroundColor: theme.colorScheme.surfaceContainerHigh,
                    onRefresh: _reload,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        16,
                        6,
                        16,
                        kGlassDockReserve + 28,
                      ),
                      children: [
                        if (hero != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: _HeroCard(hero: hero),
                          ),
                        if (data.charts.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: _SectionTitle(title: l10n.charts),
                          ),
                          SizedBox(
                            height: 164,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              padding: EdgeInsets.zero,
                              itemCount: data.charts.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 12),
                              itemBuilder: (context, index) {
                                final chart = data.charts[index];
                                return _ChartShelfCard(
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
                          Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: _SectionTitle(
                              title: l10n.recommendedPlaylists,
                            ),
                          ),
                          SizedBox(
                            height: 164,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              padding: EdgeInsets.zero,
                              itemCount: data.playlists.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 12),
                              itemBuilder: (context, index) =>
                                  PlaylistCard(playlist: data.playlists[index]),
                            ),
                          ),
                        ],
                        if (data.charts.isEmpty && data.playlists.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 24),
                            child: _EmptyView(message: l10n.searchNotFound),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroModel {
  const _HeroModel({
    required this.coverUrl,
    required this.eyebrow,
    required this.title,
    required this.caption,
    required this.onPlayAll,
    this.song,
  });

  final String? coverUrl;
  final String eyebrow;
  final String title;
  final String caption;
  final VoidCallback onPlayAll;
  final Song? song;
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.greeting,
    required this.onRefresh,
    required this.onProfile,
  });

  final String greeting;
  final VoidCallback onRefresh;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final theme = Theme.of(context);
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Image.asset(
            'assets/icons/app_icon.png',
            width: 40,
            height: 40,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'GLASS MUSIC',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: tokens.inkTertiary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                greeting,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
            ],
          ),
        ),
        GlassIconButton(
          tooltip: AppLocalizations.of(context).refresh,
          icon: Icons.refresh_rounded,
          onPressed: onRefresh,
          size: 36,
          iconSize: 18,
        ),
        const SizedBox(width: 7),
        GlassIconButton(
          tooltip: AppLocalizations.of(context).tabProfile,
          icon: Icons.person_rounded,
          onPressed: onProfile,
          size: 36,
          iconSize: 18,
        ),
      ],
    );
  }
}

class _PlatformPills extends StatelessWidget {
  const _PlatformPills({required this.platform, required this.onChanged});

  final SongSource platform;
  final ValueChanged<SongSource> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final theme = Theme.of(context);
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final item in const [
            SongSource.netease,
            SongSource.qq,
            SongSource.kugou,
          ])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => onChanged(item),
                child: GlassSurface(
                  borderRadius: BorderRadius.circular(999),
                  blurSigma: 12,
                  fill: platform == item
                      ? theme.colorScheme.primary.withValues(alpha: 0.26)
                      : tokens.chipFill,
                  borderColor: platform == item
                      ? theme.colorScheme.primary.withValues(alpha: 0.55)
                      : tokens.chipBorder,
                  boxShadow: const [],
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (platform == item) ...[
                          Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: tokens.ink,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          l10n.platformName(item),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: platform == item
                                ? tokens.ink
                                : tokens.inkSecondary,
                            fontWeight: platform == item
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HeroCard extends ConsumerWidget {
  const _HeroCard({required this.hero});

  final _HeroModel hero;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final theme = Theme.of(context);
    final song = hero.song;
    final favorite = song == null
        ? false
        : ref.watch(
            libraryProvider.select(
              (library) => (library.favorites[song.source] ?? const <Song>[])
                  .any((item) => item.identityKey == song.identityKey),
            ),
          );
    return GlassSurface(
      borderRadius: BorderRadius.circular(28),
      blurSigma: 28,
      padding: const EdgeInsets.all(13),
      child: Row(
        children: [
          SizedBox(
            width: 118,
            height: 140,
            child: Transform.rotate(
              angle: -0.025,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GlassCover(
                    url: hero.coverUrl,
                    size: 140,
                    radius: 20,
                    iconSize: 42,
                  ),
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0x4DFFFFFF),
                            Colors.transparent,
                            Color(0x1FFFFFFF),
                          ],
                          stops: [0, 0.36, 1],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  hero.eyebrow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                    color: tokens.inkTertiary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hero.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    letterSpacing: -0.25,
                    color: tokens.ink,
                  ),
                ),
                if (hero.caption.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    hero.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: tokens.inkTertiary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
                const SizedBox(height: 11),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: hero.onPlayAll,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 16),
                      label: Text(l10n.playAll),
                    ),
                    if (song != null) ...[
                      const SizedBox(width: 7),
                      GlassIconButton(
                        tooltip: favorite ? l10n.unfavorite : l10n.favorite,
                        icon: favorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        foreground: favorite
                            ? theme.colorScheme.primary
                            : tokens.inkSecondary,
                        onPressed: () => ref
                            .read(libraryProvider.notifier)
                            .toggleFavorite(song),
                        size: 34,
                        iconSize: 16,
                        blurSigma: 0,
                      ),
                    ],
                  ],
                ),
              ],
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
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: tokens.ink,
        ),
      ),
    );
  }
}

class _ChartShelfCard extends StatelessWidget {
  const _ChartShelfCard({required this.chart, required this.onTap});

  final GlassTopList chart;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.glass;
    return SizedBox(
      width: 118,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GlassCover(url: chart.coverUrl, size: 118, radius: 18),
            const SizedBox(height: 7),
            Text(
              chart.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: tokens.ink,
              ),
            ),
            if (chart.updateFrequency.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                chart.updateFrequency,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 9.5,
                  color: tokens.inkTertiary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Center(
      child: GlassSurface(
        borderRadius: BorderRadius.circular(24),
        blurSigma: 0,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_awesome_rounded,
              size: 30,
              color: tokens.inkTertiary,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: tokens.inkSecondary),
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
    final tokens = context.glass;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: GlassSurface(
          borderRadius: BorderRadius.circular(26),
          blurSigma: 0,
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_rounded,
                size: 36,
                color: tokens.inkSecondary,
              ),
              const SizedBox(height: 10),
              Text(l10n.loadFailed, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tokens.inkSecondary,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(onPressed: onRetry, child: Text(l10n.retry)),
            ],
          ),
        ),
      ),
    );
  }
}
