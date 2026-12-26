import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../core/widgets/glass_sticker.dart';
import '../../data/accounts/account_repository.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../auth/login_sheet.dart';
import '../common/brand_icon.dart';
import '../common/song_tile.dart';

/// 与 iOS `ProfileView` 一致：「我的」34pt 粗体强调色 + 主题切换 / 设置图标 + 1pt 分隔线，
/// 28pt 圆角资料卡（72pt 头像 + 21pt 昵称 + ID 胶囊 + 三项统计），2×2 功能卡，版本 / 说明脚注。
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  late final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

  void _cycleTheme(ThemeMode current) {
    final next = switch (current) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    ref.read(settingsProvider.notifier).setThemeMode(next);
    final l10n = AppLocalizations.of(context);
    showGlassToast(context, l10n.themeModeToast(l10n.themeModeName(next)));
  }

  Future<void> _showAccountHub() async {
    await showGlassSheet<void>(
      context,
      isScrollControlled: true,
      builder: (sheetContext) => const AccountHubSheet(),
    );
  }

  Future<void> _showFavoritesSheet() async {
    final l10n = AppLocalizations.of(context);
    await showGlassSheet<void>(
      context,
      isScrollControlled: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.74,
        child: Consumer(
          builder: (context, innerRef, _) {
            final library = innerRef.watch(libraryProvider);
            final songs = <Song>[
              for (final platform in SongSource.values)
                ...?library.favorites[platform],
            ];
            return Column(
              children: [
                _SheetHeader(
                  title: l10n.musicFavorites,
                  onClose: () => Navigator.of(sheetContext).pop(),
                ),
                Expanded(
                  child: songs.isEmpty
                      ? Center(
                          child: GlassEmptyState(
                            icon: Icons.favorite_border_rounded,
                            text: l10n.emptyFavorites,
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                          itemCount: songs.length,
                          itemBuilder: (context, index) {
                            final song = songs[index];
                            return SongTile(
                              song: song,
                              showSource: true,
                              onTap: () => innerRef
                                  .read(audioHandlerProvider)
                                  .playQueue(songs, startIndex: index),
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final library = ref.watch(libraryProvider);
    final settings = ref.watch(settingsProvider);
    final accounts =
        ref.watch(accountRepositoryProvider).asData?.value ??
        const <GlassAccount>[];
    final account = accounts.isEmpty ? null : accounts.first;
    final repository = ref.read(accountRepositoryProvider.notifier);
    final loggedIn = accounts.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, kGlassDockReserve),
          children: [
            _ProfileHeader(
              themeMode: settings.themeMode,
              onCycleTheme: () => _cycleTheme(settings.themeMode),
            ),
            const SizedBox(height: 16),
            _ProfileCard(
              account: account,
              loggedIn: loggedIn,
              statusLine: _statusLine(l10n, repository, accounts),
              listeningSeconds: library.totalListeningSeconds,
              historyCount: library.history.length,
              favoritesCount: library.favoriteCount,
              onTap: _showAccountHub,
            ),
            const SizedBox(height: 16),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.52,
              children: [
                _QuickEntryCard(
                  slot: GlassStickerSlot.fav,
                  fallback: Icons.favorite_rounded,
                  title: l10n.musicFavorites,
                  subtitle: library.favoriteCount == 0
                      ? l10n.emptyFavorites
                      : l10n.songCount(library.favoriteCount),
                  onTap: _showFavoritesSheet,
                ),
                _QuickEntryCard(
                  slot: GlassStickerSlot.history,
                  fallback: Icons.history_rounded,
                  title: l10n.history,
                  subtitle: library.history.isEmpty
                      ? l10n.emptyHistory
                      : l10n.songCount(library.history.length),
                  onTap: _showHistorySheet,
                ),
                _QuickEntryCard(
                  slot: GlassStickerSlot.theme,
                  fallback: Icons.palette_rounded,
                  title: l10n.themeAndAppearance,
                  subtitle:
                      '${l10n.themeModeName(settings.themeMode)} · ${l10n.accentName(settings.accent)}',
                  onTap: () => context.push('/settings'),
                ),
                _QuickEntryCard(
                  slot: GlassStickerSlot.profile,
                  fallback: Icons.manage_accounts_rounded,
                  title: l10n.accountsAndLogin,
                  subtitle: loggedIn
                      ? _statusLine(l10n, repository, accounts)
                      : l10n.loginAccountsHint,
                  onTap: _showAccountHub,
                ),
              ],
            ),
            const SizedBox(height: 16),
            FutureBuilder<PackageInfo>(
              future: _packageInfo,
              builder: (context, snapshot) =>
                  _Footer(version: snapshot.data?.version),
            ),
          ],
        ),
      ),
    );
  }

  String _statusLine(
    AppLocalizations l10n,
    AccountRepository repository,
    List<GlassAccount> accounts,
  ) {
    final parts = <String>[];
    for (final platform in const [
      SongSource.netease,
      SongSource.qq,
      SongSource.kugou,
    ]) {
      final active = repository.activeAccount(platform, accounts);
      if (active == null) continue;
      parts.add(
        '${platform.shortName(l10n)} ${active.nickname.isEmpty ? active.userId : active.nickname}',
      );
    }
    if (parts.isEmpty) return l10n.loginSyncHint;
    return parts.join(' · ');
  }
}

/// 顶部：「我的」+ 40pt 主题按钮（月亮贴纸 / 符号）+ 38pt 设置贴纸 + 1pt 分隔线。
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.themeMode, required this.onCycleTheme});

  final ThemeMode themeMode;
  final VoidCallback onCycleTheme;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              l10n.tabProfile,
              style: GlassFont.of(
                context,
                34,
                GlassFontWeight.bold,
                color: tokens.accent,
                letterSpacing: -0.6,
              ),
            ),
            const Spacer(),
            Consumer(
              builder: (context, ref, _) {
                final style = ref.watch(
                  settingsProvider.select((state) => state.iconStyle),
                );
                return GlassPressable(
                  scale: 0.92,
                  onTap: onCycleTheme,
                  semanticsLabel:
                      '${l10n.themeMode} · ${l10n.themeModeName(themeMode)}',
                  child: GlassPane(
                    width: 40,
                    height: 40,
                    borderRadius: BorderRadius.circular(20),
                    blurSigma: 12,
                    shadows: const [],
                    child: Center(
                      child: style == GlassIconStyle.ktClay
                          ? Image.asset(
                              kGlassThemeStickerAsset,
                              width: 27,
                              height: 27,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => Icon(
                                _themeSymbol(themeMode),
                                size: 15,
                                color: tokens.accent,
                                weight: 600,
                              ),
                            )
                          : Icon(
                              _themeSymbol(themeMode),
                              size: 15,
                              color: tokens.accent,
                              weight: 600,
                            ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 10),
            GlassPressable(
              scale: 0.92,
              onTap: () => context.push('/settings'),
              semanticsLabel: l10n.settings,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 5,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: GlassSticker(
                  slot: GlassStickerSlot.settings,
                  size: 38,
                  fallback: Icons.settings_rounded,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(height: 1, color: tokens.label.withValues(alpha: 0.10)),
      ],
    );
  }

  static IconData _themeSymbol(ThemeMode mode) => switch (mode) {
    ThemeMode.system => Icons.brightness_auto_rounded,
    ThemeMode.light => Icons.light_mode_rounded,
    ThemeMode.dark => Icons.dark_mode_rounded,
  };
}

/// 资料卡：72pt 头像（相机角标）+ 21pt 昵称 / 11.5pt 状态 / ID 胶囊 + 三项统计。
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.account,
    required this.loggedIn,
    required this.statusLine,
    required this.listeningSeconds,
    required this.historyCount,
    required this.favoritesCount,
    required this.onTap,
  });

  final GlassAccount? account;
  final bool loggedIn;
  final String statusLine;
  final double listeningSeconds;
  final int historyCount;
  final int favoritesCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return GlassPressable(
      scale: 0.985,
      onTap: onTap,
      child: GlassPane(
        borderRadius: BorderRadius.circular(GlassRadius.profileCard),
        blurSigma: 16,
        padding: const EdgeInsets.all(18),
        shadows: [
          BoxShadow(
            color: tokens.shadow,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _Avatar(account: account, size: 72),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              account?.nickname.isNotEmpty == true
                                  ? account!.nickname
                                  : l10n.tapToLogin,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GlassFont.of(
                                context,
                                21,
                                GlassFontWeight.semibold,
                                color: loggedIn ? tokens.accent : tokens.label,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ),
                          if (account?.vipBadge?.isNotEmpty == true) ...[
                            const SizedBox(width: 6),
                            VipBadge(label: account!.vipBadge!),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        statusLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GlassFont.of(
                          context,
                          11.5,
                          GlassFontWeight.regular,
                          color: tokens.secondary,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.label.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              account == null
                                  ? l10n.notLoggedIn
                                  : 'ID ${account!.userId}',
                              maxLines: 1,
                              style: GlassFont.of(
                                context,
                                10.5,
                                GlassFontWeight.medium,
                                color: tokens.secondary,
                                letterSpacing: 0,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 11,
                              color: tokens.secondary.withValues(alpha: 0.6),
                              weight: 600,
                            ),
                          ],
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
            const SizedBox(height: 16),
            Container(
              height: 0.7,
              color: tokens.secondary.withValues(alpha: 0.16),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _Stat(
                    value: _Stat.listeningText(l10n, listeningSeconds),
                    label: l10n.listeningTime,
                  ),
                ),
                _StatDivider(color: tokens.secondary.withValues(alpha: 0.16)),
                Expanded(
                  child: _Stat(
                    value: '$historyCount',
                    unit: l10n.songCountShort,
                    label: l10n.recentlyPlayed,
                  ),
                ),
                _StatDivider(color: tokens.secondary.withValues(alpha: 0.16)),
                Expanded(
                  child: _Stat(
                    value: '$favoritesCount',
                    unit: l10n.songCountShort,
                    label: l10n.favoritesCount,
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

class _Avatar extends StatelessWidget {
  const _Avatar({required this.account, required this.size});

  final GlassAccount? account;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final placeholder = Container(
      width: size,
      height: size,
      color: tokens.label.withValues(alpha: 0.08),
      alignment: Alignment.center,
      child: Icon(Icons.person_rounded, size: 30, color: tokens.secondary),
    );
    final url = account?.avatarUrl;
    return SizedBox(
      width: size + 4,
      height: size + 4,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipOval(
            child: url == null || url.isEmpty
                ? placeholder
                : CachedNetworkImage(
                    imageUrl: url,
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                    memCacheWidth: (size * 3).round(),
                    placeholder: (_, _) => placeholder,
                    errorWidget: (_, _, _) => placeholder,
                  ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.accent,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.85),
                  width: 1.5,
                ),
              ),
              child: Icon(
                Icons.photo_camera_rounded,
                size: 10,
                color: Colors.white,
                weight: 600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, this.unit, required this.label});

  final String value;
  final String? unit;
  final String label;

  /// iOS `listeningTimeText`：「N 分钟」/「N 小时 M 分钟」/「N 天 N 小时 M 分钟」。
  static String listeningText(AppLocalizations l10n, double seconds) {
    final total = seconds.isFinite && seconds > 0 ? seconds.round() : 0;
    final days = total ~/ 86400;
    final hours = (total % 86400) ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    if (days > 0) {
      return '$days ${l10n.dayUnit} $hours ${l10n.hourUnit} $minutes ${l10n.minuteUnit}';
    }
    if (hours > 0) return '$hours ${l10n.hourUnit} $minutes ${l10n.minuteUnit}';
    return '$minutes ${l10n.minuteUnit}';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                maxLines: 1,
                style: GlassFont.of(
                  context,
                  16,
                  GlassFontWeight.bold,
                  letterSpacing: -0.2,
                  tabular: true,
                ),
              ),
              if (unit != null)
                Text(
                  unit!,
                  style: GlassFont.of(
                    context,
                    11,
                    GlassFontWeight.medium,
                    color: tokens.secondary,
                    letterSpacing: 0,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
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
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 26, color: color);
  }
}

/// iOS `quickEntryCard`：22pt 圆角玻璃卡，40pt 贴纸图标 + 右箭头，14.5pt 半粗标题 + 11pt 副标题。
class _QuickEntryCard extends StatelessWidget {
  const _QuickEntryCard({
    required this.slot,
    required this.fallback,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final GlassStickerSlot slot;
  final IconData fallback;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.97,
      onTap: onTap,
      child: GlassPane(
        borderRadius: BorderRadius.circular(GlassRadius.pane),
        blurSigma: 12,
        padding: const EdgeInsets.all(14),
        shadows: [
          BoxShadow(
            color: tokens.shadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.10),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: GlassSticker(
                    slot: slot,
                    size: 40,
                    fallback: fallback,
                    fallbackSize: 24,
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 14,
                  color: tokens.secondary.withValues(alpha: 0.6),
                  weight: 600,
                ),
              ],
            ),
            const Spacer(),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GlassFont.of(
                context,
                14.5,
                GlassFontWeight.semibold,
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
                GlassFontWeight.regular,
                color: tokens.secondary,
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

class _Footer extends StatelessWidget {
  const _Footer({this.version});

  final String? version;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    final faint = tokens.secondary.withValues(alpha: 0.7);
    return Column(
      children: [
        Text(
          '${l10n.appTitle} · ${version ?? '—'}',
          textAlign: TextAlign.center,
          style: GlassFont.of(
            context,
            11,
            GlassFontWeight.regular,
            color: faint,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.openSourceNotice,
          textAlign: TextAlign.center,
          style: GlassFont.of(
            context,
            11,
            GlassFontWeight.regular,
            color: faint,
            letterSpacing: 0,
            height: 1.4,
          ),
        ),
      ],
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

/// iOS `AccountHubSheet`：26pt「账号」标题 + 每平台一张 20pt 圆角账号卡（48pt 品牌图标 + 15pt 名称 +
/// 12pt 状态 + 登录 / 退出胶囊）+ 已保存账号列表 + 11pt 说明脚注。
class AccountHubSheet extends ConsumerWidget {
  const AccountHubSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final accountsAsync = ref.watch(accountRepositoryProvider);
    final repository = ref.read(accountRepositoryProvider.notifier);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            GlassSectionHeader(title: l10n.accounts),
            const SizedBox(height: 14),
            accountsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: GlassLoader()),
              ),
              error: (error, stack) => GlassErrorState(
                message: '$error',
                onRetry: () => ref.invalidate(accountRepositoryProvider),
              ),
              data: (accounts) => Column(
                children: [
                  for (final platform in const [
                    SongSource.netease,
                    SongSource.qq,
                    SongSource.kugou,
                  ]) ...[
                    _PlatformAccountCard(
                      platform: platform,
                      active: repository.activeAccount(platform, accounts),
                      saved: accounts
                          .where((account) => account.platform == platform)
                          .toList(growable: false),
                      onLogin: () {
                        Navigator.of(context).pop();
                        showLoginSheet(context, platform);
                      },
                      onLogout: () async {
                        final confirmed = await showGlassConfirm(
                          context,
                          title: l10n.logout,
                          message: platform.shortName(l10n),
                          confirmLabel: l10n.logout,
                          destructive: true,
                        );
                        if (confirmed) await repository.logout(platform);
                      },
                      onSwitch: (key) =>
                          repository.switchAccount(platform, key),
                      onRemove: (key) =>
                          repository.removeAccount(platform, key),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                l10n.accountHubFooter,
                style: GlassFont.of(
                  context,
                  11,
                  GlassFontWeight.regular,
                  color: context.glass.secondary,
                  letterSpacing: 0,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlatformAccountCard extends StatelessWidget {
  const _PlatformAccountCard({
    required this.platform,
    required this.active,
    required this.saved,
    required this.onLogin,
    required this.onLogout,
    required this.onSwitch,
    required this.onRemove,
  });

  final SongSource platform;
  final GlassAccount? active;
  final List<GlassAccount> saved;
  final VoidCallback onLogin;
  final VoidCallback onLogout;
  final ValueChanged<String> onSwitch;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    final loggedIn = active != null;
    return GlassPressable(
      scale: 0.97,
      onTap: loggedIn ? onLogout : onLogin,
      child: GlassPane(
        borderRadius: BorderRadius.circular(20),
        blurSigma: 12,
        padding: const EdgeInsets.all(14),
        shadows: const [],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: BrandIcon(platform: platform, size: 48, radius: 10),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        platform.shortName(l10n),
                        style: GlassFont.of(
                          context,
                          15,
                          GlassFontWeight.semibold,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              loggedIn
                                  ? (active!.nickname.isEmpty
                                        ? l10n.loggedIn
                                        : active!.nickname)
                                  : l10n.notLoggedInHint,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GlassFont.of(
                                context,
                                12,
                                GlassFontWeight.regular,
                                color: tokens.secondary,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                          if (active?.vipBadge?.isNotEmpty == true) ...[
                            const SizedBox(width: 6),
                            VipBadge(label: active!.vipBadge!),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Text(
                  loggedIn ? l10n.logout : l10n.login,
                  style: GlassFont.of(
                    context,
                    13,
                    GlassFontWeight.medium,
                    color: loggedIn ? tokens.danger : tokens.accent,
                    letterSpacing: 0,
                  ),
                ).intoGlassPill(),
              ],
            ),
            if (saved.length > 1) ...[
              const SizedBox(height: 10),
              for (final account in saved) ...[
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSwitch(account.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(
                          account.key == active?.key
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          size: 18,
                          color: account.key == active?.key
                              ? tokens.accent
                              : tokens.secondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            [
                              account.nickname,
                              account.userId,
                            ].where((text) => text.isNotEmpty).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GlassFont.of(
                              context,
                              13,
                              GlassFontWeight.medium,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.logout,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: () => onRemove(account.key),
                          icon: Icon(
                            Icons.logout_rounded,
                            size: 18,
                            color: tokens.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

extension on Widget {
  /// iOS 账号卡右侧「登录 / 退出」：14/6 内边距的玻璃胶囊。
  Widget intoGlassPill() => Builder(
    builder: (context) => GlassPane(
      borderRadius: BorderRadius.circular(999),
      blurSigma: 10,
      shadows: const [],
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: this,
    ),
  );
}
