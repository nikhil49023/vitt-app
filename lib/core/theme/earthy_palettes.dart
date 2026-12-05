import 'package:flutter/material.dart';

/// Palette option identifiers
enum EarthyPaletteMode {
  sandstoneMoss, // Recommended Default: Warm Sandstone & Forest Moss
  terracottaSage, // Warm Clay Terracotta & Sage
  sandalwoodCharcoal, // Muted Sandalwood Taupe & Charcoal
}

/// Consolidated Earthy Palette tokens for flat, minimal, anti-slop design.
class EarthyPalette {
  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color border;
  final Color borderSubtle;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  
  final Color incomeGreen;
  final Color incomeGreenSoft;
  final Color expenseCoral;
  final Color expenseCoralSoft;
  final Color warningAmber;
  final Color warningAmberSoft;
  final Color brandPrimary;
  final Color brandAccent;

  const EarthyPalette({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.border,
    required this.borderSubtle,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.incomeGreen,
    required this.incomeGreenSoft,
    required this.expenseCoral,
    required this.expenseCoralSoft,
    required this.warningAmber,
    required this.warningAmberSoft,
    required this.brandPrimary,
    required this.brandAccent,
  });

  /// Palette B (Default): Sandstone & Forest Moss
  static const sandstoneMoss = EarthyPalette(
    background: Color(0xFFF9F8F6), // Warm Ivory Sandstone
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFF2F0EB),
    border: Color(0xFFE2DDD5),
    borderSubtle: Color(0xFFECE7DF),
    textPrimary: Color(0xFF1E2421), // Deep Charcoal Moss
    textSecondary: Color(0xFF4A5550),
    textMuted: Color(0xFF828F88),
    incomeGreen: Color(0xFF2D5A46), // Deep Forest Moss
    incomeGreenSoft: Color(0xFFE4EFEA),
    expenseCoral: Color(0xFFC85A42), // Terracotta Brick
    expenseCoralSoft: Color(0xFFF9EBE8),
    warningAmber: Color(0xFFD99B26), // Ochre Amber
    warningAmberSoft: Color(0xFFFAF3E5),
    brandPrimary: Color(0xFF1E3A2F), // Dark Pine
    brandAccent: Color(0xFF3B6B56),
  );

  /// Palette B Dark Variant
  static const sandstoneMossDark = EarthyPalette(
    background: Color(0xFF121614), // Dark Obsidian Moss
    surface: Color(0xFF1B211E),
    surfaceRaised: Color(0xFF252D29),
    border: Color(0xFF2E3833),
    borderSubtle: Color(0xFF3B4741),
    textPrimary: Color(0xFFF2F5F3),
    textSecondary: Color(0xFFB5C2BC),
    textMuted: Color(0xFF7A8B83),
    incomeGreen: Color(0xFF43A047), // Muted Meadow Green
    incomeGreenSoft: Color(0xFF1D3524),
    expenseCoral: Color(0xFFE57373), // Muted Terracotta Red
    expenseCoralSoft: Color(0xFF3D1F1C),
    warningAmber: Color(0xFFFFB74D), // Muted Ochre
    warningAmberSoft: Color(0xFF3D2F17),
    brandPrimary: Color(0xFF81C784),
    brandAccent: Color(0xFFAED581),
  );

  /// Palette A: Terracotta & Sage
  static const terracottaSage = EarthyPalette(
    background: Color(0xFFFBF8F5),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFF3EDEC),
    border: Color(0xFFE5DCD9),
    borderSubtle: Color(0xFFEFE9E7),
    textPrimary: Color(0xFF2B211F),
    textSecondary: Color(0xFF5E4E4A),
    textMuted: Color(0xFF988783),
    incomeGreen: Color(0xFF4A7C59), // Sage Green
    incomeGreenSoft: Color(0xFFEAF2ED),
    expenseCoral: Color(0xFFBF4E30), // Raw Terracotta
    expenseCoralSoft: Color(0xFFF9ECE8),
    warningAmber: Color(0xFFC7821B),
    warningAmberSoft: Color(0xFFFAF2E6),
    brandPrimary: Color(0xFF732C19),
    brandAccent: Color(0xFFA64933),
  );

  /// Palette C: Muted Sandalwood & Charcoal
  static const sandalwoodCharcoal = EarthyPalette(
    background: Color(0xFFF5F3EF),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFEBE7DF),
    border: Color(0xFFDED8CB),
    borderSubtle: Color(0xFFE8E3D8),
    textPrimary: Color(0xFF1A1A1A),
    textSecondary: Color(0xFF4F4F4F),
    textMuted: Color(0xFF8C8C8C),
    incomeGreen: Color(0xFF386641),
    incomeGreenSoft: Color(0xFFE8F0EA),
    expenseCoral: Color(0xFFBC4749),
    expenseCoralSoft: Color(0xFFF8EAEA),
    warningAmber: Color(0xFFA77405),
    warningAmberSoft: Color(0xFFFAF4E6),
    brandPrimary: Color(0xFF6B5B47), // Sandalwood Brown
    brandAccent: Color(0xFF8D7B68),
  );

  static EarthyPalette current([EarthyPaletteMode mode = EarthyPaletteMode.sandstoneMoss, bool isDark = false]) {
    if (isDark) return sandstoneMossDark;
    switch (mode) {
      case EarthyPaletteMode.terracottaSage:
        return terracottaSage;
      case EarthyPaletteMode.sandalwoodCharcoal:
        return sandalwoodCharcoal;
      case EarthyPaletteMode.sandstoneMoss:
        return sandstoneMoss;
    }
  }
}
