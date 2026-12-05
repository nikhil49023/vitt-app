import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/interaction_preferences.dart';

/// All screen effects share the app's accessibility policy. At reduced motion,
/// render the final effect state immediately and never start repeating effects.
extension VittAnimate on Widget {
  Animate vittAnimate(
    BuildContext context, {
    Key? key,
    Duration? delay,
    AnimateCallback? onPlay,
  }) {
    final reduced = AppMotion.reduced(context);
    return Animate(
      key: key,
      effects: const [],
      autoPlay: !reduced,
      value: reduced ? 1 : null,
      delay: reduced ? Duration.zero : delay,
      onPlay: reduced ? null : onPlay,
      child: this,
    );
  }
}
