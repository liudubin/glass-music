import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/api/api_exception.dart';
import '../../data/api/api_providers.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../common/song_tile.dart';
import '../media/album_detail_sheet.dart';
import '../media/glass_sheet_widgets.dart';

/// 歌手主页一次加载的结果：歌手简介（QQ 风控时可能缺失）+ 热门歌曲 + 专辑。
class ArtistHomeData {
  const ArtistHomeData({
    required this.artist,
    this.info,
    this.songs = const [],
    this.albums = const [],
  });

  /// 已定位的歌手（头像 / 名称来源之一）。
  final ArtistBrief artist;

  /// 歌手详情（别名 / 简介 / 统计）；接口失败时为空，UI 优雅降级。
  final ArtistDetail? info;
  final List<Song> songs;
  final List<AlbumBrief> albums;

  String get name {
    final detailName = info?.name ?? '';
    return detailName.isNotEmpty ? detailName : artist.name;
  }

  String? get avatarUrl => info?.avatarUrl ?? artist.avatarUrl;
}

/// 打开歌手主页弹层（iOS `ArtistHomeSheet`）。[artistId] 为与 [source] 同一 id 空间的
/// 网易云歌手 id / QQ singer mid / 酷狗 author_id；为空时按 [artistName] 搜索定位。
Future<void> showArtistHomeSheet(
  BuildContext context, {
  required String artistName,
  required SongSource source,
  String? artistId,
}) {
  return showGlassSheet<void>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.92,
      child: ArtistHomeSheet(
        artistName: artistName,
        source: source,
        artistId: artistId,
      ),
    ),
  );
}

/// 从歌曲进入歌手主页：多歌手时先弹出「选择歌手」（iOS confirmationDialog），
/// 只有首位歌手带平台 id，其余歌手按名字搜索。
Future<void> showArtistHomeForSong(BuildContext context, Song song) async {
  final l10n = AppLocalizations.of(context);
  final names = song.artists
      .split(RegExp(r'\s*[/／]\s*'))
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .toList(growable: false);
  if (names.isEmpty) {
    showGlassToast(context, l10n.searchNotFound);
    return;
  }
  var picked = names.first;
  if (names.length > 1) {
    final choice = await _pickArtist(context, l10n.viewArtist, names);
    if (choice == null || !context.mounted) return;
    picked = choice;
  }
  final artistId = picked == names.first ? _firstArtistId(song) : null;
  await showArtistHomeSheet(
    context,
    artistName: picked,
    source: song.source,
    artistId: artistId,
  );
}

String? _firstArtistId(Song song) => switch (song.source) {
  SongSource.netease => song.neteaseArtistId?.toString(),
  SongSource.qq => song.qqSingerMid,
  SongSource.kugou => song.kugouSingerId,
  SongSource.plugin => null,
};

Future<String?> _pickArtist(
  BuildContext context,
  String title,
  List<String> names,
) {
  return showGlassSheet<String>(
    context,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: GlassFont.of(sheetContext, 17, GlassFontWeight.semibold),
              ),
            ),
            for (final name in names)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassPressable(
                  scale: 0.985,
                  onTap: () => Navigator.of(sheetContext).pop(name),
                  child: GlassPane(
                    borderRadius: BorderRadius.circular(16),
                    shadows: const [],
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Center(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GlassFont.of(
                          sheetContext,
                          15,
                          GlassFontWeight.medium,
                        ),
                      ),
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

/// 歌手主页：标题「歌手主页」+ 完成；头部（头像 / 名称 / 别名 / 热门歌曲与专辑数 / 简介）、
/// 播放全部 / 随机播放、本地搜索、热门歌曲（`SongTile`）、专辑网格（点击打开专辑详情）。
class ArtistHomeSheet extends ConsumerStatefulWidget {
  const ArtistHomeSheet({
    super.key,
    required this.artistName,
    required this.source,
    this.artistId,
  });

  final String artistName;
  final SongSource source;

  /// 与 [source] 同一 id 空间的歌手 id；为空（或搜索兜底的伪 id）时按名字搜索。
  final String? artistId;

  @override
  ConsumerState<ArtistHomeSheet> createState() => _ArtistHomeSheetState();
}

class _ArtistHomeSheetState extends ConsumerState<ArtistHomeSheet> {
  ArtistHomeData? _data;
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
      final data = await _fetch();
      if (!mounted) return;
      setState(() {
        _data = data;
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

  /// 单个接口失败按空处理（与 iOS `try?` 一致），只有歌手无法定位时才报错。
  Future<T?> _guard<T>(Future<T> Function() request) async {
    try {
      return await request();
    } catch (_) {
      return null;
    }
  }

  Future<ArtistHomeData> _fetch() async {
    final name = widget.artistName.trim();
    switch (widget.source) {
      case SongSource.netease:
        return _loadNetease(name);
      case SongSource.qq:
        return _loadQQ(name);
      case SongSource.kugou:
        return _loadKugou(name);
      case SongSource.plugin:
        throw ApiException('暂不支持查看该歌手');
    }
  }

  Future<ArtistHomeData> _loadNetease(String name) async {
    final api = ref.read(netEaseApiProvider);
    ArtistBrief? brief;
    var id = int.tryParse(widget.artistId ?? '') ?? 0;
    if (id <= 0) {
      final artists = await api.searchArtists(name, limit: 5);
      if (artists.isEmpty) throw ApiException('未找到歌手「$name」');
      brief = artists.first;
      id = int.tryParse(brief.id) ?? 0;
      if (id <= 0) throw ApiException('歌手信息无效');
    }
    // 热门歌曲 / 专辑 / 详情并行；歌曲为空时 API 内部已按歌手名分页搜索兜底。
    final songsFuture = _guard(
      () => api.artistSongs(id, limit: 300, name: name),
    );
    final albumsFuture = _guard(() => api.artistAlbums(id));
    final infoFuture = _guard(() => api.artistInfo(id));
    final songs = await songsFuture;
    final albums = await albumsFuture;
    final info = await infoFuture;
    return ArtistHomeData(
      artist:
          info?.brief ??
          brief ??
          ArtistBrief(id: '$id', name: name, source: SongSource.netease),
      info: info,
      songs: songs ?? const [],
      albums: albums ?? const [],
    );
  }

  /// QQ 歌手：优先 singer mid 拉热门歌曲，为空时按歌手名分页搜索（iOS loadQQArtist）。
  Future<ArtistHomeData> _loadQQ(String name) async {
    final api = ref.read(qqMusicApiProvider);
    ArtistBrief? brief;
    var mid = (widget.artistId ?? '').trim();
    if (mid.isEmpty || mid.startsWith('qq-')) {
      final artists = await _guard(() => api.searchArtists(name, limit: 5));
      brief = artists == null || artists.isEmpty ? null : artists.first;
      mid = brief?.id ?? '';
    }
    var songs =
        await _guard(() => api.artistSongs(mid, name: name, limit: 300)) ??
        const <Song>[];
    if (songs.isEmpty) {
      songs =
          await _guard(() async {
            final result = <Song>[];
            final seen = <String>{};
            for (var offset = 0; offset < 300; offset += 30) {
              final page = await api.searchSongs(
                name,
                limit: 30,
                offset: offset,
              );
              if (page.isEmpty) break;
              for (final song in page) {
                if (seen.add(song.identityKey)) result.add(song);
              }
              if (page.length < 30) break;
            }
            return result;
          }) ??
          const <Song>[];
    }
    final albums =
        await _guard(() => api.artistAlbums(mid, name: name)) ??
        const <AlbumBrief>[];
    // GetArtistInfo 常被风控；失败时退化为「名称 + 模板头像」，统计 / 简介为空。
    final info = await _guard(() => api.artistInfo(mid, name: name));
    return ArtistHomeData(
      artist:
          info?.brief ??
          brief ??
          ArtistBrief(id: mid, name: name, source: SongSource.qq),
      info: info,
      songs: songs,
      albums: albums,
    );
  }

  /// 酷狗歌手：作者歌曲接口分页（每页 100，最多 3 页），不足 100 首时用歌曲搜索补齐。
  Future<ArtistHomeData> _loadKugou(String name) async {
    final api = ref.read(kugouMusicApiProvider);
    ArtistBrief? brief;
    var id = (widget.artistId ?? '').trim();
    if (id.isEmpty || id.startsWith('qq-')) {
      final artists = await _guard(() => api.searchArtists(name, limit: 10));
      brief = artists == null || artists.isEmpty ? null : artists.first;
      id = brief?.id ?? '';
    }
    var songs = <Song>[];
    if (id.isNotEmpty) {
      final seen = <String>{};
      for (var page = 1; page <= 3 && songs.length < 300; page++) {
        final batch =
            await _guard(() => api.artistSongs(id, page: page, limit: 100)) ??
            const <Song>[];
        if (batch.isEmpty) break;
        final before = songs.length;
        for (final song in batch) {
          if (seen.add(song.identityKey)) songs.add(song);
        }
        if (songs.length == before) break;
      }
    }
    if (songs.length < 100) {
      final extra =
          await _guard(() => api.searchSongs(name, limit: 100)) ??
          const <Song>[];
      final seen = {for (final song in songs) song.identityKey};
      songs = [
        ...songs,
        for (final song in extra)
          if (seen.add(song.identityKey)) song,
      ];
    }
    final albums =
        await _guard(() => api.artistAlbums(id, name: name)) ??
        const <AlbumBrief>[];
    final info = await _guard(() => api.artistInfo(id, name: name));
    return ArtistHomeData(
      artist:
          info?.brief ??
          brief ??
          ArtistBrief(id: id, name: name, source: SongSource.kugou),
      info: info,
      songs: songs,
      albums: albums,
    );
  }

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

  Future<void> _playAll(List<Song> songs, {bool shuffle = false}) async {
    if (songs.isEmpty) return;
    final list = shuffle ? ([...songs]..shuffle()) : songs;
    await ref.read(audioHandlerProvider).playQueue(list);
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final data = _data;
    final error = _error;
    return Column(
      children: [
        GlassSheetHeader(
          title: l10n.artistHome,
          trailing: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text(l10n.done),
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
              : _content(context, data!),
        ),
      ],
    );
  }

  Widget _content(BuildContext context, ArtistHomeData data) {
    final l10n = AppLocalizations.of(context);
    final songs = _filtered(data.songs);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _Header(data: data)),
        SliverToBoxAdapter(child: _SectionTitle(l10n.hotSongs, top: 6)),
        if (data.songs.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _Actions(songs: songs, onPlay: _playAll),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: GlassSearchField(
                hint: l10n.searchArtistSongs,
                controller: _searchController,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
        ],
        if (songs.isEmpty)
          SliverToBoxAdapter(
            child: _Hint(
              data.songs.isEmpty ? l10n.noSongs : l10n.searchNotFound,
            ),
          )
        else
          SliverList.builder(
            itemCount: songs.length,
            itemBuilder: (context, index) {
              final list = songs;
              return SongTile(
                song: list[index],
                showIndex: true,
                index: index,
                onTap: () => ref
                    .read(audioHandlerProvider)
                    .playQueue(list, startIndex: index),
              );
            },
          ),
        SliverToBoxAdapter(child: _SectionTitle(l10n.albums, top: 14)),
        if (data.albums.isEmpty)
          SliverToBoxAdapter(child: _Hint(l10n.noAlbums))
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 120,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.72,
              ),
              itemCount: data.albums.length,
              itemBuilder: (context, index) =>
                  _AlbumCard(album: data.albums[index]),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

/// 头部：72pt 圆形头像 + 20pt 粗体名称 + 12pt 别名 / 「热门歌曲 N 首 · 专辑 M 张」+ 简介（3 行）。
class _Header extends StatelessWidget {
  const _Header({required this.data});

  final ArtistHomeData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final info = data.info;
    final alias = info?.alias ?? const <String>[];
    final description = info?.description ?? '';
    final subtitle = data.albums.isEmpty
        ? '${l10n.hotSongs} · ${l10n.songCount(data.songs.length)}'
        : l10n.hotSongsAlbumsCount(data.songs.length, data.albums.length);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GlassAvatar(url: data.avatarUrl, size: 72, iconSize: 30),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(
                        context,
                        20,
                        GlassFontWeight.bold,
                        letterSpacing: -0.4,
                      ),
                    ),
                    if (alias.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        alias.join(' / '),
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
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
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
          if (description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: GlassFont.of(
                context,
                13,
                GlassFontWeight.regular,
                color: tokens.secondary,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 播放全部（强调色胶囊）/ 随机播放（描边胶囊），各占一半宽度。
class _Actions extends StatelessWidget {
  const _Actions({required this.songs, required this.onPlay});

  final List<Song> songs;
  final Future<void> Function(List<Song> songs, {bool shuffle}) onPlay;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: GlassButton(
              title: AppLocalizations.of(context).playAll,
              icon: Icons.play_arrow_rounded,
              prominent: true,
              onPressed: () => onPlay(songs),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GlassButton(
              title: AppLocalizations.of(context).modeShuffle,
              icon: Icons.shuffle_rounded,
              onPressed: () => onPlay(songs, shuffle: true),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {required this.top});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, top, 16, 6),
      child: Text(
        text,
        style: GlassFont.of(
          context,
          17,
          GlassFontWeight.bold,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Text(
        text,
        style: GlassFont.of(
          context,
          13,
          GlassFontWeight.regular,
          color: context.glass.secondary,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

/// 专辑卡（iOS 88pt 封面圆角 12 + 11pt 中等名称 + 10pt 曲数，玻璃面圆角 16）→ 打开专辑详情。
class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album});

  final AlbumBrief album;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.96,
      onTap: () => showAlbumDetailSheet(context, album: album),
      child: GlassPane(
        borderRadius: BorderRadius.circular(16),
        shadows: const [],
        padding: const EdgeInsets.all(6),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final coverSize = (constraints.maxWidth - 12).clamp(40.0, 160.0);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GlassCover(url: album.coverUrl, size: coverSize, radius: 12),
                const SizedBox(height: 6),
                Text(
                  album.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GlassFont.of(
                    context,
                    11,
                    GlassFontWeight.medium,
                    letterSpacing: 0,
                  ),
                ),
                if (album.trackCount != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    l10n.songCount(album.trackCount!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      10,
                      GlassFontWeight.regular,
                      color: tokens.secondary,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
