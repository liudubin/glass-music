import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/glass_tab.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/api/api_providers.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../collection/collection_ref.dart';
import '../common/brand_icon.dart';
import '../common/platform_picker_sheet.dart';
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

/// 与 iOS 端一致的主页布局：顶部平台入口 + 头像；推荐（每日推荐 + 私人漫游 / 心动模式）、
/// 排行榜横滑封面卡、歌单广场双列网格。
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

  Future<void> _pickPlatform() async {
    final selected = await showPlatformPickerSheet(context, current: _platform);
    if (!mounted || selected == null || selected == _platform) return;
    setState(() {
      _platform = selected;
      _future = _load();
    });
  }

  Future<void> _showDailySongs(List<Song> songs) async {
    if (songs.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.78,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.dailyRecommend,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${songs.length} ${l10n.songs}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: context.glass.inkTertiary,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () {
                      unawaited(
                        ref.read(audioHandlerProvider).playQueue(songs),
                      );
                    },
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: Text(l10n.playAll),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
                itemCount: songs.length,
                itemBuilder: (context, index) {
                  final song = songs[index];
                  return SongTile(
                    song: song,
                    showSource: true,
                    onTap: () => ref
                        .read(audioHandlerProvider)
                        .playQueue(songs, startIndex: index),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startMix({
    required bool heartOnly,
    List<Song> extra = const [],
  }) async {
    final l10n = AppLocalizations.of(context);
    final library = ref.read(libraryProvider);
    final pool = <Song>[
      ...?library.favorites[_platform],
      if (!heartOnly)
        ...library.history.where((song) => song.source == _platform),
      ...extra,
    ];
    final unique = <String, Song>{
      for (final song in pool) song.identityKey: song,
    }.values.toList();
    if (unique.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.roamEmpty)));
      return;
    }
    unique.shuffle();
    await ref.read(audioHandlerProvider).playQueue(unique);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<DiscoverData>(
          future: _future,
          builder: (context, snapshot) {
            final header = _DiscoverHeader(
              platform: _platform,
              onPlatform: _pickPlatform,
              onProfile: () => context.go(GlassTab.profile.path),
            );
            if (snapshot.connectionState == ConnectionState.waiting) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  kGlassDockReserve + 28,
                ),
                children: [
                  header,
                  const SizedBox(height: 90),
                  Center(
                    child: CircularProgressIndicator(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              );
            }
            if (snapshot.hasError) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  kGlassDockReserve + 28,
                ),
                children: [
                  header,
                  const SizedBox(height: 42),
                  GlassNotice(
                    icon: Icons.cloud_off_rounded,
                    title: l10n.loadFailed,
                    message: snapshot.error.toString(),
                    action: FilledButton(
                      onPressed: _reload,
                      child: Text(l10n.retry),
                    ),
                  ),
                ],
              );
            }
            final data = snapshot.data;
            if (data == null) return const SizedBox.shrink();
            if (data.daily.isEmpty &&
                data.charts.isEmpty &&
                data.playlists.isEmpty) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  kGlassDockReserve + 28,
                ),
                children: [
                  header,
                  const SizedBox(height: 42),
                  GlassNotice(
                    icon: Icons.auto_awesome_rounded,
                    message: l10n.searchNotFound,
                  ),
                ],
              );
            }
            final children = <Widget>[header, const SizedBox(height: 22)];
            if (data.daily.isNotEmpty) {
              children.addAll([
                _SectionHeader(title: l10n.recommended),
                _DailyHeroCard(
                  songs: data.daily,
                  onTap: () => _showDailySongs(data.daily),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _HalfCard(
                        title: l10n.personalRoam,
                        subtitle: l10n.personalRoamSubtitle,
                        icon: Icons.graphic_eq_rounded,
                        colors: const [Color(0xFF293870), Color(0xFF6847A6)],
                        onTap: () => unawaited(
                          _startMix(heartOnly: false, extra: data.daily),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _HalfCard(
                        title: l10n.heartbeatMode,
                        subtitle: l10n.heartbeatModeSubtitle,
                        icon: Icons.favorite_rounded,
                        colors: const [Color(0xFFD62961), Color(0xFFFA6E59)],
                        onTap: () => unawaited(
                          _startMix(heartOnly: true, extra: data.daily),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ]);
            }
            if (data.charts.isNotEmpty) {
              children.addAll([
                _SectionHeader(title: l10n.charts),
                SizedBox(
                  height: 150,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: EdgeInsets.zero,
                    itemCount: data.charts.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) => _RankCard(
                      chart: data.charts[index],
                      index: index,
                      onTap: () => context.push(
                        '/collection',
                        extra: CollectionRef(
                          source: data.charts[index].source,
                          id: data.charts[index].id,
                          name: data.charts[index].name,
                          coverUrl: data.charts[index].coverUrl,
                          isChart: true,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ]);
            }
            if (data.playlists.isNotEmpty) {
              children.addAll([
                _SectionHeader(title: l10n.playlistSquare),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 16,
                    childAspectRatio: 0.75,
                  ),
                  itemCount: data.playlists.length,
                  itemBuilder: (context, index) =>
                      _PlaylistSquareCard(playlist: data.playlists[index]),
                ),
              ]);
            }
            children.add(const SizedBox(height: 8));
            return RefreshIndicator(
              color: theme.colorScheme.primary,
              backgroundColor: theme.colorScheme.surfaceContainerHigh,
              onRefresh: _reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  kGlassDockReserve + 28,
                ),
                children: children,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DiscoverHeader extends StatelessWidget {
  const _DiscoverHeader({
    required this.platform,
    required this.onPlatform,
    required this.onProfile,
  });

  final SongSource platform;
  final VoidCallback onPlatform;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: Row(
        children: [
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: onPlatform,
              child: GlassSurface(
                width: 42,
                height: 42,
                borderRadius: BorderRadius.circular(999),
                blurSigma: 18,
                boxShadow: const [],
                child: Center(child: BrandIcon(platform: platform, size: 27)),
              ),
            ),
          ),
          const Spacer(),
          GlassIconButton(
            tooltip: l10n.tabProfile,
            icon: Icons.person_rounded,
            onPressed: onProfile,
            size: 42,
            iconSize: 21,
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.8,
          color: tokens.ink,
        ),
      ),
    );
  }
}

class _DailyHeroCard extends StatelessWidget {
  const _DailyHeroCard({required this.songs, required this.onTap});

  final List<Song> songs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final now = DateTime.now();
    final day = now.day.toString().padLeft(2, '0');
    final coverUrl = songs.first.coverUrl;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          height: 136,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              colors: [Color(0xFFF25C47), Color(0xFFF5AE4D)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFF25C47).withValues(alpha: 0.28),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned(
                left: -46,
                bottom: -64,
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            day,
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontSize: 50,
                              height: 0.95,
                              fontWeight: FontWeight.w800,
                              color: Colors.white.withValues(alpha: 0.96),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.dailyRecommend,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.dailyMeta(songs.length),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.82),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(1.5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(19),
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFFF8A5B),
                            Color(0xFF9A7BFF),
                            Color(0xFF59D2FF),
                            Color(0xFFF7D46A),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 12,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: GlassCover(
                        url: coverUrl,
                        size: 93,
                        radius: 16,
                        iconSize: 34,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HalfCard extends StatelessWidget {
  const _HalfCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.colors,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          height: 116,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              colors: colors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned(
                right: -20,
                top: -22,
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      icon,
                      size: 16,
                      color: Colors.white.withValues(alpha: 0.92),
                    ),
                    const Spacer(),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RankCard extends StatelessWidget {
  const _RankCard({
    required this.chart,
    required this.index,
    required this.onTap,
  });

  final GlassTopList chart;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          width: 150,
          height: 150,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GlassCover(url: chart.coverUrl, size: 150, radius: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, 0.55, 1],
                      colors: [
                        Colors.black.withValues(alpha: 0),
                        Colors.black.withValues(alpha: 0.22),
                        Colors.black.withValues(alpha: 0.74),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 9,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      chart.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    if (chart.updateFrequency.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        chart.updateFrequency,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          color: Colors.white.withValues(alpha: 0.82),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                top: 6,
                left: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: index < 3
                        ? theme.colorScheme.primary
                        : Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${index + 1}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: index < 3
                          ? theme.colorScheme.onPrimary
                          : Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistSquareCard extends StatelessWidget {
  const _PlaylistSquareCard({required this.playlist});

  final Playlist playlist;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final theme = Theme.of(context);
    final subtitle = [
      if (playlist.trackCount > 0) '${playlist.trackCount} ${l10n.songs}',
      playlist.creatorName,
    ].where((text) => text.isNotEmpty).join(' · ');
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.push(
          '/collection',
          extra: CollectionRef(
            source: playlist.source,
            id: playlist.id,
            name: playlist.name,
            coverUrl: playlist.coverUrl,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (context, constraints) => GlassCover(
                  url: playlist.coverUrl,
                  size: constraints.maxWidth,
                  radius: 18,
                  iconSize: 44,
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              playlist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: tokens.ink,
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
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
