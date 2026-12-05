import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/interaction_preferences.dart';

/// A single restrained pulse, using the system haptic channel (no forced vibration).
class HapticHelper {
  static DateTime? _lastPulse;
  static void _emit(VoidCallback pulse) {
    if (!InteractionPreferences.instance.hapticsEnabled) return;
    final now = DateTime.now();
    if (_lastPulse != null &&
        now.difference(_lastPulse!).inMilliseconds < 160) {
      return;
    }
    _lastPulse = now;
    pulse();
  }

  static void selection() => _emit(HapticFeedback.selectionClick);
  static void light() => _emit(HapticFeedback.lightImpact);
  static void medium() => light();
  static void heavy() => light();
  static Future<void> success() async => light();
  static Future<void> error() async => light();
}

/// Interactive Bounce Wrapper: Adds spring-physics compression and tactile feedback to any widget
class InteractiveBounce extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleFactor;
  final Duration duration;
  final bool enableHaptic;
  final HitTestBehavior behavior;

  const InteractiveBounce({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleFactor = 0.95,
    this.duration = const Duration(milliseconds: 120),
    this.enableHaptic = false,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<InteractiveBounce> createState() => _InteractiveBounceState();
}

class _InteractiveBounceState extends State<InteractiveBounce>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  Offset _hoverOffset = Offset.zero;
  bool _hovering = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      reverseDuration: AppMotion.press,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: widget.scaleFactor)
        .animate(
          CurvedAnimation(
            parent: _controller,
            curve: Curves.easeOutQuart,
            reverseCurve: Curves.easeOutBack,
          ),
        );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    if (widget.onTap != null || widget.onLongPress != null) {
      if (!AppMotion.reduced(context)) _controller.forward();
    }
  }

  void _onTapCancel() {
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null && widget.onLongPress == null) {
      return widget.child;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!AppMotion.reduced(context)) setState(() => _hovering = true);
      },
      onHover: (event) {
        if (AppMotion.reduced(context)) return;
        final box = context.findRenderObject();
        if (box is RenderBox && box.hasSize) {
          setState(
            () => _hoverOffset = Offset(
              ((event.localPosition.dx / box.size.width - .5) * 10).clamp(
                -5.0,
                5.0,
              ),
              ((event.localPosition.dy / box.size.height - .5) * 8).clamp(
                -4.0,
                4.0,
              ),
            ),
          );
        }
      },
      onExit: (_) => setState(() {
        _hovering = false;
        _hoverOffset = Offset.zero;
      }),
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: widget.onTap == null
              ? null
              : () {
                  if (widget.enableHaptic) HapticHelper.light();
                  widget.onTap!();
                },
          onTapDown: _onTapDown,
          onTapUp: (_) => _controller.reverse(),
          onTapCancel: _onTapCancel,
          onLongPress: widget.onLongPress,
          child: TweenAnimationBuilder<Offset>(
            tween: Tween(
              begin: Offset.zero,
              end: AppMotion.reduced(context) ? Offset.zero : _hoverOffset,
            ),
            duration: AppMotion.duration(
              context,
              const Duration(milliseconds: 380),
            ),
            curve: Curves.easeOutQuart,
            builder: (_, offset, child) => Transform.translate(
              offset: offset,
              child: AnimatedScale(
                scale: _hovering && !AppMotion.reduced(context) ? 1.012 : 1,
                duration: AppMotion.duration(
                  context,
                  const Duration(milliseconds: 260),
                ),
                curve: Curves.easeOutQuart,
                child: child,
              ),
            ),
            child: AnimatedBuilder(
              animation: _scaleAnimation,
              builder: (context, child) => Transform.scale(
                scale: AppMotion.reduced(context) ? 1 : _scaleAnimation.value,
                child: child,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Smooth Animated Counter for Currency & Statistics
class AnimatedNumberText extends ImplicitlyAnimatedWidget {
  final num value;
  final TextStyle? style;
  final String prefix;
  final String suffix;
  final int decimalPlaces;

  const AnimatedNumberText({
    super.key,
    required this.value,
    this.style,
    this.prefix = '',
    this.suffix = '',
    this.decimalPlaces = 0,
    super.duration = const Duration(milliseconds: 600),
    super.curve = Curves.easeOutCubic,
  });

  @override
  ImplicitlyAnimatedWidgetState<ImplicitlyAnimatedWidget> createState() =>
      _AnimatedNumberTextState();
}

class _AnimatedNumberTextState
    extends AnimatedWidgetBaseState<AnimatedNumberText> {
  Tween<double>? _numberTween;

  @override
  void forEachTween(TweenVisitor<dynamic> visitor) {
    _numberTween =
        visitor(
              _numberTween,
              widget.value.toDouble(),
              (dynamic value) => Tween<double>(begin: value as double),
            )
            as Tween<double>?;
  }

  @override
  Widget build(BuildContext context) {
    final val = widget.value.toDouble();
    final formatted = widget.decimalPlaces > 0
        ? val.toStringAsFixed(widget.decimalPlaces)
        : val.round().toString();

    return Text(
      '${widget.prefix}$formatted${widget.suffix}',
      style: widget.style,
    );
  }
}

/// Subtle Breathing Glow effect for Overdue alerts, live status cards, and record indicators
class PulseGlowContainer extends StatefulWidget {
  final Widget child;
  final Color glowColor;
  final double maxBlur;
  final Duration duration;
  final bool animate;

  const PulseGlowContainer({
    super.key,
    required this.child,
    required this.glowColor,
    this.maxBlur = 8.0,
    this.duration = const Duration(milliseconds: 1400),
    this.animate = true,
  });

  @override
  State<PulseGlowContainer> createState() => _PulseGlowContainerState();
}

class _PulseGlowContainerState extends State<PulseGlowContainer>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _glowAnimation = Tween<double>(begin: 0.0, end: widget.maxBlur).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  void _syncMotion() {
    if (widget.animate &&
        !AppMotion.reduced(context) &&
        TickerMode.valuesOf(context).enabled) {
      if (!_pulseController.isAnimating) _pulseController.repeat(reverse: true);
    } else {
      _pulseController.stop();
      _pulseController.value = 0;
    }
  }

  @override
  void didUpdateWidget(covariant PulseGlowContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.animate || AppMotion.reduced(context)) return widget.child;

    return AnimatedBuilder(
      animation: _glowAnimation,
      builder: (context, child) {
        return Container(
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: widget.glowColor.withValues(alpha: 0.35),
                blurRadius: _glowAnimation.value,
                spreadRadius: _glowAnimation.value * 0.25,
              ),
            ],
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Staggered Slide & Fade animation for feed items
class SlideFadeItem extends StatelessWidget {
  final Widget child;
  final int index;
  final Duration baseDelay;
  final Duration duration;

  const SlideFadeItem({
    super.key,
    required this.child,
    this.index = 0,
    this.baseDelay = const Duration(milliseconds: 30),
    this.duration = const Duration(milliseconds: 320),
  });

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: AppMotion.reveal,
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 16),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
