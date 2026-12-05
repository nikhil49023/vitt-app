/* Hallmark · redesign: unified-theme · mood: Civic Fintech Calm */
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  AppColors._();

  // Sovereign Emerald Master Palette (Shared with Web Landing Page)
  static const brandInk = Color(0xFF071710);
  static const brandNavy = Color(0xFF0D241A);
  static const brandBlue = Color(0xFF123325);
  static const brandBlueSoft = Color(0xFFA7F3D0);

  static const backgroundLight = Color(0xFFF0FDF4);
  static const surfaceLight = Color(0xFFFFFFFF);
  static const surfaceTint = Color(0xFFDCFCE7);
  static const borderSubtle = Color(0xFFE2E8F0);
  static const textMuted = Color(0xFF64748B);
  static const textFaint = Color(0xFF94A3B8);

  static const income = Color(0xFF00E676);
  static const incomeSoft = Color(0xFFD1FAE5);
  static const expense = Color(0xFFFF5252);
  static const expenseSoft = Color(0xFFFEE2E2);
  static const warning = Color(0xFFFFB300);
  static const premium = Color(0xFFFFB300);
  static const aiAccent = Color(0xFFFF2A85);
  static const insightPurple = Color(0xFFFF2A85);

  // Glowing Lotus Pink Palette
  static const lotusPink = Color(0xFFFF2A85);
  static const lotusPinkGlow = Color(0xFFFF5C9E);
  static const lotusPinkLight = Color(0xFFFF80AB);
  static const lotusPinkSoft = Color(0x2BFF2A85);
  static const lotusPinkBorder = Color(0x66FF2A85);
  static const lotusPinkDeep = Color(0xFF8A0038);

  static const Color backgroundDark = Color(0xFF0A0D14);
  static const Color surfaceDark = Color(0xFF121622);
  static const Color surfaceDarkRaised = Color(0xFF181F30);
  static const Color borderDark = Color(0xFF232C3E);
  static const Color textDark = Color(0xFFF8FAFC);
  static const Color textDarkMuted = Color(0xFF94A3B8);
  static const Color primaryDark = Color(0xFFFF2A85);
  static const Color premiumDark = Color(0xFFFFB300);
}

/// Unified radii — same value in light and dark for every component role.
abstract final class AppRadius {
  static const double card = 16;
  static const double input = 12;
  static const double button = 12;
  static const double chip = 10;
  static const double dialog = 20;
  static const double bottomSheet = 20;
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

  static const EdgeInsets screenHorizontal = EdgeInsets.symmetric(horizontal: lg);
  static const EdgeInsets cardPadding = EdgeInsets.all(lg);
  static const EdgeInsets dialogPadding = EdgeInsets.all(xxl);
  static const EdgeInsets inputPadding = EdgeInsets.symmetric(horizontal: lg, vertical: 14);
  static const EdgeInsets buttonPadding = EdgeInsets.symmetric(horizontal: xxl, vertical: 14);
  static const EdgeInsets textButtonPadding = EdgeInsets.symmetric(horizontal: lg, vertical: 10);
}

/// Consolidated decorations — single source of truth.
abstract final class AppDecorations {
  static BoxDecoration glass({
    double borderRadius = AppRadius.card,
    bool isDark = false,
    double opacity = 0.85,
    bool hasShadow = true,
    bool hasMintTint = false,
  }) {
    if (isDark) {
      return BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primaryDark.withValues(alpha: 0.06),
            AppColors.premiumDark.withValues(alpha: 0.03),
            AppColors.surfaceDark.withValues(alpha: opacity),
          ],
          stops: const [0.0, 0.4, 1.0],
        ),
        border: Border.all(color: AppColors.borderDark, width: 1),
        boxShadow: hasShadow
            ? [
                BoxShadow(
                  color: AppColors.primaryDark.withValues(alpha: 0.10),
                  blurRadius: 24, spreadRadius: -4,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 16, spreadRadius: -6,
                  offset: const Offset(0, 12),
                ),
              ]
            : null,
      );
    }
    return BoxDecoration(
      color: hasMintTint
          ? AppColors.surfaceTint.withValues(alpha: opacity)
          : Colors.white.withValues(alpha: opacity),
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: AppColors.borderSubtle, width: 1.5),
      boxShadow: hasShadow
          ? [BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 24, spreadRadius: 0,
              offset: const Offset(0, 8),
            )]
          : null,
    );
  }

  static BoxDecoration luxuryGlass({
    double borderRadius = AppRadius.card,
    bool isDark = false,
    double opacity = 0.85,
  }) {
    if (isDark) {
      return BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [
            AppColors.primaryDark.withValues(alpha: 0.10),
            AppColors.premiumDark.withValues(alpha: 0.05),
            AppColors.surfaceDarkRaised.withValues(alpha: opacity),
          ],
          stops: const [0.0, 0.3, 1.0],
        ),
        border: Border.all(color: AppColors.primaryDark.withValues(alpha: 0.15), width: 1.2),
        boxShadow: [
          BoxShadow(color: AppColors.primaryDark.withValues(alpha: 0.15), blurRadius: 40, spreadRadius: -8, offset: const Offset(0, 16)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 24, spreadRadius: -8, offset: const Offset(0, 20)),
        ],
      );
    }
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [Colors.white.withValues(alpha: opacity), AppColors.backgroundLight.withValues(alpha: opacity * 0.95)],
      ),
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: AppColors.borderSubtle, width: 1.5),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 20, spreadRadius: -2, offset: const Offset(0, 8))],
    );
  }

  static BoxDecoration elevated({
    double borderRadius = AppRadius.card,
    bool isDark = false,
  }) {
    if (isDark) {
      return BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [
            AppColors.primaryDark.withValues(alpha: 0.10),
            AppColors.premiumDark.withValues(alpha: 0.05),
            AppColors.surfaceDarkRaised.withValues(alpha: 0.70),
          ],
          stops: const [0.0, 0.3, 1.0],
        ),
        border: Border.all(color: AppColors.primaryDark.withValues(alpha: 0.15), width: 1.2),
        boxShadow: AppDecorations._darkElevation,
      );
    }
    return BoxDecoration(
      color: AppColors.surfaceLight,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: AppColors.borderSubtle),
      boxShadow: AppDecorations._softShadow,
    );
  }

  static BoxDecoration hero({
    double borderRadius = AppRadius.card,
    bool isDark = false,
  }) {
    if (isDark) {
      return BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [
            AppColors.surfaceDarkRaised.withValues(alpha: 0.9),
            AppColors.surfaceDark.withValues(alpha: 0.8),
            AppColors.backgroundDark.withValues(alpha: 0.95),
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
        border: Border.all(color: AppColors.primaryDark.withValues(alpha: 0.18), width: 1.5),
        boxShadow: AppDecorations._heroGlow,
      );
    }
    return AppDecorations.elevated(borderRadius: borderRadius, isDark: false);
  }

  static BoxDecoration aiGlass({
    double borderRadius = AppRadius.card,
    bool isDark = false,
    double opacity = 0.95,
  }) {
    if (isDark) {
      return BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [
            AppColors.primaryDark.withValues(alpha: 0.08),
            AppColors.insightPurple.withValues(alpha: 0.06),
            AppColors.surfaceDarkRaised.withValues(alpha: opacity),
          ],
          stops: const [0.0, 0.3, 1.0],
        ),
        border: Border.all(color: AppColors.insightPurple.withValues(alpha: 0.15), width: 1.2),
        boxShadow: [
          BoxShadow(color: AppColors.insightPurple.withValues(alpha: 0.10), blurRadius: 32, spreadRadius: -6, offset: const Offset(0, 12)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 20, spreadRadius: -6, offset: const Offset(0, 16)),
        ],
      );
    }
    return BoxDecoration(
      gradient: LinearGradient(
        colors: [Colors.white.withValues(alpha: opacity), AppColors.insightPurple.withValues(alpha: 0.05)],
        begin: Alignment.topLeft, end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: AppColors.borderSubtle, width: 1.5),
      boxShadow: AppDecorations._softShadow,
    );
  }

  static BoxDecoration card({
    double borderRadius = AppRadius.card,
    bool isDark = false,
  }) {
    if (isDark) {
      return BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [
            AppColors.primaryDark.withValues(alpha: 0.06),
            AppColors.premiumDark.withValues(alpha: 0.03),
            AppColors.surfaceDark.withValues(alpha: 0.65),
          ],
          stops: const [0.0, 0.4, 1.0],
        ),
        border: Border.all(color: AppColors.borderDark, width: 1),
        boxShadow: [
          BoxShadow(color: AppColors.primaryDark.withValues(alpha: 0.10), blurRadius: 24, spreadRadius: -4, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 16, spreadRadius: -6, offset: const Offset(0, 12)),
        ],
      );
    }
    return BoxDecoration(
      color: AppColors.surfaceLight,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: AppColors.borderSubtle),
      boxShadow: AppDecorations._softShadow,
    );
  }

  // ── Private shadow tokens ─────────────────────────────────
  static final List<BoxShadow> _softShadow = [
    BoxShadow(color: AppColors.brandInk.withValues(alpha: 0.04), blurRadius: 16, offset: const Offset(0, 4)),
  ];
  static final List<BoxShadow> _darkElevation = [
    BoxShadow(color: AppColors.primaryDark.withValues(alpha: 0.15), blurRadius: 40, spreadRadius: -8, offset: const Offset(0, 16)),
    BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 24, spreadRadius: -8, offset: const Offset(0, 20)),
  ];
  static final List<BoxShadow> _heroGlow = [
    BoxShadow(color: AppColors.primaryDark.withValues(alpha: 0.12), blurRadius: 48, spreadRadius: -12, offset: const Offset(0, 24)),
    BoxShadow(color: AppColors.premiumDark.withValues(alpha: 0.08), blurRadius: 32, spreadRadius: -8, offset: const Offset(-8, 16)),
    BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 32, spreadRadius: -12, offset: const Offset(0, 24)),
  ];
}

/// Shared gradients.
abstract final class AppGradients {
  static LinearGradient progress(double progress) => LinearGradient(
    colors: [AppColors.brandNavy, AppColors.brandBlue, AppColors.insightPurple.withValues(alpha: 0.6)],
    stops: [0, progress.clamp(0.0, 0.8), 1.0],
    begin: Alignment.centerLeft, end: Alignment.centerRight,
  );

  static const LinearGradient premium = LinearGradient(
    colors: [AppColors.brandInk, AppColors.brandNavy],
    begin: Alignment.topLeft, end: Alignment.bottomRight,
  );

  static const LinearGradient amethyst = LinearGradient(
    colors: [AppColors.brandNavy, AppColors.insightPurple],
    begin: Alignment.topLeft, end: Alignment.bottomRight,
  );

  static const LinearGradient subtle = LinearGradient(
    colors: [AppColors.backgroundLight, Colors.white],
    begin: Alignment.topCenter, end: Alignment.bottomCenter,
  );

  static const LinearGradient ai = LinearGradient(
    colors: [AppColors.brandNavy, AppColors.brandInk],
    begin: Alignment.topLeft, end: Alignment.bottomRight,
  );

  static LinearGradient income(BuildContext context) => const LinearGradient(
    colors: [AppColors.income, AppColors.brandNavy],
    begin: Alignment.topLeft, end: Alignment.bottomRight,
  );

  static LinearGradient expense(BuildContext context) => const LinearGradient(
    colors: [AppColors.expense, AppColors.expenseSoft],
    begin: Alignment.topLeft, end: Alignment.bottomRight,
  );

  static LinearGradient aiAccentGradient(BuildContext context) => const LinearGradient(
    colors: [AppColors.aiAccent, AppColors.brandNavy],
    begin: Alignment.topLeft, end: Alignment.bottomRight,
  );
}

/// Shared shadows.
abstract final class AppShadows {
  static final List<BoxShadow> soft = [
    BoxShadow(color: AppColors.brandInk.withValues(alpha: 0.04), blurRadius: 16, offset: const Offset(0, 4)),
  ];

  static final List<BoxShadow> aiGlow = [
    BoxShadow(color: AppColors.aiAccent.withValues(alpha: 0.15), blurRadius: 24, spreadRadius: 2),
    BoxShadow(color: AppColors.aiAccent.withValues(alpha: 0.08), blurRadius: 48, spreadRadius: -8),
  ];

  static final List<BoxShadow> successGlow = [
    BoxShadow(color: AppColors.income.withValues(alpha: 0.25), blurRadius: 20, spreadRadius: 1),
    BoxShadow(color: AppColors.income.withValues(alpha: 0.10), blurRadius: 40, spreadRadius: -6),
  ];

  static final List<BoxShadow> premiumGlow = [
    BoxShadow(color: AppColors.premiumDark.withValues(alpha: 0.20), blurRadius: 24, spreadRadius: 2),
    BoxShadow(color: AppColors.premiumDark.withValues(alpha: 0.08), blurRadius: 48, spreadRadius: -8),
  ];

  static final List<BoxShadow> deep = [
    BoxShadow(color: Colors.black.withValues(alpha: 0.40), blurRadius: 24, spreadRadius: -8, offset: const Offset(0, 16)),
    BoxShadow(color: Colors.black.withValues(alpha: 0.20), blurRadius: 8, spreadRadius: -4, offset: const Offset(0, 4)),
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

  // ── Shared text theme builder (Hallmark Typography Purity) ─────
  static TextTheme _baseTypography(Color onSurface, Color onSurfaceVariant, Color? onSurfaceDim) {
    return GoogleFonts.interTextTheme().copyWith(
      displayLarge: GoogleFonts.plusJakartaSans(fontSize: 34, fontWeight: FontWeight.w800, color: onSurface, letterSpacing: -0.8),
      displayMedium: GoogleFonts.plusJakartaSans(fontSize: 28, fontWeight: FontWeight.w700, color: onSurface, letterSpacing: -0.5),
      displaySmall: GoogleFonts.plusJakartaSans(fontSize: 24, fontWeight: FontWeight.w700, color: onSurface, letterSpacing: -0.3),
      headlineLarge: GoogleFonts.plusJakartaSans(fontSize: 22, fontWeight: FontWeight.w700, color: onSurface, letterSpacing: -0.2),
      headlineMedium: GoogleFonts.plusJakartaSans(fontSize: 20, fontWeight: FontWeight.w600, color: onSurface),
      headlineSmall: GoogleFonts.plusJakartaSans(fontSize: 18, fontWeight: FontWeight.w600, color: onSurface),
      titleLarge: GoogleFonts.plusJakartaSans(fontSize: 18, fontWeight: FontWeight.w700, color: onSurface),
      titleMedium: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w600, color: onSurface),
      titleSmall: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w600, color: onSurfaceVariant),
      bodyLarge: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w400, color: onSurface.withValues(alpha: 0.90), height: 1.5),
      bodyMedium: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w400, color: onSurfaceVariant, height: 1.5),
      bodySmall: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w400, color: onSurfaceDim ?? onSurfaceVariant.withValues(alpha: 0.75), height: 1.4),
      labelLarge: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w600, color: onSurface, letterSpacing: 0.1),
      labelMedium: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600, color: onSurfaceVariant, letterSpacing: 0.2),
      labelSmall: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w600, color: onSurfaceDim ?? onSurfaceVariant, letterSpacing: 0.5),
    );
  }

  /// High-precision JetBrains Mono typography for financial metrics & currency totals
  static TextStyle financialFont({
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    double? letterSpacing = -0.2,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle _appBarTitle(Color color) => GoogleFonts.plusJakartaSans(fontSize: 20, fontWeight: FontWeight.w700, color: color, letterSpacing: -0.3);

  // ── LIGHT THEME ───────────────────────────────────────────────
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: const ColorScheme.light(
        primary: AppColors.brandBlue,
        onPrimary: Colors.white,
        primaryContainer: AppColors.surfaceTint,
        onPrimaryContainer: AppColors.brandNavy,
        secondary: AppColors.brandNavy,
        onSecondary: Colors.white,
        secondaryContainer: AppColors.borderSubtle,
        onSecondaryContainer: AppColors.brandInk,
        tertiary: AppColors.income,
        onTertiary: Colors.white,
        surface: AppColors.surfaceLight,
        onSurface: AppColors.brandInk,
        surfaceContainerHighest: Colors.white,
        onSurfaceVariant: AppColors.textMuted,
        outline: AppColors.borderSubtle,
        error: AppColors.expense,
        onError: Colors.white,
      ),
      scaffoldBackgroundColor: AppColors.backgroundLight,
      textTheme: _baseTypography(AppColors.brandInk, AppColors.textMuted, AppColors.textFaint),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0, scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: _appBarTitle(AppColors.brandInk),
        iconTheme: const IconThemeData(color: AppColors.brandInk),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card), side: const BorderSide(color: AppColors.borderSubtle)),
        color: AppColors.surfaceLight,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceLight,
        contentPadding: AppSpacing.inputPadding,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.input), borderSide: const BorderSide(color: AppColors.borderSubtle)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.input), borderSide: const BorderSide(color: AppColors.borderSubtle)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.input), borderSide: const BorderSide(color: AppColors.brandBlue, width: 1.5)),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.input), borderSide: const BorderSide(color: AppColors.expense)),
        hintStyle: const TextStyle(color: AppColors.textFaint),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.brandBlue, foregroundColor: Colors.white, elevation: 0,
          padding: AppSpacing.buttonPadding,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
          textStyle: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.brandBlue,
          side: const BorderSide(color: AppColors.brandBlue, width: 1.5),
          padding: AppSpacing.buttonPadding,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.brandBlue,
          padding: AppSpacing.textButtonPadding,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.brandBlue, foregroundColor: Colors.white, elevation: 4,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.backgroundLight,
        selectedColor: AppColors.brandBlue.withValues(alpha: 0.15),
        labelStyle: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppColors.brandInk),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.chip)),
        side: const BorderSide(color: AppColors.borderSubtle),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.surfaceLight, selectedItemColor: AppColors.brandBlue,
        unselectedItemColor: AppColors.textMuted, type: BottomNavigationBarType.fixed, elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surfaceLight,
        indicatorColor: AppColors.brandBlue.withValues(alpha: 0.12),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.brandBlue);
          }
          return GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textMuted);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return const IconThemeData(color: AppColors.brandBlue, size: 24);
          return const IconThemeData(color: AppColors.textMuted, size: 24);
        }),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.borderSubtle, thickness: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceLight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.dialog)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.surfaceLight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.bottomSheet))),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.brandNavy,
        contentTextStyle: GoogleFonts.plusJakartaSans(color: Colors.white, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.snackbar)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ── DARK THEME ────────────────────────────────────────────────
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.primaryDark,
        onPrimary: AppColors.backgroundDark,
        primaryContainer: AppColors.surfaceDarkRaised,
        onPrimaryContainer: AppColors.textDark,
        secondary: AppColors.premiumDark,
        onSecondary: AppColors.backgroundDark,
        secondaryContainer: AppColors.surfaceDarkRaised,
        onSecondaryContainer: AppColors.premiumDark,
        tertiary: AppColors.premiumDark,
        onTertiary: AppColors.backgroundDark,
        surface: AppColors.surfaceDark,
        onSurface: AppColors.textDark,
        surfaceContainerHighest: AppColors.surfaceDarkRaised,
        onSurfaceVariant: AppColors.textDarkMuted,
        outline: AppColors.borderDark,
        error: AppColors.expense,
        onError: Colors.white,
      ),
      scaffoldBackgroundColor: AppColors.backgroundDark,
      textTheme: _baseTypography(AppColors.textDark, AppColors.textDarkMuted, AppColors.textDarkMuted),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0, scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: _appBarTitle(AppColors.textDark),
        iconTheme: const IconThemeData(color: AppColors.textDark),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: AppColors.surfaceDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: const BorderSide(color: AppColors.borderDark, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceDarkRaised,
        contentPadding: AppSpacing.inputPadding,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: const BorderSide(color: AppColors.borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: const BorderSide(color: AppColors.borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: const BorderSide(color: AppColors.primaryDark, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: BorderSide(color: AppColors.expense.withValues(alpha: 0.8)),
        ),
        hintStyle: TextStyle(color: AppColors.textDarkMuted.withValues(alpha: 0.6)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryDark, foregroundColor: AppColors.backgroundDark, elevation: 0,
          padding: AppSpacing.buttonPadding,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
          textStyle: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primaryDark,
          side: BorderSide(color: AppColors.primaryDark.withValues(alpha: 0.4), width: 1.5),
          padding: AppSpacing.buttonPadding,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primaryDark,
          padding: AppSpacing.textButtonPadding,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primaryDark, foregroundColor: AppColors.backgroundDark, elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.fab)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surfaceDarkRaised,
        selectedColor: AppColors.primaryDark.withValues(alpha: 0.20),
        labelStyle: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppColors.textDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.chip)),
        side: const BorderSide(color: AppColors.borderDark),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.surfaceDark, selectedItemColor: AppColors.primaryDark,
        unselectedItemColor: AppColors.textDarkMuted, type: BottomNavigationBarType.fixed, elevation: 8,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surfaceDark,
        indicatorColor: AppColors.primaryDark.withValues(alpha: 0.15),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryDark);
          return GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textDarkMuted);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return const IconThemeData(color: AppColors.primaryDark, size: 24);
          return const IconThemeData(color: AppColors.textDarkMuted, size: 24);
        }),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.borderDark, thickness: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceDarkRaised,
        elevation: 24,
        shadowColor: Colors.black.withValues(alpha: 0.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.dialog),
          side: const BorderSide(color: AppColors.borderDark),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.surfaceDarkRaised, elevation: 16,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.bottomSheet)),
          side: const BorderSide(color: AppColors.borderDark),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceDarkRaised,
        contentTextStyle: GoogleFonts.plusJakartaSans(color: AppColors.textDark, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.snackbar)),
        behavior: SnackBarBehavior.floating, elevation: 8,
      ),
    );
  }

  // ── Kept for backward compatibility ──────────────────────────
  static BoxDecoration luxuryGlassDecoration({double opacity = 0.85, double borderRadius = 24, bool isDark = false}) =>
    AppDecorations.luxuryGlass(borderRadius: borderRadius, isDark: isDark, opacity: opacity);

  static BoxDecoration glassDecoration({double opacity = 0.85, double borderRadius = 20, bool hasShadow = true, bool hasMintTint = false, bool isDark = false}) =>
    AppDecorations.glass(borderRadius: borderRadius, isDark: isDark, opacity: opacity, hasShadow: hasShadow, hasMintTint: hasMintTint);

  static BoxDecoration aiGlassDecoration({double opacity = 0.95, double borderRadius = 20, bool isDark = false}) =>
    AppDecorations.aiGlass(borderRadius: borderRadius, isDark: isDark, opacity: opacity);

  static LinearGradient progressGradient(double progress) => AppGradients.progress(progress);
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

  static BoxDecoration get frostedGradientBackground => const BoxDecoration(color: AppColors.backgroundLight);
  static BoxDecoration get frostedGradientBackgroundDark => const BoxDecoration(color: AppColors.backgroundDark);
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
      color: isActuallyDark ? AppTheme.frostedGradientBackgroundDark.color : AppTheme.frostedGradientBackground.color,
      child: child,
    );
  }
}
