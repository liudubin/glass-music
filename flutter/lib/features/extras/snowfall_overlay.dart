import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings/settings_controller.dart';

/// 圣诞氛围：全屏飘雪（移植 iOS `SnowfallView`）。
///
/// 由 shell 叠在标签页上方（不拦截点击、读屏忽略）。`snowfall` 设置关闭时只返回
/// `SizedBox.shrink()`：不建控制器、不创建绘制层。开启时用单个 `AnimationController`
/// 驱动一枚 `CustomPaint`：约 40–60 片雪花分 3 层（远 / 中 / 近），参数由稳定 hash
/// 决定（视图重建不会跳），每帧按时间算位置（下落 + 轻摆 + 轻微自转），
/// 不用几十个独立动画。`MediaQuery.disableAnimations`（减弱动态效果）时只画静止薄雪；
/// 应用切到后台时暂停动画，回到前台继续。
class SnowfallOverlay extends ConsumerWidget {
  const SnowfallOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(settingsProvider.select((s) => s.snowfall));
    if (!enabled) return const SizedBox.shrink();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return _SnowfallCanvas(
      animate: !reduceMotion,
      // 深色：纯白；浅色：偏蓝的雪（iOS SnowfallView 的 0.62 / 0.70 / 0.86）。
      color: dark ? Colors.white : const Color(0xFF9EB3DB),
    );
  }
}

class _SnowfallCanvas extends StatefulWidget {
  const _SnowfallCanvas({required this.animate, required this.color});

  final bool animate;
  final Color color;

  @override
  State<_SnowfallCanvas> createState() => _SnowfallCanvasState();
}

class _SnowfallCanvasState extends State<_SnowfallCanvas>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _SnowfallCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) _syncAnimation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (resumed == _resumed) return;
    _resumed = resumed;
    _syncAnimation();
  }

  void _syncAnimation() {
    if (widget.animate && _resumed) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: true,
      child: ExcludeSemantics(
        child: SizedBox.expand(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                // 用控制器开始以来的累计时间（秒）；静止模式下恒为 0。
                final elapsed = _controller.lastElapsedDuration;
                final time = widget.animate && elapsed != null
                    ? elapsed.inMicroseconds / Duration.microsecondsPerSecond
                    : 0.0;
                return CustomPaint(
                  painter: SnowfallPainter(
                    color: widget.color,
                    animate: widget.animate,
                    time: time,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// 单片的稳定参数（三层的半径 / 速度 / 摆幅 / 透明度不同）。
@immutable
class Snowflake {
  const Snowflake({
    required this.layer,
    required this.x0,
    required this.y0,
    required this.radius,
    required this.speed,
    required this.sway,
    required this.phase,
    required this.frequency,
    required this.opacity,
    required this.spin,
    required this.flatten,
  });

  /// 0 = 远，1 = 中，2 = 近。
  final int layer;

  /// 起始横 / 纵坐标（0~1，相对宽高）。
  final double x0;
  final double y0;

  /// 半径（dp）。
  final double radius;

  /// 下落速度（屏幕高度 / 秒）。
  final double speed;

  /// 水平摆幅（相对宽度）。
  final double sway;

  /// 摆动相位（弧度）。
  final double phase;

  /// 摆动频率（弧度 / 秒）。
  final double frequency;

  /// 基础不透明度。
  final double opacity;

  /// 自转角速度（弧度 / 秒；远层为 0，不可见）。
  final double spin;

  /// 椭圆压扁比例（高 / 宽）；< 1 时自转可见。
  final double flatten;
}

/// 稳定 hash（32 位运算，跨平台确定）；同一个 `index`/`seed` 永远得到同一个 0~1 值。
double snowfallHash(int index, int seed) {
  var x = (index * 73856093) ^ (seed * 19349663);
  x &= 0xFFFFFFFF;
  x ^= x >>> 13;
  x = (x * 0x5bd1e995) & 0xFFFFFFFF;
  x ^= x >>> 15;
  return (x % 10000) / 10000;
}

/// 雪花数量：按宽度自适应，限制在 40–60 片（任务约定；iOS 原版是 24–110）。
int snowflakeCountForWidth(double width) {
  final count = (width / 7).round();
  return math.max(40, math.min(60, count));
}

/// 生成 [buildSnowflakesForWidth] 的确定性雪花列表。
List<Snowflake> buildSnowflakesForWidth(double width, {int seed = 0}) {
  final count = snowflakeCountForWidth(width);
  final flakes = <Snowflake>[];
  for (var i = 0; i < count; i++) {
    double h(int salt) => snowfallHash(i, seed * 31 + salt);
    final layer = i % 3;
    final radius = switch (layer) {
      0 => 1.0 + h(3) * 1.0,
      1 => 1.6 + h(3) * 1.2,
      _ => 2.4 + h(3) * 1.8,
    };
    final speed = switch (layer) {
      0 => 0.025 + h(4) * 0.035,
      1 => 0.045 + h(4) * 0.040,
      _ => 0.070 + h(4) * 0.050,
    };
    final sway = switch (layer) {
      0 => 0.004 + h(5) * 0.010,
      1 => 0.008 + h(5) * 0.014,
      _ => 0.012 + h(5) * 0.020,
    };
    final opacity = switch (layer) {
      0 => 0.35 + h(8) * 0.25,
      1 => 0.50 + h(8) * 0.30,
      _ => 0.70 + h(8) * 0.30,
    };
    final flatten = switch (layer) {
      0 => 0.85 + h(9) * 0.15,
      1 => 0.70 + h(9) * 0.20,
      _ => 0.55 + h(9) * 0.25,
    };
    final direction = h(11) < 0.5 ? -1.0 : 1.0;
    final spin = layer == 0 ? 0.0 : direction * (0.10 + h(10) * 0.30);
    flakes.add(
      Snowflake(
        layer: layer,
        x0: h(1),
        y0: h(2),
        radius: radius,
        speed: speed,
        sway: sway,
        phase: h(6) * 2 * math.pi,
        frequency: 0.40 + h(7) * 0.80,
        opacity: opacity.clamp(0.0, 1.0),
        spin: spin,
        flatten: flatten.clamp(0.0, 1.0),
      ),
    );
  }
  return flakes;
}

/// 飘雪画笔：`animate` 为 false（减弱动态效果 / 暂停）时只画静止薄雪并降低透明度，
/// 位置不随时间变化；否则按 [time]（秒）计算下落、摆动与自转。
class SnowfallPainter extends CustomPainter {
  SnowfallPainter({
    required this.color,
    required this.animate,
    required this.time,
    this.seed = 0,
  });

  final Color color;

  /// 是否处于动画状态；false 时忽略 [time]。
  final bool animate;

  /// 动画时间（秒）。
  final double time;

  /// 雪花布局种子（默认 0 即 iOS 的固定布局）。
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final flakes = buildSnowflakesForWidth(size.width, seed: seed);
    final paint = Paint()..isAntiAlias = true;
    for (final flake in flakes) {
      final opacity = (flake.opacity * (animate ? 1.0 : 0.7)).clamp(0.0, 1.0);
      paint.color = color.withValues(alpha: opacity);
      if (!animate) {
        // 减弱动态效果 / 暂停：静止的一层薄雪（无摆动、不从顶部偏移）
        final center = Offset(flake.x0 * size.width, flake.y0 * size.height);
        canvas.drawOval(
          Rect.fromCenter(
            center: center,
            width: flake.radius * 2,
            height: flake.radius * 2 * flake.flatten,
          ),
          paint,
        );
        continue;
      }
      // 下落：按时间取模，落到底部后回到顶部（上下各留 10 的余量）。
      final progress = (flake.y0 + time * flake.speed) % 1.0;
      final y = progress * (size.height + 20) - 10;
      // 左右摆动。
      final x =
          (flake.x0 +
              math.sin(time * flake.frequency + flake.phase) * flake.sway) *
          size.width;
      final rotation = flake.spin == 0 ? 0.0 : time * flake.spin + flake.phase;
      if (rotation == 0.0) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x, y),
            width: flake.radius * 2,
            height: flake.radius * 2 * flake.flatten,
          ),
          paint,
        );
        continue;
      }
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rotation);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: flake.radius * 2,
          height: flake.radius * 2 * flake.flatten,
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant SnowfallPainter oldDelegate) {
    return oldDelegate.time != time ||
        oldDelegate.color != color ||
        oldDelegate.animate != animate ||
        oldDelegate.seed != seed;
  }
}
