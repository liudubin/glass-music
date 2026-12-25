import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/accounts/account_repository.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../auth/login_sheet.dart';
import '../common/brand_icon.dart';
import '../common/platform_picker_sheet.dart';
import '../common/song_tile.dart';

/// 与 iOS 端一致的「我的」：玻璃账号卡 + 2×2 功能卡 + 版本信息。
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
  }

  Future<void> _showAccountHub() async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(accountRepositoryProvider.notifier);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => Consumer(
        builder: (context, innerRef, _) {
          final accountsAsync = innerRef.watch(accountRepositoryProvider);
          Widget row(SongSource platform, List<GlassAccount> accounts) {
            final active = repo.activeAccount(platform);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    showLoginSheet(this.context, platform);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        BrandIcon(platform: platform, size: 28),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                l10n.platformName(platform),
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                active == null
                                    ? l10n.notLoggedIn
                                    : [
                                        active.nickname,
                                        if (accounts
                                                .where(
                                                  (a) => a.platform == platform,
                                                )
                                                .length >
                                            1)
                                          '${accounts.where((a) => a.platform == platform).length}x',
                                      ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: context.glass.inkTertiary,
                                      fontSize: 11,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            showLoginSheet(this.context, platform);
                          },
                          child: Text(
                            active == null ? l10n.login : l10n.switchAccount,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                    child: Text(
                      l10n.accountsAndLogin,
                      style: Theme.of(sheetContext).textTheme.titleMedium,
                    ),
                  ),
                  accountsAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (error, stack) => Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('$error'),
                    ),
                    data: (accounts) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final platform in kGlassPlatforms)
                          row(platform, accounts),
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
  }

  Future<void> _showFavoritesSheet() async {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.74,
        child: Consumer(
          builder: (context, innerRef, _) {
            final library = innerRef.watch(libraryProvider);
            final songs = <Song>[
              for (final platform in kGlassPlatforms)
                ...?library.favorites[platform],
            ];
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.musicFavorites,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.close,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: songs.isEmpty
                      ? Center(child: Text(l10n.emptyFavorites))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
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
    final theme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.74,
        child: Consumer(
          builder: (context, innerRef, _) {
            final history = innerRef.watch(libraryProvider).history;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.history,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (history.isNotEmpty)
                        TextButton(
                          onPressed: () => innerRef
                              .read(libraryProvider.notifier)
                              .clearHistory(),
                          child: Text(l10n.clearAll),
                        ),
                      IconButton(
                        tooltip: l10n.close,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: history.isEmpty
                      ? Center(child: Text(l10n.emptyHistory))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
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
    final theme = Theme.of(context);
    final tokens = context.glass;
    final library = ref.watch(libraryProvider);
    final settings = ref.watch(settingsProvider);
    final accounts =
        ref.watch(accountRepositoryProvider).asData?.value ??
        const <GlassAccount>[];
    final account = accounts.isEmpty ? null : accounts.first;
    final themeIcon = switch (settings.themeMode) {
      ThemeMode.system => Icons.brightness_auto_rounded,
      ThemeMode.light => Icons.light_mode_rounded,
      ThemeMode.dark => Icons.dark_mode_rounded,
    };

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, kGlassDockReserve + 28),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.tabProfile,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.9,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  GlassIconButton(
                    tooltip: l10n.themeMode,
                    icon: themeIcon,
                    onPressed: () => _cycleTheme(settings.themeMode),
                    size: 38,
                    iconSize: 18,
                  ),
                  const SizedBox(width: 7),
                  GlassIconButton(
                    tooltip: l10n.settings,
                    icon: Icons.settings_rounded,
                    onPressed: () => context.push('/settings'),
                    size: 38,
                    iconSize: 18,
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: _showAccountHub,
              behavior: HitTestBehavior.opaque,
              child: GlassSurface(
                borderRadius: BorderRadius.circular(28),
                blurSigma: 20,
                padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ProfileAvatar(account: account, size: 62),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                account?.nickname ?? l10n.tapToLogin,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.4,
                                  color: tokens.ink,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                l10n.loginSyncHint,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  height: 1.35,
                                  color: tokens.inkSecondary,
                                ),
                              ),
                              const SizedBox(height: 7),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.glassTintStrong,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: tokens.glassBorder),
                                ),
                                child: Text(
                                  account != null
                                      ? 'ID ${account.userId}'
                                      : l10n.notLoggedIn,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.inkSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.inkTertiary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Divider(
                      height: 1,
                      color: tokens.glassBorder.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 11),
                    Row(
                      children: [
                        Expanded(
                          child: _Stat(
                            value: library.totalListeningSeconds < 3600
                                ? '${(library.totalListeningSeconds / 60).floor()} ${l10n.minuteUnit}'
                                : formatLongDuration(
                                    library.totalListeningSeconds,
                                  ),
                            label: l10n.listeningTime,
                          ),
                        ),
                        _StatDivider(color: tokens.glassBorder),
                        Expanded(
                          child: _Stat(
                            value:
                                '${library.history.length} ${l10n.songCountShort}',
                            label: l10n.recentlyPlayed,
                          ),
                        ),
                        _StatDivider(color: tokens.glassBorder),
                        Expanded(
                          child: _Stat(
                            value:
                                '${library.favoriteCount} ${l10n.songCountShort}',
                            label: l10n.favoritesCount,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.2,
              children: [
                _FeatureCard(
                  icon: Icons.favorite_rounded,
                  iconColor: const Color(0xFFF04C5C),
                  title: l10n.musicFavorites,
                  subtitle: library.favoriteCount == 0
                      ? l10n.emptyFavorites
                      : '${library.favoriteCount} ${l10n.songCountShort}',
                  onTap: _showFavoritesSheet,
                ),
                _FeatureCard(
                  icon: Icons.history_rounded,
                  iconColor: const Color(0xFFF2A23C),
                  title: l10n.history,
                  subtitle: library.history.isEmpty
                      ? l10n.emptyHistory
                      : '${library.history.length} ${l10n.songCountShort}',
                  onTap: _showHistorySheet,
                ),
                _FeatureCard(
                  icon: Icons.palette_rounded,
                  iconColor: const Color(0xFF7A6BE0),
                  title: l10n.themeAndAppearance,
                  subtitle:
                      '${l10n.themeModeName(settings.themeMode)} · ${l10n.accentName(settings.accent)}',
                  onTap: () => context.push('/settings'),
                ),
                _FeatureCard(
                  icon: Icons.manage_accounts_rounded,
                  iconColor: const Color(0xFF3BAF76),
                  title: l10n.accountsAndLogin,
                  subtitle: l10n.loginAccountsHint,
                  onTap: _showAccountHub,
                ),
              ],
            ),
            const SizedBox(height: 20),
            FutureBuilder<PackageInfo>(
              future: _packageInfo,
              builder: (context, snapshot) {
                final version = snapshot.data?.version;
                return Column(
                  children: [
                    Text(
                      version == null
                          ? l10n.appTitle
                          : '${l10n.appTitle} · $version',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11.5,
                        color: tokens.inkTertiary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.openSourceNotice,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        height: 1.5,
                        color: tokens.inkTertiary,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.account, required this.size});

  final GlassAccount? account;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: tokens.glassTintStrong,
        border: Border.all(color: tokens.glassBorder),
      ),
      child: Icon(
        Icons.person_rounded,
        size: size * 0.58,
        color: tokens.inkTertiary,
      ),
    );
    final url = account?.avatarUrl;
    if (url == null || url.isEmpty) return fallback;
    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        memCacheWidth: (size * 3).round(),
        placeholder: (_, _) => fallback,
        errorWidget: (_, _, _) => fallback,
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final theme = Theme.of(context);
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: tokens.ink,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 11.5,
            color: tokens.inkSecondary,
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
    return Container(
      width: 1,
      height: 34,
      color: color.withValues(alpha: 0.45),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final theme = Theme.of(context);
    return GlassSurface(
      borderRadius: BorderRadius.circular(22),
      blurSigma: 0,
      fill: tokens.panelFill,
      padding: const EdgeInsets.fromLTRB(13, 12, 9, 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: iconColor.withValues(alpha: 0.16),
                    ),
                    child: Icon(icon, size: 21, color: iconColor),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: tokens.inkTertiary,
                  ),
                ],
              ),
              const Spacer(),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11.5,
                  height: 1.3,
                  color: tokens.inkSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
