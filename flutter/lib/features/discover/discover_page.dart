import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/glass_tab.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/accounts/account_repository.dart';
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

/// 与 iOS 主页（默认「Apple 简洁」外观）一致的布局：24pt 水平留白、顶部平台 Logo + 头像、
/// 平台分段胶囊、推荐（每日推荐主卡 + 私人漫游 / 心动模式）、排行榜横滑、推荐歌单。
class DiscoverPage extends ConsumerStatefulWidget {
  const DiscoverPage({super.key});

  @override
  ConsumerState<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends ConsumerState<DiscoverPage> {
  SongSource _platform = SongSource.netease;
  late Future<DiscoverData> _future;
  bool _playlistsExpanded = false;
  bool _mixLoading = false;

  static const _collapsedPlaylistCount = 6;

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
    final selected = await showPlatformPickerSheet(
      context,
      current: _platform,
      title: AppLocalizations.of(context).homePlatform,
    );
    if (!mounted || selected == null || selected == _platform) return;
    setState(() {
      _platform = selected;
      _playlistsExpanded = false;
      _future = _load();
    });
  }

  Future<void> _showDailySongs(List<Song> songs) async {
    if (songs.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    await showGlassSheet<void>(
      context,
      isScrollControlled: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.78,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.dailyRecommend,
                      style: GlassFont.of(
                        sheetContext,
                        19,
                        GlassFontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    l10n.songCount(songs.length),
                    style: GlassFont.of(
                      sheetContext,
                      12,
                      GlassFontWeight.regular,
                      color: sheetContext.glass.secondary,
                      letterSpacing: 0,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: sheetContext.glass.secondary,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: GlassButton(
                  title: l10n.playAll,
                  icon: Icons.play_arrow_rounded,
                  prominent: true,
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(ref.read(audioHandlerProvider).playQueue(songs));
                  },
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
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
      showGlassToast(context, l10n.roamEmpty);
      return;
    }
    setState(() => _mixLoading = true);
    unique.shuffle();
    try {
      await ref.read(audioHandlerProvider).playQueue(unique);
    } finally {
      if (mounted) setState(() => _mixLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final accounts =
        ref.watch(accountRepositoryProvider).asData?.value ??
        const <GlassAccount>[];
    final avatarUrl = accounts.isEmpty ? null : accounts.first.avatarUrl;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<DiscoverData>(
          future: _future,
          builder: (context, snapshot) {
            final header = _DiscoverHeader(
              platform: _platform,
              avatarUrl: avatarUrl,
              onPlatform: _pickPlatform,
              onProfile: () => context.go(GlassTab.profile.path),
            );
            Widget content;
            if (snapshot.connectionState == ConnectionState.waiting) {
              content = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  header,
                  const SizedBox(height: 34),
                  const GlassProviderPickerPlaceholder(),
                  const SizedBox(height: 90),
                  const Center(child: GlassLoadingState(label: '')),
                ],
              );
            } else if (snapshot.hasError) {
              content = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  header,
                  const SizedBox(height: 34),
                  _ProviderPicker(
                    platform: _platform,
                    onChanged: _pickPlatformBy,
                  ),
                  const SizedBox(height: 34),
                  GlassErrorState(
                    message: snapshot.error.toString(),
                    onRetry: _reload,
                  ),
                ],
              );
            } else {
              final data = snapshot.data;
              if (data == null) return const SizedBox.shrink();
              if (data.daily.isEmpty &&
                  data.charts.isEmpty &&
                  data.playlists.isEmpty) {
                content = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    header,
                    const SizedBox(height: 34),
                    _ProviderPicker(
                      platform: _platform,
                      onChanged: _pickPlatformBy,
                    ),
                    const SizedBox(height: 34),
                    const GlassEmptyState(
                      icon: Icons.queue_music_rounded,
                      text: '',
                    ),
                  ],
                );
              } else {
                content = _buildSections(l10n, data, header);
              }
            }
            return RefreshIndicator(
              color: tokens.accent,
              backgroundColor: tokens.card,
              onRefresh: _reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(
                  top: 36,
                  bottom: kGlassDockReserve,
                ),
                children: [content],
              ),
            );
          },
        ),
      ),
    );
  }

  void _pickPlatformBy(SongSource platform) {
    if (platform == _platform) return;
    setState(() {
      _platform = platform;
      _playlistsExpanded = false;
      _future = _load();
    });
  }

  Widget _buildSections(
    AppLocalizations l10n,
    DiscoverData data,
    Widget header,
  ) {
    final sections = <Widget>[];
    if (data.daily.isNotEmpty) {
      sections.add(_dailySection(l10n, data));
    }
    if (data.charts.isNotEmpty) {
      sections.add(_rankSection(l10n, data));
    }
    if (data.playlists.isNotEmpty) {
      sections.add(_playlistSection(l10n, data));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [header, const SizedBox(height: 34)],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: _ProviderPicker(
            platform: _platform,
            onChanged: _pickPlatformBy,
          ),
        ),
        for (final section in sections) ...[
          const SizedBox(height: 34),
          section,
        ],
      ],
    );
  }

  Widget _dailySection(AppLocalizations l10n, DiscoverData data) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassSectionHeader(title: l10n.recommended),
          const SizedBox(height: 12),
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
                  colors: const [Color(0xFF29386B), Color(0xFF6947A6)],
                  loading: _mixLoading,
                  onTap: () =>
                      unawaited(_startMix(heartOnly: false, extra: data.daily)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _HalfCard(
                  title: l10n.heartbeatMode,
                  subtitle: l10n.heartbeatModeSubtitle,
                  icon: Icons.favorite_rounded,
                  colors: const [Color(0xFFD62961), Color(0xFFFA6E59)],
                  loading: false,
                  onTap: () =>
                      unawaited(_startMix(heartOnly: true, extra: data.daily)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _rankSection(AppLocalizations l10n, DiscoverData data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: GlassSectionHeader(title: l10n.charts),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 148 + 10 + 18 + 16 + 16,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 24),
            itemCount: data.charts.length,
            separatorBuilder: (_, _) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              final chart = data.charts[index];
              return _RankCard(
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
    );
  }

  Widget _playlistSection(AppLocalizations l10n, DiscoverData data) {
    final visible = _playlistsExpanded
        ? data.playlists
        : data.playlists.take(_collapsedPlaylistCount).toList(growable: false);
    final title = switch (_platform) {
      SongSource.netease => l10n.recommendedPlaylists,
      SongSource.qq => l10n.qqHotPlaylists,
      _ => l10n.playlistSquare,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: GlassSectionHeader(title: title),
        ),
        const SizedBox(height: 12),
        if (!_playlistsExpanded)
          SizedBox(
            height: 166 + 8 + 20 * 2 + 6 + 18,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: visible.length,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (context, index) =>
                  _PlaylistRailCard(playlist: visible[index]),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.72,
              ),
              itemCount: visible.length,
              itemBuilder: (context, index) =>
                  _PlaylistGridCard(playlist: visible[index]),
            ),
          ),
        if (data.playlists.length > _collapsedPlaylistCount) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _ExpandButton(
              expanded: _playlistsExpanded,
              count: data.playlists.length,
              onTap: () =>
                  setState(() => _playlistsExpanded = !_playlistsExpanded),
            ),
          ),
        ],
      ],
    );
  }
}

class _ProviderPicker extends StatelessWidget {
  const _ProviderPicker({required this.platform, required this.onChanged});

  final SongSource platform;
  final ValueChanged<SongSource> onChanged;

  @override
  Widget build(BuildContext context) {
    return GlassProviderPicker(
      items: kGlassPlatforms,
      selected: platform,
      onChanged: onChanged,
    );
  }
}

/// 加载态下占位的分段胶囊（保持布局高度稳定）。
class GlassProviderPickerPlaceholder extends StatelessWidget {
  const GlassProviderPickerPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return GlassPane(
      borderRadius: BorderRadius.circular(999),
      blurSigma: 16,
      shadows: const [],
      padding: const EdgeInsets.all(4),
      child: const SizedBox(height: 36, child: SizedBox.expand()),
    );
  }
}

/// 顶部：38pt 平台 Logo（点击切换）+ 右侧 38pt 头像（点击进入「我的」）。
class _DiscoverHeader extends StatelessWidget {
  const _DiscoverHeader({
    required this.platform,
    required this.avatarUrl,
    required this.onPlatform,
    required this.onProfile,
  });

  final SongSource platform;
  final String? avatarUrl;
  final VoidCallback onPlatform;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        GlassPressable(
          scale: 0.92,
          onTap: onPlatform,
          semanticsLabel: l10n.homePlatform,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 0.8,
              ),
            ),
            child: ClipOval(child: BrandIcon(platform: platform, size: 38)),
          ),
        ),
        const Spacer(),
        GlassPressable(
          scale: 0.92,
          onTap: onProfile,
          semanticsLabel: l10n.tabProfile,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tokens.paneFillStrong,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 0.8,
              ),
            ),
            child: ClipOval(
              child: avatarUrl == null || avatarUrl!.isEmpty
                  ? Icon(
                      Icons.person_rounded,
                      size: 22,
                      color: tokens.secondary,
                    )
                  : CachedNetworkImage(
                      imageUrl: avatarUrl!,
                      width: 38,
                      height: 38,
                      fit: BoxFit.cover,
                      memCacheWidth: 114,
                      placeholder: (_, _) => Icon(
                        Icons.person_rounded,
                        size: 22,
                        color: tokens.secondary,
                      ),
                      errorWidget: (_, _, _) => Icon(
                        Icons.person_rounded,
                        size: 22,
                        color: tokens.secondary,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// iOS `dailyHeroCard`：136pt 高、圆角 22 的暖色渐变主卡，左侧 54pt 日期 + 标题 + 副标题，
/// 右侧第一首封面 96（圆角 16）。
class _DailyHeroCard extends StatelessWidget {
  const _DailyHeroCard({required this.songs, required this.onTap});

  final List<Song> songs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final day = DateTime.now().day.toString().padLeft(2, '0');
    final coverUrl = songs.first.coverUrl;
    return GlassPressable(
      scale: 0.97,
      onTap: onTap,
      child: Container(
        height: 136,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(GlassRadius.heroCard),
          gradient: const LinearGradient(
            colors: [Color(0xFFF25C47), Color(0xFFF5AE4D)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFF25C47).withValues(alpha: 0.28),
              blurRadius: 16,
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
              padding: const EdgeInsets.only(
                left: 18,
                top: 14,
                bottom: 14,
                right: 16,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          day,
                          style: GlassFont.of(
                            context,
                            54,
                            GlassFontWeight.bold,
                            color: Colors.white.withValues(alpha: 0.96),
                            letterSpacing: -1,
                            height: 1.0,
                            tabular: true,
                          ),
                        ),
                        Text(
                          l10n.dailyRecommend,
                          style: GlassFont.of(
                            context,
                            18,
                            GlassFontWeight.bold,
                            color: Colors.white,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.dailyMeta(songs.length),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GlassFont.of(
                            context,
                            11.5,
                            GlassFontWeight.semibold,
                            color: Colors.white.withValues(alpha: 0.82),
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  if (coverUrl != null && coverUrl.isNotEmpty)
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          GlassRadius.coverLarge,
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
                        size: 96,
                        radius: GlassRadius.coverLarge,
                      ),
                    )
                  else
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(
                          GlassRadius.coverLarge,
                        ),
                      ),
                      child: Icon(
                        Icons.calendar_month_rounded,
                        size: 34,
                        color: Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// iOS `recommendHalfCard`：116pt 高、圆角 18，图标 + 标题 + 副标题。
class _HalfCard extends StatelessWidget {
  const _HalfCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.colors,
    required this.loading,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Color> colors;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassPressable(
      scale: 0.96,
      onTap: onTap,
      child: Container(
        height: 116,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(GlassRadius.halfCard),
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
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        icon,
                        size: 15,
                        color: Colors.white.withValues(alpha: 0.92),
                        weight: 700,
                      ),
                      if (loading) ...[
                        const SizedBox(width: 6),
                        const GlassLoader(
                          size: GlassLoaderSize.mini,
                          color: Colors.white,
                        ),
                      ],
                    ],
                  ),
                  const Spacer(),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      16,
                      GlassFontWeight.bold,
                      color: Colors.white,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      11,
                      GlassFontWeight.semibold,
                      color: Colors.white.withValues(alpha: 0.78),
                      letterSpacing: 0,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// iOS `nativeRankCard`：148pt 封面（圆角 10 + 渐变 + 波形水印）+ 下方 15pt 粗体名称 + 12pt 更新频率。
class _RankCard extends StatelessWidget {
  const _RankCard({required this.chart, required this.onTap});

  final GlassTopList chart;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.96,
      onTap: onTap,
      child: SizedBox(
        width: 148,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 148,
              height: 148,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GlassCover(url: chart.coverUrl, size: 148, radius: 10),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x14000000), Color(0xAD000000)],
                      ),
                    ),
                  ),
                  Positioned(
                    right: 21,
                    top: 29,
                    child: const WaveformIcon(
                      size: 58,
                      color: Color(0x2EFFFFFF),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              chart.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GlassFont.of(
                context,
                15,
                GlassFontWeight.bold,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              chart.updateFrequency,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.medium,
                color: tokens.secondary,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 收起态歌单卡：166pt 封面（圆角 16）+ 15pt 粗体名称（2 行）+ 12pt 首数。
class _PlaylistRailCard extends StatelessWidget {
  const _PlaylistRailCard({required this.playlist});

  final Playlist playlist;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return GlassPressable(
      scale: 0.96,
      onTap: () => context.push(
        '/collection',
        extra: CollectionRef(
          source: playlist.source,
          id: playlist.id,
          name: playlist.name,
          coverUrl: playlist.coverUrl,
        ),
      ),
      child: SizedBox(
        width: 166,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GlassCover(
              url: playlist.coverUrl,
              size: 166,
              radius: GlassRadius.coverLarge,
            ),
            const SizedBox(height: 8),
            Text(
              playlist.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GlassFont.of(
                context,
                15,
                GlassFontWeight.bold,
                height: 1.25,
                letterSpacing: -0.2,
              ),
            ),
            if (playlist.trackCount > 0) ...[
              const SizedBox(height: 2),
              Text(
                l10n.songCount(playlist.trackCount),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GlassFont.of(
                  context,
                  12,
                  GlassFontWeight.medium,
                  color: tokens.secondary,
                  letterSpacing: 0,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 展开态歌单卡：2 列网格，浅色 4% 底、圆角 16、8pt 内边距，封面圆角 18 + 12pt 中等字重名称。
class _PlaylistGridCard extends StatelessWidget {
  const _PlaylistGridCard({required this.playlist});

  final Playlist playlist;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.96,
      onTap: () => context.push(
        '/collection',
        extra: CollectionRef(
          source: playlist.source,
          id: playlist.id,
          name: playlist.name,
          coverUrl: playlist.coverUrl,
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: tokens.label.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(16),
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
                  radius: GlassRadius.halfCard,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              playlist.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.medium,
                letterSpacing: 0,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 「展开全部（N）」/「收起歌单广场」胶囊按钮。
class _ExpandButton extends StatelessWidget {
  const _ExpandButton({
    required this.expanded,
    required this.count,
    required this.onTap,
  });

  final bool expanded;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.97,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: tokens.label.withValues(alpha: 0.045),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              expanded
                  ? AppLocalizations.of(context).collapsePlaylistSquare
                  : AppLocalizations.of(context).showAllPlaylists(count),
              style: GlassFont.of(
                context,
                13,
                GlassFontWeight.semibold,
                color: tokens.accent,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              size: 16,
              color: tokens.accent,
              weight: 700,
            ),
          ],
        ),
      ),
    );
  }
}
