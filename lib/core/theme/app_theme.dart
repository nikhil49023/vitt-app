/* Hallmark · redesign: unified-theme · mood: Civic Fintech Calm */
import 'package:flutter/material.dart';
import 'sovereign_theme.dart';

class AppColors {
  AppColors._();

  // Sovereign Emerald Master Palette (Shared with Web Landing Page)
  static const brandInk = SovereignTheme.ink;
  static const brandNavy = SovereignTheme.deepForest;
  static const brandBlue = SovereignTheme.deepForest;
  static const brandBlueSoft = SovereignTheme.forestMist;

  static const backgroundLight = SovereignTheme.parchment;
  static const surfaceLight = SovereignTheme.cardWhite;
  static const surfaceTint = SovereignTheme.forestMist;
  static const borderSubtle = SovereignTheme.borderWarm;
  static const textMuted = SovereignTheme.driftwood;
  static const textFaint = SovereignTheme.ashGrey;

  static const income = SovereignTheme.sageGreen;
  static const incomeSoft = SovereignTheme.forestMist;
  static const expense = SovereignTheme.terracotta;
  static const expenseSoft = SovereignTheme.terracottaWash;
  static const warning = SovereignTheme.ochreAmber;
  static const premium = SovereignTheme.ochreAmber;
  static const aiAccent = SovereignTheme.citron;
  static const insightPurple = SovereignTheme.sageGreen;

  // Emerald Palette
  static const lotusPink = SovereignTheme.lotusPink;
  static const lotusPinkGlow = SovereignTheme.lotusPinkGlow;
  static const lotusPinkLight = SovereignTheme.lotusPinkLight;
  static const lotusPinkSoft = SovereignTheme.lotusPinkSoft;
  static const lotusPinkBorder = SovereignTheme.lotusPinkBorder;
  static const lotusPinkDeep = SovereignTheme.lotusPinkDeep;

  static const Color backgroundDark = SovereignTheme.darkObsidian;
  static const Color surfaceDark = SovereignTheme.darkSurface;
  static const Color surfaceDarkRaised = SovereignTheme.darkSurfaceRaised;
  static const Color borderDark = SovereignTheme.darkBorder;
  static const Color textDark = SovereignTheme.darkTextPrimary;
  static const Color textDarkMuted = SovereignTheme.darkTextSecondary;
  static const Color primaryDark = SovereignTheme.darkEmerald;
  static const Color premiumDark = SovereignTheme.ochreAmber;
}

/// Unified radii — same value in light and dark for every component role.
abstract final class AppRadius {
  static const double card = 24;
  static const double input = 16;
  static const double button = 16;
  static const double chip = 10;
  static const double dialog = 28;
  static const double bottomSheet = 28;
  static const double fab = 16;
  static const double snackbar = 14;
  static const double navIndicator = 12;
}

/// Unified spacing tokens — shared by light and dark.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double section = 40;

  static const EdgeInsets screenHorizontal = EdgeInsets.symmetric(
    horizontal: lg,
  );
  static const EdgeInsets cardPadding = EdgeInsets.all(lg);
  static const EdgeInsets dialogPadding = EdgeInsets.all(xxl);
  static const EdgeInsets inputPadding = EdgeInsets.symmetric(
    horizontal: lg,
    vertical: 14,
  );
  static const EdgeInsets buttonPadding = EdgeInsets.symmetric(
    horizontal: xxl,
    vertical: 14,
  );
  static const EdgeInsets textButtonPadding = EdgeInsets.symmetric(
    horizontal: lg,
    vertical: 10,
  );
}

/// Consolidated decorations — single source of truth.
abstract final class AppDecorations {
  static BoxDecoration glass({
    double borderRadius = AppRadius.card,
    bool isDark = false,
    double opacity = .85,
    bool hasShadow = true,
    bool hasMintTint = false,
  }) => BoxDecoration(
    color: isDark
        ? SovereignTheme.darkSurface
        : (hasMintTint ? SovereignTheme.forestMist : SovereignTheme.cardWhite),
    borderRadius: BorderRadius.circular(borderRadius),
    border: Border.all(
      color: isDark ? SovereignTheme.darkBorder : SovereignTheme.borderWarm,
    ),
  );
  static BoxDecoration luxuryGlass({
    double borderRadius = AppRadius.card,
    bool isDark = false,
    double opacity = .85,
  }) => glass(borderRadius: borderRadius, isDark: isDark);
  static BoxDecoration elevated({
    double borderRadius = AppRadius.card,
    bool isDark = false,
  }) => glass(borderRadius: borderRadius, isDark: isDark);
  static BoxDecoration hero({
    double borderRadius = AppRadius.card,
    bool isDark = false,
  }) => glass(borderRadius: borderRadius, isDark: isDark, hasMintTint: true);
  static BoxDecoration aiGlass({
    double borderRadius = AppRadius.card,
    bool isDark = false,
    double opacity = .95,
  }) => glass(borderRadius: borderRadius, isDark: isDark);
  static BoxDecoration card({
    double borderRadius = AppRadius.card,
    bool isDark = false,
  }) => glass(borderRadius: borderRadius, isDark: isDark);
}

/// Shared gradients.
abstract final class AppGradients {
  static LinearGradient progress(double progress) => LinearGradient(
    colors: [
      AppColors.brandNavy,
      AppColors.brandBlue,
      AppColors.insightPurple.withValues(alpha: 0.6),
    ],
    stops: [0, progress.clamp(0.0, 0.8), 1.0],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const LinearGradient premium = LinearGradient(
    colors: [AppColors.brandInk, AppColors.brandNavy],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient amethyst = LinearGradient(
    colors: [AppColors.brandNavy, AppColors.insightPurple],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient subtle = LinearGradient(
    colors: [AppColors.backgroundLight, Colors.white],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient ai = LinearGradient(
    colors: [AppColors.brandNavy, AppColors.brandInk],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient income(BuildContext context) => const LinearGradient(
    colors: [AppColors.income, AppColors.brandNavy],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient expense(BuildContext context) => const LinearGradient(
    colors: [AppColors.expense, AppColors.expenseSoft],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient aiAccentGradient(BuildContext context) =>
      const LinearGradient(
        colors: [AppColors.aiAccent, AppColors.brandNavy],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
}

/// Shared shadows.
abstract final class AppShadows {
  static final List<BoxShadow> soft = [
    BoxShadow(
      color: AppColors.brandInk.withValues(alpha: 0.04),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
  ];

  static final List<BoxShadow> aiGlow = [
    BoxShadow(
      color: AppColors.aiAccent.withValues(alpha: 0.15),
      blurRadius: 24,
      spreadRadius: 2,
    ),
    BoxShadow(
      color: AppColors.aiAccent.withValues(alpha: 0.08),
      blurRadius: 48,
      spreadRadius: -8,
    ),
  ];

  static final List<BoxShadow> successGlow = [
    BoxShadow(
      color: AppColors.income.withValues(alpha: 0.25),
      blurRadius: 20,
      spreadRadius: 1,
    ),
    BoxShadow(
      color: AppColors.income.withValues(alpha: 0.10),
      blurRadius: 40,
      spreadRadius: -6,
    ),
  ];

  static final List<BoxShadow> premiumGlow = [
    BoxShadow(
      color: AppColors.premiumDark.withValues(alpha: 0.20),
      blurRadius: 24,
      spreadRadius: 2,
    ),
    BoxShadow(
      color: AppColors.premiumDark.withValues(alpha: 0.08),
      blurRadius: 48,
      spreadRadius: -8,
    ),
  ];

  static final List<BoxShadow> deep = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.40),
      blurRadius: 24,
      spreadRadius: -8,
      offset: const Offset(0, 16),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.20),
      blurRadius: 8,
      spreadRadius: -4,
      offset: const Offset(0, 4),
    ),
  ];
}

/// Consolidated AppTheme — single source of truth for light and dark ThemeData.
class AppTheme {
  AppTheme._();

  // ── Compatibility color aliases ──────────────────────────────
  static const Color slateGray = AppColors.textMuted;
  static const Color slateGrayLight = AppColors.brandNavy;
  static const Color deepNavy = AppColors.brandInk;
  static const Color mintWhisper = AppColors.surfaceTint;
  static const Color crimsonRed = AppColors.expense;
  static const Color mintGreen = AppColors.income;
  static const Color pinkLavender = AppColors.insightPurple;
  static const Color ghostWhite = AppColors.backgroundLight;
  static const Color ivoryWhite = AppColors.textDark;
  static const Color cream = AppColors.backgroundLight;
  static const Color white = Colors.white;
  static const Color surface = AppColors.surfaceLight;
  static const Color primary = AppColors.brandBlue;
  static const Color primaryLight = AppColors.brandBlueSoft;
  static const Color secondary = AppColors.brandNavy;
  static const Color tertiary = AppColors.aiAccent;
  static const Color accent = AppColors.insightPurple;
  static const Color success = AppColors.income;
  static const Color incomeGreen = AppColors.income;
  static const Color emerald = AppColors.income;
  static const Color error = AppColors.expense;
  static const Color expenseRed = AppColors.expense;
  static const Color coral = AppColors.expense;
  static const Color warning = AppColors.warning;
  static const Color info = AppColors.brandBlueSoft;
  static const Color darkBg = AppColors.backgroundDark;
  static const Color darkCard = AppColors.surfaceDark;
  static const Color darkElevated = AppColors.surfaceDarkRaised;
  static const Color oceanDeep = AppColors.backgroundDark;
  static const Color oceanMid = AppColors.surfaceDark;
  static const Color oceanLight = AppColors.surfaceDark;
  static const Color oceanMist = AppColors.borderDark;
  static const Color navy = AppColors.brandNavy;
  static const Color navyLight = AppColors.brandBlueSoft;
  static const Color navyDark = AppColors.brandInk;
  static const Color gold = AppColors.premium;
  static const Color goldLight = AppColors.premiumDark;
  static const Color goldDark = AppColors.premium;
  static const Color royalPurple = AppColors.insightPurple;
  static const Color purpleLight = AppColors.insightPurple;
  static const Color purpleDark = AppColors.brandInk;
  static const Color purpleGlow = Color(0x336D5BD0);
  static const Color forestGreen = AppColors.brandInk;
  static const Color forestLight = AppColors.brandNavy;
  static const Color forestMuted = AppColors.textMuted;
  static const Color mint = AppColors.surfaceTint;
  static const Color mintLight = AppColors.surfaceTint;
  static const Color mintDark = AppColors.brandNavy;
  static const Color warmCream = AppColors.surfaceTint;
  static const Color secondaryLight = AppColors.brandBlueSoft;
  static const Color lavender = AppColors.insightPurple;
  static const Color lavenderLight = AppColors.insightPurple;
  static const Color lavenderMist = AppColors.insightPurple;
  static const Color accentLight = AppColors.insightPurple;
  static const Color warmCoral = AppColors.expense;
  static const Color peach = AppColors.warning;
  static const Color sageGreen = AppColors.aiAccent;
  static const Color sageLight = AppColors.aiAccent;
  static const Color mutedRose = AppColors.expense;
  static const Color coralLight = AppColors.expenseSoft;
  static const Color slate900 = AppColors.brandInk;
  static const Color slate700 = AppColors.brandNavy;
  static const Color slate500 = AppColors.brandBlue;
  static const Color slate300 = AppColors.borderSubtle;
  static const Color slate100 = AppColors.backgroundLight;
  static const Color glassMint = AppColors.incomeSoft;
  static const Color glassWhite = Colors.white;
  static const Color glassBorder = AppColors.borderSubtle;
  static const Color glassShadow = Color(0x08000000);
  static const Color sereneTeal = AppColors.aiAccent;
  static const Color sereneTealLight = AppColors.aiAccent;
  static const Color sereneTealDark = AppColors.brandNavy;
  static const Color emeraldLight = AppColors.incomeSoft;
  static const Color gradientStart = AppColors.brandNavy;
  static const Color gradientEnd = AppColors.brandBlue;

  static TextStyle financialFont({
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
  }) => SovereignTheme.monoNumeric(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
  );

  static ThemeData get lightTheme =>
      SovereignTheme.materialTheme(Brightness.light);
  static ThemeData get darkTheme =>
      SovereignTheme.materialTheme(Brightness.dark);

  // ── Kept for backward compatibility ──────────────────────────
  static BoxDecoration luxuryGlassDecoration({
    double opacity = 0.85,
    double borderRadius = 24,
    bool isDark = false,
  }) => AppDecorations.luxuryGlass(
    borderRadius: borderRadius,
    isDark: isDark,
    opacity: opacity,
  );

  static BoxDecoration glassDecoration({
    double opacity = 0.85,
    double borderRadius = 20,
    bool hasShadow = true,
    bool hasMintTint = false,
    bool isDark = false,
  }) => AppDecorations.glass(
    borderRadius: borderRadius,
    isDark: isDark,
    opacity: opacity,
    hasShadow: hasShadow,
    hasMintTint: hasMintTint,
  );

  static BoxDecoration aiGlassDecoration({
    double opacity = 0.95,
    double borderRadius = 20,
    bool isDark = false,
  }) => AppDecorations.aiGlass(
    borderRadius: borderRadius,
    isDark: isDark,
    opacity: opacity,
  );

  static LinearGradient progressGradient(double progress) =>
      AppGradients.progress(progress);
  static LinearGradient get premiumGradient => AppGradients.premium;
  static LinearGradient get amethystGradient => AppGradients.amethyst;
  static LinearGradient get growthGradient => AppGradients.premium;
  static LinearGradient get subtleGradient => AppGradients.subtle;
  static LinearGradient get aiGradient => AppGradients.ai;

  static List<BoxShadow> get softShadow => AppShadows.soft;
  static List<BoxShadow> get aiGlow => AppShadows.aiGlow;
  static List<BoxShadow> get successGlow => AppShadows.successGlow;
  static List<BoxShadow> get premiumGlow => AppShadows.premiumGlow;
  static List<BoxShadow> get deepElevation => AppShadows.deep;

  static BoxDecoration get frostedGradientBackground =>
      const BoxDecoration(color: AppColors.backgroundLight);
  static BoxDecoration get frostedGradientBackgroundDark =>
      const BoxDecoration(color: AppColors.backgroundDark);
}

class FrostedGradientBackground extends StatelessWidget {
  final Widget child;
  final bool isDark;
  final double blurAmount;

  const FrostedGradientBackground({
    super.key,
    required this.child,
    this.isDark = false,
    this.blurAmount = 80.0,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isActuallyDark = isDark || theme.brightness == Brightness.dark;
    return Container(
      color: isActuallyDark
          ? AppTheme.frostedGradientBackgroundDark.color
          : AppTheme.frostedGradientBackground.color,
      child: child,
    );
  }
}
