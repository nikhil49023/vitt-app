import 'package:flutter/material.dart';
import '../services/interaction_preferences.dart';

/// One-shot, viewport-triggered choreography with overlapping timing intervals.
/// Financial values remain exact; only their container moves.
class VittReveal extends StatefulWidget {
  final Widget child;
  final int index;
  final double distance;
  const VittReveal({
    super.key,
    required this.child,
    this.index = 0,
    this.distance = 24,
  });
  @override
  State<VittReveal> createState() => _VittRevealState();
}

class _VittRevealState extends State<VittReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
  );
  ScrollPosition? _position;
  BuildContext? _viewportContext;
  bool _entered = false;
  bool _visibilityCheckScheduled = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scrollable = Scrollable.maybeOf(context);
    if (_position != scrollable?.position) {
      _position?.removeListener(_onScroll);
      _position = scrollable?.position;
      _viewportContext = scrollable?.context;
      _position?.addListener(_onScroll);
    }
    if (AppMotion.reduced(context)) {
      _controller.stop();
      _controller.value = 1;
      _entered = true;
    } else if (!TickerMode.valuesOf(context).enabled) {
      _controller.stop();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkVisibility();
      });
    }
  }

  void _onScroll() {
    if (_visibilityCheckScheduled) return;
    _visibilityCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityCheckScheduled = false;
      if (mounted) _checkVisibility();
    });
  }

  void _checkVisibility() {
    if (!mounted ||
        AppMotion.reduced(context) ||
        !TickerMode.valuesOf(context).enabled) {
      return;
    }
    if (_entered) {
      if (_controller.value < 1 && !_controller.isAnimating) {
        _controller.forward();
      }
      return;
    }
    final box = context.findRenderObject();
    final viewport = _viewportContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = top + box.size.height;
    final viewportTop = viewport is RenderBox && viewport.hasSize
        ? viewport.localToGlobal(Offset.zero).dy
        : 0.0;
    final viewportHeight = viewport is RenderBox && viewport.hasSize
        ? viewport.size.height
        : MediaQuery.sizeOf(context).height;
    if (top < viewportTop + viewportHeight * .99 && bottom > viewportTop) {
      _entered = true;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return widget.child;
    final start = (widget.index * .085).clamp(0.0, .32);
    final animation = _controller.drive(
      CurveTween(curve: Interval(start, 1, curve: Curves.easeOutQuart)),
    );
    return FadeTransition(
      opacity: animation,
      alwaysIncludeSemantics: true,
      child: AnimatedBuilder(
        animation: animation,
        child: widget.child,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, widget.distance * (1 - animation.value)),
          child: child,
        ),
      ),
    );
  }
}

/// Scroll-linked movement for print artwork. No autonomous animation loop.
class VittParallax extends StatefulWidget {
  final Widget child;
  final double travel;
  const VittParallax({super.key, required this.child, this.travel = 18});
  @override
  State<VittParallax> createState() => _VittParallaxState();
}

class _VittParallaxState extends State<VittParallax> {
  ScrollPosition? _position;
  final ValueNotifier<double> _offset = ValueNotifier(0);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (_position != position) {
      _position?.removeListener(_scroll);
      _position = position;
      _position?.addListener(_scroll);
    }
    _scroll();
  }

  void _scroll() {
    if (!mounted ||
        AppMotion.reduced(context) ||
        !TickerMode.valuesOf(context).enabled) {
      _offset.value = 0;
      return;
    }
    _offset.value =
        ((_position?.hasPixels ?? false) ? _position!.pixels / 500 : 0.0).clamp(
          -1.0,
          1.0,
        );
  }

  @override
  void dispose() {
    _position?.removeListener(_scroll);
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: _offset,
    child: widget.child,
    builder: (_, progress, child) => Transform.translate(
      offset: Offset(0, progress * widget.travel),
      child: Transform.rotate(angle: progress * .12, child: child),
    ),
  );
}

class VittPageTransitions extends PageTransitionsBuilder {
  const VittPageTransitions();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (AppMotion.reduced(context)) return child;
    final curve = animation.drive(CurveTween(curve: Curves.easeOutQuart));
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: curve.drive(
          Tween(begin: const Offset(.035, .02), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }
}
