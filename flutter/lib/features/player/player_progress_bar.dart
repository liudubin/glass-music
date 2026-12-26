import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/widgets/glass_kit.dart';
import 'player_prefs.dart';

/// 可切换样式的进度条（iOS `SeekBar`）：流光 / 辉光 / 极光 / 波浪，统一支持点按与拖动定位。
class GlassSeekBar extends StatefulWidget {
  const GlassSeekBar({
    super.key,
    required this.progress,
    required this.duration,
    required this.accent,
    required this.track,
    required this.style,
    required this.playing,
    required this.onSeek,
  });

  final Duration progress;
  final Duration duration;
  final Color accent;
  final Color track;
  final PlayerProgressStyle style;
  final bool playing;
  final ValueChanged<double> onSeek;

  @override
  State<GlassSeekBar> createState() => _GlassSeekBarState();
}

class _GlassSeekBarState extends State<GlassSeekBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  double? _dragRatio;

  bool get _animateFlow =>
      widget.playing && widget.style == PlayerProgressStyle.flow;

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant GlassSeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (_animateFlow) {
      if (!_flow.isAnimating) _flow.repeat(reverse: true);
    } else if (_flow.isAnimating) {
      _flow.stop();
    }
  }

  @override
  void dispose() {
    _flow.dispose();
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
    if (widget.style == PlayerProgressStyle.wave) {
      // 波浪样式直接复用现有 [WaveSeekBar]（纯 Sine 波形 + 发光已播放段）。
      return WaveSeekBar(
        progress: widget.progress,
        duration: widget.duration,
        accent: widget.accent,
        track: widget.track,
        playing: widget.playing,
        onSeek: widget.onSeek,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) =>
              widget.onSeek((details.localPosition.dx / width).clamp(0.0, 1.0)),
          onHorizontalDragStart: (_) => setState(() => _dragRatio = _ratio),
          onHorizontalDragUpdate: (details) => setState(
            () =>
                _dragRatio = (details.localPosition.dx / width).clamp(0.0, 1.0),
          ),
          onHorizontalDragEnd: (_) {
            final ratio = _dragRatio;
            setState(() => _dragRatio = null);
            if (ratio != null) widget.onSeek(ratio);
          },
          onHorizontalDragCancel: () => setState(() => _dragRatio = null),
          child: SizedBox(
            height: 32,
            width: double.infinity,
            child: AnimatedBuilder(
              animation: _flow,
              builder: (context, _) => CustomPaint(
                painter: _GlassSeekPainter(
                  style: widget.style,
                  ratio: _ratio,
                  accent: widget.accent,
                  track: widget.track,
                  phase: _flow.value,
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

class _GlassSeekPainter extends CustomPainter {
  const _GlassSeekPainter({
    required this.style,
    required this.ratio,
    required this.accent,
    required this.track,
    required this.phase,
    required this.dragging,
  });

  final PlayerProgressStyle style;
  final double ratio;
  final Color accent;
  final Color track;
  final double phase;
  final bool dragging;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    if (width <= 0) return;
    final centerY = size.height / 2;
    final played = width * ratio;
    final thumbX = (width * ratio)
        .clamp(7.0, math.max(width - 7, 7.0))
        .toDouble();

    switch (style) {
      case PlayerProgressStyle.flow:
        _paintFlow(canvas, width, centerY, played, thumbX);
      case PlayerProgressStyle.glow:
        _paintGlow(canvas, width, centerY, played, thumbX);
      case PlayerProgressStyle.aurora:
        _paintAurora(canvas, width, centerY, played, thumbX);
      case PlayerProgressStyle.wave:
        break;
    }
  }

  RRect _capsule(double left, double top, double w, double h) {
    return RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, math.max(w, 0), h),
      Radius.circular(h / 2),
    );
  }

  void _glowRect(Canvas canvas, RRect rect, Color color, double blur) {
    canvas.drawRRect(
      rect,
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
  }

  void _paintKnob(Canvas canvas, double thumbX, double centerY) {
    final radius = dragging ? 11.0 : 7.0;
    canvas.drawCircle(
      Offset(thumbX, centerY + 1),
      radius,
      Paint()
        ..color = accent.withValues(alpha: 0.7)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, dragging ? 10 : 3.5),
    );
    canvas.drawCircle(
      Offset(thumbX, centerY),
      radius,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(thumbX, centerY),
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.white.withValues(alpha: 0.95),
    );
  }

  void _paintFlow(
    Canvas canvas,
    double width,
    double centerY,
    double played,
    double thumbX,
  ) {
    const height = 5.0;
    final top = centerY - height / 2;
    // 清透轨道 + 顶部高光。
    canvas.drawRRect(
      _capsule(0, top, width, height),
      Paint()..color = track.withValues(alpha: 0.55),
    );
    canvas.drawRRect(
      _capsule(0, top, width, height),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.5
        ..color = Colors.white.withValues(alpha: 0.2),
    );
    // 已播放：渐变 + 柔光。
    if (played > 0.5) {
      final rect = _capsule(0, top, played, height);
      _glowRect(canvas, rect, accent.withValues(alpha: 0.45), 4);
      canvas.drawRRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              accent,
              accent.withValues(alpha: 0.6),
              Colors.white.withValues(alpha: 0.85),
            ],
          ).createShader(Rect.fromLTWH(0, top, width, height)),
      );
      canvas.drawRRect(
        _capsule(0, top, math.max(played - 2, 0), 2.5),
        Paint()..color = Colors.white.withValues(alpha: 0.55),
      );
      // 游动光点（仅在播放中随相位移动）。
      final dotX = math.max(2.0, played - 5) * phase;
      canvas.drawCircle(
        Offset(dotX, centerY),
        7,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(
        Offset(dotX, centerY),
        2.5,
        Paint()..color = Colors.white.withValues(alpha: 0.95),
      );
    }
    _paintKnob(canvas, thumbX, centerY);
  }

  void _paintGlow(
    Canvas canvas,
    double width,
    double centerY,
    double played,
    double thumbX,
  ) {
    const height = 7.0;
    final top = centerY - height / 2;
    canvas.drawRRect(
      _capsule(0, top, width, height),
      Paint()
        ..shader = LinearGradient(
          colors: [
            accent.withValues(alpha: 0.28),
            track.withValues(alpha: 0.5),
            accent.withValues(alpha: 0.18),
          ],
        ).createShader(Rect.fromLTWH(0, top, width, height)),
    );
    if (played > 0.5) {
      final rect = _capsule(0, top, played, height);
      _glowRect(canvas, rect, accent.withValues(alpha: 0.65), 5);
      canvas.drawRRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [Colors.white.withValues(alpha: 0.9), accent],
          ).createShader(Rect.fromLTWH(0, top, width, height)),
      );
      canvas.drawRRect(
        _capsule(0, top - 2, math.max(played - 4, 0), 2),
        Paint()..color = Colors.white.withValues(alpha: 0.85),
      );
    }
    _paintKnob(canvas, thumbX, centerY);
  }

  void _paintAurora(
    Canvas canvas,
    double width,
    double centerY,
    double played,
    double thumbX,
  ) {
    const height = 2.5;
    final top = centerY - height / 2;
    canvas.drawRRect(
      _capsule(0, top, width, height),
      Paint()..color = track.withValues(alpha: 0.6),
    );
    if (played > 0.5) {
      final rect = _capsule(0, top, played, height);
      _glowRect(canvas, rect, accent.withValues(alpha: 0.7), 4);
      canvas.drawRRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              accent,
              Colors.white.withValues(alpha: 0.85),
              accent.withValues(alpha: 0.6),
            ],
          ).createShader(Rect.fromLTWH(0, top, width, height)),
      );
    }
    // 大号光晕滑块。
    final outerRadius = 15.0 * (dragging ? 1.08 : 1.0);
    final innerRadius = 9.0 * (dragging ? 1.15 : 1.0);
    final center = Offset(thumbX, centerY);
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()..color = Colors.white.withValues(alpha: 0.16),
    );
    canvas.drawCircle(
      center,
      outerRadius + 4,
      Paint()
        ..color = accent.withValues(alpha: 0.85)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, dragging ? 9 : 6),
    );
    canvas.drawCircle(
      center,
      innerRadius,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, accent.withValues(alpha: 0.85)],
        ).createShader(Rect.fromCircle(center: center, radius: innerRadius)),
    );
    canvas.drawCircle(
      center,
      innerRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.95),
    );
  }

  @override
  bool shouldRepaint(covariant _GlassSeekPainter old) {
    return old.style != style ||
        old.ratio != ratio ||
        old.accent != accent ||
        old.track != track ||
        old.phase != phase ||
        old.dragging != dragging;
  }
}
