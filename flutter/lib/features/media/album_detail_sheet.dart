import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/api/api_exception.dart';
import '../../data/api/api_providers.dart';
import '../../data/api/netease_api.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../common/song_tile.dart';
import 'glass_sheet_widgets.dart';

/// 歌曲是否带有可用的专辑信息（专辑名或平台专辑 id）。
bool hasAlbumReference(Song song) =>
    song.album.trim().isNotEmpty ||
    song.neteaseAlbumId != null ||
    (song.qqAlbumMid?.isNotEmpty ?? false) ||
    (song.kugouAlbumId?.isNotEmpty ?? false);

/// 打开专辑详情弹层（iOS `AlbumDetailView`：封面 + 名称 + 歌手 + 曲数、播放全部、歌曲列表）。
Future<void> showAlbumDetailSheet(
  BuildContext context, {
  required AlbumBrief album,
}) {
  return showGlassSheet<void>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.9,
      child: AlbumDetailSheet(album: album),
    ),
  );
}

/// 从歌曲进入专辑详情：缺少平台专辑 id 时（网易云）由弹层内按「歌手 专辑名」搜索定位；
/// QQ / 酷狗的 `albumDetail` 自带按专辑名 + 歌手搜索过滤的兜底。
Future<void> showAlbumDetailForSong(BuildContext context, Song song) {
  final albumId = switch (song.source) {
    SongSource.netease => song.neteaseAlbumId?.toString() ?? '',
    SongSource.qq => song.qqAlbumMid ?? '',
    SongSource.kugou => song.kugouAlbumId ?? '',
    SongSource.plugin => '',
  };
  return showAlbumDetailSheet(
    context,
    album: AlbumBrief(
      id: albumId,
      name: song.album.trim(),
      coverUrl: song.coverUrl,
      artistName: song.artists.trim(),
      source: song.source,
    ),
  );
}

/// 专辑详情：头部卡（96pt 封面、19pt 粗体名称、歌手、发行时间 / 公司、曲数、简介）、
/// 播放全部 / 随机播放、本地搜索「搜索歌曲」、`SongTile` 歌曲列表。
class AlbumDetailSheet extends ConsumerStatefulWidget {
  const AlbumDetailSheet({super.key, required this.album});

  final AlbumBrief album;

  @override
  ConsumerState<AlbumDetailSheet> createState() => _AlbumDetailSheetState();
}

class _AlbumDetailSheetState extends ConsumerState<AlbumDetailSheet> {
  AlbumDetail? _detail;
  bool _loading = true;
  Object? _error;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _fetch();
      if (!mounted) return;
      setState(() {
        _detail = detail;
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

  Future<AlbumDetail> _fetch() async {
    final album = widget.album;
    switch (album.source) {
      case SongSource.netease:
        final api = ref.read(netEaseApiProvider);
        var id = int.tryParse(album.id) ?? 0;
        if (id <= 0) id = await _resolveNeteaseAlbumId(api);
        return api.albumDetail(id);
      case SongSource.qq:
        return ref
            .read(qqMusicApiProvider)
            .albumDetail(
              album.id,
              name: album.name,
              artistName: album.artistName,
            );
      case SongSource.kugou:
        return ref
            .read(kugouMusicApiProvider)
            .albumDetail(
              album.id,
              name: album.name,
              artistName: album.artistName,
            );
      case SongSource.plugin:
        throw ApiException('暂不支持查看该专辑');
    }
  }

  /// 网易云歌曲缺少专辑 id 时按「歌手 专辑名」搜索，按专辑名 + 歌手匹配（iOS searchFallback）。
  Future<int> _resolveNeteaseAlbumId(NetEaseApi api) async {
    final album = widget.album;
    final keyword = [
      album.artistName,
      album.name,
    ].where((text) => text.trim().isNotEmpty).join(' ');
    if (keyword.trim().isEmpty) throw ApiException('缺少专辑信息');
    final results = await api.searchAlbums(keyword, limit: 10);
    if (results.isEmpty) throw ApiException('未找到专辑');
    final expectedName = _normalize(album.name);
    final expectedArtist = _normalize(album.artistName);
    AlbumBrief? best;
    for (final candidate in results) {
      if (expectedName.isNotEmpty &&
          _normalize(candidate.name) != expectedName) {
        continue;
      }
      final artist = _normalize(candidate.artistName);
      if (expectedArtist.isEmpty ||
          artist.contains(expectedArtist) ||
          expectedArtist.contains(artist)) {
        best = candidate;
        break;
      }
      best ??= candidate;
    }
    final id = int.tryParse(best?.id ?? '') ?? 0;
    if (id <= 0) throw ApiException('未找到专辑');
    return id;
  }

  static final RegExp _punctuation = RegExp(
    r'''[\s（）()【】\[\]·\-—–_「」『』"“”'’!！?？.。]''',
  );

  static String _normalize(String text) =>
      text.toLowerCase().replaceAll(_punctuation, '');

  List<Song> _filtered(List<Song> songs) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return songs;
    return songs
        .where(
          (song) =>
              song.name.toLowerCase().contains(query) ||
              song.artists.toLowerCase().contains(query) ||
              song.album.toLowerCase().contains(query),
        )
        .toList(growable: false);
  }

  Future<void> _play(List<Song> songs, {bool shuffle = false}) async {
    if (songs.isEmpty) return;
    final list = shuffle ? ([...songs]..shuffle()) : songs;
    await ref.read(audioHandlerProvider).playQueue(list);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final album = _detail?.brief ?? widget.album;
    final error = _error;
    return Column(
      children: [
        GlassSheetHeader(
          title: album.name.isEmpty ? l10n.viewAlbum : album.name,
          trailing: [
            GlassIconButton(
              tooltip: l10n.close,
              icon: Icons.close_rounded,
              iconSize: 18,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
        Expanded(
          child: _loading
              ? Center(child: GlassLoadingState(label: l10n.loading))
              : error != null
              ? Center(
                  child: GlassErrorState(
                    message: error is ApiException
                        ? error.message
                        : l10n.loadFailed,
                    onRetry: _load,
                  ),
                )
              : _content(context, _detail!),
        ),
      ],
    );
  }

  Widget _content(BuildContext context, AlbumDetail detail) {
    final l10n = AppLocalizations.of(context);
    final songs = _filtered(detail.songs);
    if (detail.songs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlassEmptyState(
              icon: Icons.music_off_rounded,
              text: l10n.searchNotFound,
            ),
            GlassButton(
              title: l10n.retry,
              icon: Icons.refresh_rounded,
              onPressed: _load,
            ),
            const SizedBox(height: 24),
          ],
        ),
      );
    }
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          sliver: SliverToBoxAdapter(
            child: _HeaderCard(
              detail: detail,
              songs: songs,
              onPlay: _play,
              searchController: _searchController,
              onChanged: () => setState(() {}),
            ),
          ),
        ),
        if (songs.isEmpty)
          const SliverToBoxAdapter(child: SizedBox(height: 12))
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(6, 12, 6, 0),
            sliver: SliverList.builder(
              itemCount: songs.length,
              itemBuilder: (context, index) {
                final list = songs;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: SongTile(
                    song: list[index],
                    onTap: () => ref
                        .read(audioHandlerProvider)
                        .playQueue(list, startIndex: index),
                  ),
                );
              },
            ),
          ),
        if (songs.isEmpty)
          SliverToBoxAdapter(
            child: GlassEmptyState(
              icon: Icons.search_off_rounded,
              text: l10n.searchNotFound,
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

/// 头部卡（24pt 圆角玻璃面）：96pt 封面（圆角 16）+ 19pt 粗体名称（2 行）+ 13pt 歌手 +
/// 发行时间 / 公司 + 曲数；播放全部 / 随机播放；搜索歌曲；简介（3 行）。
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.detail,
    required this.songs,
    required this.onPlay,
    required this.searchController,
    required this.onChanged,
  });

  final AlbumDetail detail;
  final List<Song> songs;
  final Future<void> Function(List<Song> songs, {bool shuffle}) onPlay;
  final TextEditingController searchController;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final meta = [
      formatPublishDate(detail.publishTime),
      detail.company,
    ].where((text) => text.isNotEmpty).join(' · ');
    return GlassPane(
      borderRadius: BorderRadius.circular(GlassRadius.card),
      blurSigma: 14,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GlassCover(
                url: detail.coverUrl,
                size: 96,
                radius: GlassRadius.coverLarge,
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detail.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(
                        context,
                        19,
                        GlassFontWeight.bold,
                        height: 1.2,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (detail.artistName.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        detail.artistName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GlassFont.of(
                          context,
                          13,
                          GlassFontWeight.regular,
                          color: tokens.secondary,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        meta,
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
                    const SizedBox(height: 6),
                    Text(
                      l10n.songCount(detail.songs.length),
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
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  title: l10n.playAll,
                  icon: Icons.play_arrow_rounded,
                  prominent: true,
                  onPressed: () => onPlay(songs),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  title: l10n.modeShuffle,
                  icon: Icons.shuffle_rounded,
                  onPressed: () => onPlay(songs, shuffle: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GlassSearchField(
            hint: l10n.searchSongs,
            controller: searchController,
            onChanged: (_) => onChanged(),
          ),
          if (detail.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              detail.description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.regular,
                color: tokens.secondary,
                height: 1.35,
                letterSpacing: 0,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
