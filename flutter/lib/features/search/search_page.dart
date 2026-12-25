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
import '../collection/collection_ref.dart';
import '../common/brand_icon.dart';
import '../common/platform_picker_sheet.dart';
import '../common/song_tile.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  static const _pageSize = 30;

  final TextEditingController _controller = TextEditingController();
  SongSource _platform = SongSource.netease;
  bool _showPlaylists = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasSearched = false;
  Object? _error;
  List<Song> _songs = const [];
  List<Playlist> _playlists = const [];
  List<String> _hot = const [];
  List<Playlist> _hotPlaylists = const [];
  bool _hasMoreSongs = false;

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
              .recommendedPlaylists(loggedIn: false, limit: 4);
        case SongSource.qq:
          hotPlaylists = await ref
              .read(qqMusicApiProvider)
              .recommendPlaylists(limit: 4);
        case SongSource.kugou:
          hotPlaylists = await ref
              .read(kugouMusicApiProvider)
              .recommendPlaylists(limit: 4);
        case SongSource.plugin:
          hotPlaylists = const [];
      }
    } catch (_) {
      hotPlaylists = const [];
    }
    if (!mounted) return;
    setState(() {
      _hot = hot;
      _hotPlaylists = hotPlaylists.take(4).toList(growable: false);
    });
  }

  Future<void> _pickPlatform() async {
    final selected = await showPlatformPickerSheet(context, current: _platform);
    if (!mounted || selected == null || selected == _platform) return;
    setState(() {
      _platform = selected;
      _hot = const [];
      _hotPlaylists = const [];
      _songs = const [];
      _playlists = const [];
      _hasSearched = false;
      _error = null;
    });
    unawaited(_loadHot());
  }

  Future<({List<Song> songs, List<Playlist> playlists})> _searchPage(
    String keyword,
    int offset,
  ) async {
    switch (_platform) {
      case SongSource.netease:
        final api = ref.read(netEaseApiProvider);
        final results = await Future.wait<dynamic>([
          api.searchSongs(keyword, limit: _pageSize, offset: offset),
          api.searchPlaylists(keyword, limit: _pageSize, offset: 0),
        ]);
        return (
          songs: results[0] as List<Song>,
          playlists: results[1] as List<Playlist>,
        );
      case SongSource.qq:
        final api = ref.read(qqMusicApiProvider);
        final results = await Future.wait<dynamic>([
          api.searchSongs(keyword, limit: _pageSize, offset: offset),
          api
              .searchPlaylists(keyword, limit: _pageSize, offset: 0)
              .catchError((_) => <Playlist>[]),
        ]);
        return (
          songs: results[0] as List<Song>,
          playlists: results[1] as List<Playlist>,
        );
      case SongSource.kugou:
        final api = ref.read(kugouMusicApiProvider);
        final songs = await api.searchSongs(
          keyword,
          limit: _pageSize,
          offset: offset,
        );
        return (songs: songs, playlists: const <Playlist>[]);
      case SongSource.plugin:
        return (songs: const <Song>[], playlists: const <Playlist>[]);
    }
  }

  Future<void> _search({String? keyword}) async {
    final query = (keyword ?? _controller.text).trim();
    if (query.isEmpty) return;
    _controller.text = query;
    _controller.selection = TextSelection.collapsed(offset: query.length);
    unawaited(ref.read(searchHistoryProvider.notifier).record(query));
    setState(() {
      _loading = true;
      _error = null;
      _hasSearched = true;
      _songs = const [];
      _playlists = const [];
      _hasMoreSongs = false;
    });
    try {
      final page = await _searchPage(query, 0);
      if (!mounted) return;
      setState(() {
        _songs = page.songs;
        _playlists = page.playlists;
        _hasMoreSongs = page.songs.length >= _pageSize;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _loadMoreSongs() async {
    if (_loadingMore || !_hasMoreSongs) return;
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _searchPage(query, _songs.length);
      if (!mounted) return;
      final seen = _songs.map((song) => song.identityKey).toSet();
      final newSongs = page.songs
          .where((song) => seen.add(song.identityKey))
          .toList(growable: false);
      setState(() {
        _songs = [..._songs, ...newSongs];
        _hasMoreSongs = page.songs.length >= _pageSize && newSongs.isNotEmpty;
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
    final theme = Theme.of(context);
    final tokens = context.glass;
    final history = ref.watch(searchHistoryProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.search,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.9,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  _PlatformButton(platform: _platform, onTap: _pickPlatform),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: GlassSurface(
                borderRadius: BorderRadius.circular(18),
                blurSigma: 16,
                padding: const EdgeInsets.only(
                  left: 13,
                  right: 4,
                  top: 3,
                  bottom: 3,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: tokens.inkSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 14.5,
                          color: tokens.ink,
                        ),
                        decoration: InputDecoration(
                          hintText: l10n.searchHint,
                          hintStyle: TextStyle(
                            color: tokens.inkTertiary,
                            fontSize: 14,
                          ),
                          filled: false,
                          isDense: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _search(),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(l10n.search),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: _buildBody(context, l10n, theme, history)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
    List<String> history,
  ) {
    final tokens = context.glass;
    if (_loading) {
      return Center(
        child: CircularProgressIndicator(color: theme.colorScheme.primary),
      );
    }
    if (!_hasSearched) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, kGlassDockReserve + 28),
        children: [
          if (history.isNotEmpty) ...[
            _SearchSectionHeader(
              title: l10n.searchHistory,
              action: TextButton(
                onPressed: () =>
                    ref.read(searchHistoryProvider.notifier).clear(),
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(l10n.clearAll),
              ),
            ),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final item in history)
                  InputChip(
                    label: Text(item),
                    onPressed: () => _search(keyword: item),
                    onDeleted: () =>
                        ref.read(searchHistoryProvider.notifier).remove(item),
                  ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          if (_hot.isNotEmpty) ...[
            _SearchSectionHeader(
              title: l10n.hotSearchBoard,
              trailing: l10n.platformName(_platform),
            ),
            _HotWordsBoard(
              words: _hot,
              onSelected: (word) => _search(keyword: word),
            ),
            const SizedBox(height: 20),
          ],
          if (_hotPlaylists.isNotEmpty) ...[
            _SearchSectionHeader(
              title: l10n.hotPlaylists,
              trailing: '${_hotPlaylists.length}',
            ),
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
              itemCount: _hotPlaylists.length,
              itemBuilder: (context, index) =>
                  _HotPlaylistCard(playlist: _hotPlaylists[index]),
            ),
          ],
          if (_hot.isEmpty && history.isEmpty && _hotPlaylists.isEmpty)
            _SearchNotice(
              icon: Icons.explore_outlined,
              message: l10n.searchPlaceholder,
            ),
        ],
      );
    }
    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, kGlassDockReserve + 28),
        children: [
          _SearchNotice(
            icon: Icons.cloud_off_rounded,
            title: l10n.loadFailed,
            message: _error.toString(),
            action: FilledButton(
              onPressed: () => _search(),
              child: Text(l10n.retry),
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
          child: GlassSegmentedControl(
            labels: [
              '${l10n.songs} ${_songs.length}',
              '${l10n.playlists} ${_playlists.length}',
            ],
            selectedIndex: _showPlaylists ? 1 : 0,
            onChanged: (index) => setState(() => _showPlaylists = index == 1),
          ),
        ),
        Expanded(
          child: _showPlaylists
              ? (_playlists.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(
                          16,
                          10,
                          16,
                          kGlassDockReserve + 28,
                        ),
                        children: [
                          _SearchNotice(
                            icon: Icons.playlist_play_rounded,
                            message: l10n.searchNotFound,
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          8,
                          2,
                          8,
                          kGlassDockReserve + 28,
                        ),
                        itemCount: _playlists.length,
                        itemBuilder: (context, index) =>
                            PlaylistListTile(playlist: _playlists[index]),
                      ))
              : (_songs.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(
                          16,
                          10,
                          16,
                          kGlassDockReserve + 28,
                        ),
                        children: [
                          _SearchNotice(
                            icon: Icons.music_off_rounded,
                            message: l10n.searchNotFound,
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          8,
                          2,
                          8,
                          kGlassDockReserve + 28,
                        ),
                        itemCount: _songs.length + (_hasMoreSongs ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _songs.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              child: FilledButton.tonal(
                                onPressed: _loadingMore ? null : _loadMoreSongs,
                                child: _loadingMore
                                    ? SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: tokens.ink,
                                        ),
                                      )
                                    : Text(l10n.songs),
                              ),
                            );
                          }
                          final song = _songs[index];
                          return SongTile(
                            song: song,
                            showSource: true,
                            onTap: () => ref
                                .read(audioHandlerProvider)
                                .playQueue(_songs, startIndex: index),
                          );
                        },
                      )),
        ),
      ],
    );
  }
}

class _PlatformButton extends StatelessWidget {
  const _PlatformButton({required this.platform, required this.onTap});

  final SongSource platform;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              BrandIcon(platform: platform, size: 24),
              const SizedBox(width: 6),
              Text(
                l10n.platformName(platform),
                style: theme.textTheme.labelLarge?.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: tokens.inkTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchSectionHeader extends StatelessWidget {
  const _SearchSectionHeader({required this.title, this.trailing, this.action});

  final String title;
  final String? trailing;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(fontSize: 12.5, color: tokens.inkTertiary),
            ),
          ?action,
        ],
      ),
    );
  }
}

class _HotWordsBoard extends StatelessWidget {
  const _HotWordsBoard({required this.words, required this.onSelected});

  final List<String> words;
  final ValueChanged<String> onSelected;

  static const _topColors = [
    Color(0xFFF26B3A),
    Color(0xFFF2B03D),
    Color(0xFF4FA8D8),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final theme = Theme.of(context);
    final split = (words.length / 2).ceil();
    final left = words.take(split).toList(growable: false);
    final right = words.skip(split).toList(growable: false);

    Widget column(List<String> part, int offset) => Expanded(
      child: Column(
        children: [
          for (var i = 0; i < part.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onSelected(part[i]),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: Center(
                            child: offset + i < 3
                                ? Container(
                                    width: 25,
                                    height: 25,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _topColors[offset + i],
                                    ),
                                    child: Text(
                                      '${offset + i + 1}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  )
                                : Text(
                                    '${offset + i + 1}',
                                    style: TextStyle(
                                      color: tokens.inkSecondary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            part[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: tokens.ink,
                            ),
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

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        column(left, 0),
        const SizedBox(width: 14),
        column(right, split),
      ],
    );
  }
}

class _HotPlaylistCard extends StatelessWidget {
  const _HotPlaylistCard({required this.playlist});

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
                  iconSize: 42,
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

class _SearchNotice extends StatelessWidget {
  const _SearchNotice({
    required this.icon,
    required this.message,
    this.title,
    this.action,
  });

  final IconData icon;
  final String message;
  final String? title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final theme = Theme.of(context);
    return GlassSurface(
      borderRadius: BorderRadius.circular(24),
      blurSigma: 0,
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: tokens.inkTertiary),
            const SizedBox(height: 10),
            if (title != null) ...[
              Text(
                title!,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(color: tokens.ink),
              ),
              const SizedBox(height: 5),
            ],
            Text(
              message,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.inkSecondary,
                fontSize: 12,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 14), action!],
          ],
        ),
      ),
    );
  }
}
