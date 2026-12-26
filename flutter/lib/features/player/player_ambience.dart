import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'player_prefs.dart';

/// 播放器氛围层：背景浮尘（`ambienceDust`）+ DJ 节奏脉冲光效（`djGlow`）。
///
/// - 浮尘：26 × 密度 个小白点缓慢下落 / 漂移 / 闪烁（iOS `AmbientGlowView`）。
/// - DJ 光效：约 110 BPM 的两圈径向扩散光环 + 环绕光点链（iOS `DJVisualView`）。
/// - 只在播放中运行；暂停 / `MediaQuery.disableAnimations` 时静止不耗电。
class PlayerAtmosphere extends StatefulWidget {
  const PlayerAtmosphere({
    super.key,
    required this.accent,
    required this.secondary,
    required this.playing,
    required this.prefs,
  });

  final Color accent;
  final Color secondary;
  final bool playing;
  final PlayerPrefs prefs;

  bool get hasDust => prefs.dustMode == PlayerDustMode.snow;

  bool get hasGlow => prefs.djGlow;

  @override
  State<PlayerAtmosphere> createState() => _PlayerAtmosphereState();
}

class _PlayerAtmosphereState extends State<PlayerAtmosphere>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  );
  bool _reduceMotion = false;

  bool get _shouldRun =>
      widget.playing && !_reduceMotion && (widget.hasDust || widget.hasGlow);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncClock();
  }

  @override
  void didUpdateWidget(covariant PlayerAtmosphere oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncClock();
  }

  void _syncClock() {
    if (_shouldRun) {
      if (!_clock.isAnimating) _clock.repeat();
    } else if (_clock.isAnimating) {
      _clock.stop();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.hasDust && !widget.hasGlow) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: PlayerAtmospherePainter(
            animation: _clock,
            animate: _shouldRun,
            accent: widget.accent,
            secondary: widget.secondary,
            dust: widget.hasDust,
            dustDensity: widget.prefs.dustDensity,
            dustSize: widget.prefs.dustSize,
            djGlow: widget.hasGlow,
            djIntensity: widget.prefs.djGlowIntensity,
          ),
        ),
      ),
    );
  }
}

class PlayerAtmospherePainter extends CustomPainter {
  PlayerAtmospherePainter({
    required this.animation,
    required this.animate,
    required this.accent,
    required this.secondary,
    required this.dust,
    required this.dustDensity,
    required this.dustSize,
    required this.djGlow,
    required this.djIntensity,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final bool animate;
  final Color accent;
  final Color secondary;
  final bool dust;
  final double dustDensity;
  final double dustSize;
  final bool djGlow;
  final double djIntensity;

  double get _t => animation.value <= 0 ? 1.7 : animation.value * 60.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final t = _t;
    final w = size.width;
    final h = size.height;
    if (dust) _paintDust(canvas, size, t);
    if (djGlow) _paintDjGlow(canvas, Size(w, h), t);
  }

  void _paintDust(Canvas canvas, Size size, double t) {
    final w = size.width;
    final h = size.height;
    final count = math.max(
      8,
      math.min(80, (26 * dustDensity.clamp(0.4, 2.6)).round()),
    );
    final sizeScale = dustSize.clamp(0.6, 3.2);
    for (var i = 0; i < count; i++) {
      final seed = i.toDouble();
      final drift = math.sin(t * 0.35 + seed * 1.9) * 18;
      final rawX = w * (0.08 + (seed * 0.137) % 0.84) + drift;
      final px = rawX % math.max(w, 1);
      final rawFall = t * (18 + seed.toDouble() % 9) + seed * 47;
      final fall = rawFall % math.max(h + 60, 1) - 30;
      final tw = 0.55 + 0.45 * math.sin(t * 1.2 + seed);
      final r = (1.15 + 1.55 * tw) * sizeScale;
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: 0.055 + 0.055 * tw);
      canvas.drawCircle(Offset(px, fall), r, paint);
    }
  }

  void _paintDjGlow(Canvas canvas, Size size, double t) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w * 0.5, h * 0.42);
    final rMax = math.min(w, h) * 0.9;

    void halo(double progress, Color color, double alphaScale) {
      final eased = progress * progress * (3 - 2 * progress);
      final radius = rMax * (0.15 + 0.55 * eased);
      final alpha = (0.5 * (1 - eased) * djIntensity.clamp(0, 1) * alphaScale)
          .clamp(0.0, 1.0);
      if (alpha <= 0.001 || radius <= 0) return;
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    halo((t % 0.55) / 0.55, accent, 1.0);
    halo(((t + 0.275) % 0.55) / 0.55, secondary, 0.8);

    // 环绕彩带：缓慢公转的光点链。
    final angle = t * 0.25;
    const segments = 7;
    for (var i = 0; i < segments; i++) {
      final a = angle + i / segments * 2 * math.pi;
      final px = center.dx + math.cos(a) * rMax * 0.34;
      final py = center.dy + math.sin(a) * rMax * 0.34;
      final r = rMax * 0.10;
      final alpha = (0.16 * djIntensity.clamp(0, 1)).clamp(0.0, 1.0);
      if (alpha <= 0.001) continue;
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: alpha),
            accent.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: Offset(px, py), radius: r));
      canvas.drawCircle(Offset(px, py), r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant PlayerAtmospherePainter old) {
    return old.animate != animate ||
        old.accent != accent ||
        old.secondary != secondary ||
        old.dust != dust ||
        old.dustDensity != dustDensity ||
        old.dustSize != dustSize ||
        old.djGlow != djGlow ||
        old.djIntensity != djIntensity;
  }
}
