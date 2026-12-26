import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../artist/artist_home_sheet.dart';
import '../collection/collection_ref.dart';
import '../comments/comments_sheet.dart';
import '../downloads/download_actions.dart';
import '../media/album_detail_sheet.dart';

/// iOS `CoverImage`：固定尺寸圆角封面；无封面 / 失败时只保留玻璃底色，加载中显示声波。
class GlassCover extends StatelessWidget {
  const GlassCover({
    super.key,
    this.url,
    this.size = 46,
    this.radius = GlassRadius.cover,
    this.iconSize,
    this.emptyHint,
  });

  final String? url;
  final double size;
  final double radius;
  final double? iconSize;

  /// 无封面时的提示文字（播放器大封面：「等待开始播放…」）。
  final String? emptyHint;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final placeholder = Container(
      width: size,
      height: size,
      color: tokens.paneFillStrong,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: emptyHint == null
          ? null
          : Text(
              emptyHint!,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: GlassFont.of(
                context,
                (size * 0.09).clamp(11, 15),
                GlassFontWeight.medium,
                color: tokens.secondary,
                letterSpacing: 0,
              ),
            ),
    );
    final target = (size * 3 * MediaQuery.devicePixelRatioOf(context)).round();
    final loading = Container(
      width: size,
      height: size,
      color: tokens.paneFillStrong,
      alignment: Alignment.center,
      child: GlassLoader(size: GlassLoaderSize.compact),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url == null || url!.isEmpty
          ? placeholder
          : CachedNetworkImage(
              imageUrl: url!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              memCacheWidth: target,
              memCacheHeight: target,
              fadeOutDuration: const Duration(milliseconds: 180),
              placeholder: (context, child) => loading,
              errorWidget: (context, child, error) => placeholder,
            ),
    );
  }
}

/// iOS `VIPBadgeView`：9pt 粗体白字 + 红色胶囊。
class VipBadge extends StatelessWidget {
  const VipBadge({super.key, this.label = 'VIP'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: const Color(0xFFED4038),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: GlassFont.of(
          context,
          9,
          GlassFontWeight.bold,
          color: Colors.white,
          letterSpacing: 0,
          height: 1.2,
        ),
      ),
    );
  }
}

/// iOS `SongCell`：封面 46（圆角 10）+ 歌名 15 + 歌手 12 + 时长 12 等宽；
/// 当前行强调色半粗 + 均衡器指示；玻璃行圆角 16、左右 10pt。
class SongTile extends ConsumerWidget {
  const SongTile({
    super.key,
    required this.song,
    this.onTap,
    this.showIndex,
    this.index,
    this.showSource = false,
    this.glassRow = true,
    this.onRemove,
    this.dense = false,
  });

  final Song song;
  final VoidCallback? onTap;
  final bool? showIndex;
  final int? index;

  /// 副标题是否带平台名（iOS 无此字段；搜索结果跨平台时保留）。
  final bool showSource;

  /// 为行添加玻璃底（二级列表页统一风格）；分组列表内传 false 只画分隔线。
  final bool glassRow;
  final bool dense;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final playback = ref.watch(playerStateProvider).asData?.value;
    final current = playback?.currentSong?.identityKey == song.identityKey;
    final playing = current && (playback?.playing ?? false);
    final subtitle = song.isLocal
        ? [
            l10n.localFile,
            if (song.artists.isNotEmpty) song.artists,
          ].join(' · ')
        : (showSource && song.artists.isNotEmpty
              ? '${l10n.platformName(song.source)} · ${song.artists}'
              : (song.artists.isNotEmpty ? song.artists : song.album));

    final row = GlassPressable(
      scale: 0.985,
      onTap: onTap,
      onLongPress: () => _showSongActions(context, ref, song),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: dense ? 4 : 6),
        child: Row(
          children: [
            if (showIndex == true)
              SizedBox(
                width: 22,
                child: Text(
                  '${(index ?? 0) + 1}',
                  style: GlassFont.of(
                    context,
                    13,
                    GlassFontWeight.medium,
                    color: tokens.secondary,
                    letterSpacing: 0,
                  ),
                ),
              ),
            GlassCover(url: song.coverUrl, size: 46, radius: GlassRadius.cover),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          song.name.isEmpty ? '—' : song.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GlassFont.of(
                            context,
                            15,
                            current
                                ? GlassFontWeight.semibold
                                : GlassFontWeight.regular,
                            color: current ? tokens.accent : tokens.label,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      if (song.isVip) ...[
                        const SizedBox(width: 6),
                        VipBadge(label: l10n.vip),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle.isEmpty ? '—' : subtitle,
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
            if (playing)
              const NowPlayingIndicator()
            else if (song.duration > 0)
              Text(
                formatSongDuration(song.duration),
                style: GlassFont.of(
                  context,
                  12,
                  GlassFontWeight.regular,
                  color: tokens.secondary,
                  letterSpacing: 0,
                  monospaced: true,
                ),
              ),
            if (onRemove != null) ...[
              const SizedBox(width: 2),
              IconButton(
                tooltip: l10n.removeSong,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: onRemove,
                icon: Icon(
                  Icons.remove_circle_outline_rounded,
                  size: 18,
                  color: tokens.secondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (!glassRow) return row;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: GlassPane(
        borderRadius: BorderRadius.circular(16),
        shadows: const [],
        strokeWidth: 0.5,
        child: row,
      ),
    );
  }
}

/// 长按操作单（iOS `SongCell` contextMenu + 更多操作）：下一首播放 / 立即播放 / 加入播放队列 /
/// 添加到歌单 / 下载歌曲 / 查看歌手主页 / 查看专辑 / 查看评论 / 收藏。
Future<void> _showSongActions(
  BuildContext context,
  WidgetRef ref,
  Song song,
) async {
  final l10n = AppLocalizations.of(context);
  final isLocal = song.isLocal;
  final showComments = !isLocal && canViewComments(song);
  final showAlbum = !isLocal && hasAlbumReference(song);
  final action = await showGlassSheet<String>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: Text(
                  song.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: GlassFont.of(
                    sheetContext,
                    15,
                    GlassFontWeight.semibold,
                  ),
                ),
              ),
              _actionTile(
                sheetContext,
                Icons.playlist_play_rounded,
                l10n.playNext,
                'next',
              ),
              _actionTile(
                sheetContext,
                Icons.play_arrow_rounded,
                l10n.playNow,
                'playNow',
              ),
              _actionTile(
                sheetContext,
                Icons.queue_music_rounded,
                l10n.addToQueue,
                'queue',
              ),
              _actionTile(
                sheetContext,
                Icons.library_add_rounded,
                l10n.addToPlaylist,
                'playlist',
              ),
              if (!isLocal)
                _actionTile(
                  sheetContext,
                  Icons.download_rounded,
                  l10n.downloadSong,
                  'download',
                ),
              if (!isLocal)
                _actionTile(
                  sheetContext,
                  Icons.person_rounded,
                  l10n.viewArtist,
                  'artist',
                ),
              if (showAlbum)
                _actionTile(
                  sheetContext,
                  Icons.album_rounded,
                  l10n.viewAlbum,
                  'album',
                ),
              if (showComments)
                _actionTile(
                  sheetContext,
                  Icons.chat_bubble_outline_rounded,
                  l10n.viewComments,
                  'comments',
                ),
              _actionTile(
                sheetContext,
                Icons.favorite_border_rounded,
                l10n.favorite,
                'favorite',
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'next':
      await ref.read(audioHandlerProvider).enqueue([song], next: true);
    case 'playNow':
      // iOS：在当前队列中则从该首开始播整个队列，否则单曲播放。
      final handler = ref.read(audioHandlerProvider);
      final queue =
          ref.read(playerStateProvider).asData?.value.queue ?? const <Song>[];
      final index = queue.indexWhere(
        (item) => item.identityKey == song.identityKey,
      );
      if (index >= 0) {
        await handler.playQueue(queue, startIndex: index);
      } else {
        await handler.playQueue([song]);
      }
    case 'queue':
      await ref.read(audioHandlerProvider).enqueue([song]);
    case 'playlist':
      await showAddToPlaylistSheet(context, ref, song);
    case 'download':
      await showDownloadQualityPicker(context, ref, song);
    case 'artist':
      await showArtistHomeForSong(context, song);
    case 'album':
      await showAlbumDetailForSong(context, song);
    case 'comments':
      await showCommentsSheet(context, song);
    case 'favorite':
      final library = ref.read(libraryProvider.notifier);
      final applied = await library.toggleFavoriteWithSync(song);
      if (!context.mounted) return;
      if (!applied) {
        showGlassToast(context, l10n.likesSyncFailed);
      } else {
        showGlassToast(
          context,
          library.isFavorite(song) ? l10n.favorite : l10n.unfavorite,
        );
      }
  }
}

Widget _actionTile(
  BuildContext context,
  IconData icon,
  String title,
  String value,
) {
  final tokens = context.glass;
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: GlassPressable(
      onTap: () => Navigator.of(context).pop(value),
      child: GlassPane(
        borderRadius: BorderRadius.circular(16),
        shadows: const [],
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 16, color: tokens.accent, weight: 600),
            const SizedBox(width: 12),
            Text(
              title,
              style: GlassFont.of(context, 15, GlassFontWeight.medium),
            ),
          ],
        ),
      ),
    ),
  );
}

/// iOS `AddToLocalPlaylistSheet`：选择本地歌单 / 新建并加入。
Future<void> showAddToPlaylistSheet(
  BuildContext context,
  WidgetRef ref,
  Song song,
) async {
  final l10n = AppLocalizations.of(context);
  final target = await showGlassSheet<String>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => Consumer(
      builder: (context, innerRef, _) {
        final playlists = innerRef.watch(
          libraryProvider.select((state) => state.playlists),
        );
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: Text(
                    l10n.addToPlaylist,
                    style: GlassFont.of(context, 19, GlassFontWeight.bold),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final playlist in playlists)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: GlassPressable(
                            scale: 0.985,
                            onTap: () =>
                                Navigator.of(sheetContext).pop(playlist.id),
                            child: GlassPane(
                              borderRadius: BorderRadius.circular(16),
                              shadows: const [],
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  const LocalPlaylistTile(size: 40, radius: 10),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          playlist.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GlassFont.of(
                                            context,
                                            15,
                                            GlassFontWeight.medium,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          l10n.localSongCount(
                                            playlist.songs.length,
                                          ),
                                          style: GlassFont.of(
                                            context,
                                            11,
                                            GlassFontWeight.regular,
                                            color: context.glass.secondary,
                                            letterSpacing: 0,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.add_circle_rounded,
                                    size: 15,
                                    color: context.glass.accent,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (playlists.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 4,
                          ),
                          child: Text(
                            l10n.noLocalPlaylistsHint,
                            style: GlassFont.of(
                              context,
                              13,
                              GlassFontWeight.regular,
                              color: context.glass.secondary,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      GlassPressable(
                        scale: 0.985,
                        onTap: () => Navigator.of(sheetContext).pop('__new__'),
                        child: GlassPane(
                          borderRadius: BorderRadius.circular(16),
                          shadows: const [],
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.add_circle_outline_rounded,
                                size: 18,
                                color: context.glass.accent,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                l10n.createPlaylistAndAdd,
                                style: GlassFont.of(
                                  context,
                                  15,
                                  GlassFontWeight.medium,
                                  color: context.glass.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (target == null || !context.mounted) return;
  final notifier = ref.read(libraryProvider.notifier);
  if (target == '__new__') {
    final created = await _createLocalPlaylist(context, ref);
    if (created == null) return;
    await notifier.addToPlaylist(created.id, song);
    if (context.mounted) {
      showGlassToast(context, l10n.createdAndAdded(created.name));
    }
    return;
  }
  await notifier.addToPlaylist(target, song);
  final name = ref
      .read(libraryProvider)
      .playlists
      .where((p) => p.id == target)
      .firstOrNull
      ?.name;
  if (context.mounted) {
    showGlassToast(context, l10n.addedToPlaylistName(name ?? ''));
  }
}

/// 本地歌单占位封面：强调色渐变方块 + 音符列表图标。
class LocalPlaylistTile extends StatelessWidget {
  const LocalPlaylistTile({
    super.key,
    this.size = 56,
    this.radius = 12,
    this.iconSize,
  });

  final double size;
  final double radius;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tokens.accent.withValues(alpha: 0.75),
            tokens.accent.withValues(alpha: 0.35),
          ],
        ),
      ),
      child: Icon(
        Icons.queue_music_rounded,
        size: iconSize ?? size * 0.36,
        color: Colors.white,
        weight: 600,
      ),
    );
  }
}

Future<LocalPlaylist?> _createLocalPlaylist(
  BuildContext context,
  WidgetRef ref,
) async {
  final l10n = AppLocalizations.of(context);
  final controller = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (dialogContext) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.createPlaylist,
              textAlign: TextAlign.center,
              style: GlassFont.of(dialogContext, 17, GlassFontWeight.semibold),
            ),
            const SizedBox(height: 14),
            GlassPane(
              borderRadius: BorderRadius.circular(14),
              fill: context.glass.chipFill,
              stroke: Colors.transparent,
              shadows: const [],
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                controller: controller,
                autofocus: true,
                style: GlassFont.of(
                  dialogContext,
                  15,
                  GlassFontWeight.regular,
                  letterSpacing: 0,
                ),
                decoration: InputDecoration(
                  hintText: l10n.playlistName,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(l10n.cancel),
                  ),
                ),
                Container(width: 1, height: 28, color: context.glass.hairline),
                Expanded(
                  child: TextButton(
                    onPressed: () =>
                        Navigator.of(dialogContext).pop(controller.text),
                    style: TextButton.styleFrom(
                      foregroundColor: context.glass.accent,
                    ),
                    child: Text(
                      l10n.create,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (name == null || name.trim().isEmpty) return null;
  return ref.read(libraryProvider.notifier).createPlaylist(name);
}

/// 横滑歌单卡（118pt 封面，iOS 卡片圆角 18）。
class PlaylistCard extends StatelessWidget {
  const PlaylistCard({super.key, required this.playlist, this.onTap});

  final Playlist playlist;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    final subtitle = playlist.trackCount > 0
        ? l10n.songCount(playlist.trackCount)
        : playlist.creatorName;
    return GlassPressable(
      scale: 0.96,
      onTap: onTap ?? () => _open(context, playlist),
      child: SizedBox(
        width: 118,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GlassCover(
              url: playlist.coverUrl,
              size: 118,
              radius: GlassRadius.halfCard,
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
                letterSpacing: -0.2,
                height: 1.25,
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle,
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
      ),
    );
  }
}

void _open(BuildContext context, Playlist playlist) {
  context.push(
    '/collection',
    extra: CollectionRef(
      source: playlist.source,
      id: playlist.id,
      name: playlist.name,
      coverUrl: playlist.coverUrl,
    ),
  );
}

/// 歌单列表行（搜索结果 / 歌单列表）：56pt 封面 + 名称 15 中等 + 首数 12。
class PlaylistListTile extends StatelessWidget {
  const PlaylistListTile({
    super.key,
    required this.playlist,
    this.onTap,
    this.glassRow = true,
  });

  final Playlist playlist;
  final VoidCallback? onTap;
  final bool glassRow;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    final subtitle = [
      if (playlist.trackCount > 0) l10n.songCount(playlist.trackCount),
      playlist.creatorName,
    ].where((text) => text.isNotEmpty).join(' · ');
    final row = GlassPressable(
      scale: 0.985,
      onTap: onTap ?? () => _open(context, playlist),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            GlassCover(url: playlist.coverUrl, size: 56, radius: 12),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    playlist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      15,
                      GlassFontWeight.medium,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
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
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: tokens.secondary.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
    if (!glassRow) return row;
    return GlassPane(
      borderRadius: BorderRadius.circular(16),
      shadows: const [],
      strokeWidth: 0.5,
      child: row,
    );
  }
}
