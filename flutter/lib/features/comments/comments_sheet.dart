import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/api/api_exception.dart';
import '../../data/api/api_providers.dart';
import '../../data/api/qq_api.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../common/song_tile.dart';
import '../media/glass_sheet_widgets.dart';

/// 单页评论条数（网易云 / QQ / 酷狗接口内部各自截断到上限）。
const int kCommentsPageSize = 20;

/// 是否支持查看评论：第三方插件歌曲不支持；QQ 智能盒兜底解析出的哈希 id 无法查评论。
bool canViewComments(Song song) {
  switch (song.source) {
    case SongSource.netease:
    case SongSource.kugou:
      return true;
    case SongSource.qq:
      return QQMusicApi.hasRealSongId(song);
    case SongSource.plugin:
      return false;
  }
}

/// 打开歌曲评论弹层（iOS `CommentsSheet`）：歌曲头部 + 精彩评论 / 最新评论分栏 + 加载更多。
Future<void> showCommentsSheet(BuildContext context, Song song) {
  return showGlassSheet<void>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.86,
      child: CommentsSheet(song: song),
    ),
  );
}

enum CommentsTab { hot, latest }

/// 评论区：首页同时拿到热评（仅首页）与最新评论，「加载更多」只追加最新评论；
/// 热评为空时不显示分栏（与 iOS 只在有热评时才渲染「精彩评论」分组一致）。
class CommentsSheet extends ConsumerStatefulWidget {
  const CommentsSheet({super.key, required this.song});

  final Song song;

  @override
  ConsumerState<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<CommentsSheet> {
  SongCommentPage _page = const SongCommentPage();
  bool _loading = true;
  bool _loadingMore = false;
  bool _moreFailed = false;
  Object? _error;
  int _offset = 0;
  CommentsTab _tab = CommentsTab.hot;

  bool get _unsupported => !canViewComments(widget.song);

  @override
  void initState() {
    super.initState();
    if (_unsupported) {
      _loading = false;
    } else {
      _load();
    }
  }

  Future<SongCommentPage> _fetch(int offset) {
    final song = widget.song;
    switch (song.source) {
      case SongSource.netease:
        return ref
            .read(netEaseApiProvider)
            .commentPage(song, limit: kCommentsPageSize, offset: offset);
      case SongSource.qq:
        return ref
            .read(qqMusicApiProvider)
            .commentPage(song, limit: kCommentsPageSize, offset: offset);
      case SongSource.kugou:
        return ref
            .read(kugouMusicApiProvider)
            .commentPage(song, limit: kCommentsPageSize, offset: offset);
      case SongSource.plugin:
        throw StateError('comments are not supported for plugin songs');
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _fetch(0);
      if (!mounted) return;
      setState(() {
        _page = page;
        _offset = kCommentsPageSize;
        _loading = false;
        _loadingMore = false;
        _moreFailed = false;
        _tab = page.hot.isNotEmpty ? CommentsTab.hot : CommentsTab.latest;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  /// 翻页：追加最新评论并去重；失败时保留已加载内容并提供重试（iOS 会退回整页错误）。
  Future<void> _loadMore() async {
    if (_loadingMore || !_page.hasMore) return;
    setState(() {
      _loadingMore = true;
      _moreFailed = false;
    });
    try {
      final next = await _fetch(_offset);
      if (!mounted) return;
      setState(() {
        final seen = <String>{for (final item in _page.all) item.id};
        _page = SongCommentPage(
          total: next.total > 0 ? next.total : _page.total,
          hot: _page.hot,
          comments: [
            ..._page.comments,
            for (final item in next.comments)
              if (seen.add(item.id)) item,
          ],
          hasMore: next.hasMore,
        );
        _offset += kCommentsPageSize;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _moreFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final showTabs = !_loading && _error == null && _page.hot.isNotEmpty;
    return Column(
      children: [
        GlassSheetHeader(
          title: l10n.comments,
          trailing: [
            GlassIconButton(
              tooltip: l10n.close,
              icon: Icons.close_rounded,
              iconSize: 18,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
        _SongHeader(song: widget.song),
        if (showTabs) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GlassSegmentedControl(
              labels: [l10n.hotComments, l10n.latestComments],
              selectedIndex: _tab.index,
              onChanged: (index) =>
                  setState(() => _tab = CommentsTab.values[index]),
            ),
          ),
          const SizedBox(height: 4),
        ],
        Expanded(child: _body(context)),
      ],
    );
  }

  Widget _body(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_unsupported) {
      return Center(
        child: GlassEmptyState(
          icon: Icons.chat_bubble_outline_rounded,
          text: l10n.commentsUnsupported,
        ),
      );
    }
    if (_loading) {
      return Center(child: GlassLoadingState(label: l10n.loading));
    }
    final error = _error;
    if (error != null) {
      final detail = error is ApiException ? error.message : '$error';
      return Center(
        child: GlassErrorState(
          message: detail.isEmpty
              ? l10n.commentsLoadFailed
              : '${l10n.commentsLoadFailed}\n$detail',
          onRetry: _load,
        ),
      );
    }
    final page = _page;
    if (page.isEmpty && !page.hasMore) {
      return Center(
        child: GlassEmptyState(
          icon: Icons.chat_bubble_outline_rounded,
          text: l10n.noComments,
        ),
      );
    }
    if (_tab == CommentsTab.hot) {
      return _list(l10n, page.hot, paginate: false);
    }
    return _list(l10n, page.comments, paginate: true);
  }

  Widget _list(
    AppLocalizations l10n,
    List<SongComment> items, {
    required bool paginate,
  }) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _CountLine(total: _page.total)),
        if (items.isEmpty && !(paginate && _page.hasMore))
          SliverToBoxAdapter(
            child: GlassEmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              text: l10n.noComments,
            ),
          )
        else
          SliverList.builder(
            itemCount: items.length,
            itemBuilder: (context, index) => CommentRow(comment: items[index]),
          ),
        if (paginate) SliverToBoxAdapter(child: _footer(context)),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }

  /// 列表尾部：加载中 / 失败重试 / 「加载更多」（14pt 半粗强调色，与 iOS 一致）。
  Widget _footer(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Center(child: GlassLoader(size: GlassLoaderSize.compact)),
      );
    }
    if (_moreFailed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.loadFailed,
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.regular,
                color: tokens.secondary,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 8),
            GlassButton(
              title: l10n.retry,
              icon: Icons.refresh_rounded,
              onPressed: _loadMore,
            ),
          ],
        ),
      );
    }
    if (!_page.hasMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: GlassPressable(
          scale: 0.96,
          onTap: _loadMore,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
            child: Text(
              l10n.loadMore,
              style: GlassFont.of(
                context,
                14,
                GlassFontWeight.semibold,
                color: tokens.accent,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 歌曲头部：46pt 封面 + 15pt 半粗歌名 + 12pt 歌手。
class _SongHeader extends StatelessWidget {
  const _SongHeader({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
      child: Row(
        children: [
          GlassCover(url: song.coverUrl, size: 46, radius: GlassRadius.cover),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  song.name.isEmpty ? '—' : song.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GlassFont.of(
                    context,
                    15,
                    GlassFontWeight.semibold,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  song.artists.isNotEmpty ? song.artists : song.album,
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
        ],
      ),
    );
  }
}

/// 首行：「评论 · 总数」（平台未返回总数时只显示「评论」）。
class _CountLine extends StatelessWidget {
  const _CountLine({required this.total});

  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        total > 0 ? '${l10n.comments} · $total' : l10n.comments,
        style: GlassFont.of(
          context,
          12,
          GlassFontWeight.regular,
          color: context.glass.secondary,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

/// iOS `CommentRow`：36pt 圆形头像 + 13pt 中等昵称（热评胶囊）+ 11pt 时间，
/// 14pt 正文，右下角点赞数（文字在后、图标在后），楼中楼回复缩进显示。
class CommentRow extends StatelessWidget {
  const CommentRow({super.key, required this.comment});

  final SongComment comment;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final date = comment.dateTime;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassAvatar(url: comment.avatarUrl, size: 36, iconSize: 14),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        comment.nickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GlassFont.of(
                          context,
                          13,
                          GlassFontWeight.medium,
                          color: tokens.secondary,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                    if (comment.isHot) ...[
                      const SizedBox(width: 8),
                      const _HotBadge(),
                    ],
                    if (date != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        formatCommentTime(date),
                        style: GlassFont.of(
                          context,
                          11,
                          GlassFontWeight.regular,
                          color: tokens.secondary.withValues(alpha: 0.8),
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  comment.content,
                  style: GlassFont.of(
                    context,
                    14,
                    GlassFontWeight.regular,
                    color: tokens.label,
                    height: 1.35,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${comment.likedCount}',
                        style: GlassFont.of(
                          context,
                          11,
                          GlassFontWeight.medium,
                          color: tokens.secondary,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.favorite_rounded,
                        size: 11,
                        color: tokens.secondary,
                      ),
                    ],
                  ),
                ),
                if (comment.replies.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _RepliesBlock(replies: comment.replies),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 热评标记：9pt 粗体白字 + 强调色渐变胶囊。
class _HotBadge extends StatelessWidget {
  const _HotBadge();

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(colors: tokens.accentGradient),
      ),
      child: Text(
        AppLocalizations.of(context).hotCommentBadge,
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

/// 楼中楼回复（QQ `middlecommentcontent`）：缩进的浅色块，首行「N 条回复」。
class _RepliesBlock extends StatelessWidget {
  const _RepliesBlock({required this.replies});

  final List<SongComment> replies;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.chipFill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.repliesCount(replies.length),
            style: GlassFont.of(
              context,
              11,
              GlassFontWeight.semibold,
              color: tokens.secondary,
              letterSpacing: 0,
            ),
          ),
          for (final reply in replies)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reply.nickname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      12,
                      GlassFontWeight.semibold,
                      color: tokens.secondary,
                      letterSpacing: 0,
                    ),
                  ),
                  if (reply.content.isNotEmpty)
                    Text(
                      reply.content,
                      style: GlassFont.of(
                        context,
                        13,
                        GlassFontWeight.regular,
                        color: tokens.label,
                        height: 1.3,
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
