import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/navigation/feature_routes.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/glass_theme.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../core/widgets/glass_sticker.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/plugin/plugin_providers.dart';
import '../../services/update/update_service.dart';
import '../profile/profile_page.dart';
import 'update_dialog.dart';

/// iOS `SettingsView`：固定顶栏（返回 + 19pt 标题 + 42pt 搜索框）+ 分组玻璃卡片
/// （12.5pt 分组标题 / 24pt 圆角卡片 / 15pt 半粗行 + 11pt 副标题 + 贴纸图标）。
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final UpdateService _updateService = UpdateService();
  late final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();
  final TextEditingController _searchController = TextEditingController();
  bool _checking = false;
  String? _updateError;
  String _query = '';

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
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matches(String title, List<String> keywords) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) ||
        keywords.any((keyword) => keyword.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final tokens = context.glass;
    final packageInfo = ref.watch(_packageInfoFutureProvider).asData?.value;
    // 「第三方音源」行副标题：已启用 N 个（iOS 设置页「N 个」尾注）；无音源时回退功能说明。
    final pluginState = ref.watch(pluginManagerProvider).asData?.value;
    final sourcesEnabledCount =
        pluginState == null || pluginState.sources.isEmpty
        ? l10n.featureComingSoon
        : l10n.sourcesEnabledCount(pluginState.enabledSources.length);

    final showAccount = _matches(l10n.accountLogin, ['账号', '登录', 'account']);
    final showAppearance = _matches(l10n.appearanceSettings, [
      '主题',
      '外观',
      '配色',
      '字体',
      '图标',
      '语言',
      'theme',
      'accent',
      'icon',
      'language',
    ]);
    final showPlayback = _matches(l10n.playbackSettings, [
      '播放',
      '音质',
      '均衡器',
      '第三方',
      '下载',
      'playback',
      'quality',
      'eq',
    ]);
    final showData = _matches(l10n.dataSettings, [
      '数据',
      '缓存',
      '清理',
      '统计',
      'cache',
      'data',
      'stats',
      'usage',
    ]);
    final showAbout = _matches(l10n.about, [
      '关于',
      '版本',
      '更新',
      '免责',
      '许可',
      '隐私',
      'about',
      'version',
      'update',
    ]);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (tokens.isDark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
      child: Scaffold(
        backgroundColor: tokens.background,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _PinnedHeader(
                title: l10n.settings,
                controller: _searchController,
                onBack: () => Navigator.of(context).maybePop(),
                onChanged: (value) => setState(() => _query = value),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: [
                    if (showAccount) ...[
                      _SettingsGroup(
                        title: l10n.settingsAccountPlatform,
                        icon: Icons.group_rounded,
                        children: [
                          _SettingsActionRow(
                            icon: Icons.manage_accounts_rounded,
                            slot: GlassStickerSlot.account,
                            title: l10n.accountLogin,
                            subtitle: settings.isEnglish
                                ? 'NetEase / QQ Music / Kugou'
                                : '网易云 / QQ音乐 / 酷狗',
                            onTap: () => showGlassSheet<void>(
                              context,
                              isScrollControlled: true,
                              builder: (_) => const AccountHubSheet(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                    ],
                    if (showAppearance) ...[
                      _SettingsGroup(
                        title: l10n.appearanceSettings,
                        icon: Icons.brush_rounded,
                        children: [
                          _ExpandableSettingsRow(
                            icon: Icons.palette_rounded,
                            slot: GlassStickerSlot.theme,
                            title: l10n.themeMode,
                            subtitle:
                                '${l10n.themeModeName(settings.themeMode)} · ${l10n.accentName(settings.accent)}',
                            panel: _AppearancePanel(
                              settings: settings,
                              controller: controller,
                              accents: _visibleAccents,
                            ),
                          ),
                          const _RowDivider(),
                          _SettingsActionRow(
                            icon: Icons.translate_rounded,
                            title: l10n.language,
                            trailingText: settings.isEnglish ? 'English' : '中文',
                            onTap: () =>
                                _showLanguageSheet(settings, controller),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                    ],
                    if (showPlayback) ...[
                      _SettingsGroup(
                        title: l10n.settingsPlaybackSound,
                        icon: Icons.graphic_eq_rounded,
                        children: [
                          _ExpandableSettingsRow(
                            icon: Icons.graphic_eq_rounded,
                            slot: GlassStickerSlot.audio,
                            title: l10n.sourceAndQuality,
                            subtitle: l10n.qualityName(settings.audioQuality),
                            panel: _QualityPanel(
                              settings: settings,
                              controller: controller,
                            ),
                          ),
                          const _RowDivider(),
                          _SettingsToggleRow(
                            icon: Icons.play_circle_fill_rounded,
                            slot: GlassStickerSlot.play,
                            title: l10n.autoResumeLast,
                            subtitle: l10n.autoResumeLastDesc,
                            value: settings.autoResumeLast,
                            onChanged: controller.setAutoResumeLast,
                          ),
                          const _RowDivider(),
                          _SettingsToggleRow(
                            icon: Icons.skip_next_rounded,
                            title: l10n.autoSkipOnFailure,
                            subtitle: l10n.autoSkipOnFailureDesc,
                            value: settings.autoSkipOnFailure,
                            onChanged: controller.setAutoSkipOnFailure,
                          ),
                          const _RowDivider(),
                          _SettingsActionRow(
                            icon: Icons.extension_rounded,
                            title: l10n.thirdPartySources,
                            subtitle: sourcesEnabledCount,
                            route: FeatureRoutes.thirdPartySources,
                            onTap: () =>
                                context.push(FeatureRoutes.thirdPartySources),
                          ),
                          const _RowDivider(),
                          _SettingsActionRow(
                            icon: Icons.tune_rounded,
                            slot: GlassStickerSlot.equalizer,
                            title: l10n.equalizer,
                            route: FeatureRoutes.equalizer,
                            onTap: () => context.push(FeatureRoutes.equalizer),
                          ),
                          const _RowDivider(),
                          _SettingsActionRow(
                            icon: Icons.download_rounded,
                            slot: GlassStickerSlot.download,
                            title: l10n.downloadManager,
                            route: FeatureRoutes.downloadManager,
                            onTap: () =>
                                context.push(FeatureRoutes.downloadManager),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                    ],
                    if (showData) ...[
                      _SettingsGroup(
                        title: l10n.dataSettings,
                        icon: Icons.save_rounded,
                        children: [
                          _SettingsActionRow(
                            icon: Icons.cleaning_services_rounded,
                            slot: GlassStickerSlot.cache,
                            title: l10n.clearCache,
                            onTap: _clearCache,
                          ),
                          const _RowDivider(),
                          _SettingsToggleRow(
                            icon: Icons.insights_rounded,
                            title: settings.isEnglish
                                ? 'Anonymous usage statistics'
                                : '匿名使用统计',
                            subtitle: settings.isEnglish
                                ? 'Uploads online / listening duration with a '
                                      'random install ID only — no account, '
                                      'cookie or personal data. You can turn it '
                                      'off anytime.'
                                : '仅上传在线 / 听歌时长和一个随机安装 ID，'
                                      '不含账号、Cookie 或任何个人信息，可随时关闭',
                            value: settings.usageStatsEnabled,
                            onChanged: controller.setUsageStatsEnabled,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                    ],
                    if (showAbout) ...[
                      _SettingsGroup(
                        title: l10n.about,
                        icon: Icons.info_outline_rounded,
                        children: [
                          _SettingsActionRow(
                            icon: Icons.history_rounded,
                            slot: GlassStickerSlot.changelog,
                            title: l10n.version,
                            trailingText: packageInfo == null
                                ? null
                                : 'v${packageInfo.version}',
                            chevron: SettingsChevron.none,
                            onTap: () => _showVersion(packageInfo),
                          ),
                          const _RowDivider(),
                          _SettingsActionRow(
                            icon: Icons.system_update_rounded,
                            slot: GlassStickerSlot.update,
                            title: _checking
                                ? l10n.checkingUpdate
                                : l10n.checkUpdate,
                            subtitle: _updateError,
                            subtitleColor: tokens.danger,
                            onTap: _checking ? null : _checkUpdate,
                          ),
                          const _RowDivider(),
                          _SettingsActionRow(
                            icon: Icons.privacy_tip_outlined,
                            title: l10n.privacyPolicy,
                            onTap: () => launchUrl(
                              Uri.parse(
                                'https://github.com/liudubin/glass-music/blob/main/PRIVACY.md',
                              ),
                              mode: LaunchMode.externalApplication,
                            ),
                          ),
                          const _RowDivider(),
                          _SettingsActionRow(
                            icon: Icons.article_rounded,
                            title: l10n.licenses,
                            onTap: _showLicenses,
                          ),
                          const _RowDivider(),
                          _SettingsActionRow(
                            icon: Icons.warning_amber_rounded,
                            slot: GlassStickerSlot.disclaimer,
                            title: l10n.disclaimer,
                            onTap: _showDisclaimer,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          l10n.openSourceNotice,
                          textAlign: TextAlign.center,
                          style: GlassFont.of(
                            context,
                            11,
                            GlassFontWeight.regular,
                            color: tokens.commentFaint,
                            letterSpacing: 0,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showLanguageSheet(
    SettingsState settings,
    SettingsController controller,
  ) async {
    final l10n = AppLocalizations.of(context);
    final selected = await showGlassSheet<String>(
      context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final option in const [('zh-Hans', '中文'), ('en', 'English')])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GlassPressable(
                    scale: 0.985,
                    onTap: () => Navigator.of(sheetContext).pop(option.$1),
                    child: GlassPane(
                      borderRadius: BorderRadius.circular(16),
                      shadows: const [],
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Text(
                            option.$2,
                            style: GlassFont.of(
                              sheetContext,
                              15,
                              GlassFontWeight.medium,
                            ),
                          ),
                          const Spacer(),
                          if ((settings.isEnglish ? 'en' : 'zh-Hans') ==
                              option.$1)
                            Icon(
                              Icons.check_rounded,
                              size: 18,
                              color: sheetContext.glass.accent,
                              weight: 700,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    controller.setLanguage(selected);
    showGlassToast(context, l10n.languageChanged);
  }

  Future<void> _clearCache() async {
    final l10n = AppLocalizations.of(context);
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    showGlassToast(context, l10n.cacheCleared);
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
    showGlassToast(context, l10n.alreadyLatest);
  }

  Future<void> _showVersion(PackageInfo? info) async {
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.appTitle,
                style: GlassFont.of(
                  dialogContext,
                  17,
                  GlassFontWeight.semibold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${l10n.version} ${info?.version ?? '—'} (${info?.buildNumber ?? '—'})',
                textAlign: TextAlign.center,
                style: GlassFont.of(
                  dialogContext,
                  13,
                  GlassFontWeight.regular,
                  color: dialogContext.glass.secondary,
                ),
              ),
              const SizedBox(height: 18),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: dialogContext.glass.accent,
                ),
                child: Text(
                  l10n.ok,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDisclaimer() async {
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.disclaimer,
                style: GlassFont.of(
                  dialogContext,
                  17,
                  GlassFontWeight.semibold,
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                child: Text(
                  l10n.disclaimerBody,
                  textAlign: TextAlign.center,
                  style: GlassFont.of(
                    dialogContext,
                    13,
                    GlassFontWeight.regular,
                    color: dialogContext.glass.secondary,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: dialogContext.glass.accent,
                ),
                child: Text(
                  l10n.close,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showLicenses() async {
    final l10n = AppLocalizations.of(context);
    String? version;
    try {
      version = (await _packageInfo).version;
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

/// 让 Future 只解析一次并在重建间共享。
final _packageInfoFutureProvider = FutureProvider<PackageInfo>(
  (ref) => PackageInfo.fromPlatform(),
);

enum SettingsChevron { right, down, up, none }

/// iOS `SettingsPinnedHeader`：磨砂底 + 19pt 居中标题 + 38pt 玻璃返回键 + 42pt 搜索胶囊 + 底部发丝线。
class _PinnedHeader extends StatelessWidget {
  const _PinnedHeader({
    required this.title,
    required this.controller,
    required this.onBack,
    required this.onChanged,
  });

  final String title;
  final TextEditingController controller;
  final VoidCallback onBack;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return GlassPane(
      borderRadius: BorderRadius.zero,
      blurSigma: 24,
      fill: tokens.isDark
          ? tokens.background.withValues(alpha: 0.86)
          : tokens.background.withValues(alpha: 0.86),
      stroke: Colors.transparent,
      shadows: const [],
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
        child: Column(
          children: [
            SizedBox(
              height: 40,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Text(
                    title,
                    style: GlassFont.of(context, 19, GlassFontWeight.bold),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GlassIconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      icon: Icons.chevron_left_rounded,
                      iconSize: 22,
                      liquid: true,
                      onPressed: onBack,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            GlassPane(
              borderRadius: BorderRadius.circular(999),
              blurSigma: 12,
              shadows: const [],
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: SizedBox(
                height: 42,
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 15,
                      color: tokens.secondary,
                      weight: 600,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: TextField(
                        controller: controller,
                        onChanged: onChanged,
                        autocorrect: false,
                        cursorColor: tokens.accent,
                        style: GlassFont.of(
                          context,
                          14.5,
                          GlassFontWeight.regular,
                          letterSpacing: 0,
                        ),
                        decoration: InputDecoration(
                          hintText: l10n.searchSettings,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          hintStyle: GlassFont.of(
                            context,
                            14.5,
                            GlassFontWeight.regular,
                            color: tokens.secondary,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                    if (controller.text.isNotEmpty)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          controller.clear();
                          onChanged('');
                        },
                        child: Icon(
                          Icons.cancel_rounded,
                          size: 15,
                          color: tokens.secondary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// iOS `SettingsGroupCard`：12.5pt 半粗分组标题（11pt 图标）+ 24pt 圆角玻璃卡片。
class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 14, bottom: 8),
          child: Row(
            children: [
              Icon(icon, size: 11, color: tokens.secondary, weight: 700),
              const SizedBox(width: 6),
              Text(
                title,
                style: GlassFont.of(
                  context,
                  12.5,
                  GlassFontWeight.semibold,
                  color: tokens.secondary,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
        GlassPane(
          borderRadius: BorderRadius.circular(GlassRadius.card),
          blurSigma: 14,
          padding: const EdgeInsets.symmetric(vertical: 2),
          shadows: [
            BoxShadow(
              color: tokens.shadow,
              blurRadius: 9,
              offset: const Offset(0, 3),
            ),
          ],
          child: Column(children: children),
        ),
      ],
    );
  }
}

/// iOS `SettingsRowDivider`：0.7pt 发丝线，左缩进 60、右 14。
class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 60, right: 14),
      child: Container(
        height: 0.7,
        color: context.glass.secondary.withValues(alpha: 0.14),
      ),
    );
  }
}

/// 行左侧图标：贴纸风格显示 28pt 贴纸，系统符号风格显示 18pt 强调色 Material 图标；占位 30pt。
class _RowIcon extends StatelessWidget {
  const _RowIcon({this.slot, required this.icon});

  final GlassStickerSlot? slot;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return SizedBox(
      width: 30,
      child: slot == null
          ? Center(
              child: Icon(icon, size: 18, color: tokens.accent, weight: 500),
            )
          : GlassSticker(
              slot: slot!,
              size: 28,
              fallback: icon,
              fallbackSize: 18,
            ),
    );
  }
}

/// iOS `SettingsActionRow`：图标 + 15pt 半粗标题 / 11pt 副标题 + 11.5pt 尾注胶囊 + 12pt 箭头；
/// `route` 未在 [FeatureRoutes] 启用时整行置灰。
class _SettingsActionRow extends StatelessWidget {
  const _SettingsActionRow({
    required this.icon,
    required this.title,
    this.slot,
    this.subtitle,
    this.subtitleColor,
    this.trailingText,
    this.chevron = SettingsChevron.right,
    this.onTap,
    this.route,
  });

  final IconData icon;
  final GlassStickerSlot? slot;
  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final String? trailingText;
  final SettingsChevron chevron;
  final VoidCallback? onTap;
  final String? route;

  @override
  Widget build(BuildContext context) {
    final enabled = route == null || FeatureRoutes.isEnabled(route!);
    return Opacity(
      opacity: enabled ? 1 : 0.42,
      child: GlassPressable(
        scale: 0.985,
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              _RowIcon(slot: slot, icon: icon),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GlassFont.of(
                        context,
                        15,
                        GlassFontWeight.semibold,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: GlassFont.of(
                          context,
                          11,
                          GlassFontWeight.regular,
                          color: subtitleColor ?? context.glass.secondary,
                          letterSpacing: 0,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (trailingText != null && trailingText!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: context.glass.label.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    trailingText!,
                    style: GlassFont.of(
                      context,
                      11.5,
                      GlassFontWeight.medium,
                      color: context.glass.secondary,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              _Chevron(kind: chevron),
            ],
          ),
        ),
      ),
    );
  }
}

/// iOS `SettingsToggleRow`：同上行 + 54×32 玻璃开关。
class _SettingsToggleRow extends StatelessWidget {
  const _SettingsToggleRow({
    required this.icon,
    required this.title,
    this.slot,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final GlassStickerSlot? slot;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          _RowIcon(slot: slot, icon: icon),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GlassFont.of(
                    context,
                    15,
                    GlassFontWeight.semibold,
                    letterSpacing: -0.2,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      11,
                      GlassFontWeight.regular,
                      color: context.glass.secondary,
                      letterSpacing: 0,
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          GlassSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// 可展开行：点击切换箭头方向，展开后在行下方显示面板（iOS `SettingsActionRow` + `.transition(.opacity)`）。
class _ExpandableSettingsRow extends StatefulWidget {
  const _ExpandableSettingsRow({
    required this.icon,
    required this.slot,
    required this.title,
    required this.subtitle,
    required this.panel,
  });

  final IconData icon;
  final GlassStickerSlot slot;
  final String title;
  final String subtitle;
  final Widget panel;

  @override
  State<_ExpandableSettingsRow> createState() => _ExpandableSettingsRowState();
}

class _ExpandableSettingsRowState extends State<_ExpandableSettingsRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _SettingsActionRow(
          icon: widget.icon,
          slot: widget.slot,
          title: widget.title,
          subtitle: widget.subtitle,
          chevron: _expanded ? SettingsChevron.up : SettingsChevron.down,
          onTap: () => setState(() => _expanded = !_expanded),
        ),
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 260),
          crossFadeState: _expanded
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          firstChild: const SizedBox(width: double.infinity, height: 0),
          secondChild: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: widget.panel,
          ),
        ),
        if (_expanded) const _RowDivider(),
      ],
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron({required this.kind});

  final SettingsChevron kind;

  @override
  Widget build(BuildContext context) {
    final color = context.glass.secondary.withValues(alpha: 0.7);
    return switch (kind) {
      SettingsChevron.right => Icon(
        Icons.chevron_right_rounded,
        size: 16,
        color: color,
        weight: 600,
      ),
      SettingsChevron.down => Icon(
        Icons.expand_more_rounded,
        size: 16,
        color: color,
        weight: 600,
      ),
      SettingsChevron.up => Icon(
        Icons.expand_less_rounded,
        size: 16,
        color: color,
        weight: 600,
      ),
      SettingsChevron.none => const SizedBox(width: 16),
    };
  }
}

/// 外观面板：主题模式分段 + 9 色配色圆点 + 图标风格分段。
class _AppearancePanel extends StatelessWidget {
  const _AppearancePanel({
    required this.settings,
    required this.controller,
    required this.accents,
  });

  final SettingsState settings;
  final SettingsController controller;
  final List<GlassAccent> accents;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassSegmentedControl(
          labels: [l10n.themeSystem, l10n.themeLight, l10n.themeDark],
          selectedIndex: const [
            ThemeMode.system,
            ThemeMode.light,
            ThemeMode.dark,
          ].indexOf(settings.themeMode),
          onChanged: (index) => controller.setThemeMode(
            const [ThemeMode.system, ThemeMode.light, ThemeMode.dark][index],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          l10n.themeColor,
          style: GlassFont.of(
            context,
            11,
            GlassFontWeight.semibold,
            color: tokens.secondary,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            for (final accent in accents)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => controller.setAccent(accent),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: accent.gradientColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border.all(
                          color: settings.accent == accent
                              ? tokens.label
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: settings.accent == accent
                          ? Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: Colors.white,
                              weight: 800,
                            )
                          : null,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.accentName(accent),
                      style: GlassFont.of(
                        context,
                        10,
                        GlassFontWeight.medium,
                        color: settings.accent == accent
                            ? tokens.label
                            : tokens.secondary,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          l10n.iconStyle,
          style: GlassFont.of(
            context,
            11,
            GlassFontWeight.semibold,
            color: tokens.secondary,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 8),
        GlassSegmentedControl(
          labels: [GlassIconStyle.ktClay.title, l10n.iconStyleSystem],
          selectedIndex: settings.iconStyle == GlassIconStyle.ktClay ? 0 : 1,
          onChanged: (index) => controller.setIconStyle(
            index == 0 ? GlassIconStyle.ktClay : GlassIconStyle.system,
          ),
        ),
      ],
    );
  }
}

/// 音质面板：五个音质选项行（选中项强调色对勾）。
class _QualityPanel extends StatelessWidget {
  const _QualityPanel({required this.settings, required this.controller});

  final SettingsState settings;
  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        for (var i = 0; i < AudioQuality.values.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.only(left: 24),
              child: Container(
                height: 0.7,
                color: tokens.secondary.withValues(alpha: 0.12),
              ),
            ),
          GlassPressable(
            scale: 0.985,
            onTap: () => controller.setAudioQuality(AudioQuality.values[i]),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
              child: Row(
                children: [
                  Text(
                    l10n.qualityName(AudioQuality.values[i]),
                    style: GlassFont.of(
                      context,
                      14,
                      GlassFontWeight.medium,
                      letterSpacing: 0,
                    ),
                  ),
                  const Spacer(),
                  if (settings.audioQuality == AudioQuality.values[i])
                    Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: tokens.accent,
                      weight: 700,
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
