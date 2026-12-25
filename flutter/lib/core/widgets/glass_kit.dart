import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/glass_theme_colors.dart';

/// 悬浮玻璃表面：背景模糊 + 半透明渐变 + 细边高光。
/// 列表容器等廉价场景可把 [blurSigma] 设为 0，只保留玻璃质感而不做实时模糊。
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.padding = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
    this.blurSigma = 22,
    this.fill,
    this.borderColor,
    this.boxShadow,
    this.width,
    this.height,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double blurSigma;
  final Color? fill;
  final Color? borderColor;
  final List<BoxShadow>? boxShadow;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final radius = borderRadius;
    final shadows =
        boxShadow ??
        [
          BoxShadow(
            color: tokens.shadow,
            blurRadius: 28,
            offset: const Offset(0, 16),
          ),
        ];
    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            fill ?? tokens.glassTint,
            fill ??
                tokens.glassTint.withValues(alpha: tokens.glassTint.a * 0.42),
          ],
        ),
        border: Border.all(color: borderColor ?? tokens.glassBorder, width: 1),
        borderRadius: radius,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    stops: const [0, 0.34, 0.72, 1],
                    colors: [
                      tokens.glassHighlight.withValues(alpha: 0.22),
                      Colors.transparent,
                      Colors.transparent,
                      tokens.glassHighlight.withValues(alpha: 0.06),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
    if (blurSigma > 0) {
      body = BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: body,
      );
    }
    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(borderRadius: radius, boxShadow: shadows),
      child: ClipRRect(borderRadius: radius, child: body),
    );
  }
}

/// 圆形玻璃图标按钮，配合 Tooltip 与无障碍标签。
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.size = 38,
    this.iconSize = 18,
    this.foreground,
    this.blurSigma = 16,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double iconSize;
  final Color? foreground;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final button = GlassSurface(
      width: size,
      height: size,
      borderRadius: BorderRadius.circular(size / 2),
      blurSigma: blurSigma,
      boxShadow: const [],
      child: Center(
        child: Icon(icon, size: iconSize, color: foreground ?? tokens.ink),
      ),
    );
    final tappable = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(size / 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(size / 2),
        onTap: onPressed,
        child: SizedBox(width: size, height: size, child: button),
      ),
    );
    final semantic = Semantics(
      button: true,
      enabled: onPressed != null,
      label: tooltip,
      child: tappable,
    );
    if (tooltip == null) return semantic;
    return Tooltip(message: tooltip!, child: semantic);
  }
}

/// 分段玻璃选择器（音乐库 / 搜索结果）。
class GlassSegmentedControl extends StatelessWidget {
  const GlassSegmentedControl({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.padding = const EdgeInsets.all(4),
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final theme = Theme.of(context);
    return GlassSurface(
      blurSigma: 14,
      borderRadius: BorderRadius.circular(18),
      padding: padding,
      boxShadow: const [],
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selectedIndex,
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(13),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: () => onChanged(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == selectedIndex
                            ? tokens.activeTabFill
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: i == selectedIndex
                              ? tokens.glassBorder
                              : Colors.transparent,
                        ),
                      ),
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: i == selectedIndex
                              ? tokens.ink
                              : tokens.inkSecondary,
                          fontWeight: i == selectedIndex
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 图片模糊 + 深色遮罩，铺满父级的沉浸式氛围背景。
class BlurredArtBackdrop extends StatelessWidget {
  const BlurredArtBackdrop({
    super.key,
    this.url,
    this.blurSigma = 58,
    this.scrim = const Color(0xB3061015),
    this.overlay,
    this.scale = 1.3,
  });

  final String? url;
  final double blurSigma;
  final Color scrim;
  final Gradient? overlay;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final image = url == null || url!.isEmpty
        ? const SizedBox.shrink()
        : ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: blurSigma,
              sigmaY: blurSigma,
            ),
            child: Transform.scale(
              scale: scale,
              child: CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                memCacheWidth: 480,
                memCacheHeight: 480,
                placeholder: (_, _) => const SizedBox.shrink(),
                errorWidget: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          );
    return Stack(
      fit: StackFit.expand,
      children: [
        image,
        ColoredBox(color: scrim),
        if (overlay != null)
          IgnorePointer(
            child: DecoratedBox(decoration: BoxDecoration(gradient: overlay)),
          ),
      ],
    );
  }
}

/// 全局环境背景：深色/浅色基底 + 封面模糊取光 + 青 / 主题色光斑。
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key, this.coverUrl, this.immersive = false});

  final String? coverUrl;

  /// 播放器等沉浸页固定使用深色底，不随明暗主题切换。
  final bool immersive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.glass;
    final primary = theme.colorScheme.primary;
    final dark = immersive || tokens.isDark;
    final scrim = immersive ? const Color(0xCC040B0E) : tokens.ambientScrim;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? const [
                      Color(0xFF061015),
                      Color(0xFF0A171C),
                      Color(0xFF090F11),
                    ]
                  : [tokens.ambientStart, tokens.ambientMid, tokens.ambientEnd],
            ),
          ),
        ),
        if (coverUrl != null && coverUrl!.isNotEmpty)
          BlurredArtBackdrop(
            url: coverUrl,
            blurSigma: 66,
            scrim: scrim,
            scale: 1.42,
          ),
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.86, -0.95),
                radius: 0.95,
                colors: [
                  primary.withValues(alpha: dark ? 0.26 : 0.2),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.9, 0.76),
                radius: 1.0,
                colors: [
                  tokens.tealGlow.withValues(alpha: dark ? 0.23 : 0.22),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        if (dark && !immersive)
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.22),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 无底 Dock 时，页面底部给悬浮导航 / 迷你播放器留出的空间。
const double kGlassDockReserve = 160;

/// 根导航器上的详情页外壳：环境背景 + 玻璃返回键 + 大标题。
class GlassPageScaffold extends StatelessWidget {
  const GlassPageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.coverUrl,
    this.actions = const [],
    this.immersive = false,
  });

  final String title;
  final Widget body;
  final String? coverUrl;
  final List<Widget> actions;
  final bool immersive;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final theme = Theme.of(context);
    final dark = immersive || tokens.isDark;
    final overlay = dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            AmbientBackground(coverUrl: coverUrl, immersive: immersive),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                    child: Row(
                      children: [
                        GlassIconButton(
                          tooltip: MaterialLocalizations.of(context)
                              .backButtonTooltip,
                          icon: Icons.arrow_back_ios_new_rounded,
                          size: 36,
                          iconSize: 15,
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                              color: dark ? Colors.white : tokens.ink,
                            ),
                          ),
                        ),
                        ...actions,
                      ],
                    ),
                  ),
                  Expanded(child: body),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 根页面里使用的玻璃化提示面板。
class GlassNotice extends StatelessWidget {
  const GlassNotice({
    super.key,
    required this.icon,
    required this.message,
    this.title,
    this.action,
  });

  final IconData icon;
  final String message;
  final String? title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final theme = Theme.of(context);
    return GlassSurface(
      borderRadius: BorderRadius.circular(24),
      blurSigma: 0,
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: tokens.inkTertiary),
          const SizedBox(height: 10),
          if (title != null) ...[
            Text(
              title!,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(color: tokens.ink),
            ),
            const SizedBox(height: 5),
          ],
          Text(
            message,
            textAlign: TextAlign.center,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: tokens.inkSecondary,
              fontSize: 12,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 14), action!],
        ],
      ),
    );
  }
}
