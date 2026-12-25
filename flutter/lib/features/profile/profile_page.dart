import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/accounts/account_repository.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../auth/login_sheet.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = context.glass;
    final library = ref.watch(libraryProvider);
    final accountsAsync = ref.watch(accountRepositoryProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, kGlassDockReserve + 28),
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    'assets/icons/app_icon.png',
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'GLASS MUSIC',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.1,
                          color: tokens.inkTertiary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.tabProfile,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.8,
                          color: tokens.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    label: l10n.listeningTime,
                    value: formatLongDuration(library.totalListeningSeconds),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatCard(
                    label: l10n.favoritesCount,
                    value: '${library.favoriteCount}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatCard(
                    label: l10n.myPlaylistsCount,
                    value: '${library.playlists.length}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _SectionLabel(title: l10n.accounts),
            const SizedBox(height: 8),
            accountsAsync.when(
              loading: () => GlassSurface(
                borderRadius: BorderRadius.circular(22),
                blurSigma: 0,
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: CircularProgressIndicator(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              error: (error, stack) => GlassSurface(
                borderRadius: BorderRadius.circular(22),
                blurSigma: 0,
                padding: const EdgeInsets.all(16),
                child: Text(
                  '$error',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.inkSecondary,
                  ),
                ),
              ),
              data: (accounts) {
                final repository = ref.read(accountRepositoryProvider.notifier);
                return Column(
                  children: [
                    for (final platform in const [
                      SongSource.netease,
                      SongSource.qq,
                      SongSource.kugou,
                    ]) ...[
                      _PlatformAccountCard(
                        platform: platform,
                        active: repository.activeAccount(platform),
                        accountCount: accounts
                            .where((account) => account.platform == platform)
                            .length,
                        onTap: () => showLoginSheet(context, platform),
                      ),
                      if (platform != SongSource.kugou)
                        const SizedBox(height: 8),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            GlassSurface(
              borderRadius: BorderRadius.circular(22),
              blurSigma: 0,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => context.push('/settings'),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
                    child: Row(
                      children: [
                        _IconWell(icon: Icons.settings_rounded),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            l10n.settings,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.ink,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.inkTertiary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              l10n.openSourceNotice,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                color: tokens.inkTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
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

class _IconWell extends StatelessWidget {
  const _IconWell({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.colorScheme.primary.withValues(alpha: 0.16),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.28),
        ),
      ),
      child: Icon(icon, size: 19, color: theme.colorScheme.primary),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.glass;
    return GlassSurface(
      borderRadius: BorderRadius.circular(20),
      blurSigma: 0,
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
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
              fontSize: 10,
              color: tokens.inkTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatformAccountCard extends StatelessWidget {
  const _PlatformAccountCard({
    required this.platform,
    required this.active,
    required this.accountCount,
    required this.onTap,
  });

  final SongSource platform;
  final GlassAccount? active;
  final int accountCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = context.glass;
    final icon = switch (platform) {
      SongSource.netease => Icons.music_note_rounded,
      SongSource.qq => Icons.headphones_rounded,
      SongSource.kugou => Icons.graphic_eq_rounded,
      SongSource.plugin => Icons.extension_rounded,
    };
    final loggedIn = active != null;
    return GlassSurface(
      borderRadius: BorderRadius.circular(22),
      blurSigma: 0,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 11, 8, 11),
            child: Row(
              children: [
                _IconWell(icon: icon),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.platformName(platform),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        loggedIn
                            ? [
                                active!.nickname,
                                if (accountCount > 1) '${accountCount}x',
                              ].join(' · ')
                            : l10n.notLoggedIn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: tokens.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: onTap,
                  child: Text(loggedIn ? l10n.switchAccount : l10n.login),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
