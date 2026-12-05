import 'package:flutter/material.dart';

/// Sovereign App Logo
/// Displays the official VITT 2K brand mark with tailored rounded corners,
/// subtle ambient emerald-gold glow, and optional hero animation support.
class SovereignAppLogo extends StatelessWidget {
  final double size;
  final bool hasGlow;
  final bool hasBorder;
  final String? heroTag;

  const SovereignAppLogo({
    super.key,
    this.size = 100,
    this.hasGlow = true,
    this.hasBorder = true,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(size * 0.22);

    Widget logoBox = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        color: const Color(0xFFFAF5EE),
        border: hasBorder
            ? Border.all(
                color: const Color(0xFFD4622A).withValues(alpha: 0.25),
                width: size > 60 ? 1.5 : 1.0,
              )
            : null,
        boxShadow: hasGlow
            ? [
                BoxShadow(
                  color: const Color(0xFFD4622A).withValues(alpha: 0.14),
                  blurRadius: size * 0.25,
                  spreadRadius: size * 0.02,
                  offset: const Offset(0, 4),
                ),
                BoxShadow(
                  color: const Color(0xFF4A3225).withValues(alpha: 0.06),
                  blurRadius: size * 0.35,
                  spreadRadius: -2,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Image.asset(
          'assets/vitt_logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
        ),
      ),
    );

    if (heroTag != null) {
      return Hero(
        tag: heroTag!,
        child: logoBox,
      );
    }

    return logoBox;
  }
}

