import 'package:flutter/material.dart';
import 'interactive_haptic_widgets.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/sovereign_theme.dart';

/// Sovereign Material 3 Design System Components
/// High-craft, fluid, responsive Material widgets customized for VITT.

/// Material 3 Card with interactive InkWell feedback, surface tint, and elevation.
class SovereignMaterialCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final double elevation;
  final Color? backgroundColor;
  final BorderSide? borderSide;
  final Clip clipBehavior;

  const SovereignMaterialCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(16.0),
    this.margin = EdgeInsets.zero,
    this.borderRadius = 24.0,
    this.elevation = 0,
    this.backgroundColor,
    this.borderSide,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultBg = backgroundColor ?? SovereignTheme.getCardBg(context);
    final defaultBorder =
        borderSide ??
        BorderSide(
          color: SovereignTheme.getBorder(context),
          width: 0.8,
        );

    return Container(
      margin: margin,
      child: Card(
        elevation: elevation,
        color: defaultBg,
        shadowColor: isDark ? Colors.black45 : Colors.black12,
        surfaceTintColor: SovereignTheme.deepForest.withValues(alpha: 0.05),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(borderRadius),
          side: defaultBorder,
        ),
        clipBehavior: clipBehavior,
        child: InkWell(
          onTap: onTap != null
              ? () {
                  HapticHelper.light();
                  onTap!();
                }
              : null,
          onLongPress: onLongPress != null
              ? () {
                  HapticHelper.light();
                  onLongPress!();
                }
              : null,
          borderRadius: BorderRadius.circular(borderRadius),
          splashColor: SovereignTheme.deepForest.withValues(alpha: 0.08),
          highlightColor: SovereignTheme.deepForest.withValues(alpha: 0.04),
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Material 3 Segmented Control for switching categories / filters.
class SovereignSegmentedControl<T> extends StatelessWidget {
  final T selectedValue;
  final List<ButtonSegment<T>> segments;
  final ValueChanged<T> onSelectionChanged;

  const SovereignSegmentedControl({
    super.key,
    required this.selectedValue,
    required this.segments,
    required this.onSelectionChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SegmentedButton<T>(
      segments: segments,
      selected: {selectedValue},
      onSelectionChanged: (newSelection) {
        if (newSelection.isNotEmpty) {
          HapticHelper.selection();
          onSelectionChanged(newSelection.first);
        }
      },
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return isDark
                ? SovereignTheme.darkEmerald
                : SovereignTheme.deepForest;
          }
          return isDark ? const Color(0xFF16241D) : const Color(0xFFF1F5F2);
        }),
        foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return Theme.of(context).colorScheme.onPrimary;
          }
          return isDark ? Colors.white70 : SovereignTheme.charcoal;
        }),
        side: WidgetStateProperty.all(
          BorderSide(
            color: SovereignTheme.getBorder(context),
            width: 0.8,
          ),
        ),
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}

/// Material 3 Search Bar component with clear and filter triggers.
class SovereignMaterialSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final VoidCallback? onFilterTap;

  const SovereignMaterialSearchBar({
    super.key,
    required this.controller,
    this.hintText = 'Search transactions, goals, contacts...',
    this.onChanged,
    this.onClear,
    this.onFilterTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);

    return Material(
      color: cardBg,
      elevation: 0.5,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: SovereignTheme.getBorder(context),
            width: 0.8,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Row(
          children: [
            Icon(
              Icons.search_rounded,
              color: SovereignTheme.getTextSecondary(context),
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                style: SovereignTheme.bodySans(
                  fontSize: 14,
                  context: context,
                ),
                decoration: InputDecoration(
                  hintText: hintText,
                  hintStyle: SovereignTheme.bodySans(
                    fontSize: 14,
                    color: SovereignTheme.getTextSecondary(context),
                    context: context,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            if (controller.text.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  controller.clear();
                  if (onClear != null) onClear!();
                  if (onChanged != null) onChanged!('');
                },
                tooltip: 'Clear search',
              ),
            if (onFilterTap != null) ...[
              Container(
                height: 20,
                width: 1,
                color: SovereignTheme.getBorder(context),
                margin: const EdgeInsets.symmetric(horizontal: 4),
              ),
              IconButton(
                icon: Icon(
                  Icons.tune_rounded,
                  color: isDark
                      ? SovereignTheme.darkEmerald
                      : SovereignTheme.deepForest,
                  size: 20,
                ),
                onPressed: onFilterTap,
                tooltip: 'Import Doc',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Material 3 Badge Tile with icon avatar, title, subtitle, count badge, and InkWell feedback.
class SovereignMaterialBadgeTile extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final String title;
  final String? subtitle;
  final String? badgeText;
  final Color? badgeColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  const SovereignMaterialBadgeTile({
    super.key,
    required this.icon,
    required this.title,
    this.iconColor,
    this.iconBackgroundColor,
    this.subtitle,
    this.badgeText,
    this.badgeColor,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultIconBg =
        iconBackgroundColor ??
        (isDark ? SovereignTheme.darkForestMist : SovereignTheme.forestMist);
    final defaultIconColor =
        iconColor ??
        (isDark ? SovereignTheme.darkEmerald : SovereignTheme.deepForest);

    Widget avatarWidget = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: defaultIconBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, color: defaultIconColor, size: 22),
    );

    if (badgeText != null && badgeText!.isNotEmpty) {
      avatarWidget = Badge(
        label: Text(
          badgeText!,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        backgroundColor: badgeColor ?? SovereignTheme.terracotta,
        child: avatarWidget,
      );
    }

    return SovereignMaterialCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          avatarWidget,
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: SovereignTheme.bodySans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    context: context,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: SovereignTheme.bodySans(
                      fontSize: 12,
                      color: SovereignTheme.getTextSecondary(context),
                      context: context,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Material 3 Extended Floating Action Button styled for Sovereign theme.
class SovereignMaterialFAB extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool isExtended;

  const SovereignMaterialFAB({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.isExtended = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fabBg = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final fabFg = isDark ? SovereignTheme.ink : SovereignTheme.onInk;

    if (isExtended) {
      return FloatingActionButton.extended(
        onPressed: () {
          HapticHelper.light();
          onPressed();
        },
        backgroundColor: fabBg,
        foregroundColor: fabFg,
        elevation: 3.0,
        highlightElevation: 6.0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: Icon(icon, size: 20),
        label: Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: fabFg,
          ),
        ),
      );
    }

    return FloatingActionButton(
      onPressed: () {
        HapticHelper.light();
        onPressed();
      },
      backgroundColor: fabBg,
      foregroundColor: fabFg,
      elevation: 3.0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Icon(icon, size: 22),
    );
  }
}

/// Material 3 Choice and Filter Chip Group for categories.
class SovereignMaterialChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final IconData? icon;
  final VoidCallback onTap;
  final String? badgeText;

  const SovereignMaterialChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.icon,
    this.badgeText,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeBg = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final activeFg = isDark ? SovereignTheme.ink : SovereignTheme.onInk;
    final inactiveBg = isDark
        ? const Color(0xFF18261F)
        : const Color(0xFFF1F5F2);
    final inactiveFg = SovereignTheme.getTextSecondary(context);

    Widget chipContent = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(
            icon,
            size: 15,
            color: isSelected ? activeFg : inactiveFg,
          ),
          const SizedBox(width: 6),
        ],
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected ? activeFg : inactiveFg,
          ),
        ),
        if (badgeText != null && badgeText!.isNotEmpty) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: isSelected
                  ? Colors.white24
                  : (isDark ? Colors.white12 : Colors.black12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              badgeText!,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: isSelected ? activeFg : inactiveFg,
              ),
            ),
          ),
        ],
      ],
    );

    return FilterChip(
      label: chipContent,
      selected: isSelected,
      onSelected: (_) {
        HapticHelper.selection();
        onTap();
      },
      backgroundColor: inactiveBg,
      selectedColor: activeBg,
      checkmarkColor: Colors.white,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected ? activeBg : SovereignTheme.getBorder(context),
          width: 0.8,
        ),
      ),
    );
  }
}

/// Helper to show a Material 3 Modal Bottom Sheet.
Future<T?> showSovereignMaterialBottomSheet<T>({
  required BuildContext context,
  required String title,
  required Widget child,
  String? subtitle,
  Widget? action,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final cardBg = SovereignTheme.getCardBg(context);

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: cardBg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: (MediaQuery.of(ctx).viewInsets.bottom).clamp(0.0, 600.0),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: SovereignTheme.displaySerif(
                            fontSize: 18,
                            context: ctx,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: SovereignTheme.bodySans(
                              fontSize: 12,
                              color: SovereignTheme.getTextSecondary(ctx),
                              context: ctx,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (action != null) action,
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: child,
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Material 3 Metric Summary Card.
class SovereignMaterialMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;
  final String? badgeText;
  final bool isPositiveBadge;
  final VoidCallback? onTap;

  const SovereignMaterialMetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    this.badgeText,
    this.isPositiveBadge = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SovereignMaterialCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: isDark ? 0.15 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              if (badgeText != null && badgeText!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isPositiveBadge
                        ? (isDark
                              ? SovereignTheme.darkEmerald.withValues(
                                  alpha: 0.2,
                                )
                              : SovereignTheme.forestMist)
                        : SovereignTheme.terracottaWash,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isPositiveBadge
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 11,
                        color: isPositiveBadge
                            ? (isDark
                                  ? SovereignTheme.darkEmerald
                                  : SovereignTheme.deepForest)
                            : SovereignTheme.terracotta,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        badgeText!,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: isPositiveBadge
                              ? (isDark
                                    ? SovereignTheme.darkEmerald
                                    : SovereignTheme.deepForest)
                              : SovereignTheme.terracotta,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: SovereignTheme.bodySans(
              fontSize: 12,
              color: SovereignTheme.getTextSecondary(context),
              context: context,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: SovereignTheme.displaySerif(
                fontSize: 20,
                context: context,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
