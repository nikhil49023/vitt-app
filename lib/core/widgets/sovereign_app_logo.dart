import 'package:flutter/material.dart';
import '../services/interaction_preferences.dart';
import '../theme/sovereign_theme.dart';

/// Open-ledger V: two folded strokes and a clear aperture.
/// Geometry is shared with the SVG and Android launcher master.
class SovereignAppLogo extends StatelessWidget {
  final double size;
  final bool hasGlow;
  final bool hasBorder;
  final String? heroTag;
  const SovereignAppLogo({
    super.key,
    this.size = 100,
    this.hasGlow = false,
    this.hasBorder = true,
    this.heroTag,
  });
  @override
  Widget build(BuildContext context) {
    final logo = Semantics(
      label: 'VITT',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: VittMarkPainter()),
      ),
    );
    return heroTag == null ? logo : Hero(tag: heroTag!, child: logo);
  }
}

class VittMarkPainter extends CustomPainter {
  final double progress;
  VittMarkPainter({this.progress = 1});
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 108, size.height / 108);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 108, 108),
        const Radius.circular(28),
      ),
      Paint()..color = SovereignTheme.ink,
    );
    final left = Path()
      ..moveTo(22, 28)
      ..lineTo(40, 28)
      ..lineTo(55, 59)
      ..lineTo(46, 82)
      ..close();
    final right = Path()
      ..moveTo(68, 28)
      ..lineTo(86, 28)
      ..lineTo(60, 82)
      ..lineTo(46, 82)
      ..close();
    // The rising stroke anchors frame one; the ledger fold resolves behind it.
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, 108, 28 + 54 * progress));
    canvas.drawPath(left, Paint()..color = SovereignTheme.onInk);
    canvas.restore();
    canvas.drawPath(right, Paint()..color = SovereignTheme.citron);
    canvas.restore();
  }

  @override
  bool shouldRepaint(VittMarkPainter oldDelegate) =>
      progress != oldDelegate.progress;
}

/// One short reveal. Never loops, vibrates, or waits before permitting startup.
class VittBrandReveal extends StatefulWidget {
  final double size;
  const VittBrandReveal({super.key, this.size = 88});
  @override
  State<VittBrandReveal> createState() => _VittBrandRevealState();
}

class _VittBrandRevealState extends State<VittBrandReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.reveal,
  );
  bool _started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _controller.value = 1;
    } else if (!_started) {
      _started = true;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'VITT',
    image: true,
    child: SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, _) => CustomPaint(
          painter: VittMarkPainter(
            progress: AppMotion.reduced(context)
                ? 1
                : Curves.easeOutCubic.transform(_controller.value),
          ),
        ),
      ),
    ),
  );
}
