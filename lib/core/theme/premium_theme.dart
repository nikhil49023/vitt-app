/* Hallmark · redesign: unified-theme (premium_theme delegate) */
import 'package:flutter/material.dart';
import 'app_theme.dart';

/// Premium Dark Theme Utilities — delegates to AppDecorations.
/// Exists for backward compatibility; all decoration logic now lives
/// in AppDecorations inside app_theme.dart.
class PremiumDark {
  PremiumDark._();

  static const Color orangeGlow = AppColors.primaryDark;
  static const Color _orangeGlow = AppColors.primaryDark;
  static const Color goldGlow = AppColors.premiumDark;
  static const Color purpleGlow = AppColors.insightPurple;
  static const Color warmBase = AppColors.backgroundDark;

  static BoxDecoration glassCard({
    double borderRadius = AppRadius.card,
    Color? accentColor,
    double opacity = 0.65,
  }) => AppDecorations.glass(
    borderRadius: borderRadius, isDark: true, opacity: opacity,
  );

  static BoxDecoration elevatedGlassCard({
    double borderRadius = AppRadius.card,
    Color? accentColor,
  }) => AppDecorations.elevated(
    borderRadius: borderRadius, isDark: true,
  );

  static BoxDecoration heroCard({
    double borderRadius = AppRadius.card,
  }) => AppDecorations.hero(
    borderRadius: borderRadius, isDark: true,
  );

  static InputDecoration glassInput({
    required String hint,
    IconData? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: AppColors.textDarkMuted.withValues(alpha: 0.5)),
      prefixIcon: prefixIcon != null ? Icon(prefixIcon, color: AppColors.textDarkMuted, size: 20) : null,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: _orangeGlow.withValues(alpha: 0.04),
      contentPadding: AppSpacing.inputPadding,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: _orangeGlow.withValues(alpha: 0.10)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: _orangeGlow.withValues(alpha: 0.10)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: _orangeGlow.withValues(alpha: 0.5), width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: AppColors.expense.withValues(alpha: 0.5)),
      ),
    );
  }

  static BoxDecoration glassButton({
    Color? accentColor,
    double borderRadius = AppRadius.button,
  }) {
    final accent = accentColor ?? _orangeGlow;
    return BoxDecoration(
      borderRadius: BorderRadius.circular(borderRadius),
      gradient: LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [accent.withValues(alpha: 0.85), accent.withValues(alpha: 0.65)],
      ),
      boxShadow: [
        BoxShadow(color: accent.withValues(alpha: 0.3), blurRadius: 16, spreadRadius: -2, offset: const Offset(0, 6)),
      ],
    );
  }

  static BoxDecoration get ambientBackground => const BoxDecoration(
    gradient: RadialGradient(
      center: Alignment(-0.6, -0.8), radius: 1.4,
      colors: [Color(0x1AFF8C42), Colors.transparent],
    ),
  );

  static BoxDecoration glowDot({required Color color, double size = 8}) {
    return BoxDecoration(
      shape: BoxShape.circle, color: color,
      boxShadow: [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: size, spreadRadius: size * 0.3)],
    );
  }

  static List<Widget> stackedLayers({
    required Widget child, required bool isDark,
    int layers = 3, double offset = 4, double scaleShrink = 0.01,
  }) {
    if (!isDark) return [child];
    return List.generate(layers, (i) {
      final layerIndex = layers - i;
      return Transform.translate(
        offset: Offset(0, offset * layerIndex),
        child: Transform.scale(
          scale: 1.0 - (scaleShrink * layerIndex),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.card),
              color: AppColors.surfaceDark.withValues(alpha: 0.3 + (0.1 * layerIndex)),
              border: Border.all(color: _orangeGlow.withValues(alpha: 0.04 * layerIndex)),
            ),
          ),
        ),
      );
    })..add(child);
  }

  static LinearGradient shimmerGradient({required double animationValue}) {
    final x = animationValue * 2 - 1;
    return LinearGradient(
      begin: Alignment(x - 0.5, -0.5), end: Alignment(x + 0.5, 0.5),
      colors: [Colors.transparent, _orangeGlow.withValues(alpha: 0.04), Colors.transparent],
      stops: const [0.0, 0.5, 1.0],
    );
  }

  static BoxDecoration glassTabBar() {
    return BoxDecoration(
      color: _orangeGlow.withValues(alpha: 0.04),
      border: Border(bottom: BorderSide(color: _orangeGlow.withValues(alpha: 0.08))),
    );
  }

  static BoxDecoration get glassDivider => BoxDecoration(
    gradient: LinearGradient(
      colors: [Colors.transparent, _orangeGlow.withValues(alpha: 0.10), Colors.transparent],
    ),
  );
}
