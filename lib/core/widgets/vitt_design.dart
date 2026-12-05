import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/sovereign_theme.dart';
import '../services/interaction_preferences.dart';
import 'vitt_motion.dart';

/// Editorial page introduction. It grows with system text size.
class VittPageIntro extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String? description;
  final Widget? trailing;
  const VittPageIntro({
    super.key,
    required this.eyebrow,
    required this.title,
    this.description,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        VittReveal(
          child: Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: SovereignTheme.getHeadingColor(context),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  eyebrow.toUpperCase(),
                  style: SovereignTheme.overline(context: context),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        const SizedBox(height: 14),
        VittReveal(
          index: 1,
          distance: 32,
          child: Text(
            title,
            style: SovereignTheme.displaySerif(fontSize: 36, context: context),
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: 12),
          VittReveal(
            index: 2,
            child: Text(
              description!,
              style: SovereignTheme.bodySans(
                color: SovereignTheme.getTextSecondary(context),
                context: context,
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

class VittSectionHeading extends StatelessWidget {
  final String title;
  final String? index;
  final Widget? action;
  const VittSectionHeading({
    super.key,
    required this.title,
    this.index,
    this.action,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 16),
    child: Row(
      children: [
        if (index != null) ...[
          Text(
            index!,
            style: SovereignTheme.monoNumeric(
              fontSize: 11,
              color: SovereignTheme.getTextSecondary(context),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Text(
            title,
            style: SovereignTheme.displaySerif(fontSize: 23, context: context),
          ),
        ),
        ?action,
      ],
    ),
  );
}

/// A decorative print motif, never a chart or a representation of account data.
class VittOrbit extends StatelessWidget {
  final double size;
  final Color? color;
  const VittOrbit({super.key, this.size = 160, this.color});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _OrbitPainter(
          color ?? SovereignTheme.getHeadingColor(context),
        ),
      ),
    ),
  );
}

class _OrbitPainter extends CustomPainter {
  final Color color;
  const _OrbitPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-math.pi / 5);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 9; i++) {
      final width = size.width * (0.32 + i * 0.073);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: width,
          height: size.height * .88,
        ),
        paint,
      );
    }
    canvas.restore();
    canvas.drawCircle(
      Offset(size.width * .8, size.height * .22),
      5,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) => color != oldDelegate.color;
}

class VittEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;
  const VittEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
  });
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: SovereignTheme.cardDecoration(context: context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Icon(
              icon,
              color: SovereignTheme.getHeadingColor(context),
              size: 28,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            title,
            textAlign: TextAlign.center,
            style: SovereignTheme.displaySerif(fontSize: 26, context: context),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Text(
              description,
              textAlign: TextAlign.center,
              style: SovereignTheme.bodySans(
                color: SovereignTheme.getTextSecondary(context),
                context: context,
              ),
            ),
          ),
          if (onAction != null && actionLabel != null) ...[
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add, size: 18),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    ),
  );
}

class VittNavigationBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<String> labels;
  final List<IconData> icons;
  const VittNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.labels,
    required this.icons,
  });
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: SovereignTheme.getPageBg(context),
      border: Border(top: BorderSide(color: SovereignTheme.getBorder(context))),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  selected: i == selectedIndex,
                  button: true,
                  label: labels[i],
                  excludeSemantics: true,
                  child: Tooltip(
                    message: labels[i],
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => onSelected(i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 2,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedContainer(
                                duration: AppMotion.duration(
                                  context,
                                  AppMotion.stateChange,
                                ),
                                curve: Curves.easeOutCubic,
                                width: 48,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: i == selectedIndex
                                      ? SovereignTheme.citron
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  icons[i],
                                  size: 21,
                                  color: i == selectedIndex
                                      ? SovereignTheme.ink
                                      : SovereignTheme.getTextSecondary(
                                          context,
                                        ),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                labels[i],
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                style: SovereignTheme.bodySans(
                                  fontSize: 10,
                                  fontWeight: i == selectedIndex
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: SovereignTheme.getTextPrimary(context),
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
