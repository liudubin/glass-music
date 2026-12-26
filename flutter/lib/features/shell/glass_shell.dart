import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/glass_tab.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../core/widgets/glass_sticker.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/download/download_manager.dart';
import '../../services/playback/playback_providers.dart';
import '../downloads/downloads_page.dart';
import '../extras/snowfall_overlay.dart';
import '../player/mini_player.dart';

/// 四标签壳：与 iOS 一致——systemBackground 底色 + 透明页面 + 悬浮迷你播放器 + 玻璃胶囊底栏，
/// 顶部覆盖下载进度横幅（iOS `RootView` 的 `.overlay(alignment: .top)`）。
class GlassShell extends ConsumerWidget {
  const GlassShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.glass;
    final song = ref.watch(
      playerStateProvider.select((state) => state.asData?.value.currentSong),
    );
    final banner = ref.watch(downloadBannerProvider);
    final wallpaperPath = ref.watch(
      settingsProvider.select((state) => state.wallpaperPath),
    );
    final wallpaperBlur = ref.watch(
      settingsProvider.select((state) => state.wallpaperBlur),
    );
    final backgroundHex = ref.watch(
      settingsProvider.select((state) => state.backgroundHex),
    );
    final snowfall = ref.watch(
      settingsProvider.select((state) => state.snowfall),
    );
    final overlay = tokens.isDark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        extendBody: true,
        backgroundColor: tokens.background,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 个性化背景：壁纸（可模糊 + 压暗）> 自定义背景色 > systemBackground。
            _ShellBackdrop(
              wallpaperPath: wallpaperPath,
              wallpaperBlur: wallpaperBlur,
              backgroundHex: backgroundHex,
            ),
            navigationShell,
            // 圣诞飘雪：盖在四个标签页之上、底栏 / 迷你播放器之下，不拦截点击。
            if (snowfall)
              const Positioned.fill(
                child: IgnorePointer(child: SnowfallOverlay()),
              ),
            _DownloadBannerHost(banner: banner),
          ],
        ),
        bottomNavigationBar: GlassDock(
          navigationShell: navigationShell,
          hasSong: song != null,
        ),
      ),
    );
  }
}

/// 四个标签页的页面背景（iOS `GlassBackdrop` 的 Android 精简版）：
/// 壁纸（可选模糊 + 压暗遮罩，保证玻璃面板上的文字可读）> 自定义背景色 > systemBackground。
class _ShellBackdrop extends StatelessWidget {
  const _ShellBackdrop({
    required this.wallpaperPath,
    required this.wallpaperBlur,
    required this.backgroundHex,
  });

  final String? wallpaperPath;
  final bool wallpaperBlur;
  final int? backgroundHex;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final path = wallpaperPath;
    Widget? content;

    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      // 压暗遮罩与 iOS 一致：浅色 8% → 18%，深色 35% → 55%。
      final wallpaper = Stack(
        fit: StackFit.expand,
        children: [
          Image.file(
            File(path),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: tokens.isDark
                    ? [
                        Colors.black.withValues(alpha: 0.35),
                        Colors.black.withValues(alpha: 0.55),
                      ]
                    : [
                        Colors.black.withValues(alpha: 0.08),
                        Colors.black.withValues(alpha: 0.18),
                      ],
              ),
            ),
          ),
        ],
      );
      content = wallpaperBlur
          ? ClipRect(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                // 轻微放大避免模糊后边缘露出透明像素。
                child: Transform.scale(scale: 1.12, child: wallpaper),
              ),
            )
          : wallpaper;
    } else if (backgroundHex != null) {
      // iOS 自定义背景色：自 90% 透明渐变到 55%，叠在 systemBackground 上。
      final color = Color(0xFF000000 | (backgroundHex! & 0xFFFFFF));
      content = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.9),
              color.withValues(alpha: 0.55),
            ],
          ),
        ),
      );
    }

    return ColoredBox(
      color: tokens.background,
      child: content == null
          ? const SizedBox.shrink()
          : SizedBox.expand(child: content),
    );
  }
}

/// 下载横幅宿主：横幅出现 / 消失带「顶部滑入 + 淡入淡出」过渡（iOS `.transition(.opacity.combined(with: .move(edge: .top)))`）。
class _DownloadBannerHost extends StatefulWidget {
  const _DownloadBannerHost({required this.banner});

  final DownloadBanner? banner;

  @override
  State<_DownloadBannerHost> createState() => _DownloadBannerHostState();
}

class _DownloadBannerHostState extends State<_DownloadBannerHost> {
  DownloadBanner? _shown;

  @override
  void initState() {
    super.initState();
    _shown = widget.banner;
  }

  @override
  void didUpdateWidget(covariant _DownloadBannerHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    final banner = widget.banner;
    if (banner != null) _shown = banner;
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (shown == null) return const SizedBox.shrink();
    final visible = widget.banner != null;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: IgnorePointer(
          ignoring: !visible,
          child: AnimatedSlide(
            offset: visible ? Offset.zero : const Offset(0, -1.4),
            duration: const Duration(milliseconds: 340),
            curve: const Cubic(0.34, 1.2, 0.64, 1),
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              child: _DownloadBanner(banner: shown),
            ),
          ),
        ),
      ),
    );
  }
}

/// iOS `DownloadProgressBanner`：顶部悬浮胶囊「下载图标 + 歌名 + 进度」，批量时附「第几首 / 共几首」，
/// 已下载部分以强调色淡层从左往右铺在胶囊底色里；点击进入下载管理页。
class _DownloadBanner extends StatelessWidget {
  const _DownloadBanner({required this.banner});

  final DownloadBanner banner;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final current = banner.current;
    if (current == null) return const SizedBox.shrink();
    final fraction = current.fraction;
    final percent = fraction == null
        ? formatDownloadBytes(current.received)
        : '${(fraction * 100).round()}%';
    final progressText = banner.batchTotal > 0
        ? '${(banner.batchDone + 1).clamp(0, banner.batchTotal)}/${banner.batchTotal} · $percent'
        : percent;
    final sizeText = current.total > 0
        ? '${formatDownloadBytes(current.received)}/${formatDownloadBytes(current.total)}'
        : '';
    final extra = banner.active.length - 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width - 36,
          ),
          child: Semantics(
            button: true,
            label: '${current.title} $progressText',
            child: GlassPressable(
              scale: 0.97,
              onTap: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(builder: (_) => const DownloadsPage()),
              ),
              child: GlassPane(
                borderRadius: BorderRadius.circular(999),
                blurSigma: 20,
                fill: tokens.tabBarFill,
                stroke: tokens.tabBarStroke,
                strokeWidth: 0.5,
                shadows: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: tokens.isDark ? 0.26 : 0.12,
                    ),
                    blurRadius: 9,
                    offset: const Offset(0, 5),
                  ),
                ],
                padding: EdgeInsets.zero,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: Stack(
                    children: [
                      // 已下载部分：强调色淡层从左往右铺满
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: fraction ?? 0,
                          child: ColoredBox(
                            color: tokens.accent.withValues(alpha: 0.24),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.arrow_circle_down_rounded,
                              size: 12,
                              weight: 600,
                              color: tokens.accent,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                current.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GlassFont.of(
                                  context,
                                  11,
                                  GlassFontWeight.semibold,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              progressText,
                              style: GlassFont.of(
                                context,
                                10,
                                GlassFontWeight.medium,
                                color: tokens.secondary,
                                letterSpacing: 0,
                              ),
                            ),
                            if (sizeText.isNotEmpty) ...[
                              const SizedBox(width: 5),
                              Text(
                                sizeText,
                                style: GlassFont.of(
                                  context,
                                  10,
                                  GlassFontWeight.regular,
                                  color: tokens.secondary,
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                            if (extra > 0) ...[
                              const SizedBox(width: 5),
                              Text(
                                '+$extra',
                                style: GlassFont.of(
                                  context,
                                  10,
                                  GlassFontWeight.semibold,
                                  color: tokens.secondary,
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 底部 Dock：迷你播放器 + 8pt 间距 + 胶囊底栏；水平 18、底部 12（iOS `legacyFloatingTabBar`）。
class GlassDock extends StatelessWidget {
  const GlassDock({
    super.key,
    required this.navigationShell,
    required this.hasSong,
    this.showMiniPlayer = true,
  });

  final StatefulNavigationShell navigationShell;
  final bool hasSong;
  final bool showMiniPlayer;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasSong && showMiniPlayer) ...[
              const MiniPlayer(),
              const SizedBox(height: kGlassDockSpacing),
            ],
            KumoneGlassTabBar(navigationShell: navigationShell),
          ],
        ),
      ),
    );
  }
}

/// iOS `KumoneGlassTabBar`：56pt 内容 + 4pt 内边距的 regularMaterial 胶囊，
/// 选中胶囊白 0.10 / 黑 0.075，贴纸图标 28（选中 30）+ 10pt 半粗标签，选中态强调色。
///
/// 标签按设置里的 `tabOrder` 渲染（iOS `TabOrderStore`），但切换时始终使用
/// [GlassTab] 的规范分支索引（discover=0 / search=1 / library=2 / profile=3）。
class KumoneGlassTabBar extends ConsumerStatefulWidget {
  const KumoneGlassTabBar({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<KumoneGlassTabBar> createState() => _KumoneGlassTabBarState();
}

class _KumoneGlassTabBarState extends ConsumerState<KumoneGlassTabBar> {
  /// 拖动中的胶囊中心 x（相对胶囊内容区）。
  double? _dragCenterX;

  void _select(GlassTab tab) {
    final shell = widget.navigationShell;
    final branch = tab.index;
    if (branch == shell.currentIndex) return;
    if (mounted) HapticFeedback.selectionClick();
    shell.goBranch(branch, initialLocation: branch == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final storedOrder = ref.watch(
      settingsProvider.select((state) => state.tabOrder),
    );
    final tabs = GlassTab.orderedFrom(storedOrder);
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = tabs.length;
        final cellW = constraints.maxWidth / count;
        final selectedBranch = widget.navigationShell.currentIndex.clamp(
          0,
          GlassTab.values.length - 1,
        );
        // 当前分支在「用户排序」里的位置，用于放置选中胶囊。
        var selectedIndex = tabs.indexWhere(
          (tab) => tab.index == selectedBranch,
        );
        if (selectedIndex < 0) selectedIndex = 0;
        final restCenter = cellW * (selectedIndex + 0.5);
        final centerX =
            _dragCenterX?.clamp(cellW / 2, constraints.maxWidth - cellW / 2) ??
            restCenter;
        return GestureDetector(
          onHorizontalDragStart: (_) =>
              setState(() => _dragCenterX = restCenter),
          onHorizontalDragUpdate: (details) {
            final x = (_dragCenterX ?? restCenter) + details.delta.dx;
            setState(() => _dragCenterX = x);
            final position = (x / cellW).floor().clamp(0, count - 1);
            final tab = tabs[position];
            if (tab.index != widget.navigationShell.currentIndex) {
              _select(tab);
            }
          },
          onHorizontalDragEnd: (_) => setState(() => _dragCenterX = null),
          onHorizontalDragCancel: () => setState(() => _dragCenterX = null),
          child: GlassPane(
            borderRadius: BorderRadius.circular(999),
            blurSigma: 24,
            fill: tokens.tabBarFill,
            stroke: tokens.tabBarStroke,
            strokeWidth: 0.5,
            shadows: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: tokens.isDark ? 0.26 : 0.12,
                ),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
            padding: const EdgeInsets.all(kGlassTabBarInset),
            child: SizedBox(
              height: kGlassTabBarContentHeight,
              child: Stack(
                children: [
                  // 选中胶囊（cellW - 8 宽，跟随拖动 / 弹簧回位）
                  AnimatedPositioned(
                    duration: _dragCenterX == null
                        ? const Duration(milliseconds: 350)
                        : Duration.zero,
                    curve: const Cubic(0.34, 1.2, 0.64, 1),
                    left: centerX - (cellW - 8) / 2,
                    top: 0,
                    width: cellW - 8,
                    height: kGlassTabBarContentHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: tokens.pillFill,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < count; i++)
                        Expanded(
                          child: _TabItem(
                            tab: tabs[i],
                            label: tabs[i].label(l10n),
                            selected: tabs[i].index == selectedBranch,
                            onTap: () => _select(tabs[i]),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.tab,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final GlassTab tab;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final color = selected
        ? tokens.accent
        : tokens.label.withValues(alpha: 0.8);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          color: Colors.transparent,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 贴纸图标：选中 30pt（略放大 + 强调色柔光），未选中 28pt、0.78 透明度
              SizedBox(
                width: 30,
                height: 30,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (selected)
                      ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: tokens.accent.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                    AnimatedOpacity(
                      opacity: selected ? 1 : 0.78,
                      duration: const Duration(milliseconds: 220),
                      child: AnimatedScale(
                        scale: selected ? 30 / 28 : 1,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        child: GlassTabIcon(
                          sticker: tab.sticker,
                          size: 28,
                          fallback: selected ? tab.icon : tab.outlinedIcon,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GlassFont.of(
                  context,
                  10,
                  GlassFontWeight.semibold,
                  color: color,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
