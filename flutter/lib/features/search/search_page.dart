import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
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
    final history = ref.watch(searchHistoryProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.tabSearch)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: l10n.searchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  onPressed: () => _search(),
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(26),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          SizedBox(
            height: 46,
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
                          _hot = const [];
                          _songs = const [];
                          _playlists = const [];
                          _hasSearched = false;
                          _error = null;
                        });
                        unawaited(_loadHot());
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: _buildBody(context, l10n, theme, history)),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
    List<String> history,
  ) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!_hasSearched) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (_hot.isNotEmpty) ...[
            Text(
              l10n.hotSearch,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final item in _hot)
                  ActionChip(
                    label: Text(item),
                    onPressed: () => _search(keyword: item),
                  ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          if (history.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.searchHistory,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      ref.read(searchHistoryProvider.notifier).clear(),
                  child: Text(l10n.clearAll),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 6,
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
          if (_hot.isEmpty && history.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  l10n.searchPlaceholder,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.loadFailed, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                _error.toString(),
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              FilledButton.tonal(
                onPressed: () => _search(),
                child: Text(l10n.retry),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('${l10n.songs} ${_songs.length}'),
                  selected: !_showPlaylists,
                  onSelected: (_) => setState(() => _showPlaylists = false),
                ),
              ),
              ChoiceChip(
                label: Text('${l10n.playlists} ${_playlists.length}'),
                selected: _showPlaylists,
                onSelected: (_) => setState(() => _showPlaylists = true),
              ),
            ],
          ),
        ),
        Expanded(
          child: _showPlaylists
              ? (_playlists.isEmpty
                    ? Center(child: Text(l10n.searchNotFound))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: _playlists.length,
                        itemBuilder: (context, index) =>
                            PlaylistListTile(playlist: _playlists[index]),
                      ))
              : (_songs.isEmpty
                    ? Center(child: Text(l10n.searchNotFound))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: _songs.length + (_hasMoreSongs ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _songs.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              child: OutlinedButton(
                                onPressed: _loadingMore ? null : _loadMoreSongs,
                                child: _loadingMore
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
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
