import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/interaction_preferences.dart';
import '../theme/app_theme.dart';

/// A premium, beautiful custom loading indicator for Vitt.
/// Features a layered, glowing rotating ring and a breathing center pulse.
class VittLoadingIndicator extends StatefulWidget {
  final double size;
  final Color? color;
  final String? message;

  const VittLoadingIndicator({
    super.key,
    this.size = 64.0,
    this.color,
    this.message,
  });

  @override
  State<VittLoadingIndicator> createState() => _VittLoadingIndicatorState();
}

class _VittLoadingIndicatorState extends State<VittLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor =
        widget.color ?? (isDark ? AppColors.aiAccent : AppColors.brandBlue);
    final s = widget.size.clamp(16.0, 300.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            // Breathing Outer Glow
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final pulse =
                    1.0 + 0.15 * math.sin(_controller.value * math.pi * 2);
                return Container(
                  width: s * pulse,
                  height: s * pulse,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: primaryColor.withValues(alpha: 0.12),
                        blurRadius: 24,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                );
              },
            ),
            // Outer Rotating Ring
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                return Transform.rotate(
                  angle: _controller.value * 2 * math.pi,
                  child: CustomPaint(
                    size: Size(s, s),
                    painter: _LoaderRingPainter(
                      color: primaryColor,
                      trackColor: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.05),
                    ),
                  ),
                );
              },
            ),
            // Inner Breathing Dot
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final scale =
                    0.45 +
                    0.12 * math.sin(_controller.value * math.pi * 2 + math.pi);
                return Transform.scale(
                  scale: scale,
                  child: Container(
                    width: widget.size * 0.5,
                    height: widget.size * 0.5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: isDark
                            ? [
                                primaryColor,
                                primaryColor.withValues(alpha: 0.6),
                              ]
                            : [
                                primaryColor,
                                primaryColor.withValues(alpha: 0.7),
                              ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: primaryColor.withValues(alpha: 0.4),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        if (widget.message != null) ...[
          const SizedBox(height: 16),
          Text(
            widget.message!,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            ),
            textAlign: Alignment.center.x == 0 ? TextAlign.center : null,
          ),
        ],
      ],
    );
  }
}

class _LoaderRingPainter extends CustomPainter {
  final Color color;
  final Color trackColor;

  const _LoaderRingPainter({
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;

    // Track
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawCircle(center, radius - 4, trackPaint);

    // Active segments
    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromCircle(center: center, radius: radius - 4);
    // Draw two arcs on opposite sides
    canvas.drawArc(rect, 0, math.pi * 0.5, false, activePaint);
    canvas.drawArc(rect, math.pi, math.pi * 0.5, false, activePaint);
  }

  @override
  bool shouldRepaint(covariant _LoaderRingPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.trackColor != trackColor;
  }
}
