import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'tokens.dart';

/// 둥근 진행 링. 주간 날짜, 컨디션 점수, 타이머에 써요.
/// 처음 그려질 때 0에서 차오르고, 값이나 색이 바뀌면 부드럽게 따라가요.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.size,
    required this.strokeWidth,
    required this.progress,
    required this.color,
    this.trackColor = AppColors.ringTrack,
    this.fillColor,
    this.child,
    this.duration = Motion.long,
  });

  final double size;
  final double strokeWidth;

  /// 0~1.
  final double progress;
  final Color color;
  final Color trackColor;
  final Color? fillColor;
  final Widget? child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final d = Motion.of(context, duration);
    final colorDuration = Motion.of(context, Motion.medium);
    return SizedBox.square(
      dimension: size,
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0)),
          duration: d,
          curve: Motion.emphasized,
          builder: (context, p, child) => TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: color),
            duration: colorDuration,
            curve: Motion.standard,
            builder: (context, c, child) => TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: fillColor ?? const Color(0x00000000)),
              duration: colorDuration,
              curve: Motion.standard,
              builder: (context, f, child) => CustomPaint(
                painter: _RingPainter(
                  strokeWidth: strokeWidth,
                  progress: p,
                  color: c ?? color,
                  trackColor: trackColor,
                  fillColor: fillColor == null ? null : f,
                ),
                child: child,
              ),
              child: child,
            ),
            child: child,
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.strokeWidth,
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.fillColor,
  });

  final double strokeWidth;
  final double progress;
  final Color color;
  final Color trackColor;
  final Color? fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final fill = fillColor;
    if (fill != null) {
      canvas.drawCircle(center, radius, Paint()..color = fill);
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = trackColor,
    );
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * p,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.fillColor != fillColor ||
      old.strokeWidth != strokeWidth;
}
