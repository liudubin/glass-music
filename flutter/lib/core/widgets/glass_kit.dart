import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_localizations.dart';
import '../theme/glass_theme_colors.dart';
import '../theme/glass_type.dart';

export '../theme/glass_type.dart';

/// 无底 Dock 时，页面底部给迷你播放器 + 底栏留出的空间（iOS 内容底部 190）。
const double kGlassDockReserve = 150;

/// 底栏胶囊内容高度（iOS `KumoneGlassTabBar.contentHeight`）。
const double kGlassTabBarContentHeight = 56;

/// 底栏胶囊内边距（iOS `innerInset`）。
const double kGlassTabBarInset = 4;

/// 迷你播放器与底栏之间的间距（iOS 8）。
const double kGlassDockSpacing = 8;

/// iOS `GlassPressButtonStyle`：按压缩放 0.94 + 轻微提亮 + 弹簧回弹。
class GlassPressable extends StatefulWidget {
  const GlassPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.94,
    this.behavior = HitTestBehavior.opaque,
    this.semanticsLabel,
    this.button = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final HitTestBehavior behavior;
  final String? semanticsLabel;
  final bool button;

  @override
  State<GlassPressable> createState() => _GlassPressableState();
}

class _GlassPressableState extends State<GlassPressable> {
  bool _pressed = false;

  void _set(bool pressed) {
    if (_pressed == pressed) return;
    setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return Semantics(
      button: widget.button,
      enabled: enabled,
      label: widget.semanticsLabel,
      child: Listener(
        behavior: widget.behavior,
        onPointerDown: enabled ? (_) => _set(true) : null,
        onPointerUp: enabled ? (_) => _set(false) : null,
        onPointerCancel: enabled ? (_) => _set(false) : null,
        child: GestureDetector(
          behavior: widget.behavior,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: AnimatedScale(
            scale: _pressed ? widget.scale : 1,
            duration: const Duration(milliseconds: 240),
            curve: const Cubic(0.34, 1.3, 0.64, 1),
            child: AnimatedOpacity(
              opacity: _pressed ? 0.92 : 1,
              duration: const Duration(milliseconds: 120),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// iOS `GlassPane`：模糊 + 半透明基底 + 0.6pt 白色高光描边 + 柔和阴影。
class GlassPane extends StatelessWidget {
  const GlassPane({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(GlassRadius.card),
    ),
    this.padding = EdgeInsets.zero,
    this.blurSigma = 0,
    this.fill,
    this.stroke,
    this.strokeGradient,
    this.strokeWidth = 0.6,
    this.shadows,
    this.sheen = false,
    this.width,
    this.height,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final double blurSigma;
  final Color? fill;
  final Color? stroke;

  /// 渐变描边（迷你播放器：白 0.45 → 0.08 竖向渐变），优先于 [stroke]。
  final Gradient? strokeGradient;
  final double strokeWidth;
  final List<BoxShadow>? shadows;

  /// 顶部白色渐变反光（迷你播放器 / 播放页托盘）。
  final bool sheen;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final radius = borderRadius;
    final effectiveShadows =
        shadows ??
        [
          BoxShadow(
            color: tokens.shadow,
            blurRadius: 9,
            offset: const Offset(0, 3),
          ),
        ];
    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        color: fill ?? tokens.paneFill,
        borderRadius: radius,
        border: strokeGradient == null
            ? Border.all(color: stroke ?? tokens.paneStroke, width: strokeWidth)
            : null,
      ),
      child: Stack(
        children: [
          if (sheen)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0x40FFFFFF),
                        Color(0x00FFFFFF),
                        Color(0x0DFFFFFF),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Padding(padding: padding, child: child),
          if (strokeGradient != null)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _GradientStrokePainter(
                    borderRadius: radius,
                    gradient: strokeGradient!,
                    width: strokeWidth,
                  ),
                ),
              ),
            ),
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
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: effectiveShadows,
      ),
      child: ClipRRect(borderRadius: radius, child: body),
    );
  }
}

/// 渐变描边（RRect 路径 + 渐变 shader，内缩半个线宽避免被裁切）。
class _GradientStrokePainter extends CustomPainter {
  const _GradientStrokePainter({
    required this.borderRadius,
    required this.gradient,
    required this.width,
  });

  final BorderRadius borderRadius;
  final Gradient gradient;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = gradient.createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _GradientStrokePainter old) =>
      old.borderRadius != borderRadius ||
      old.gradient != gradient ||
      old.width != width;
}

/// iOS `GlassIconButton`：38pt 圆形按钮，图标 0.42×；默认无底（nativeClean），
/// 激活时强调色 + 0.12 着色圆；`liquid` 时带玻璃圆底（播放器 / 迷你播放器）。
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.size = 38,
    this.iconSize,
    this.foreground,
    this.active = false,
    this.liquid = false,
    this.blurSigma = 12,
    this.activeFill,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double? iconSize;
  final Color? foreground;
  final bool active;
  final bool liquid;
  final double blurSigma;
  final Color? activeFill;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final fg = active ? tokens.accent : (foreground ?? tokens.label);
    final button = GlassPressable(
      onTap: onPressed,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (liquid)
              GlassPane(
                borderRadius: BorderRadius.circular(size / 2),
                blurSigma: blurSigma,
                fill: active
                    ? (activeFill ?? tokens.accent.withValues(alpha: 0.12))
                    : null,
                stroke: active ? tokens.accent.withValues(alpha: 0.52) : null,
                strokeWidth: 0.8,
                shadows: const [],
                child: const SizedBox.shrink(),
              )
            else if (active)
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: activeFill ?? tokens.accent.withValues(alpha: 0.12),
                ),
              ),
            Center(
              child: Icon(
                icon,
                size: iconSize ?? size * 0.42,
                color: fg,
                weight: 600,
              ),
            ),
          ],
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// iOS `GlassButton`：胶囊按钮；`prominent` 为玻璃 + 强调色 0.78 的主按钮。
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.title,
    this.icon,
    this.prominent = false,
    this.onPressed,
    this.busy = false,
    this.color,
    this.foreground,
  });

  final String title;
  final IconData? icon;
  final bool prominent;
  final VoidCallback? onPressed;
  final bool busy;

  /// 自定义强调色（prominent 时覆盖 glassAmber）。
  final Color? color;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final accent = color ?? tokens.accent;
    final fg = foreground ?? (prominent ? Colors.white : tokens.label);
    return GlassPressable(
      onTap: busy ? null : onPressed,
      child: GlassPane(
        borderRadius: BorderRadius.circular(999),
        fill: prominent
            ? accent.withValues(alpha: 0.78)
            : tokens.label.withValues(alpha: 0.055),
        stroke: prominent
            ? Colors.white.withValues(alpha: 0.22)
            : tokens.label.withValues(alpha: 0.075),
        strokeWidth: prominent ? 0.8 : 0.7,
        shadows: const [],
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              GlassLoader(size: GlassLoaderSize.mini, color: fg)
            else if (icon != null) ...[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 8),
            ],
            Text(
              title,
              style: GlassFont.of(
                context,
                15,
                GlassFontWeight.semibold,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// iOS `SectionHeader`：26pt 粗体标题（nativeClean），右侧 13pt 中等字重 + 10pt chevron。
class GlassSectionHeader extends StatelessWidget {
  const GlassSectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.onTrailingTap,
    this.titleColor,
    this.trailingColor,
    this.large = true,
  });

  final String title;
  final String? trailing;
  final VoidCallback? onTrailingTap;
  final Color? titleColor;
  final Color? trailingColor;

  /// true → 26pt（Apple 简洁）；false → 21pt（液态样式）。
  final bool large;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          title,
          style: GlassFont.of(
            context,
            large ? GlassTextSize.sectionHeader : GlassTextSize.cardTitle,
            GlassFontWeight.bold,
            color: titleColor ?? tokens.label,
          ),
        ),
        const SizedBox(width: 8),
        const Spacer(),
        if (trailing != null)
          GlassPressable(
            scale: 0.9,
            onTap: onTrailingTap,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  trailing!,
                  style: GlassFont.of(
                    context,
                    13,
                    GlassFontWeight.medium,
                    color: trailingColor ?? tokens.secondary,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 14,
                  color: trailingColor ?? tokens.secondary,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// iOS `GlassLoader`：五根胶囊声波，错相位往复起伏。
enum GlassLoaderSize { regular, compact, mini }

class GlassLoader extends StatefulWidget {
  const GlassLoader({
    super.key,
    this.size = GlassLoaderSize.regular,
    this.color,
    this.animating = true,
  });

  final GlassLoaderSize size;
  final Color? color;
  final bool animating;

  @override
  State<GlassLoader> createState() => _GlassLoaderState();
}

class _GlassLoaderState extends State<GlassLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 840),
  );

  static const _rest = [0.35, 0.7, 1.0, 0.6, 0.3];
  static const _peak = [1.0, 0.45, 0.7, 1.0, 0.5];

  @override
  void initState() {
    super.initState();
    if (widget.animating) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant GlassLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animating && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.animating && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final color = widget.color ?? tokens.accent;
    final s = widget.size;
    final barWidth = s == GlassLoaderSize.regular
        ? 4.0
        : (s == GlassLoaderSize.compact ? 3.0 : 2.0);
    final spacing = s == GlassLoaderSize.regular
        ? 5.0
        : (s == GlassLoaderSize.compact ? 3.0 : 2.0);
    final minHeight = s == GlassLoaderSize.regular
        ? 8.0
        : (s == GlassLoaderSize.compact ? 6.0 : 4.0);
    final maxHeight = s == GlassLoaderSize.regular
        ? 28.0
        : (s == GlassLoaderSize.compact ? 18.0 : 12.0);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = widget.animating ? _controller.value : 0.0;
          return SizedBox(
            height: maxHeight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 5; i++) ...[
                  if (i > 0) SizedBox(width: spacing),
                  Builder(
                    builder: (context) {
                      // 每根柱子相位错开 0.08 周期
                      final phase = (t - i * 0.08) % 1.0;
                      final amount =
                          _rest[i] +
                          (_peak[i] - _rest[i]) *
                              Curves.easeInOut.transform(
                                phase < 0 ? phase + 1 : phase,
                              );
                      return Container(
                        width: barWidth,
                        height: minHeight + (maxHeight - minHeight) * amount,
                        decoration: BoxDecoration(
                          color: color.withValues(
                            alpha: (0.6 + 0.2 * (2 - (i - 2).abs())).clamp(
                              0.0,
                              1.0,
                            ),
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// iOS `EmptyStateView`：44pt 细线图标 + 14pt 注释文字，上下留白 48。
class GlassEmptyState extends StatelessWidget {
  const GlassEmptyState({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, weight: 300, color: tokens.secondary),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: GlassFont.of(
              context,
              14,
              GlassFontWeight.regular,
              color: tokens.secondary,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

/// iOS `ErrorStateView`：网络图标 + 错误信息 + 「重试」玻璃按钮。
class GlassErrorState extends StatelessWidget {
  const GlassErrorState({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.wifi_off_rounded,
            size: 40,
            weight: 300,
            color: tokens.secondary,
          ),
          const SizedBox(height: 14),
          Text(
            message,
            textAlign: TextAlign.center,
            style: GlassFont.of(
              context,
              14,
              GlassFontWeight.regular,
              color: tokens.secondary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          GlassButton(
            title: AppLocalizations.of(context).retry,
            icon: Icons.refresh_rounded,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

/// iOS `LoadingStateView`：声波加载符号 + 「加载中…」。
class GlassLoadingState extends StatelessWidget {
  const GlassLoadingState({
    super.key,
    this.compact = false,
    required this.label,
  });

  final bool compact;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: compact ? 10 : 40,
        horizontal: 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassLoader(
            size: compact ? GlassLoaderSize.compact : GlassLoaderSize.regular,
          ),
          if (!compact) ...[
            const SizedBox(height: 10),
            Text(
              label,
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.regular,
                color: tokens.secondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// iOS `ToastView`：底部悬浮胶囊（磨砂 + 0.8pt 白描边 + 阴影），距底 92。
ToastEntry? _activeToast;
Timer? _toastTimer;

/// 显示一条玻璃轻提示（替代 Material SnackBar），显示在所有弹层之上。
void showGlassToast(
  BuildContext context,
  String message, {
  Duration duration = const Duration(milliseconds: 2200),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _toastTimer?.cancel();
  _activeToast?.entry.remove();
  late final ToastEntry toast;
  final entry = OverlayEntry(
    builder: (context) => _ToastHost(
      message: message,
      onDismissed: () {
        if (_activeToast == toast) _activeToast = null;
      },
    ),
  );
  toast = ToastEntry(entry);
  _activeToast = toast;
  overlay.insert(entry);
  _toastTimer = Timer(duration, () {
    entry.remove();
    if (_activeToast == toast) _activeToast = null;
  });
}

@visibleForTesting
void dismissGlassToastForTesting() {
  _toastTimer?.cancel();
  _activeToast?.entry.remove();
  _activeToast = null;
}

class ToastEntry {
  const ToastEntry(this.entry);
  final OverlayEntry entry;
}

class _ToastHost extends StatefulWidget {
  const _ToastHost({required this.message, required this.onDismissed});
  final String message;
  final VoidCallback onDismissed;

  @override
  State<_ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<_ToastHost> {
  final _dismissed = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _dismissed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens =
        Theme.of(context).extension<GlassThemeColors>() ??
        GlassThemeColors.forBrightness(Theme.of(context).brightness);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.only(
            left: 30,
            right: 30,
            bottom: 92 + bottomInset,
          ),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 350),
            curve: const Cubic(0.34, 1.2, 0.64, 1),
            // 曲线会过冲到 > 1；Opacity 只接受 0–1，否则在 pumpAndSettle 下触发断言。
            builder: (context, value, child) => Transform.translate(
              offset: Offset(0, (1 - value) * 16),
              child: Opacity(opacity: value.clamp(0.0, 1.0), child: child),
            ),
            child: Material(
              color: Colors.transparent,
              child: GlassPane(
                borderRadius: BorderRadius.circular(999),
                blurSigma: 20,
                fill: tokens.isDark
                    ? const Color(0xE61C1C1E)
                    : const Color(0xE6FFFFFF),
                stroke: Colors.white.withValues(alpha: 0.18),
                strokeWidth: 0.8,
                shadows: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                child: Text(
                  widget.message,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  style: GlassFont.of(
                    context,
                    14,
                    GlassFontWeight.medium,
                    color: tokens.label,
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

/// iOS `GlassSwitchToggleStyle`：54×32 轨道、28pt 圆钮带对勾 / 叉号。
class GlassSwitch extends StatelessWidget {
  const GlassSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Semantics(
      toggled: value,
      child: ExcludeSemantics(
        child: GlassPressable(
          scale: 0.97,
          button: false,
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: SizedBox(
            width: 54,
            height: 32,
            child: Stack(
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: const Cubic(0.34, 1.2, 0.64, 1),
                  width: 54,
                  height: 32,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: value
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              tokens.label.withValues(alpha: 0.86),
                              tokens.label.withValues(alpha: 0.72),
                            ],
                          )
                        : null,
                    color: value
                        ? null
                        : tokens.secondary.withValues(alpha: 0.24),
                    border: Border.all(
                      color: Colors.white.withValues(
                        alpha: value ? 0.30 : 0.14,
                      ),
                      width: 0.6,
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: const Cubic(0.34, 1.2, 0.64, 1),
                  width: 28,
                  height: 28,
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tokens.background,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.20),
                        blurRadius: 2.5,
                        offset: const Offset(0, 1.5),
                      ),
                    ],
                  ),
                  child: Icon(
                    value ? Icons.check_rounded : Icons.close_rounded,
                    size: 13,
                    color: value
                        ? tokens.label
                        : tokens.secondary.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// iOS `typeTabs` 分段控件：玻璃胶囊容器，选中项白色 0.20/0.24 胶囊，13pt 半粗。
class GlassSegmentedControl extends StatelessWidget {
  const GlassSegmentedControl({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.padding = const EdgeInsets.all(4),
    this.height = 36,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(999),
      blurSigma: 14,
      shadows: const [],
      padding: padding,
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GlassPressable(
                scale: 0.97,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  height: height - 8,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selectedIndex
                        ? Colors.white.withValues(
                            alpha: tokens.isDark ? 0.24 : 0.20,
                          )
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    labels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      13,
                      GlassFontWeight.semibold,
                      color: i == selectedIndex
                          ? tokens.label
                          : tokens.secondary,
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

/// 页面背景：iOS nativeClean 使用 `systemBackground`（纯白 / 纯黑），无光斑。
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, this.child, this.immersive = false});

  final Widget? child;

  /// 播放页等沉浸页面由封面取色背景负责底色。
  final bool immersive;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return ColoredBox(
      color: immersive ? const Color(0xFF0A0A0C) : tokens.background,
      child: child,
    );
  }
}

/// 0~1 RGB 颜色 + HSL 转换（对应 iOS `RGBColor`）。
class RgbColor {
  const RgbColor(this.r, this.g, this.b);

  final double r;
  final double g;
  final double b;

  Color get color => Color.from(
    alpha: 1,
    red: r.clamp(0, 1),
    green: g.clamp(0, 1),
    blue: b.clamp(0, 1),
  );

  double get luminance => 0.2126 * r + 0.7152 * g + 0.0722 * b;

  ({double h, double s, double l}) toHsl() {
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    final delta = maxC - minC;
    var h = 0.0;
    if (delta > 0) {
      if (maxC == r) {
        h = 60 * ((g - b) / delta) % 6;
      } else if (maxC == g) {
        h = 60 * ((b - r) / delta + 2);
      } else {
        h = 60 * ((r - g) / delta + 4);
      }
    }
    if (h < 0) h += 360;
    final l = (maxC + minC) / 2;
    final s = delta == 0 ? 0.0 : delta / (1 - (2 * l - 1).abs());
    return (h: h, s: s, l: l);
  }

  static RgbColor fromHsl(double h, double s, double l) {
    final c = (1 - (2 * l - 1).abs()) * s;
    final hp = h / 60;
    final x = c * (1 - (hp.remainder(2) - 1).abs());
    var r1 = 0.0, g1 = 0.0, b1 = 0.0;
    switch (hp.floor()) {
      case 0:
        r1 = c;
        g1 = x;
      case 1:
        r1 = x;
        g1 = c;
      case 2:
        g1 = c;
        b1 = x;
      case 3:
        g1 = x;
        b1 = c;
      case 4:
        r1 = x;
        b1 = c;
      default:
        r1 = c;
        b1 = x;
    }
    final m = l - c / 2;
    return RgbColor(r1 + m, g1 + m, b1 + m);
  }

  RgbColor withSaturation(double s) {
    final hsl = toHsl();
    return fromHsl(hsl.h, s, hsl.l);
  }

  RgbColor withLightness(double l) {
    final hsl = toHsl();
    return fromHsl(hsl.h, hsl.s, l);
  }

  RgbColor mixed(RgbColor other, double amount) {
    final a = amount.clamp(0.0, 1.0);
    return RgbColor(
      r * (1 - a) + other.r * a,
      g * (1 - a) + other.g * a,
      b * (1 - a) + other.b * a,
    );
  }

  RgbColor lightened(double amount) => mixed(const RgbColor(1, 1, 1), amount);

  RgbColor darkened(double amount) => mixed(const RgbColor(0, 0, 0), amount);
}

/// 播放器动态调色板（对应 iOS `CoverPalette`）。
class CoverPalette {
  const CoverPalette({
    required this.backgroundTop,
    required this.backgroundBottom,
    required this.accent,
    required this.text,
    required this.secondary,
    required this.blurTop,
    required this.blurBottom,
  });

  final Color backgroundTop;
  final Color backgroundBottom;
  final Color accent;
  final Color text;
  final Color secondary;

  /// 模糊封面上 / 下半区平均色（背景渐变端点）。
  final Color blurTop;
  final Color blurBottom;

  Color get accentSoft => accent.withValues(alpha: 0.26);

  /// 无封面 / 提取失败：回退到全局主题色。
  static CoverPalette fallback(GlassThemeColors tokens) {
    return CoverPalette(
      backgroundTop: tokens.background,
      backgroundBottom: Color.lerp(tokens.background, Colors.black, 0.14)!,
      accent: tokens.highlight,
      text: tokens.label,
      secondary: tokens.secondary,
      blurTop: tokens.background,
      blurBottom: tokens.background,
    );
  }

  static CoverPalette make(
    RgbColor? dominant,
    CoverSamples samples,
    Brightness brightness,
    GlassThemeColors tokens,
  ) {
    if (dominant == null) return fallback(tokens);
    final dark = brightness == Brightness.dark;
    final bgBase = dominant.withSaturation(dark ? 0.26 : 0.32);
    final bgTop = bgBase.withLightness(dark ? 0.20 : 0.74);
    final bgBottom = bgBase.withLightness(dark ? 0.08 : 0.56);
    final accent = dominant
        .withSaturation(dark ? 0.68 : 0.62)
        .withLightness(dark ? 0.72 : 0.50)
        .color;
    final text = bgTop.luminance > 0.52
        ? const Color(0xFF1C1C21)
        : const Color(0xFFFAFAFC);
    return CoverPalette(
      backgroundTop: bgTop.color,
      backgroundBottom: bgBottom.color,
      accent: accent,
      text: text,
      secondary: text.withValues(alpha: 0.66),
      blurTop: samples.top.lightened(0.28).color,
      blurBottom: samples.bottom.darkened(0.48).color,
    );
  }
}

/// 封面缩略图采样：主色（色相聚类）+ 上 / 下半区平均色。
class CoverSamples {
  const CoverSamples({
    required this.dominant,
    required this.top,
    required this.bottom,
  });

  final RgbColor? dominant;
  final RgbColor top;
  final RgbColor bottom;
}

/// 对应 iOS `PaletteExtractor.dominantColor`：48×48 缩图按色相 16 桶聚类取最大簇。
class CoverPaletteExtractor {
  const CoverPaletteExtractor._();

  static final Map<String, Future<CoverSamples?>> _cache = {};

  static Future<CoverSamples?> extract(String? url, ImageProvider? provider) {
    if (url == null || url.isEmpty || provider == null) {
      return Future.value(null);
    }
    return _cache.putIfAbsent(url, () => _extract(provider));
  }

  static Future<CoverSamples?> _extract(ImageProvider provider) async {
    try {
      final completer = Completer<ui.Image>();
      final stream = ResizeImage(
        provider,
        width: 48,
        height: 48,
      ).resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (info, _) {
          if (!completer.isCompleted) completer.complete(info.image);
        },
        onError: (error, stack) {
          if (!completer.isCompleted) {
            completer.completeError(error);
          }
        },
      );
      stream.addListener(listener);
      final image = await completer.future.timeout(const Duration(seconds: 6));
      stream.removeListener(listener);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      final px = data.buffer.asUint8List();
      const size = 48;
      final buckets = List.generate(16, (_) => List.filled(4, 0.0));
      final top = List.filled(3, 0.0);
      final bottom = List.filled(3, 0.0);
      var topCount = 0, bottomCount = 0;
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          final off = (y * size + x) * 4;
          final a = px[off + 3] / 255;
          if (a <= 0.85) continue;
          final r = px[off] / 255, g = px[off + 1] / 255, b = px[off + 2] / 255;
          // 图片坐标原点在左上：y < size/2 为视觉上半区
          if (y < size ~/ 2) {
            top[0] += r;
            top[1] += g;
            top[2] += b;
            topCount++;
          } else {
            bottom[0] += r;
            bottom[1] += g;
            bottom[2] += b;
            bottomCount++;
          }
          final hsl = RgbColor(r, g, b).toHsl();
          if (hsl.l <= 0.09 || hsl.l >= 0.93) continue;
          final bucket = (hsl.h / 360 * 16).clamp(0, 15).floor();
          final weight = 0.30 + hsl.s * 0.70;
          buckets[bucket][0] += 1; // count
          buckets[bucket][1] += r * weight;
          buckets[bucket][2] += g * weight;
          buckets[bucket][3] += b * weight;
        }
      }
      var best = buckets[0];
      for (final b in buckets) {
        if (b[0] > best[0]) best = b;
      }
      final dominant = best[0] > 0
          ? RgbColor(best[1] / best[0], best[2] / best[0], best[3] / best[0])
          : null;
      return CoverSamples(
        dominant: dominant,
        top: topCount > 0
            ? RgbColor(top[0] / topCount, top[1] / topCount, top[2] / topCount)
            : const RgbColor(0.5, 0.5, 0.5),
        bottom: bottomCount > 0
            ? RgbColor(
                bottom[0] / bottomCount,
                bottom[1] / bottomCount,
                bottom[2] / bottomCount,
              )
            : const RgbColor(0.4, 0.4, 0.4),
      );
    } catch (_) {
      return null;
    }
  }
}

/// 封面取色解析结果：异步提取并缓存，失败回退全局主题色。
class CoverPaletteBuilder extends StatelessWidget {
  const CoverPaletteBuilder({
    super.key,
    required this.coverUrl,
    required this.builder,
  });

  final String? coverUrl;
  final Widget Function(BuildContext context, CoverPalette palette) builder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.glass;
    final provider = coverUrl == null || coverUrl!.isEmpty
        ? null
        : CachedNetworkImageProvider(coverUrl!);
    return FutureBuilder<CoverSamples?>(
      future: CoverPaletteExtractor.extract(coverUrl, provider),
      builder: (context, snapshot) => builder(
        context,
        CoverPalette.make(
          snapshot.data?.dominant,
          snapshot.data ??
              const CoverSamples(
                dominant: null,
                top: RgbColor(0.5, 0.5, 0.5),
                bottom: RgbColor(0.4, 0.4, 0.4),
              ),
          theme.brightness,
          tokens,
        ),
      ),
    );
  }
}

/// iOS `CoverBlurBackground`：主色渐变 + 高斯模糊封面（呼吸缩放）+ 封面上下区渐变 + 明暗遮罩。
class CoverBlurBackdrop extends StatelessWidget {
  const CoverBlurBackdrop({
    super.key,
    required this.coverUrl,
    required this.palette,
  });

  final String? coverUrl;
  final CoverPalette palette;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final dark = tokens.isDark;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [palette.backgroundTop, palette.backgroundBottom],
            ),
          ),
        ),
        if (coverUrl != null && coverUrl!.isNotEmpty) ...[
          _BreathingImage(url: coverUrl!, opacity: 0.38),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  palette.blurTop.withValues(alpha: 0.62),
                  palette.blurBottom.withValues(alpha: 0.62),
                ],
              ),
            ),
          ),
        ],
        ColoredBox(
          color: dark
              ? Colors.black.withValues(alpha: 0.30)
              : Colors.white.withValues(alpha: 0.10),
        ),
        // AmbientGlowView：主色 / 次色两团柔光
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.3, -0.7),
                radius: 0.9,
                colors: [
                  palette.accent.withValues(alpha: 0.22),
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
                center: const Alignment(-0.6, 0.9),
                radius: 1.0,
                colors: [
                  palette.secondary.withValues(alpha: 0.10),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: dark
                  ? [
                      Colors.black.withValues(alpha: 0.22),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.34),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.08),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.12),
                    ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BreathingImage extends StatefulWidget {
  const _BreathingImage({required this.url, required this.opacity});
  final String url;
  final double opacity;

  @override
  State<_BreathingImage> createState() => _BreathingImageState();
}

class _BreathingImageState extends State<_BreathingImage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  @override
  void initState() {
    super.initState();
    _controller.repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Transform.scale(
        scale: 1.0 + 0.10 * Curves.easeInOut.transform(_controller.value),
        child: Opacity(
          opacity: widget.opacity,
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 36, sigmaY: 36),
            child: CachedNetworkImage(
              imageUrl: widget.url,
              fit: BoxFit.cover,
              memCacheWidth: 480,
              memCacheHeight: 480,
              placeholder: (_, _) => const SizedBox.shrink(),
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}

/// iOS `PlayPauseMorphIcon`：三角 / 双竖线在固定画布内淡入淡出 + 缩放。
class PlayPauseMorphIcon extends StatelessWidget {
  const PlayPauseMorphIcon({
    super.key,
    required this.isPlaying,
    required this.color,
    this.size = 22,
  });

  final bool isPlaying;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size + 6,
      height: size + 6,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedOpacity(
            opacity: isPlaying ? 0 : 1,
            duration: const Duration(milliseconds: 280),
            child: AnimatedScale(
              scale: isPlaying ? 0.82 : 1,
              duration: const Duration(milliseconds: 280),
              curve: const Cubic(0.34, 1.3, 0.64, 1),
              child: Icon(
                Icons.play_arrow_rounded,
                size: size * 1.15,
                color: color,
              ),
            ),
          ),
          AnimatedOpacity(
            opacity: isPlaying ? 1 : 0,
            duration: const Duration(milliseconds: 280),
            child: AnimatedScale(
              scale: isPlaying ? 1 : 0.82,
              duration: const Duration(milliseconds: 280),
              curve: const Cubic(0.34, 1.3, 0.64, 1),
              child: Icon(Icons.pause_rounded, size: size * 1.1, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// iOS `NowPlayingIndicator`：三根 3pt 均衡器柱，高 5 ↔ 14。
class NowPlayingIndicator extends StatefulWidget {
  const NowPlayingIndicator({super.key, this.color});

  final Color? color;

  @override
  State<NowPlayingIndicator> createState() => _NowPlayingIndicatorState();
}

class _NowPlayingIndicatorState extends State<NowPlayingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );

  @override
  void initState() {
    super.initState();
    _controller.repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? context.glass.accent;
    return SizedBox(
      width: 13,
      height: 16,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 3; i++)
                Container(
                  width: 3,
                  height:
                      5 +
                      9 *
                          Curves.easeInOut.transform(
                            (t + i * 0.12) %
                                1.0 *
                                (t > 0.5 ? 2 * (1 - t) : 2 * t),
                          ),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// iOS `WaveBar` 进度条（默认样式 3 波浪）：正弦波形，已播放段高亮发光，拖动定位。
class WaveSeekBar extends StatefulWidget {
  const WaveSeekBar({
    super.key,
    required this.progress,
    required this.duration,
    required this.accent,
    required this.track,
    required this.playing,
    required this.onSeek,
    this.onSeekBy,
  });

  final Duration progress;
  final Duration duration;
  final Color accent;
  final Color track;
  final bool playing;
  final ValueChanged<double>? onSeek;
  final ValueChanged<Duration>? onSeekBy;

  @override
  State<WaveSeekBar> createState() => _WaveSeekBarState();
}

class _WaveSeekBarState extends State<WaveSeekBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _phase = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );
  double? _dragRatio;

  @override
  void initState() {
    super.initState();
    if (widget.playing) _phase.repeat();
  }

  @override
  void didUpdateWidget(covariant WaveSeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !_phase.isAnimating) {
      _phase.repeat();
    } else if (!widget.playing && _phase.isAnimating) {
      _phase.stop();
    }
  }

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  double get _ratio {
    if (_dragRatio != null) return _dragRatio!;
    final total = widget.duration.inMilliseconds;
    if (total <= 0) return 0;
    return (widget.progress.inMilliseconds / total).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => setState(() => _dragRatio = _ratio),
          onHorizontalDragUpdate: (details) {
            setState(
              () => _dragRatio = (details.localPosition.dx / width).clamp(
                0.0,
                1.0,
              ),
            );
          },
          onHorizontalDragEnd: (_) {
            final ratio = _dragRatio;
            setState(() => _dragRatio = null);
            if (ratio != null) widget.onSeek?.call(ratio);
          },
          onHorizontalDragCancel: () => setState(() => _dragRatio = null),
          onTapUp: (details) => widget.onSeek?.call(
            (details.localPosition.dx / width).clamp(0.0, 1.0),
          ),
          child: SizedBox(
            height: 20,
            child: AnimatedBuilder(
              animation: _phase,
              builder: (context, _) => CustomPaint(
                painter: _WavePainter(
                  phase: widget.playing ? _phase.value : 0.0,
                  ratio: _ratio,
                  accent: widget.accent,
                  track: widget.track,
                  dragging: _dragRatio != null,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WavePainter extends CustomPainter {
  const _WavePainter({
    required this.phase,
    required this.ratio,
    required this.accent,
    required this.track,
    required this.dragging,
  });

  final double phase;
  final double ratio;
  final Color accent;
  final Color track;
  final bool dragging;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _wavePath(size);
    // 未播放：暗色渐变轨道
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [
            accent.withValues(alpha: 0.25),
            track.withValues(alpha: 0.45),
            accent.withValues(alpha: 0.15),
          ],
        ).createShader(Offset.zero & size),
    );
    // 已播放：辉光 + 高亮波形（裁剪到已播放宽度）
    final playedWidth = size.width * ratio;
    if (playedWidth > 0.5) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, playedWidth, size.height));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = accent.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.6
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0.95),
              accent,
              accent.withValues(alpha: 0.6),
            ],
          ).createShader(Offset.zero & size)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, dragging ? 8 : 5),
      );
      canvas.restore();
    }
  }

  Path _wavePath(Size size) {
    final path = Path();
    final mid = size.height / 2;
    path.moveTo(0, mid);
    for (var x = 2.0; x <= size.width; x += 2) {
      final y =
          mid +
          math.sin(x / size.width * math.pi * 2 * 2.4 + phase * math.pi * 2) *
              3.2;
      path.lineTo(x, y);
    }
    return path;
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) =>
      old.phase != phase ||
      old.ratio != ratio ||
      old.accent != accent ||
      old.track != track ||
      old.dragging != dragging;
}

/// iOS `seekPillButton`：±15 秒胶囊按钮（30×22，11pt）。
class SeekPillButton extends StatelessWidget {
  const SeekPillButton({
    super.key,
    required this.forward,
    required this.color,
    required this.onTap,
  });

  final bool forward;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassPressable(
      onTap: onTap,
      child: SizedBox(
        width: 30,
        height: 22,
        child: CustomPaint(
          painter: _Seek15Painter(forward: forward, color: color),
        ),
      ),
    );
  }
}

class _Seek15Painter extends CustomPainter {
  const _Seek15Painter({required this.forward, required this.color});
  final bool forward;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.height / 2 - 1.5;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = color;
    final start = forward ? -math.pi * 0.35 : -math.pi * 0.65;
    final sweep = forward ? math.pi * 1.7 : -math.pi * 1.7;
    canvas.drawArc(rect, start, sweep, false, paint);
    // 箭头
    final tip = Offset(
      rect.center.dx + radius * math.cos(start),
      rect.center.dy + radius * math.sin(start),
    );
    final arrow = Path()
      ..moveTo(tip.dx + (forward ? -4 : 4), tip.dy - 4)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(tip.dx + (forward ? -4 : 4), tip.dy + 4);
    canvas.drawPath(arrow, paint);
    final painter = TextPainter(
      text: TextSpan(
        text: '15',
        style: TextStyle(
          color: color,
          fontSize: 7.5,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      size.center(Offset.zero) - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _Seek15Painter old) =>
      old.forward != forward || old.color != color;
}

/// SF Symbol `backward.fill` / `forward.fill`：双三角。
class SkipFillIcon extends StatelessWidget {
  const SkipFillIcon({
    super.key,
    required this.forward,
    required this.size,
    required this.color,
  });

  final bool forward;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _SkipFillPainter(forward: forward, color: color),
      ),
    );
  }
}

class _SkipFillPainter extends CustomPainter {
  const _SkipFillPainter({required this.forward, required this.color});
  final bool forward;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final w = size.width, h = size.height;
    final half = w / 2;
    Path tri(double x) {
      final p = Path();
      if (forward) {
        p.moveTo(x, 0);
        p.lineTo(x + half, h / 2);
        p.lineTo(x, h);
      } else {
        p.moveTo(x + half, 0);
        p.lineTo(x, h / 2);
        p.lineTo(x + half, h);
      }
      return p..close();
    }

    canvas.drawPath(tri(0), paint);
    canvas.drawPath(tri(half + 1), paint);
  }

  @override
  bool shouldRepaint(covariant _SkipFillPainter old) =>
      old.forward != forward || old.color != color;
}

/// SF Symbol `waveform`：排行榜卡水印。
class WaveformIcon extends StatelessWidget {
  const WaveformIcon({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _WaveformPainter(color: color)),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round;
    const heights = [0.35, 0.7, 1.0, 0.6, 0.85, 0.45, 0.75];
    final bars = heights.length;
    final barWidth = size.width / (bars * 1.6);
    final gap = barWidth * 0.6;
    for (var i = 0; i < bars; i++) {
      final x = i * (barWidth + gap) + barWidth / 2;
      final h = size.height * heights[i];
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - barWidth / 2, (size.height - h) / 2, barWidth, h),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter old) => old.color != color;
}

/// 根导航器上的详情页外壳：systemBackground + 38pt 玻璃返回键 + 居中 17pt 标题。
class GlassPageScaffold extends StatelessWidget {
  const GlassPageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.loading = false,
    this.loadingLabel = '',
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final bool loading;
  final String loadingLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final overlay = tokens.isDark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: tokens.background,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                child: Row(
                  children: [
                    GlassIconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      icon: Icons.chevron_left_rounded,
                      iconSize: 22,
                      liquid: true,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: GlassFont.of(
                          context,
                          17,
                          GlassFontWeight.semibold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(mainAxisSize: MainAxisSize.min, children: actions),
                  ],
                ),
              ),
              Expanded(
                child: loading
                    ? Center(child: GlassLoadingState(label: loadingLabel))
                    : body,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// iOS 风格底部弹层：顶部圆角 + 可选拖动指示条 + 安全区。
Future<T?> showGlassSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool dragHandle = true,
  bool isScrollControlled = false,
  bool isDismissible = true,
  Color? backgroundColor,
  double? height,
}) {
  return showModalBottomSheet<T>(
    context: context,
    // iOS 的 sheet 覆盖整个屏幕（包括底部标签栏）；这里统一挂到根导航器上，
    // 避免从标签页内部弹出的面板被 shell 的 dock 压在下面。
    useRootNavigator: true,
    isScrollControlled: isScrollControlled,
    showDragHandle: dragHandle,
    isDismissible: isDismissible,
    backgroundColor: backgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(GlassRadius.sheet),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (sheetContext) {
      final bottom = MediaQuery.viewInsetsOf(sheetContext).bottom;
      Widget child = builder(sheetContext);
      if (height != null) child = SizedBox(height: height, child: child);
      return Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: child,
      );
    },
  );
}

/// iOS 风格确认弹窗（UIAlert 观感：17pt 半粗标题、13pt 正文、强调色文字按钮）。
Future<bool> showGlassConfirm(
  BuildContext context, {
  required String title,
  String? message,
  String? confirmLabel,
  String? cancelLabel,
  bool destructive = false,
}) async {
  final l10n = MaterialLocalizations.of(context);
  final tokens = context.glass;
  final result = await showDialog<bool>(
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
              title,
              textAlign: TextAlign.center,
              style: GlassFont.of(dialogContext, 17, GlassFontWeight.semibold),
            ),
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: GlassFont.of(
                  dialogContext,
                  13,
                  GlassFontWeight.regular,
                  color: tokens.secondary,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    style: TextButton.styleFrom(foregroundColor: tokens.accent),
                    child: Text(cancelLabel ?? l10n.cancelButtonLabel),
                  ),
                ),
                Container(width: 1, height: 28, color: tokens.hairline),
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    style: TextButton.styleFrom(
                      foregroundColor: destructive
                          ? tokens.danger
                          : tokens.accent,
                    ),
                    child: Text(
                      confirmLabel ?? l10n.okButtonLabel,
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
  return result ?? false;
}
