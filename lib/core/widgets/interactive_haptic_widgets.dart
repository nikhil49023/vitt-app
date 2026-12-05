import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Centralized Haptic Engine for tactile micro-interactions
class HapticHelper {
  /// Subtle click for filter pills, tab selection, and segmented controls
  static void selection() {
    HapticFeedback.selectionClick();
  }

  /// Gentle tap for standard button presses, chips, and cards
  static void light() {
    HapticFeedback.lightImpact();
  }

  /// Affirmative feedback for primary actions, UPI intent, and confirmations
  static void medium() {
    HapticFeedback.mediumImpact();
  }

  /// Strong tactile response for deletions, warnings, or threshold alerts
  static void heavy() {
    HapticFeedback.heavyImpact();
  }

  /// Celebratory double pulse when a debt is settled or savings goal funded
  static Future<void> success() async {
    HapticFeedback.mediumImpact();
    await Future.delayed(const Duration(milliseconds: 70));
    HapticFeedback.lightImpact();
  }

  /// Error or rejection bump
  static Future<void> error() async {
    HapticFeedback.heavyImpact();
    await Future.delayed(const Duration(milliseconds: 60));
    HapticFeedback.heavyImpact();
  }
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
    this.enableHaptic = true,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<InteractiveBounce> createState() => _InteractiveBounceState();
}

class _InteractiveBounceState extends State<InteractiveBounce>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      reverseDuration: const Duration(milliseconds: 200),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: widget.scaleFactor).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOutQuad,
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
      _controller.forward();
    }
  }

  void _onTapUp(TapUpDetails details) {
    if (widget.onTap != null) {
      if (widget.enableHaptic) {
        HapticHelper.light();
      }
      _controller.reverse();
      widget.onTap!();
    } else {
      _controller.reverse();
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

    return GestureDetector(
      behavior: widget.behavior,
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      onLongPress: widget.onLongPress != null
          ? () {
              if (widget.enableHaptic) {
                HapticHelper.medium();
              }
              _controller.reverse();
              widget.onLongPress!();
            }
          : null,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) => Transform.scale(
          scale: _scaleAnimation.value,
          child: child,
        ),
        child: widget.child,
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
    _numberTween = visitor(
      _numberTween,
      widget.value.toDouble(),
      (dynamic value) => Tween<double>(begin: value as double),
    ) as Tween<double>?;
  }

  @override
  Widget build(BuildContext context) {
    final val = _numberTween?.evaluate(animation) ?? widget.value.toDouble();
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

    if (widget.animate) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant PulseGlowContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate != oldWidget.animate) {
      if (widget.animate) {
        _pulseController.repeat(reverse: true);
      } else {
        _pulseController.stop();
        _pulseController.reset();
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.animate) return widget.child;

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
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: duration + (baseDelay * (index.clamp(0, 10))),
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
