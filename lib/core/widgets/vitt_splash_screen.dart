import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'sovereign_app_logo.dart';


/// VittSplashScreen — Cinematic 2K Logo Reveal Experience
/// Features:
/// - Radial ambient glow in brand emerald and gold
/// - Expanding resonant energy rings
/// - 3D spring-physics logo reveal
/// - Serif typography with letter-spacing choreography
/// - Seamless automatic & tap-to-skip transition
class VittSplashScreen extends StatefulWidget {
  final VoidCallback onInitializationComplete;
  final Duration minDisplayDuration;

  const VittSplashScreen({
    super.key,
    required this.onInitializationComplete,
    this.minDisplayDuration = const Duration(milliseconds: 2100),
  });

  @override
  State<VittSplashScreen> createState() => _VittSplashScreenState();
}

class _VittSplashScreenState extends State<VittSplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _masterController;
  late final AnimationController _ringController;
  late final AnimationController _shimmerController;

  late final Animation<double> _logoScale;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _glowRadius;
  late final Animation<double> _titleOpacity;
  late final Animation<double> _titleLetterSpacing;
  late final Animation<double> _taglineOpacity;

  bool _isExiting = false;

  @override
  void initState() {
    super.initState();

    _masterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();

    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );

    // 1. Logo Scale: Elastic spring entry
    _logoScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.3, end: 1.08)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.08, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 40,
      ),
    ]).animate(CurvedAnimation(
      parent: _masterController,
      curve: const Interval(0.15, 0.70, curve: Curves.linear),
    ));

    // 2. Logo Opacity
    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _masterController,
        curve: const Interval(0.10, 0.45, curve: Curves.easeOut),
      ),
    );

    // 3. Radial Glow expansion
    _glowRadius = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _masterController,
        curve: const Interval(0.0, 0.60, curve: Curves.easeOutCubic),
      ),
    );

    // 4. Title Opacity & Letter Spacing
    _titleOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _masterController,
        curve: const Interval(0.50, 0.80, curve: Curves.easeOut),
      ),
    );

    _titleLetterSpacing = Tween<double>(begin: 10.0, end: 4.5).animate(
      CurvedAnimation(
        parent: _masterController,
        curve: const Interval(0.50, 0.90, curve: Curves.easeOutCubic),
      ),
    );

    // 5. Tagline Opacity
    _taglineOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _masterController,
        curve: const Interval(0.70, 1.0, curve: Curves.easeOut),
      ),
    );

    _startAnimationSequence();
  }

  Future<void> _startAnimationSequence() async {
    _masterController.forward();
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) _shimmerController.forward();
    });

    await Future.delayed(widget.minDisplayDuration);
    _exitSplash();
  }

  void _exitSplash() {
    if (_isExiting || !mounted) return;
    setState(() => _isExiting = true);
    widget.onInitializationComplete();
  }

  @override
  void dispose() {
    _masterController.dispose();
    _ringController.dispose();
    _shimmerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;

    return GestureDetector(
      onTap: _exitSplash,
      behavior: HitTestBehavior.opaque,
      child: Scaffold(
        backgroundColor: const Color(0xFFFAF5EE),
        body: Stack(
          alignment: Alignment.center,
          children: [
            // ── Background Ambient Radial Aura (Light Earthy Cream) ───────────
            AnimatedBuilder(
              animation: _glowRadius,
              builder: (context, _) {
                return Container(
                  width: screenSize.width,
                  height: screenSize.height,
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.08),
                      radius: 0.9 * _glowRadius.value + 0.1,
                      colors: const [
                        Color(0xFFFFFFFF),
                        Color(0xFFFAF5EE),
                        Color(0xFFF3E8D9),
                      ],
                      stops: const [0.0, 0.55, 1.0],
                    ),
                  ),
                );
              },
            ),

            // ── Resonant Wave Rings Behind Logo ───────────────────────────
            AnimatedBuilder(
              animation: _ringController,
              builder: (context, _) {
                final progress = _ringController.value;
                return CustomPaint(
                  size: const Size(360, 360),
                  painter: _PulseWavePainter(
                    progress: progress,
                    masterOpacity: _logoOpacity.value,
                  ),
                );
              },
            ),

            // ── Center Logo & Brand Typography ─────────────────────────────
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Animated Logo Reveal
                  AnimatedBuilder(
                    animation: _masterController,
                    builder: (context, child) {
                      return Opacity(
                        opacity: _logoOpacity.value.clamp(0.0, 1.0),
                        child: Transform.scale(
                          scale: _logoScale.value,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Ambient Warm Gold & Terracotta Halo
                              Container(
                                width: 140,
                                height: 140,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFD4622A)
                                          .withValues(alpha: 0.18 * _logoOpacity.value),
                                      blurRadius: 40,
                                      spreadRadius: 6,
                                    ),
                                    BoxShadow(
                                      color: const Color(0xFFE0C070)
                                          .withValues(alpha: 0.22 * _logoOpacity.value),
                                      blurRadius: 50,
                                      spreadRadius: 10,
                                    ),
                                  ],
                                ),
                              ),

                              // The Brand Icon
                              const SovereignAppLogo(
                                size: 120,
                                hasGlow: true,
                                hasBorder: true,
                                heroTag: 'vitt_splash_logo',
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 28),

                  // 2. Animated App Title: "V I T T"
                  AnimatedBuilder(
                    animation: _masterController,
                    builder: (context, _) {
                      return Opacity(
                        opacity: _titleOpacity.value.clamp(0.0, 1.0),
                        child: Text(
                          'VITT',
                          style: GoogleFonts.lora(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: _titleLetterSpacing.value,
                            color: const Color(0xFF1E120D),
                            shadows: [
                              Shadow(
                                color: const Color(0xFFD4622A).withValues(alpha: 0.2),
                                blurRadius: 12,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 8),

                  // 3. Subtitle / Tagline
                  AnimatedBuilder(
                    animation: _taglineOpacity,
                    builder: (context, _) {
                      return Opacity(
                        opacity: _taglineOpacity.value.clamp(0.0, 1.0),
                        child: Column(
                          children: [
                            Text(
                              'SMART FINANCIAL COMPANION',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.8,
                                color: const Color(0xFF786558),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Security Badge Pill
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAF0E6),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: const Color(0xFFD4622A).withValues(alpha: 0.3),
                                  width: 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF4A3225).withValues(alpha: 0.05),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.shield_outlined,
                                    color: Color(0xFFD4622A),
                                    size: 13,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '100% On-Device · AES-256 Encrypted',
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF4A3225),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            // ── Subtle Bottom Version / Footer ─────────────────────────────
            Positioned(
              bottom: 28,
              child: AnimatedBuilder(
                animation: _taglineOpacity,
                builder: (context, _) {
                  return Opacity(
                    opacity: (_taglineOpacity.value * 0.6).clamp(0.0, 1.0),
                    child: Text(
                      'v3.0.0 · Private & Simple',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF8C7768),
                        letterSpacing: 0.5,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Custom Painter for expanding pulse waves around the logo
class _PulseWavePainter extends CustomPainter {
  final double progress;
  final double masterOpacity;

  _PulseWavePainter({
    required this.progress,
    required this.masterOpacity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (masterOpacity <= 0.05) return;

    final center = Offset(size.width / 2, size.height / 2);

    // Wave 1 (Terracotta)
    final r1 = 65.0 + (progress * 55.0);
    final a1 = (1.0 - progress) * 0.22 * masterOpacity;
    final paint1 = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = const Color(0xFFD4622A).withValues(alpha: a1);
    canvas.drawCircle(center, r1, paint1);

    // Wave 2 (Golden amber)
    final p2 = (progress + 0.5) % 1.0;
    final r2 = 65.0 + (p2 * 55.0);
    final a2 = (1.0 - p2) * 0.18 * masterOpacity;
    final paint2 = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFE0C070).withValues(alpha: a2);
    canvas.drawCircle(center, r2, paint2);
  }

  @override
  bool shouldRepaint(covariant _PulseWavePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.masterOpacity != masterOpacity;
  }
}
