import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';

/// 진행률 링. value는 0~1, 12시 방향에서 시계 방향으로 채워요.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.size,
    required this.value,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
    this.fill,
    this.child,
    this.duration = Motion.long,
  });

  final double size;
  final double value;
  final Color color;
  final Color trackColor;
  final double strokeWidth;
  final Color? fill;
  final Widget? child;

  /// 링이 차오르는 시간. 처음 그려질 때는 0에서 차오르고, 값이 바뀌면 그 값까지 따라가요.
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final colorDuration = Motion.of(context, Motion.medium);
    return SizedBox.square(
      dimension: size,
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
          duration: Motion.of(context, duration),
          curve: Motion.emphasized,
          builder: (context, v, child) => TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: color),
            duration: colorDuration,
            curve: Motion.standard,
            builder: (context, c, child) => TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: fill ?? const Color(0x00000000)),
              duration: colorDuration,
              curve: Motion.standard,
              builder: (context, f, child) => CustomPaint(
                painter: _RingPainter(
                  value: v,
                  color: c ?? color,
                  trackColor: trackColor,
                  strokeWidth: strokeWidth,
                  fill: fill == null ? null : f,
                ),
                child: child,
              ),
              child: child,
            ),
            child: child,
          ),
          child: child == null ? null : Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
    required this.fill,
  });

  final double value;
  final Color color;
  final Color trackColor;
  final double strokeWidth;
  final Color? fill;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (fill != null) {
      canvas.drawCircle(center, radius, Paint()..color = fill!);
    }
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawCircle(center, radius, track);
    if (value <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), -math.pi / 2, 2 * math.pi * value, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth ||
      old.fill != fill;
}
