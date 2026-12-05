import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/interaction_preferences.dart';

/// A widget that wraps its child with an animated liquid-glass
/// gradient border that slowly cycles its hue, creating the
/// effect of light refracting through frosted glass.
class LiquidGlassContainer extends StatefulWidget {
  final Widget child;
  final double borderRadius;
  final bool isDark;
  final double borderWidth;

  const LiquidGlassContainer({
    super.key,
    required this.child,
    required this.borderRadius,
    required this.isDark,
    this.borderWidth = 1.4,
  });

  @override
  State<LiquidGlassContainer> createState() => _LiquidGlassContainerState();
}

class _LiquidGlassContainerState extends State<LiquidGlassContainer>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context) || !TickerMode.valuesOf(context).enabled) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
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
      builder: (context, child) {
        return CustomPaint(
          painter: LiquidGlassBorderPainter(
            progress: _controller.value,
            borderRadius: widget.borderRadius,
            borderWidth: widget.borderWidth,
            isDark: widget.isDark,
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Paints an animated gradient border that smoothly rotates its
/// hue sweep around the capsule border — the "liquid glass" effect.
class LiquidGlassBorderPainter extends CustomPainter {
  final double progress;
  final double borderRadius;
  final double borderWidth;
  final bool isDark;

  const LiquidGlassBorderPainter({
    required this.progress,
    required this.borderRadius,
    required this.borderWidth,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(borderRadius),
    );

    // Build a sweeping gradient that rotates with progress
    final angle = progress * 2 * math.pi;

    // Colour stops: Electric Orange → Warm Gold → Coral Orange cycle
    final colors = isDark
        ? [
            HSVColor.fromAHSV(
              1.0,
              (15 + progress * 360) % 360,
              0.85,
              1.0,
            ).toColor(), // Bright Orange
            HSVColor.fromAHSV(
              1.0,
              (35 + progress * 360) % 360,
              0.75,
              1.0,
            ).toColor(), // Warm Amber
            HSVColor.fromAHSV(
              1.0,
              (45 + progress * 360) % 360,
              0.65,
              1.0,
            ).toColor(), // Golden Yellow
            HSVColor.fromAHSV(
              1.0,
              (15 + progress * 360) % 360,
              0.85,
              1.0,
            ).toColor(), // Bright Orange
          ]
        : [
            HSVColor.fromAHSV(
              0.85,
              (20 + progress * 360) % 360,
              0.60,
              0.95,
            ).toColor(),
            HSVColor.fromAHSV(
              0.85,
              (35 + progress * 360) % 360,
              0.50,
              0.95,
            ).toColor(),
            HSVColor.fromAHSV(
              0.85,
              (45 + progress * 360) % 360,
              0.40,
              0.95,
            ).toColor(),
            HSVColor.fromAHSV(
              0.85,
              (20 + progress * 360) % 360,
              0.60,
              0.95,
            ).toColor(),
          ];

    final sweepGradient = SweepGradient(
      center: Alignment.center,
      startAngle: angle,
      endAngle: angle + 2 * math.pi,
      colors: colors,
    );

    final paint = Paint()
      ..shader = sweepGradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth
      ..isAntiAlias = true;

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(LiquidGlassBorderPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.isDark != isDark;
}
