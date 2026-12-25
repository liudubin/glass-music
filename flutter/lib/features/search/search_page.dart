import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/api/api_providers.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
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
    try {
      final List<String> hot;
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
      if (!mounted) return;
      setState(() => _hot = hot);
    } catch (_) {
      if (!mounted) return;
      setState(() => _hot = const []);
    }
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.search,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.9,
                      color: tokens.inkTertiary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    l10n.searchTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      height: 1.12,
                      letterSpacing: -0.8,
                      color: tokens.ink,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: GlassSurface(
                borderRadius: BorderRadius.circular(18),
                blurSigma: 16,
                padding: const EdgeInsets.only(left: 13, right: 2),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 19,
                      color: tokens.inkSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 13.5,
                          color: tokens.ink,
                        ),
                        decoration: InputDecoration(
                          hintText: l10n.searchHint,
                          hintStyle: TextStyle(
                            color: tokens.inkTertiary,
                            fontSize: 13,
                          ),
                          filled: false,
                          isDense: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 13,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.search,
                      onPressed: () => _search(),
                      icon: Icon(
                        Icons.arrow_forward_rounded,
                        size: 20,
                        color: tokens.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _SearchPlatformPills(
              platform: _platform,
              onChanged: (platform) {
                if (_platform == platform) return;
                setState(() {
                  _platform = platform;
                  _hot = const [];
                  _songs = const [];
                  _playlists = const [];
                  _hasSearched = false;
                  _error = null;
                });
                unawaited(_loadHot());
              },
            ),
            const SizedBox(height: 2),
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
        padding: const EdgeInsets.fromLTRB(16, 12, 16, kGlassDockReserve + 28),
        children: [
          if (_hot.isNotEmpty) ...[
            _SearchSectionLabel(title: l10n.hotSearch),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final item in _hot)
                  ActionChip(
                    label: Text(item),
                    onPressed: () => _search(keyword: item),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          if (history.isNotEmpty) ...[
            Row(
              children: [
                Expanded(child: _SearchSectionLabel(title: l10n.searchHistory)),
                TextButton(
                  onPressed: () =>
                      ref.read(searchHistoryProvider.notifier).clear(),
                  child: Text(l10n.clearAll),
                ),
              ],
            ),
            const SizedBox(height: 4),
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
          ],
          if (history.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: _SearchNotice(
                icon: Icons.explore_outlined,
                message: l10n.searchPlaceholder,
              ),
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
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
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

class _SearchPlatformPills extends StatelessWidget {
  const _SearchPlatformPills({required this.platform, required this.onChanged});

  final SongSource platform;
  final ValueChanged<SongSource> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final theme = Theme.of(context);
    return SizedBox(
      height: 36,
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
                  blurSigma: 10,
                  fill: platform == item
                      ? theme.colorScheme.primary.withValues(alpha: 0.26)
                      : tokens.chipFill,
                  borderColor: platform == item
                      ? theme.colorScheme.primary.withValues(alpha: 0.55)
                      : tokens.chipBorder,
                  boxShadow: const [],
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (platform == item) ...[
                          Icon(
                            Icons.check_rounded,
                            size: 13,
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

class _SearchSectionLabel extends StatelessWidget {
  const _SearchSectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: tokens.ink,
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
