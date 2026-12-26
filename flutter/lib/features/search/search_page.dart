import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/api/api_providers.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../../services/plugin/musicfree_runtime.dart';
import '../../services/plugin/plugin_manager.dart';
import '../../services/plugin/plugin_providers.dart';
import '../collection/collection_ref.dart';
import '../common/brand_icon.dart';
import '../common/platform_picker_sheet.dart';
import '../artist/artist_home_sheet.dart';
import '../common/song_tile.dart';
import '../media/album_detail_sheet.dart';
import '../media/glass_sheet_widgets.dart';

/// iOS `SearchView`：32pt 粗体标题 + 平台胶囊、50pt 玻璃搜索框（放大镜 + 输入 + 搜索胶囊键）、
/// 搜索历史胶囊、热搜榜玻璃卡（两栏）、热门歌单两列网格；结果页为分类分段 + 玻璃歌曲行。
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  static const _pageSize = 30;

  final TextEditingController _controller = TextEditingController();
  SongSource _platform = SongSource.netease;

  /// 结果分类：0 歌曲 / 1 歌手 / 2 专辑（iOS `SearchResultType`）。
  int _resultTab = 0;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasSearched = false;
  Object? _error;
  List<Song> _songs = const [];
  List<ArtistBrief> _artists = const [];
  List<AlbumBrief> _albums = const [];
  List<String> _hot = const [];
  List<Playlist> _hotPlaylists = const [];
  bool _hasMoreSongs = false;

  /// 第三方 MusicFree 插件搜索结果（按插件分组，追加在平台结果之后；iOS `pluginResults`）。
  List<MusicFreeSearchResult> _pluginResults = const [];
  bool _pluginSearching = false;
  int _searchGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadHot());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadHot() async {
    List<String> hot = const [];
    List<Playlist> hotPlaylists = const [];
    try {
      switch (_platform) {
        case SongSource.netease:
          hot = await ref.read(netEaseApiProvider).hotSearch();
        case SongSource.qq:
          hot = await ref.read(qqMusicApiProvider).hotKeys();
        case SongSource.kugou:
          hot = await ref.read(kugouMusicApiProvider).hotWords();
        case SongSource.plugin:
          hot = const [];
      }
    } catch (_) {
      hot = const [];
    }
    try {
      switch (_platform) {
        case SongSource.netease:
          hotPlaylists = await ref
              .read(netEaseApiProvider)
              .recommendedPlaylists(loggedIn: false, limit: 6);
        case SongSource.qq:
          hotPlaylists = await ref
              .read(qqMusicApiProvider)
              .recommendPlaylists(limit: 6);
        case SongSource.kugou:
          hotPlaylists = await ref
              .read(kugouMusicApiProvider)
              .recommendPlaylists(limit: 6);
        case SongSource.plugin:
          hotPlaylists = const [];
      }
    } catch (_) {
      hotPlaylists = const [];
    }
    if (!mounted) return;
    setState(() {
      _hot = hot;
      _hotPlaylists = hotPlaylists.take(6).toList(growable: false);
    });
  }

  Future<void> _pickPlatform() async {
    final selected = await showPlatformPickerSheet(context, current: _platform);
    if (!mounted || selected == null || selected == _platform) return;
    _searchGeneration++;
    setState(() {
      _platform = selected;
      _hot = const [];
      _hotPlaylists = const [];
      _songs = const [];
      _artists = const [];
      _albums = const [];
      _pluginResults = const [];
      _pluginSearching = false;
      _hasSearched = false;
      _error = null;
    });
    unawaited(_loadHot());
  }

  Future<List<Song>> _searchPage(String keyword, int offset) {
    switch (_platform) {
      case SongSource.netease:
        return ref
            .read(netEaseApiProvider)
            .searchSongs(keyword, limit: _pageSize, offset: offset);
      case SongSource.qq:
        return ref
            .read(qqMusicApiProvider)
            .searchSongs(keyword, limit: _pageSize, offset: offset);
      case SongSource.kugou:
        return ref
            .read(kugouMusicApiProvider)
            .searchSongs(keyword, limit: _pageSize, offset: offset);
      case SongSource.plugin:
        return Future<List<Song>>.value(const <Song>[]);
    }
  }

  Future<List<ArtistBrief>> _searchArtistList(String keyword) {
    switch (_platform) {
      case SongSource.netease:
        return ref.read(netEaseApiProvider).searchArtists(keyword);
      case SongSource.qq:
        return ref.read(qqMusicApiProvider).searchArtists(keyword);
      case SongSource.kugou:
        return ref.read(kugouMusicApiProvider).searchArtists(keyword);
      case SongSource.plugin:
        return Future<List<ArtistBrief>>.value(const <ArtistBrief>[]);
    }
  }

  Future<List<AlbumBrief>> _searchAlbumList(String keyword) {
    switch (_platform) {
      case SongSource.netease:
        return ref.read(netEaseApiProvider).searchAlbums(keyword);
      case SongSource.qq:
        return ref.read(qqMusicApiProvider).searchAlbums(keyword);
      case SongSource.kugou:
        return ref.read(kugouMusicApiProvider).searchAlbums(keyword);
      case SongSource.plugin:
        return Future<List<AlbumBrief>>.value(const <AlbumBrief>[]);
    }
  }

  Future<void> _search({String? keyword}) async {
    final query = (keyword ?? _controller.text).trim();
    if (query.isEmpty) return;
    _controller.text = query;
    _controller.selection = TextSelection.collapsed(offset: query.length);
    unawaited(ref.read(searchHistoryProvider.notifier).record(query));
    FocusManager.instance.primaryFocus?.unfocus();
    final generation = ++_searchGeneration;
    setState(() {
      _loading = true;
      _error = null;
      _hasSearched = true;
      _songs = const [];
      _artists = const [];
      _albums = const [];
      _hasMoreSongs = false;
      _pluginResults = const [];
      _pluginSearching = _resultTab == 0 && _thirdPartySearchAllowed;
    });
    // 第三方插件与平台并行搜索（iOS `startSearch`：仅歌曲类型、插件 Task 与平台 Task 同时发起）
    if (_resultTab == 0 && _thirdPartySearchAllowed) {
      unawaited(_searchPlugins(query, generation));
    }
    try {
      switch (_resultTab) {
        case 1:
          final artists = await _searchArtistList(query);
          if (!mounted || generation != _searchGeneration) return;
          setState(() {
            _artists = artists;
            _loading = false;
          });
        case 2:
          final albums = await _searchAlbumList(query);
          if (!mounted || generation != _searchGeneration) return;
          setState(() {
            _albums = albums;
            _loading = false;
          });
        default:
          final songs = await _searchPage(query, 0);
          if (!mounted || generation != _searchGeneration) return;
          setState(() {
            _songs = songs;
            _hasMoreSongs = songs.length >= _pageSize;
            _loading = false;
          });
      }
    } catch (error) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  /// 切换分类：清空该分类旧结果并立即按新分类重新搜索（iOS `typeTabs` 行为）。
  void _switchResultTab(int index) {
    if (index == _resultTab) return;
    setState(() {
      _resultTab = index;
      _error = null;
      if (index == 1) _artists = const [];
      if (index == 2) _albums = const [];
    });
    final query = _controller.text.trim();
    if (query.isNotEmpty && _hasSearched) unawaited(_search());
  }

  /// 是否并行搜索第三方音源：有已启用的 MusicFree 插件且音源模式允许第三方
  /// （iOS 搜索始终调用 `MusicFreePluginManager.search`，内部按已启用插件过滤；
  /// 这里额外遵守「仅官方」模式，避免与播放行为不一致）。
  bool get _thirdPartySearchAllowed {
    final pluginState = ref.read(pluginManagerProvider).asData?.value;
    if (pluginState == null || !pluginState.hasEnabledSources) return false;
    if (pluginState.sourceMode == PlaybackSourceMode.official) return false;
    return pluginState.enabledMusicFreePlugins.isNotEmpty;
  }

  Future<void> _searchPlugins(String query, int generation) async {
    List<MusicFreeSearchResult> results;
    try {
      results = await ref
          .read(pluginManagerProvider.notifier)
          .searchAll(query, page: 1);
    } catch (_) {
      results = const [];
    }
    if (!mounted || generation != _searchGeneration) return;
    setState(() {
      _pluginResults = results;
      _pluginSearching = false;
    });
  }

  Future<void> _loadMoreSongs() async {
    if (_loadingMore || !_hasMoreSongs) return;
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final songs = await _searchPage(query, _songs.length);
      if (!mounted) return;
      final seen = _songs.map((song) => song.identityKey).toSet();
      final newSongs = songs
          .where((song) => seen.add(song.identityKey))
          .toList(growable: false);
      setState(() {
        _songs = [..._songs, ...newSongs];
        _hasMoreSongs = songs.length >= _pageSize && newSongs.isNotEmpty;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final history = ref.watch(searchHistoryProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(platform: _platform, onPick: _pickPlatform),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: _SearchField(
                controller: _controller,
                searching: _loading,
                onSubmitted: (_) => _search(),
                onChanged: (value) => setState(() {}),
                onClear: () {
                  _controller.clear();
                  _searchGeneration++;
                  setState(() {
                    _hasSearched = false;
                    _songs = const [];
                    _artists = const [];
                    _albums = const [];
                    _pluginResults = const [];
                    _pluginSearching = false;
                    _error = null;
                  });
                },
              ),
            ),
            Expanded(
              child: _hasSearched
                  ? _buildResults(context, l10n)
                  : _buildHot(context, l10n, history),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResults(BuildContext context, AppLocalizations l10n) {
    final tokens = context.glass;
    // 第三方插件结果只在「歌曲」分段展示（iOS 仅歌曲类型并行搜索插件）
    final pluginResults = _resultTab == 0
        ? _pluginResults
        : const <MusicFreeSearchResult>[];
    final pluginSongs = pluginResults.expand((result) => result.songs).length;
    final Widget content;
    switch (_resultTab) {
      case 1:
        content = _buildArtistResults(context, l10n, tokens);
      case 2:
        content = _buildAlbumResults(context, l10n, tokens);
      default:
        if ((_loading || _pluginSearching) &&
            _songs.isEmpty &&
            pluginSongs == 0) {
          content = const Center(child: GlassLoadingState(label: ''));
        } else if (_error != null && _songs.isEmpty && pluginSongs == 0) {
          content = _errorList();
        } else {
          content = _buildSongResults(
            context,
            l10n,
            tokens,
            _songs,
            pluginResults,
            _hasSearched && !_thirdPartySearchAllowed,
          );
        }
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: GlassSegmentedControl(
            labels: [l10n.songs, l10n.artists, l10n.albums],
            selectedIndex: _resultTab,
            onChanged: _switchResultTab,
          ),
        ),
        Expanded(child: content),
      ],
    );
  }

  Widget _errorList() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, kGlassDockReserve),
      children: [
        GlassErrorState(message: _error.toString(), onRetry: () => _search()),
      ],
    );
  }

  /// 歌手分段（iOS `artistResultsArea`）：找到 N 位 · 平台 + 46pt 圆头像行，点按打开歌手主页。
  Widget _buildArtistResults(
    BuildContext context,
    AppLocalizations l10n,
    GlassThemeColors tokens,
  ) {
    if (_loading) return const Center(child: GlassLoadingState(label: ''));
    if (_error != null) return _errorList();
    if (_artists.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, kGlassDockReserve),
        children: [
          GlassEmptyState(
            icon: Icons.person_rounded,
            text: l10n.noArtistResults(l10n.platformName(_platform)),
          ),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, kGlassDockReserve),
      itemCount: _artists.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
            child: Text(
              l10n.foundArtists(_artists.length, l10n.platformName(_platform)),
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.regular,
                color: tokens.secondary,
                letterSpacing: 0,
              ),
            ),
          );
        }
        final artist = _artists[index - 1];
        return _ArtistResultRow(
          artist: artist,
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            unawaited(
              showArtistHomeSheet(
                context,
                artistName: artist.name,
                source: artist.source,
                artistId: artist.id,
              ),
            );
          },
        );
      },
    );
  }

  /// 专辑分段（iOS `albumResultsArea`）：找到 N 张 · 平台 + 46pt 封面行，点按打开专辑详情。
  Widget _buildAlbumResults(
    BuildContext context,
    AppLocalizations l10n,
    GlassThemeColors tokens,
  ) {
    if (_loading) return const Center(child: GlassLoadingState(label: ''));
    if (_error != null) return _errorList();
    if (_albums.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, kGlassDockReserve),
        children: [
          GlassEmptyState(
            icon: Icons.collections_rounded,
            text: l10n.noAlbumResults(l10n.platformName(_platform)),
          ),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, kGlassDockReserve),
      itemCount: _albums.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
            child: Text(
              l10n.foundAlbums(_albums.length, l10n.platformName(_platform)),
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.regular,
                color: tokens.secondary,
                letterSpacing: 0,
              ),
            ),
          );
        }
        final album = _albums[index - 1];
        return _AlbumResultRow(
          album: album,
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            unawaited(showAlbumDetailSheet(context, album: album));
          },
        );
      },
    );
  }

  /// 歌曲分段：平台结果（找到 N 首 · 播放全部 + 行）→ 第三方插件分组（`plugin.name · N 首` +
  /// 播放全部 + 行；失败时 `plugin.name：error`）→ 无插件可用时的 `thirdPartyNoSources` 提示
  /// → 加载更多。
  Widget _buildSongResults(
    BuildContext context,
    AppLocalizations l10n,
    GlassThemeColors tokens,
    List<Song> songs,
    List<MusicFreeSearchResult> pluginResults,
    bool noThirdParty,
  ) {
    final pluginGroups = pluginResults
        .where((result) => result.songs.isNotEmpty || result.error != null)
        .toList();
    final pluginSongs = pluginResults.expand((result) => result.songs).length;
    if (songs.isEmpty && pluginSongs == 0 && pluginGroups.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, kGlassDockReserve),
        children: [
          GlassEmptyState(
            icon: Icons.music_note_rounded,
            text: l10n.searchNotFound,
          ),
          if (noThirdParty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.thirdPartyNoSources,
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
            ),
        ],
      );
    }
    // 列表项：[平台头(0)] + 平台歌曲 + 插件分组(头 + 歌曲 / 错误) + [加载更多] + [插件加载中]
    final officialHeader = songs.isNotEmpty ? 1 : 0;
    final officialCount = officialHeader + songs.length;
    final pluginGroupsCount = pluginGroups.length;
    final trailerCount = (_hasMoreSongs ? 1 : 0) + (_pluginSearching ? 1 : 0);
    final itemCount = officialCount + pluginGroupsCount + trailerCount;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, kGlassDockReserve),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index == 0 && officialHeader == 1) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
            child: _ResultsHeader(
              label: l10n.foundSongs(songs.length, _platform.shortName(l10n)),
              onPlayAll: () =>
                  unawaited(ref.read(audioHandlerProvider).playQueue(songs)),
            ),
          );
        }
        if (index < officialCount) {
          final songIndex = index - officialHeader;
          final song = songs[songIndex];
          return SongTile(
            song: song,
            showSource: true,
            onTap: () => ref
                .read(audioHandlerProvider)
                .playQueue(songs, startIndex: songIndex),
          );
        }
        final groupIndex = index - officialCount;
        if (groupIndex < pluginGroupsCount) {
          return _PluginResultGroup(
            result: pluginGroups[groupIndex],
            l10n: l10n,
            tokens: tokens,
          );
        }
        final trailerIndex = groupIndex - pluginGroupsCount;
        if (_hasMoreSongs && trailerIndex == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Center(
              child: _loadingMore
                  ? const GlassLoader(size: GlassLoaderSize.compact)
                  : GlassButton(
                      title: l10n.loadMore,
                      onPressed: _loadMoreSongs,
                    ),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const GlassLoader(size: GlassLoaderSize.compact),
                const SizedBox(height: 8),
                Text(
                  l10n.searchThirdParty,
                  style: GlassFont.of(
                    context,
                    11,
                    GlassFontWeight.regular,
                    color: tokens.secondary,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHot(
    BuildContext context,
    AppLocalizations l10n,
    List<String> history,
  ) {
    final width = MediaQuery.sizeOf(context).width;
    final side = ((width.clamp(0, 860) - 40 - 12) / 2).clamp(120.0, 400.0);
    final empty = _hot.isEmpty && history.isEmpty && _hotPlaylists.isEmpty;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, kGlassDockReserve),
      children: [
        if (history.isNotEmpty) ...[
          _HotHeader(
            title: l10n.searchHistory,
            trailing: l10n.clearAll,
            trailingIcon: Icons.delete_outline_rounded,
            onTrailingTap: () {
              ref.read(searchHistoryProvider.notifier).clear();
              showGlassToast(context, l10n.searchHistoryCleared);
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in history)
                _HistoryChip(
                  word: item,
                  onTap: () => _search(keyword: item),
                  onRemove: () =>
                      ref.read(searchHistoryProvider.notifier).remove(item),
                ),
            ],
          ),
          const SizedBox(height: 18),
        ],
        if (_hot.isNotEmpty) ...[
          _HotHeader(
            title: l10n.hotSearchBoard,
            trailing: _platform.shortName(l10n),
          ),
          const SizedBox(height: 4),
          GlassPane(
            borderRadius: BorderRadius.circular(20),
            shadows: const [],
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _hotColumn(
                    l10n,
                    _hot.take((_hot.length + 1) ~/ 2).toList(),
                    0,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _hotColumn(
                    l10n,
                    _hot.skip((_hot.length + 1) ~/ 2).toList(),
                    (_hot.length + 1) ~/ 2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (_hotPlaylists.isNotEmpty) ...[
          _HotHeader(
            title: l10n.hotPlaylists,
            trailing: l10n.listCount(_hotPlaylists.length),
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 14,
              mainAxisExtent: side + 64,
            ),
            itemCount: _hotPlaylists.length,
            itemBuilder: (context, index) =>
                _HotPlaylistCard(playlist: _hotPlaylists[index], side: side),
          ),
        ],
        if (_hot.isEmpty && _hotPlaylists.isEmpty && history.isNotEmpty) ...[
          const SizedBox(height: 12),
          Center(child: GlassLoader(size: GlassLoaderSize.compact)),
        ],
        if (empty) ...[
          const SizedBox(height: 36),
          GlassEmptyState(
            icon: Icons.explore_rounded,
            text: l10n.searchPlaceholder,
          ),
        ],
        const SizedBox(height: 40),
      ],
    );
  }

  Widget _hotColumn(AppLocalizations l10n, List<String> words, int offset) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < words.length; i++)
          _HotRow(
            index: offset + i,
            word: words[i],
            onTap: () => _search(keyword: words[i]),
          ),
      ],
    );
  }
}

/// 结果分组头：左侧 12pt 注释色说明（可带 11pt 拼图图标）+ 右侧「播放全部」玻璃胶囊。
/// 歌手结果行（iOS `artistResultsArea` 行）：46pt 圆头像 + 15pt 名称 + 12pt「查看歌手主页」+ 箭头。
class _ArtistResultRow extends StatelessWidget {
  const _ArtistResultRow({required this.artist, required this.onTap});

  final ArtistBrief artist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassPressable(
        scale: 0.98,
        onTap: onTap,
        child: GlassPane(
          borderRadius: BorderRadius.circular(GlassRadius.card),
          shadows: const [],
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              GlassAvatar(url: artist.avatarUrl, size: 46, iconSize: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      artist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(context, 15, GlassFontWeight.medium),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      l10n.viewArtist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(
                        context,
                        12,
                        GlassFontWeight.regular,
                        color: tokens.secondary,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: tokens.secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 专辑结果行（iOS `albumResultsArea` 行）：46pt 封面 + 15pt 名称 + 12pt 歌手 + 箭头。
class _AlbumResultRow extends StatelessWidget {
  const _AlbumResultRow({required this.album, required this.onTap});

  final AlbumBrief album;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassPressable(
        scale: 0.98,
        onTap: onTap,
        child: GlassPane(
          borderRadius: BorderRadius.circular(GlassRadius.card),
          shadows: const [],
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              GlassCover(
                url: album.coverUrl,
                size: 46,
                radius: GlassRadius.cover,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      album.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(context, 15, GlassFontWeight.medium),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      album.artistName.isEmpty
                          ? l10n.unknownArtist
                          : album.artistName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(
                        context,
                        12,
                        GlassFontWeight.regular,
                        color: tokens.secondary,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: tokens.secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultsHeader extends StatelessWidget {
  const _ResultsHeader({
    required this.label,
    required this.onPlayAll,
    this.icon,
    this.topPadding = 4,
  });

  final String label;
  final VoidCallback onPlayAll;
  final IconData? icon;

  /// iOS 插件分组头上留 14（`padding(.top, 14)`），平台头为 4。
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(6, topPadding, 6, 8),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: tokens.accent, weight: 700),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GlassFont.of(
                context,
                12,
                icon == null
                    ? GlassFontWeight.regular
                    : GlassFontWeight.semibold,
                color: tokens.secondary,
                letterSpacing: 0,
              ),
            ),
          ),
          GlassPressable(
            scale: 0.96,
            onTap: onPlayAll,
            child: GlassPane(
              borderRadius: BorderRadius.circular(999),
              shadows: const [],
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.play_arrow_rounded,
                    size: 12,
                    color: tokens.accent,
                    weight: 700,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    l10n.playAll,
                    style: GlassFont.of(
                      context,
                      12,
                      GlassFontWeight.semibold,
                      color: tokens.accent,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 第三方 MusicFree 插件结果分组（iOS `pluginResultsSections`）：
/// 有结果 → `plugin.name · N 首` 头 + 播放全部 + 歌曲行；失败 → `plugin.name：error` 11pt 注释。
class _PluginResultGroup extends ConsumerWidget {
  const _PluginResultGroup({
    required this.result,
    required this.l10n,
    required this.tokens,
  });

  final MusicFreeSearchResult result;
  final AppLocalizations l10n;
  final GlassThemeColors tokens;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = result.songs;
    if (songs.isEmpty) {
      final error = result.error;
      if (error == null || error.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
        child: Text(
          '${result.plugin.name}：$error',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: GlassFont.of(
            context,
            11,
            GlassFontWeight.regular,
            color: tokens.secondary,
            letterSpacing: 0,
          ),
        ),
      );
    }
    // 插件歌曲走同一 audioHandler（解析器自动把 SongSource.plugin 路由到 PluginManager）
    void play(int startIndex) => unawaited(
      ref.read(audioHandlerProvider).playQueue(songs, startIndex: startIndex),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ResultsHeader(
          icon: Icons.extension_rounded,
          topPadding: 14,
          label: '${result.plugin.name} · ${l10n.songCount(songs.length)}',
          onPlayAll: () => play(0),
        ),
        for (var i = 0; i < songs.length; i++)
          SongTile(song: songs[i], showSource: false, onTap: () => play(i)),
      ],
    );
  }
}

/// 顶部标题：32pt 粗体强调色「搜索」+ 右侧平台胶囊（22pt 圆形 Logo + 13pt 半粗名称 + 10pt 下箭头）。
class _Header extends StatelessWidget {
  const _Header({required this.platform, required this.onPick});

  final SongSource platform;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
      child: Row(
        children: [
          Text(
            l10n.search,
            style: GlassFont.of(
              context,
              32,
              GlassFontWeight.bold,
              color: tokens.accent,
              letterSpacing: -0.6,
            ),
          ),
          const Spacer(),
          GlassPressable(
            scale: 0.94,
            onTap: onPick,
            semanticsLabel: l10n.choosePlatform,
            child: GlassPane(
              borderRadius: BorderRadius.circular(999),
              blurSigma: 12,
              stroke: Colors.white.withValues(alpha: 0.14),
              strokeWidth: 0.8,
              shadows: const [],
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BrandIcon(platform: platform, size: 22),
                  const SizedBox(width: 6),
                  Text(
                    platform.shortName(l10n),
                    style: GlassFont.of(
                      context,
                      13,
                      GlassFontWeight.semibold,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 14,
                    color: tokens.secondary,
                    weight: 700,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// iOS `searchField`：圆角 18 玻璃框（左右 15 / 上下 6），32pt 输入，右侧 54×30 搜索胶囊键。
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.searching,
    required this.onSubmitted,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool searching;
  final ValueChanged<String> onSubmitted;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    final hasText = controller.text.trim().isNotEmpty;
    return GlassPane(
      borderRadius: BorderRadius.circular(18),
      blurSigma: 16,
      shadows: [
        BoxShadow(
          color: tokens.shadow,
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ],
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: 17,
            color: tokens.secondary,
            weight: 500,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 32,
              child: TextField(
                controller: controller,
                textInputAction: TextInputAction.search,
                onSubmitted: onSubmitted,
                onChanged: onChanged,
                cursorColor: tokens.accent,
                cursorHeight: 16,
                cursorWidth: 2,
                style: GlassFont.of(
                  context,
                  15,
                  GlassFontWeight.medium,
                  letterSpacing: 0,
                ),
                decoration: InputDecoration(
                  hintText: l10n.searchHint,
                  hintStyle: GlassFont.of(
                    context,
                    15,
                    GlassFontWeight.regular,
                    color: tokens.secondary,
                    letterSpacing: 0,
                  ),
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 20,
            height: 22,
            child: searching
                ? const Center(child: GlassLoader(size: GlassLoaderSize.mini))
                : hasText
                ? GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onClear,
                    child: Icon(
                      Icons.cancel_rounded,
                      size: 15,
                      color: tokens.secondary.withValues(alpha: 0.85),
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 4),
          GlassPressable(
            scale: 0.9,
            onTap: () => onSubmitted(controller.text),
            semanticsLabel: l10n.search,
            child: GlassPane(
              width: 54,
              height: 30,
              borderRadius: BorderRadius.circular(999),
              blurSigma: 10,
              shadows: const [],
              child: Center(
                child: Text(
                  l10n.search,
                  style: GlassFont.of(
                    context,
                    13,
                    GlassFontWeight.semibold,
                    color: tokens.accent,
                    letterSpacing: 0,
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

class _HotHeader extends StatelessWidget {
  const _HotHeader({
    required this.title,
    this.trailing,
    this.trailingIcon,
    this.onTrailingTap,
  });

  final String title;
  final String? trailing;
  final IconData? trailingIcon;
  final VoidCallback? onTrailingTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Text(
            title,
            style: GlassFont.of(
              context,
              16,
              GlassFontWeight.bold,
              letterSpacing: -0.2,
            ),
          ),
          const Spacer(),
          if (trailing != null)
            GlassPressable(
              scale: 0.96,
              onTap: onTrailingTap,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (trailingIcon != null) ...[
                    Icon(trailingIcon, size: 12, color: tokens.secondary),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    trailing!,
                    style: GlassFont.of(
                      context,
                      trailingIcon == null ? 11 : 12,
                      GlassFontWeight.medium,
                      color: tokens.secondary,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 历史搜索胶囊：时钟 10 + 13pt 中等字重，12/7 内边距；右侧 16pt 圆形叉号。
class _HistoryChip extends StatelessWidget {
  const _HistoryChip({
    required this.word,
    required this.onTap,
    required this.onRemove,
  });

  final String word;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GlassPressable(
          scale: 0.96,
          onTap: onTap,
          child: GlassPane(
            borderRadius: BorderRadius.circular(999),
            blurSigma: 10,
            shadows: const [],
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 11,
                  color: tokens.label,
                  weight: 500,
                ),
                const SizedBox(width: 4),
                Text(
                  word,
                  style: GlassFont.of(
                    context,
                    13,
                    GlassFontWeight.medium,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        GlassPressable(
          scale: 0.9,
          onTap: onRemove,
          child: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tokens.paneFillStrong,
            ),
            child: Icon(
              Icons.close_rounded,
              size: 9,
              color: tokens.secondary.withValues(alpha: 0.8),
              weight: 700,
            ),
          ),
        ),
      ],
    );
  }
}

/// iOS `hotRow`：前三名 22pt 渐变圆标 + 14pt 半粗词条；其余 22pt 宽注释色序号 + 13pt 中等词条。
class _HotRow extends StatelessWidget {
  const _HotRow({required this.index, required this.word, required this.onTap});

  static const _topColors = [
    [Color(0xFFFF9E2E), Color(0xFFF2402E)],
    [Color(0xFFFFD14D), Color(0xFFFA8F1F)],
    [Color(0xFF8CD9FF), Color(0xFF4D85FA)],
  ];

  final int index;
  final String word;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final top3 = index < 3;
    return GlassPressable(
      scale: 0.97,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: top3
                  ? Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: _topColors[index],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Text(
                        '${index + 1}',
                        style: GlassFont.of(
                          context,
                          11,
                          GlassFontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 0,
                          height: 1,
                        ),
                      ),
                    )
                  : Center(
                      child: Text(
                        '${index + 1}',
                        style: GlassFont.of(
                          context,
                          11.5,
                          GlassFontWeight.bold,
                          color: tokens.secondary,
                          letterSpacing: 0,
                          tabular: true,
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                word,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GlassFont.of(
                  context,
                  top3 ? 14 : 13,
                  top3 ? GlassFontWeight.semibold : GlassFontWeight.medium,
                  color: top3
                      ? tokens.label
                      : tokens.label.withValues(alpha: 0.86),
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 热门歌单卡：方形封面（圆角 18）+ 13pt 中等字重名称（2 行）+ 11pt 首数。
class _HotPlaylistCard extends StatelessWidget {
  const _HotPlaylistCard({required this.playlist, required this.side});

  final Playlist playlist;
  final double side;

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: side,
            height: side,
            child: GlassCover(
              url: playlist.coverUrl,
              size: side,
              radius: GlassRadius.halfCard,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            playlist.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GlassFont.of(
              context,
              13,
              GlassFontWeight.medium,
              height: 1.3,
              letterSpacing: 0,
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
                11,
                GlassFontWeight.regular,
                color: tokens.secondary,
                letterSpacing: 0,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
