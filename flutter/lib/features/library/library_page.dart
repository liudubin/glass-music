import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/accounts/account_repository.dart';
import '../../data/api/api_exception.dart';
import '../../data/api/api_providers.dart';
import '../../data/api/qq_api.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../auth/login_sheet.dart';
import '../collection/collection_ref.dart';
import '../collection/ios_playlist_scaffold.dart';
import '../common/brand_icon.dart';
import '../common/platform_picker_sheet.dart';
import '../common/song_tile.dart';
import 'local_music_page.dart';
import 'local_playlist_page.dart';

/// 当前平台的云端歌单（iOS `AuthStore.loadLibrary` / QQ / 酷狗 `userPlaylists`）。
/// 未登录时各 API 抛出 `ApiException.unauthorized`，UI 据此显示登录引导。
/// 关闭 Riverpod 3 的自动退避重试：错误直接展示，由「重试 / 刷新」按钮手动重试（与 iOS 下拉刷新一致）。
final cloudPlaylistsProvider =
    FutureProvider.family<List<Playlist>, SongSource>((ref, source) async {
      switch (source) {
        case SongSource.netease:
          return ref.read(netEaseApiProvider).userPlaylists();
        case SongSource.qq:
          return ref.read(qqMusicApiProvider).userPlaylists();
        case SongSource.kugou:
          return ref.read(kugouMusicApiProvider).userPlaylists();
        case SongSource.plugin:
          return const <Playlist>[];
      }
    }, retry: (retryCount, error) => null);

/// 平台是否支持云端歌单的新建 / 删除（iOS：酷狗两个接口都没有）。
bool cloudPlaylistCanModify(SongSource source) =>
    source == SongSource.netease || source == SongSource.qq;

/// 平台「我喜欢的音乐」占位：网易云 `specialType == 5`，QQ 固定 id `qqLikedPlaylistId`。
bool isLikedPlaylist(Playlist playlist) =>
    (playlist.source == SongSource.netease && playlist.specialType == 5) ||
    (playlist.source == SongSource.qq &&
        playlist.id == QQMusicApi.qqLikedPlaylistId);

/// 与 iOS `LibraryView`（Apple 简洁外观）一致：34pt 粗体强调色「音乐库」+ 下箭头、12pt 副标题、1pt 分隔线，
/// 平台分段胶囊，30pt 板块间距；本地音乐库 / 我的歌单（当前平台云端歌单）/ 最近播放 / 音乐收藏 分组玻璃卡片。
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  SongSource _platform = SongSource.netease;

  Future<void> _pickPlatform() async {
    final selected = await showPlatformPickerSheet(context, current: _platform);
    if (!mounted || selected == null || selected == _platform) return;
    setState(() => _platform = selected);
  }

  // ---- 登录态 ---------------------------------------------------------------

  /// 账号仓库加载中返回 null（避免登录态未知时闪现「登录」引导）。
  bool? _isLoggedIn(SongSource source) {
    final accounts = ref.read(accountRepositoryProvider);
    if (accounts.isLoading) return null;
    return switch (source) {
      SongSource.netease => ref.read(netEaseApiProvider).isLoggedIn,
      SongSource.qq => ref.read(qqMusicApiProvider).isLoggedIn,
      SongSource.kugou => ref.read(kugouMusicApiProvider).isLoggedIn,
      SongSource.plugin => false,
    };
  }

  Future<void> _login() async {
    final platform = _platform;
    await showLoginSheet(context, platform);
    if (!mounted) return;
    if (_isLoggedIn(platform) == true) {
      ref.invalidate(cloudPlaylistsProvider(platform));
    }
  }

  // ---- 本地歌单 ---------------------------------------------------------------

  Future<void> _createPlaylist() async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _NameDialog(
        title: l10n.createPlaylist,
        hint: l10n.playlistName,
        controller: controller,
        confirmLabel: l10n.create,
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    final created = await ref
        .read(libraryProvider.notifier)
        .createPlaylist(name);
    if (!mounted) return;
    showGlassToast(context, l10n.playlistCreated(created.name));
  }

  Future<void> _renamePlaylist(LocalPlaylist playlist) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController(text: playlist.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _NameDialog(
        title: l10n.rename,
        hint: l10n.playlistName,
        controller: controller,
        confirmLabel: l10n.confirm,
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    await ref.read(libraryProvider.notifier).renamePlaylist(playlist.id, name);
  }

  Future<void> _deletePlaylist(LocalPlaylist playlist) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showGlassConfirm(
      context,
      title: l10n.deletePlaylist,
      message: playlist.name,
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref.read(libraryProvider.notifier).deletePlaylist(playlist.id);
    if (!mounted) return;
    showGlassToast(context, l10n.playlistDeleted);
  }

  // ---- 云端歌单（当前平台） -----------------------------------------------------

  Future<void> _createCloudPlaylist() async {
    final l10n = AppLocalizations.of(context);
    final platform = _platform;
    if (!cloudPlaylistCanModify(platform)) return;
    if (_isLoggedIn(platform) != true) {
      await _login();
      return;
    }
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _NameDialog(
        title: l10n.createPlaylist,
        hint: l10n.playlistName,
        message: l10n.cloudCreateHint(l10n.platformName(platform)),
        controller: controller,
        confirmLabel: l10n.create,
      ),
    );
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty || !mounted) return;
    String? error;
    try {
      switch (platform) {
        case SongSource.netease:
          await ref.read(netEaseApiProvider).createPlaylist(trimmed);
        case SongSource.qq:
          final ok = await ref.read(qqMusicApiProvider).createPlaylist(trimmed);
          if (!ok) error = l10n.createPlaylistFailed;
        case SongSource.kugou:
        case SongSource.plugin:
          break;
      }
    } on ApiException catch (e) {
      error = e.message;
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    if (error != null) {
      showGlassToast(context, '${l10n.createPlaylistFailed}：$error');
      return;
    }
    showGlassToast(context, l10n.playlistCreated(trimmed));
    ref.invalidate(cloudPlaylistsProvider(platform));
  }

  Future<void> _deleteCloudPlaylist(Playlist playlist) async {
    final l10n = AppLocalizations.of(context);
    if (!cloudPlaylistCanModify(playlist.source) || isLikedPlaylist(playlist)) {
      return;
    }
    final confirmed = await showGlassConfirm(
      context,
      title: l10n.deletePlaylist,
      message: l10n.deletePlaylistConfirm(playlist.name),
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    var ok = false;
    String? error;
    try {
      switch (playlist.source) {
        case SongSource.netease:
          ok = await ref.read(netEaseApiProvider).deletePlaylist(playlist.id);
        case SongSource.qq:
          ok = await ref.read(qqMusicApiProvider).deletePlaylist(playlist.id);
        case SongSource.kugou:
        case SongSource.plugin:
          break;
      }
    } on ApiException catch (e) {
      error = e.message;
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    if (error != null) {
      showGlassToast(context, '${l10n.deletePlaylistFailed}：$error');
      return;
    }
    if (!ok) {
      showGlassToast(context, l10n.deletePlaylistFailed);
      return;
    }
    showGlassToast(context, l10n.playlistDeleted);
    ref.invalidate(cloudPlaylistsProvider(playlist.source));
  }

  Future<void> _showCloudPlaylistActions(Playlist playlist) async {
    final l10n = AppLocalizations.of(context);
    await showGlassSheet<void>(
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
                  playlist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GlassFont.of(
                    sheetContext,
                    15,
                    GlassFontWeight.semibold,
                  ),
                ),
              ),
              _SheetAction(
                icon: Icons.delete_outline_rounded,
                label: l10n.deletePlaylist,
                destructive: true,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _deleteCloudPlaylist(playlist);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openCloudPlaylist(Playlist playlist) {
    // QQ「我的喜欢」是本地收藏的占位歌单，不走云端接口
    if (playlist.source == SongSource.qq &&
        playlist.id == QQMusicApi.qqLikedPlaylistId) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const LocalFavoritesPage(source: SongSource.qq),
        ),
      );
      return;
    }
    context.push(
      '/collection',
      extra: CollectionRef(
        source: playlist.source,
        id: playlist.id,
        name: playlist.name.isEmpty
            ? AppLocalizations.of(context).playlist
            : playlist.name,
        coverUrl: playlist.coverUrl,
      ),
    );
  }

  // ---- 最近播放 ---------------------------------------------------------------

  Future<void> _showHistorySheet() async {
    final l10n = AppLocalizations.of(context);
    await showGlassSheet<void>(
      context,
      isScrollControlled: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.74,
        child: Consumer(
          builder: (context, innerRef, _) {
            final history = innerRef.watch(libraryProvider).history;
            return Column(
              children: [
                _SheetHeader(
                  title: l10n.history,
                  trailing: history.isEmpty ? null : l10n.clearAll,
                  onTrailing: () =>
                      innerRef.read(libraryProvider.notifier).clearHistory(),
                  onClose: () => Navigator.of(sheetContext).pop(),
                ),
                Expanded(
                  child: history.isEmpty
                      ? Center(
                          child: GlassEmptyState(
                            icon: Icons.history_rounded,
                            text: l10n.emptyHistory,
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                          itemCount: history.length,
                          itemBuilder: (context, index) {
                            final song = history[index];
                            return SongTile(
                              song: song,
                              showSource: true,
                              onTap: () => innerRef
                                  .read(audioHandlerProvider)
                                  .playQueue(history, startIndex: index),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ---- 布局 -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final library = ref.watch(libraryProvider);
    // 账号变化（登录 / 切换 / 退出）时重建，以及时反映云端歌单登录态
    ref.watch(accountRepositoryProvider);
    final favorites = library.favorites[_platform] ?? const <Song>[];
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, kGlassDockReserve),
          children: [
            _AppleHeader(
              platform: _platform,
              onPick: _pickPlatform,
              subtitle: _subtitle(l10n),
            ),
            const SizedBox(height: 30),
            GlassProviderPicker(
              items: kGlassPlatforms,
              selected: _platform,
              onChanged: (platform) => setState(() => _platform = platform),
            ),
            const SizedBox(height: 30),
            _localPlaylistsSection(l10n, library.playlists),
            const SizedBox(height: 30),
            _cloudPlaylistsSection(l10n, _platform),
            const SizedBox(height: 30),
            _historySection(l10n, library.history),
            const SizedBox(height: 30),
            _favoritesSection(l10n, favorites, _platform),
          ],
        ),
      ),
    );
  }

  String _subtitle(AppLocalizations l10n) => switch (_platform) {
    SongSource.netease => l10n.librarySubtitleNetease,
    SongSource.qq => l10n.librarySubtitleQQ,
    _ => l10n.librarySubtitleKugou,
  };

  // 本地音乐库：本机歌单（新建 / 重命名 / 删除），iOS `LocalMusicSection`
  Widget _localPlaylistsSection(
    AppLocalizations l10n,
    List<LocalPlaylist> playlists,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: GlassSectionHeader(
                title: l10n.localMusicLibrary,
                large: false,
              ),
            ),
            GlassIconButton(
              tooltip: l10n.createPlaylist,
              icon: Icons.add_rounded,
              size: 32,
              iconSize: 18,
              foreground: context.glass.accent,
              onPressed: _createPlaylist,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _LocalMusicImportRow(onTap: _openLocalMusic),
        const SizedBox(height: 10),
        if (playlists.isEmpty)
          GlassEmptyState(
            icon: Icons.storage_rounded,
            text: l10n.emptyLocalPlaylists,
          )
        else
          _GroupCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < playlists.length; i++) ...[
                  if (i > 0) const _RowDivider(leading: 14),
                  _LocalPlaylistRow(
                    playlist: playlists[i],
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            LocalPlaylistPage(playlistId: playlists[i].id),
                      ),
                    ),
                    onRename: () => _renamePlaylist(playlists[i]),
                    onDelete: () => _deletePlaylist(playlists[i]),
                  ),
                ],
                const _RowDivider(leading: 14),
                _NewPlaylistRow(onTap: _createPlaylist),
              ],
            ),
          ),
      ],
    );
  }

  /// 我的歌单（当前平台云端歌单，iOS `playlistsSection` / `qqPlaylistsSection` / `kugouPlaylistsSection`）。
  Widget _cloudPlaylistsSection(AppLocalizations l10n, SongSource platform) {
    final canModify = cloudPlaylistCanModify(platform);
    final loggedIn = _isLoggedIn(platform);
    final subtitle = l10n.platformName(platform);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: GlassSectionHeader(
                title: l10n.myCloudPlaylists,
                large: false,
              ),
            ),
            if (loggedIn == true)
              GlassIconButton(
                tooltip: l10n.refresh,
                icon: Icons.refresh_rounded,
                size: 32,
                iconSize: 18,
                foreground: context.glass.secondary,
                onPressed: () =>
                    ref.invalidate(cloudPlaylistsProvider(platform)),
              ),
            if (loggedIn == true && canModify) ...[
              const SizedBox(width: 4),
              GlassIconButton(
                tooltip: l10n.createPlaylist,
                icon: Icons.add_rounded,
                size: 32,
                iconSize: 18,
                foreground: context.glass.accent,
                onPressed: _createCloudPlaylist,
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        if (loggedIn == null)
          const GlassLoadingState(label: '')
        else if (loggedIn == false)
          _CloudLoginState(platform: platform, onLogin: _login)
        else
          Consumer(
            builder: (context, ref, _) {
              final async = ref.watch(cloudPlaylistsProvider(platform));
              return async.when(
                skipLoadingOnReload: true,
                skipLoadingOnRefresh: true,
                loading: () => GlassLoadingState(label: l10n.syncing),
                error: (error, _) =>
                    error is ApiException && error.isUnauthorized
                    ? _CloudLoginState(platform: platform, onLogin: _login)
                    : GlassErrorState(
                        message: '$error',
                        onRetry: () =>
                            ref.invalidate(cloudPlaylistsProvider(platform)),
                      ),
                data: (playlists) {
                  final rows = playlists
                      .where((item) => item.id > 0 || isLikedPlaylist(item))
                      .toList(growable: false);
                  if (rows.isEmpty) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GlassEmptyState(
                          icon: Icons.queue_music_rounded,
                          text: l10n.searchNotFound,
                        ),
                        if (canModify)
                          _GroupCard(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: _NewPlaylistRow(
                              onTap: _createCloudPlaylist,
                              subtitle: subtitle,
                            ),
                          ),
                      ],
                    );
                  }
                  return _GroupCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        for (var i = 0; i < rows.length; i++) ...[
                          if (i > 0) const _RowDivider(leading: 14),
                          _CloudPlaylistRow(
                            playlist: rows[i],
                            onTap: () => _openCloudPlaylist(rows[i]),
                            onMore: canModify && !isLikedPlaylist(rows[i])
                                ? () => _showCloudPlaylistActions(rows[i])
                                : null,
                          ),
                        ],
                        if (canModify) ...[
                          const _RowDivider(leading: 14),
                          _NewPlaylistRow(
                            onTap: _createCloudPlaylist,
                            subtitle: subtitle,
                          ),
                        ],
                      ],
                    ),
                  );
                },
              );
            },
          ),
      ],
    );
  }

  Widget _historySection(AppLocalizations l10n, List<Song> history) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassSectionHeader(
          title: l10n.recentlyPlayed,
          large: false,
          trailing: history.isEmpty ? null : l10n.viewAll,
          onTrailingTap: history.isEmpty ? null : _showHistorySheet,
        ),
        const SizedBox(height: 10),
        if (history.isEmpty)
          GlassEmptyState(icon: Icons.history_rounded, text: l10n.emptyHistory)
        else
          _GroupCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < history.length && i < 5; i++) ...[
                  if (i > 0) const _RowDivider(leading: 0),
                  SongTile(
                    song: history[i],
                    glassRow: false,
                    showSource: true,
                    onTap: () => ref
                        .read(audioHandlerProvider)
                        .playQueue(history, startIndex: i),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  void _openLocalMusic() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const LocalMusicPage()));
  }

  Future<void> _syncFavorites() async {
    final l10n = AppLocalizations.of(context);
    final outcome = await ref
        .read(libraryProvider.notifier)
        .syncFavoritesFromCloud();
    if (!mounted) return;
    showGlassToast(
      context,
      outcome.hasFailure ? l10n.likesSyncFailed : l10n.likesSynced,
    );
  }

  Widget _favoritesSection(
    AppLocalizations l10n,
    List<Song> favorites,
    SongSource platform,
  ) {
    final canCloudSync =
        (platform == SongSource.netease || platform == SongSource.qq) &&
        _isLoggedIn(platform) == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassSectionHeader(
          title: l10n.musicFavorites,
          large: false,
          trailing: canCloudSync ? l10n.cloudFavorites : null,
          onTrailingTap: canCloudSync ? _syncFavorites : null,
        ),
        const SizedBox(height: 10),
        if (favorites.isEmpty)
          GlassEmptyState(
            icon: Icons.favorite_border_rounded,
            text: l10n.emptyFavorites,
          )
        else
          _GroupCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < favorites.length; i++) ...[
                  if (i > 0) const _RowDivider(leading: 0),
                  SongTile(
                    song: favorites[i],
                    glassRow: false,
                    showSource: true,
                    onTap: () => ref
                        .read(audioHandlerProvider)
                        .playQueue(favorites, startIndex: i),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// QQ「我的喜欢」占位歌单打开的本地收藏页（云端 `playlistSongs(-201)` 不可用，iOS 同样回退到本地收藏）。
class LocalFavoritesPage extends ConsumerWidget {
  const LocalFavoritesPage({super.key, required this.source});

  final SongSource source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final songs = ref.watch(
      libraryProvider.select((state) => state.favoritesOf(source)),
    );
    return GlassPageScaffold(
      title: l10n.likedPlaylist,
      body: IosPlaylistScaffold(
        title: l10n.likedPlaylist,
        songs: songs,
        creatorName: l10n.platformName(source),
      ),
    );
  }
}

/// iOS `appleHeader`：「音乐库」34pt 粗体强调色 + 11pt 下箭头，12pt 中等字重副标题，1pt 分隔线。
class _AppleHeader extends StatelessWidget {
  const _AppleHeader({
    required this.platform,
    required this.onPick,
    required this.subtitle,
  });

  final SongSource platform;
  final VoidCallback onPick;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            GlassPressable(
              scale: 0.97,
              onTap: onPick,
              semanticsLabel: l10n.choosePlatform,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.tabLibrary,
                    style: GlassFont.of(
                      context,
                      34,
                      GlassFontWeight.bold,
                      color: tokens.accent,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: tokens.secondary.withValues(alpha: 0.7),
                    weight: 700,
                  ),
                ],
              ),
            ),
            const Spacer(),
            BrandIcon(platform: platform, size: 28),
          ],
        ),
        const SizedBox(height: 9),
        Text(
          subtitle,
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
        const SizedBox(height: 9),
        Container(height: 1, color: tokens.label.withValues(alpha: 0.10)),
      ],
    );
  }
}

/// 未登录引导（iOS `EmptyStateView("登录…后即可查看你的歌单")`）+ 「登录」玻璃按钮。
class _CloudLoginState extends StatelessWidget {
  const _CloudLoginState({required this.platform, required this.onLogin});

  final SongSource platform;
  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        GlassEmptyState(
          icon: Icons.queue_music_rounded,
          text: l10n.loginToViewPlaylists(l10n.platformName(platform)),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: GlassButton(
            title: l10n.login,
            icon: Icons.login_rounded,
            prominent: true,
            onPressed: onLogin,
          ),
        ),
      ],
    );
  }
}

/// 分组玻璃卡片（iOS `GlassPane` 圆角 22/24 + 卡片阴影）。
class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return GlassPane(
      borderRadius: BorderRadius.circular(22),
      padding: padding,
      child: child,
    );
  }
}

/// iOS 分隔线：`glassComment.opacity(0.12)`。
class _RowDivider extends StatelessWidget {
  const _RowDivider({required this.leading});

  final double leading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: leading),
      child: Container(
        height: 0.7,
        color: context.glass.secondary.withValues(alpha: 0.12),
      ),
    );
  }
}

/// 歌单行通用布局：56pt 封面（圆角 12）+ 15pt 中等字重名称 + 12pt 副标题 + 右箭头 + 可选 ⋯ 更多。
class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({
    required this.cover,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.onLongPress,
    this.onMore,
  });

  final Widget cover;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.985,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            cover,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      15,
                      GlassFontWeight.medium,
                      letterSpacing: -0.2,
                    ),
                  ),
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
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: tokens.secondary.withValues(alpha: 0.6),
              weight: 600,
            ),
            if (onMore != null)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onMore,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.more_horiz_rounded,
                    size: 18,
                    color: tokens.secondary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 本地歌单行：56pt 强调色渐变封面 + 「N 首 · 本机」。
class _LocalPlaylistRow extends StatelessWidget {
  const _LocalPlaylistRow({
    required this.playlist,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  final LocalPlaylist playlist;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _PlaylistRow(
      cover: const LocalPlaylistTile(size: 56, radius: 12, iconSize: 20),
      title: playlist.name,
      subtitle: l10n.localSongCount(playlist.songs.length),
      onTap: onTap,
      onLongPress: () => _showActions(context),
      onMore: () => _showActions(context),
    );
  }

  void _showActions(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    showGlassSheet<void>(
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
                  playlist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GlassFont.of(
                    sheetContext,
                    15,
                    GlassFontWeight.semibold,
                  ),
                ),
              ),
              _SheetAction(
                icon: Icons.edit_outlined,
                label: l10n.rename,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onRename();
                },
              ),
              _SheetAction(
                icon: Icons.delete_outline_rounded,
                label: l10n.delete,
                destructive: true,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onDelete();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 本地音乐库入口：导入本地音乐（从文件导入）/ 打开本地音乐页。
class _LocalMusicImportRow extends StatelessWidget {
  const _LocalMusicImportRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.985,
      onTap: onTap,
      child: GlassPane(
        borderRadius: BorderRadius.circular(22),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: tokens.secondary.withValues(alpha: 0.45),
                  width: 1.2,
                  strokeAlign: BorderSide.strokeAlignInside,
                ),
              ),
              child: Icon(
                Icons.library_music_rounded,
                size: 22,
                color: tokens.accent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.localMusicImport,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      15,
                      GlassFontWeight.medium,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    l10n.importMusicHint,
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
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: tokens.secondary.withValues(alpha: 0.6),
              weight: 600,
            ),
          ],
        ),
      ),
    );
  }
}

/// 云端歌单行：56pt 网络封面（「我喜欢的音乐」带红心角标）+ 「N 首」。
class _CloudPlaylistRow extends StatelessWidget {
  const _CloudPlaylistRow({
    required this.playlist,
    required this.onTap,
    this.onMore,
  });

  final Playlist playlist;
  final VoidCallback onTap;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final liked = isLikedPlaylist(playlist);
    final cover = liked
        ? Stack(
            children: [
              GlassCover(url: playlist.coverUrl, size: 56, radius: 12),
              Positioned(
                right: 4,
                bottom: 4,
                child: Icon(
                  Icons.favorite_rounded,
                  size: 14,
                  weight: 700,
                  color: tokens.danger,
                  shadows: const [Shadow(color: Colors.black54, blurRadius: 3)],
                ),
              ),
            ],
          )
        : GlassCover(url: playlist.coverUrl, size: 56, radius: 12);
    return _PlaylistRow(
      cover: cover,
      title: playlist.name.isEmpty && liked
          ? l10n.likedPlaylist
          : playlist.name,
      subtitle: playlist.trackCount > 0
          ? l10n.songCount(playlist.trackCount)
          : '',
      onTap: onTap,
      onLongPress: onMore,
      onMore: onMore,
    );
  }
}

/// 「新建歌单」行：56pt 虚线方框 + 15pt 中等字重注释色文字（云端新建时副标题显示同步平台）。
class _NewPlaylistRow extends StatelessWidget {
  const _NewPlaylistRow({required this.onTap, this.subtitle});

  final VoidCallback onTap;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return GlassPressable(
      scale: 0.985,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: tokens.secondary.withValues(alpha: 0.45),
                  width: 1.2,
                  strokeAlign: BorderSide.strokeAlignInside,
                ),
              ),
              child: Icon(
                Icons.add_rounded,
                size: 18,
                color: tokens.secondary,
                weight: 500,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.createPlaylist,
                    style: GlassFont.of(
                      context,
                      15,
                      GlassFontWeight.medium,
                      color: tokens.secondary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(
                        context,
                        12,
                        GlassFontWeight.regular,
                        color: tokens.secondary.withValues(alpha: 0.8),
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.title,
    this.trailing,
    this.onTrailing,
    required this.onClose,
  });

  final String title;
  final String? trailing;
  final VoidCallback? onTrailing;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: GlassFont.of(context, 19, GlassFontWeight.bold),
            ),
          ),
          if (trailing != null)
            GlassPressable(
              scale: 0.96,
              onTap: onTrailing,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(
                  trailing!,
                  style: GlassFont.of(
                    context,
                    13,
                    GlassFontWeight.medium,
                    color: tokens.accent,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: AppLocalizations.of(context).close,
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            icon: Icon(Icons.close_rounded, size: 20, color: tokens.secondary),
          ),
        ],
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final color = destructive ? tokens.danger : tokens.label;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassPressable(
        scale: 0.985,
        onTap: onTap,
        child: GlassPane(
          borderRadius: BorderRadius.circular(16),
          shadows: const [],
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 12),
              Text(
                label,
                style: GlassFont.of(
                  context,
                  15,
                  GlassFontWeight.medium,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// iOS alert 风格的文本输入弹窗（17pt 半粗标题 + 可选 13pt 说明 + 玻璃输入框 + 分隔线双按钮）。
class _NameDialog extends StatelessWidget {
  const _NameDialog({
    required this.title,
    required this.hint,
    required this.controller,
    required this.confirmLabel,
    this.message,
  });

  final String title;
  final String hint;
  final String? message;
  final TextEditingController controller;
  final String confirmLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: GlassFont.of(context, 17, GlassFontWeight.semibold),
            ),
            if (message != null && message!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: GlassFont.of(
                  context,
                  13,
                  GlassFontWeight.regular,
                  color: tokens.secondary,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 14),
            GlassPane(
              borderRadius: BorderRadius.circular(14),
              fill: tokens.chipFill,
              stroke: Colors.transparent,
              shadows: const [],
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                controller: controller,
                autofocus: true,
                cursorColor: tokens.accent,
                style: GlassFont.of(
                  context,
                  15,
                  GlassFontWeight.regular,
                  letterSpacing: 0,
                ),
                decoration: InputDecoration(
                  hintText: hint,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onSubmitted: (value) => Navigator.of(context).pop(value),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                ),
                Container(width: 1, height: 28, color: tokens.hairline),
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(controller.text),
                    style: TextButton.styleFrom(foregroundColor: tokens.accent),
                    child: Text(
                      confirmLabel,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
