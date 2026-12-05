/* Hallmark - redesign: unified-theme (vitt_theme delegate) */
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_theme.dart';

/// VittColors — alias constants delegating to AppColors.
/// Import app_theme.dart directly for new code; this file exists for
/// clean semantic theming across feature screens.
class VittColors {
  VittColors._();

  // Dark
  static const Color deepObsidian = AppColors.backgroundDark;
  static const Color vaultCobalt = AppColors.surfaceDark;
  static const Color cyanGlow = AppColors.primaryDark;
  static const Color cobaltGlow = AppColors.primaryDark;
  static const Color regalGold = AppColors.warning;
  static const Color pureFrost = AppColors.textDark;
  static const Color jadeShadow = AppColors.textDarkMuted;

  // Light
  static const Color ivoryMist = AppColors.backgroundLight;
  static const Color paperWhite = AppColors.surfaceLight;
  static const Color mintBorder = AppColors.borderSubtle;
  static const Color trueEmerald = AppColors.brandBlue;
  static const Color vintageGold = AppColors.brandNavy;
  static const Color deepForest = AppColors.brandInk;
  static const Color sageGray = AppColors.textMuted;

  // Semantic
  static const Color success = AppColors.income;
  static const Color successLight = AppColors.incomeSoft;
  static const Color error = AppColors.expense;
  static const Color errorLight = AppColors.expenseSoft;
  static const Color warning = AppColors.warning;
  static const Color info = AppColors.aiAccent;

  // Legacy
  static const Color primary = deepForest;
  static const Color primaryLight = cobaltGlow;
  static const Color background = ivoryMist;
  static const Color surfaceLight = paperWhite;
  static const Color white = paperWhite;
  static const Color textPrimary = deepForest;
  static const Color textSecondary = sageGray;
  static const Color border = mintBorder;
  static const Color black = deepObsidian;
  static const Color blackLight = AppColors.backgroundDark;
  static const Color blackCard = vaultCobalt;
  static const Color blackSurface = AppColors.backgroundDark;
  static const Color blackElevated = AppColors.surfaceDarkRaised;
  static const Color blackBorder = AppColors.borderDark;
  static const Color textPrimaryDark = pureFrost;
  static const Color textSecondaryDark = jadeShadow;
}

/// VittTheme — delegates to AppTheme for light/dark ThemeData.
/// Canonical theme container for VITT application.
class VittTheme {
  VittTheme._();

  // Dark aliases
  static const Color deepObsidian = VittColors.deepObsidian;
  static const Color vaultCobalt = VittColors.vaultCobalt;
  static const Color cyanGlow = VittColors.cyanGlow;
  static const Color cobaltGlow = VittColors.cobaltGlow;
  static const Color regalGold = VittColors.regalGold;
  static const Color pureFrost = VittColors.pureFrost;
  static const Color jadeShadow = VittColors.jadeShadow;
  static const Color ivoryMist = VittColors.ivoryMist;
  static const Color paperWhite = VittColors.paperWhite;
  static const Color mintBorder = VittColors.mintBorder;
  static const Color trueEmerald = VittColors.trueEmerald;
  static const Color vintageGold = VittColors.vintageGold;
  static const Color deepForest = VittColors.deepForest;
  static const Color sageGray = VittColors.sageGray;
  static const Color income = AppColors.income;
  static const Color expense = AppColors.expense;
  static const Color savings = AppColors.premium;
  static const Color warning = AppColors.warning;
  static const Color info = AppColors.aiAccent;
  static const Color emeraldDark = AppColors.brandNavy;
  static const Color emeraldLight = AppColors.incomeSoft;
  static const Color navy = AppColors.brandBlue;
  static const Color navyLight = AppColors.brandBlueSoft;
  static const Color gold = AppColors.premium;
  static const Color emerald = AppColors.income;
  static const Color coral = AppColors.expense;
  static const Color purple = AppColors.insightPurple;
  static const Color purpleLight = AppColors.insightPurple;
  static const Color purpleDark = AppColors.brandInk;
  static const Color black = deepObsidian;
  static const Color blackCard = vaultCobalt;
  static const Color blackElevated = AppColors.surfaceDarkRaised;
  static const Color blackBorder = AppColors.borderDark;
  static const Color gray50 = AppColors.backgroundLight;
  static const Color gray100 = AppColors.surfaceTint;
  static const Color gray200 = AppColors.borderSubtle;
  static const Color gray300 = AppColors.textFaint;
  static const Color gray400 = AppColors.textMuted;
  static const Color gray500 = AppColors.textMuted;
  static const Color gray600 = AppColors.brandBlue;
  static const Color gray700 = AppColors.brandNavy;
  static const Color gray800 = AppColors.brandInk;
  static const Color gray900 = AppColors.brandInk;
  static const Color darkEmerald = AppColors.income;
  static const Color darkCoral = AppColors.expense;
  static const Color darkPurple = AppColors.insightPurple;
  static const Color darkGold = AppColors.premium;

  // Gradients
  static const LinearGradient primaryGradientDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [cyanGlow, cobaltGlow],
  );
  static const LinearGradient primaryGradientLight = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [trueEmerald, AppColors.brandNavy],
  );
  static const LinearGradient primaryGradient = primaryGradientDark;
  static const LinearGradient successGradient = primaryGradientDark;

  static BoxShadow aiGlowShadow = BoxShadow(
    color: cyanGlow.withValues(alpha: 0.6),
    blurRadius: 15,
    spreadRadius: 5,
  );

  static TextStyle get headlineFont => GoogleFonts.plusJakartaSans();
  static TextStyle get moneyFont => GoogleFonts.jetBrainsMono();

  static ThemeData get lightTheme => AppTheme.lightTheme;
  static ThemeData get darkTheme => AppTheme.darkTheme;

  // ── Delegated helpers — all point to AppDecorations ─────────

  static Color getTransactionColor(String type, BuildContext context) =>
      type == 'income' ? AppColors.income : AppColors.expense;

  static Color getAIColor(BuildContext context) => AppColors.aiAccent;

  static TextStyle currencyStyle(
    BuildContext context, {
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: isDark ? AppColors.textDark : AppColors.brandInk,
    );
  }

  static BoxDecoration cardDecoration(BuildContext context) =>
      AppDecorations.card(
        isDark: Theme.of(context).brightness == Brightness.dark,
      );

  static BoxDecoration elevatedCardDecoration(BuildContext context) =>
      AppDecorations.elevated(
        isDark: Theme.of(context).brightness == Brightness.dark,
      );

  static BoxDecoration glassDecoration(BuildContext context) =>
      AppDecorations.glass(
        isDark: Theme.of(context).brightness == Brightness.dark,
        borderRadius: 16,
      );

  static LinearGradient incomeGradient(BuildContext context) =>
      AppGradients.income(context);
  static LinearGradient expenseGradient(BuildContext context) =>
      AppGradients.expense(context);
  static LinearGradient aiGradient(BuildContext context) =>
      AppGradients.aiAccentGradient(context);

  static LinearGradient buttonGradient(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? primaryGradientDark : primaryGradientLight;
  }
}

/// Backward-compatible aliases
typedef ArthaColors = VittColors;
typedef ArthaTheme = VittTheme;
