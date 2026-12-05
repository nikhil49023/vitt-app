import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/interaction_preferences.dart';

/// Enhanced Sovereign Radial Rangoli Pattern.
/// Multi-ring radial symmetry with 16-fold geometric precision,
/// animated rotation support, beautiful curved lotus petals,
/// money plant leaf patterns, and kolam dot-grid overlay.
class RangoliPatternPainter extends CustomPainter {
  final Color color;
  final double opacity;
  final bool dense;
  final double rotationAngle;

  const RangoliPatternPainter({
    required this.color,
    this.opacity = 0.055,
    this.dense = false,
    this.rotationAngle = 0.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..strokeCap = StrokeCap.round;

    final dotPaint = Paint()
      ..color = color.withValues(alpha: opacity * 1.6)
      ..style = PaintingStyle.fill;

    final gridSpacing = dense ? 68.0 : 92.0;
    final cols = (size.width / gridSpacing).ceil() + 2;
    final rows = (size.height / gridSpacing).ceil() + 2;

    // Kolam lattice grid in the background
    for (int row = -1; row < rows; row++) {
      for (int col = -1; col < cols; col++) {
        final cx = col * gridSpacing + (row.isOdd ? gridSpacing / 2 : 0);
        final cy = row * gridSpacing;
        final center = Offset(cx, cy);
        _drawKolamNode(canvas, center, gridSpacing * 0.36, paint, dotPaint);
      }
    }

    // Large radial anchor motif at top-right
    canvas.save();
    final anchor = Offset(size.width * 0.82, size.height * 0.07);
    canvas.translate(anchor.dx, anchor.dy);
    canvas.rotate(rotationAngle);
    canvas.translate(-anchor.dx, -anchor.dy);
    _drawSovereignRadialMotif(
      canvas,
      anchor,
      gridSpacing * 1.8,
      paint,
      dotPaint,
    );
    canvas.restore();

    // Secondary smaller motif bottom-left
    canvas.save();
    final anchor2 = Offset(size.width * 0.12, size.height * 0.88);
    canvas.translate(anchor2.dx, anchor2.dy);
    canvas.rotate(-rotationAngle * 0.7);
    canvas.translate(-anchor2.dx, -anchor2.dy);
    _drawSovereignRadialMotif(
      canvas,
      anchor2,
      gridSpacing * 1.1,
      paint,
      dotPaint,
    );
    canvas.restore();
  }

  void _drawKolamNode(
    Canvas canvas,
    Offset center,
    double r,
    Paint linePaint,
    Paint dotPaint,
  ) {
    canvas.drawCircle(center, 1.2, dotPaint);
    canvas.drawCircle(center, r * 0.25, linePaint);

    // 8-petal curved flower
    _drawCurvedLotusPetals(canvas, center, r * 0.82, 8, linePaint);
    canvas.drawCircle(center, r * 0.55, linePaint);
    canvas.drawCircle(center, r, linePaint);

    for (int i = 0; i < 4; i++) {
      final a = (math.pi / 4) + (math.pi / 2) * i;
      canvas.drawCircle(
        Offset(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r),
        1.0,
        dotPaint,
      );
    }
  }

  /// 16-fold Sovereign radial motif with concentric rings, curved lotus petals, and money plant leaf rings
  void _drawSovereignRadialMotif(
    Canvas canvas,
    Offset center,
    double r,
    Paint paint,
    Paint dotPaint,
  ) {
    const folds = 16;

    // Ring 1: inner 8-petal curved lotus
    _drawCurvedLotusPetals(canvas, center, r * 0.28, 8, paint);
    // Ring 2: 12-point curved starburst petals
    _drawCurvedLotusPetals(canvas, center, r * 0.55, 12, paint);
    // Ring 3: 16-fold outer money plant leaves representing abundance
    _drawRadialMoneyPlantLeaves(canvas, center, r, folds, paint);

    // Concentric rings
    canvas.drawCircle(center, r * 0.18, paint);
    canvas.drawCircle(center, r * 0.42, paint);
    canvas.drawCircle(center, r * 0.7, paint);
    canvas.drawCircle(center, r, paint);

    // Centre dot cluster
    canvas.drawCircle(center, 2.5, dotPaint);
    for (int i = 0; i < 8; i++) {
      final a = (2 * math.pi / 8) * i;
      canvas.drawCircle(
        Offset(
          center.dx + math.cos(a) * r * 0.18,
          center.dy + math.sin(a) * r * 0.18,
        ),
        1.2,
        dotPaint,
      );
    }

    // Spoke lines
    final spokePaint = Paint()
      ..color = paint.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;
    for (int i = 0; i < folds; i++) {
      final a = (2 * math.pi / folds) * i;
      canvas.drawLine(
        Offset(
          center.dx + math.cos(a) * r * 0.18,
          center.dy + math.sin(a) * r * 0.18,
        ),
        Offset(
          center.dx + math.cos(a) * r * 0.7,
          center.dy + math.sin(a) * r * 0.7,
        ),
        spokePaint,
      );
    }
  }

  /// Draw elegant double-curved lotus petals
  void _drawCurvedLotusPetals(
    Canvas canvas,
    Offset center,
    double r,
    int count,
    Paint paint,
  ) {
    final path = Path();
    for (int i = 0; i < count; i++) {
      final a = (2 * math.pi / count) * i;
      final tip = Offset(
        center.dx + math.cos(a) * r,
        center.dy + math.sin(a) * r,
      );

      final cpLeft1 = Offset(
        center.dx + math.cos(a - 0.25) * r * 0.4,
        center.dy + math.sin(a - 0.25) * r * 0.4,
      );
      final cpLeft2 = Offset(
        center.dx + math.cos(a - 0.12) * r * 0.8,
        center.dy + math.sin(a - 0.12) * r * 0.8,
      );

      final cpRight1 = Offset(
        center.dx + math.cos(a + 0.12) * r * 0.8,
        center.dy + math.sin(a + 0.12) * r * 0.8,
      );
      final cpRight2 = Offset(
        center.dx + math.cos(a + 0.25) * r * 0.4,
        center.dy + math.sin(a + 0.25) * r * 0.4,
      );

      path.moveTo(center.dx, center.dy);
      path.cubicTo(
        cpLeft1.dx,
        cpLeft1.dy,
        cpLeft2.dx,
        cpLeft2.dy,
        tip.dx,
        tip.dy,
      );
      path.cubicTo(
        cpRight1.dx,
        cpRight1.dy,
        cpRight2.dx,
        cpRight2.dy,
        center.dx,
        center.dy,
      );
    }
    canvas.drawPath(path, paint);
  }

  /// Draw a ring of money plant leaf silhouettes
  void _drawRadialMoneyPlantLeaves(
    Canvas canvas,
    Offset center,
    double r,
    int count,
    Paint paint,
  ) {
    for (int i = 0; i < count; i++) {
      final a = (2 * math.pi / count) * i;
      final tip = Offset(
        center.dx + math.cos(a) * r,
        center.dy + math.sin(a) * r,
      );
      _drawMoneyPlantLeaf(canvas, center, tip, paint);
    }
  }

  /// Draws a heart-shaped money plant leaf pointing from center to tip
  void _drawMoneyPlantLeaf(
    Canvas canvas,
    Offset center,
    Offset tip,
    Paint paint,
  ) {
    final direction = tip - center;
    final length = direction.distance;
    final angle = math.atan2(direction.dy, direction.dx);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);

    final path = Path();
    path.moveTo(0, 0);
    // Left lobed side of the heart leaf
    path.cubicTo(
      length * 0.3,
      -length * 0.38,
      length * 0.7,
      -length * 0.2,
      length,
      0,
    );
    // Right lobed side of the heart leaf
    path.cubicTo(length * 0.7, length * 0.2, length * 0.3, length * 0.38, 0, 0);
    canvas.drawPath(path, paint);

    // Central vein
    final veinPaint = Paint()
      ..color = paint.color.withValues(alpha: paint.color.a * 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = paint.strokeWidth * 0.7;
    canvas.drawLine(Offset.zero, Offset(length, 0), veinPaint);

    // Secondary curved lateral veins
    canvas.drawLine(
      Offset(length * 0.3, 0),
      Offset(length * 0.45, -length * 0.12),
      veinPaint,
    );
    canvas.drawLine(
      Offset(length * 0.3, 0),
      Offset(length * 0.45, length * 0.12),
      veinPaint,
    );
    canvas.drawLine(
      Offset(length * 0.6, 0),
      Offset(length * 0.72, -length * 0.08),
      veinPaint,
    );
    canvas.drawLine(
      Offset(length * 0.6, 0),
      Offset(length * 0.72, length * 0.08),
      veinPaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(RangoliPatternPainter old) =>
      old.color != color ||
      old.opacity != opacity ||
      old.dense != dense ||
      old.rotationAngle != rotationAngle;
}

/// Static rangoli background (no animation)
class RangoliBackground extends StatelessWidget {
  final Widget child;
  final Color? patternColor;
  final double opacity;
  final bool dense;

  const RangoliBackground({
    super.key,
    required this.child,
    this.patternColor,
    this.opacity = 0.055,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = patternColor ?? Theme.of(context).colorScheme.primary;
    return CustomPaint(
      painter: RangoliPatternPainter(
        color: color,
        opacity: opacity,
        dense: dense,
      ),
      child: child,
    );
  }
}

/// Animated rotating rangoli background (slow 90s full rotation)
class AnimatedRangoliBackground extends StatefulWidget {
  final Widget child;
  final Color? patternColor;
  final double opacity;
  final bool dense;
  final Duration duration;

  const AnimatedRangoliBackground({
    super.key,
    required this.child,
    this.patternColor,
    this.opacity = 0.055,
    this.dense = false,
    this.duration = const Duration(seconds: 90),
  });

  @override
  State<AnimatedRangoliBackground> createState() =>
      _AnimatedRangoliBackgroundState();
}

class _AnimatedRangoliBackgroundState extends State<AnimatedRangoliBackground>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context) || !TickerMode.valuesOf(context).enabled) {
      _ctrl.stop();
      _ctrl.value = 0;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.patternColor ?? Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        return CustomPaint(
          painter: RangoliPatternPainter(
            color: color,
            opacity: widget.opacity,
            dense: widget.dense,
            rotationAngle: _ctrl.value * 2 * math.pi,
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
