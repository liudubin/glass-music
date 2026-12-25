import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/glass_theme.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/update/update_service.dart';
import 'update_dialog.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final UpdateService _updateService = UpdateService();
  late final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();
  bool _checking = false;
  String? _updateError;

  static const _visibleAccents = [
    GlassAccent.amber,
    GlassAccent.mint,
    GlassAccent.pink,
    GlassAccent.sky,
    GlassAccent.violet,
    GlassAccent.cyber,
    GlassAccent.peach,
    GlassAccent.gold,
    GlassAccent.emerald,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);

    return GlassPageScaffold(
      title: l10n.settings,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _SectionHeader(title: l10n.appearanceSettings),
          ListTile(
            title: Text(l10n.language),
            trailing: DropdownButton<String>(
              value: settings.isEnglish ? 'en' : 'zh-Hans',
              underline: const SizedBox.shrink(),
              onChanged: (value) {
                if (value != null) controller.setLanguage(value);
              },
              items: [
                DropdownMenuItem(
                  value: 'zh-Hans',
                  child: Text(l10n.languageChinese),
                ),
                DropdownMenuItem(
                  value: 'en',
                  child: Text(l10n.languageEnglish),
                ),
              ],
            ),
          ),
          ListTile(
            title: Text(l10n.themeMode),
            trailing: DropdownButton<ThemeMode>(
              value: settings.themeMode,
              underline: const SizedBox.shrink(),
              onChanged: (value) {
                if (value != null) controller.setThemeMode(value);
              },
              items: [
                for (final mode in const [
                  ThemeMode.system,
                  ThemeMode.light,
                  ThemeMode.dark,
                ])
                  DropdownMenuItem(
                    value: mode,
                    child: Text(l10n.themeModeName(mode)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(l10n.themeColor, style: theme.textTheme.titleSmall),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final accent in _visibleAccents)
                  FilterChip(
                    avatar: CircleAvatar(
                      backgroundColor: accent.gradientColors.first,
                      radius: 8,
                    ),
                    label: Text(l10n.accentName(accent)),
                    selected: settings.accent == accent,
                    onSelected: (_) => controller.setAccent(accent),
                  ),
              ],
            ),
          ),
          const Divider(height: 28),
          _SectionHeader(title: l10n.playbackSettings),
          ListTile(
            title: Text(l10n.audioQuality),
            trailing: DropdownButton<AudioQuality>(
              value: settings.audioQuality,
              underline: const SizedBox.shrink(),
              onChanged: (value) {
                if (value != null) controller.setAudioQuality(value);
              },
              items: [
                for (final quality in AudioQuality.values)
                  DropdownMenuItem(
                    value: quality,
                    child: Text(l10n.qualityName(quality)),
                  ),
              ],
            ),
          ),
          SwitchListTile(
            title: Text(l10n.autoSkipOnFailure),
            subtitle: Text(l10n.autoSkipOnFailureDesc),
            value: settings.autoSkipOnFailure,
            onChanged: controller.setAutoSkipOnFailure,
          ),
          SwitchListTile(
            title: Text(l10n.autoResumeLast),
            subtitle: Text(l10n.autoResumeLastDesc),
            value: settings.autoResumeLast,
            onChanged: controller.setAutoResumeLast,
          ),
          const Divider(height: 28),
          _SectionHeader(title: l10n.dataSettings),
          ListTile(
            leading: const Icon(Icons.cleaning_services_rounded),
            title: Text(l10n.clearCache),
            onTap: _clearCache,
          ),
          const Divider(height: 28),
          _SectionHeader(title: l10n.about),
          FutureBuilder<PackageInfo>(
            future: _packageInfo,
            builder: (context, snapshot) {
              final info = snapshot.data;
              return ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: Text(l10n.version),
                subtitle: info == null
                    ? null
                    : Text('${info.version} (${info.buildNumber})'),
              );
            },
          ),
          ListTile(
            leading: _checking
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.system_update_rounded),
            title: Text(_checking ? l10n.checkingUpdate : l10n.checkUpdate),
            subtitle: _updateError == null
                ? null
                : Text(
                    _updateError!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
            onTap: _checking ? null : _checkUpdate,
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(l10n.privacyPolicy),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => launchUrl(
              Uri.parse(
                'https://github.com/liudubin/glass-music/blob/main/PRIVACY.md',
              ),
              mode: LaunchMode.externalApplication,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(l10n.licenses),
            onTap: _showLicenses,
          ),
          ListTile(
            leading: const Icon(Icons.gavel_rounded),
            title: Text(l10n.disclaimer),
            onTap: () => showDialog<void>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text(l10n.disclaimer),
                content: SingleChildScrollView(
                  child: Text(
                    l10n.disclaimerBody,
                    style: const TextStyle(height: 1.45),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(l10n.close),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              l10n.openSourceNotice,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _clearCache() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    messenger.showSnackBar(SnackBar(content: Text(l10n.cacheCleared)));
  }

  Future<void> _checkUpdate() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _checking = true;
      _updateError = null;
    });
    final result = await _updateService.check();
    if (!mounted) return;
    setState(() => _checking = false);
    if (result.update != null) {
      await showUpdateDialog(context, result.update!, _updateService);
      return;
    }
    if (result.error != null) {
      setState(() => _updateError = result.error);
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.alreadyLatest)));
  }

  Future<void> _showLicenses() async {
    final l10n = AppLocalizations.of(context);
    String? version;
    try {
      final info = await _packageInfo;
      version = info.version;
    } catch (_) {
      // ignore
    }
    if (!mounted) return;
    showLicensePage(
      context: context,
      applicationName: l10n.appTitle,
      applicationVersion: version,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
