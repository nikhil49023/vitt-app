import 'package:flutter/material.dart';

/// A teardrop/lotus-petal shape painter for decorative containers.
/// Used to replace plain circles with organic lotus petal aesthetics.
class LotusPetalPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final Color? strokeColor;

  LotusPetalPainter({
    required this.color,
    this.strokeWidth = 0,
    this.strokeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path();
    final w = size.width;
    final h = size.height;

    // Lotus petal: pointed top, wide curved body, narrow rounded base
    path.moveTo(w / 2, 0); // Top point
    path.cubicTo(
      w * 0.85, h * 0.15,   // Control 1: right shoulder
      w, h * 0.55,          // Control 2: right bulge
      w * 0.65, h * 0.85,   // End: right base curve
    );
    path.cubicTo(
      w * 0.55, h * 0.95,   // Control 1: right base
      w * 0.45, h * 0.95,   // Control 2: left base
      w * 0.35, h * 0.85,   // End: left base curve
    );
    path.cubicTo(
      0, h * 0.55,          // Control 1: left bulge
      w * 0.15, h * 0.15,   // Control 2: left shoulder
      w / 2, 0,             // Back to top point
    );
    path.close();

    canvas.drawPath(path, paint);

    if (strokeWidth > 0 && strokeColor != null) {
      final strokePaint = Paint()
        ..color = strokeColor!
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawPath(path, strokePaint);
    }
  }

  @override
  bool shouldRepaint(covariant LotusPetalPainter oldDelegate) =>
      color != oldDelegate.color || strokeWidth != oldDelegate.strokeWidth;
}

/// A decorative widget shaped like a lotus petal.
/// Use as a replacement for circular containers behind icons.
class LotusPetalContainer extends StatelessWidget {
  final double width;
  final double height;
  final Color color;
  final Widget child;
  final double? strokeWidth;
  final Color? strokeColor;

  const LotusPetalContainer({
    super.key,
    required this.width,
    required this.height,
    required this.color,
    required this.child,
    this.strokeWidth,
    this.strokeColor,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, height),
      painter: LotusPetalPainter(
        color: color,
        strokeWidth: strokeWidth ?? 0,
        strokeColor: strokeColor,
      ),
      child: SizedBox(
        width: width,
        height: height,
        child: Center(child: child),
      ),
    );
  }
}

/// A small decorative lotus petal dot (replaces circle indicator dots).
class LotusPetalDot extends StatelessWidget {
  final double size;
  final Color color;

  const LotusPetalDot({super.key, required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size * 1.2),
      painter: LotusPetalPainter(color: color),
    );
  }
}
