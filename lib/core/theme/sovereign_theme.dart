import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Sovereign Design System for VITT
///
/// Earthy editorial palette inspired by India's craft heritage.
/// The app's mission aligns with Viksit Bharat 2047 — empowering individual
/// financial health as a building block for collective national resilience.
/// Four pillars: Youth, Women, Farmers, Poor — each gaining financial literacy.
///
/// Typography triad:
///   Lora — editorial serif for headings
///   Plus Jakarta Sans — clean sans for body
///   JetBrains Mono — tabular numerals for currency
class SovereignTheme {
  SovereignTheme._();

  // ─── Earthy Color Tokens ─────────────────────────────────────

  /// Page background — warm parchment off-white
  static const Color parchment = Color(0xFFF6F3EC);

  /// Elevated card surface
  static const Color warmIvory = Color(0xFFFFFDF7);

  /// Standard card surface
  static const Color cardWhite = Color(0xFFFFFFFF);

  /// Primary brand — headings, nav active, key actions
  static const Color deepForest = Color(0xFF1A3A2A);

  /// Positive signals, success backgrounds
  static const Color forestMist = Color(0xFFE4EDE7);

  /// Warm accent — expense markers, alerts
  static const Color terracotta = Color(0xFF9C5035);

  /// Terracotta wash for backgrounds
  static const Color terracottaWash = Color(0xFFF5E6E0);

  /// Tertiary — warnings, investment/SIP signals
  static const Color ochreAmber = Color(0xFFBE8C3C);

  /// Ochre wash for backgrounds
  static const Color ochreWash = Color(0xFFFFF4E1);

  /// Secondary green — savings, goals
  static const Color sageGreen = Color(0xFF5A7C5E);

  /// Primary text
  static const Color charcoal = Color(0xFF1C2420);

  /// Secondary text
  static const Color driftwood = Color(0xFF5C6460);

  /// Muted text, captions (WCAG AA compliant >= 4.5:1)
  static const Color ashGrey = Color(0xFF52655B);

  /// Card borders, dividers
  static const Color borderWarm = Color(0xFFE2DDD3);

  /// Subtle inner dividers
  static const Color borderFaint = Color(0xFFEDE9E0);

  // ─── Dark Mode Tokens (Glowing Lotus Pink Accent) ───────────────
  static const Color darkObsidian = Color(0xFF0A0D14);
  static const Color darkSurface = Color(0xFF121622);
  static const Color darkSurfaceRaised = Color(0xFF181F30);
  static const Color darkBorder = Color(0xFF232C3E);
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkEmerald = Color(0xFF00E676);
  static const Color darkForestMist = Color(0xFF0E251A);
  static const Color darkTerracottaWash = Color(0xFF2B1914);

  // ─── Signature Glowing Lotus Pink Palette ─────────────────────
  static const Color lotusPink = Color(0xFFFF2A85);
  static const Color lotusPinkGlow = Color(0xFFFF5C9E);
  static const Color lotusPinkLight = Color(0xFFFF80AB);
  static const Color lotusPinkSoft = Color(0x2BFF2A85);
  static const Color lotusPinkBorder = Color(0x66FF2A85);
  static const Color lotusPinkDeep = Color(0xFF8A0038);

  static Color getPageBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkObsidian : parchment;

  static Color getCardBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkSurface : cardWhite;

  static Color getCardRaisedBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkSurfaceRaised : warmIvory;

  static Color getTextPrimary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkTextPrimary : charcoal;

  static Color getTextSecondary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkTextSecondary : driftwood;

  static Color getHeadingColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkTextPrimary : deepForest;

  static Color getBorder(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkBorder : borderWarm;

  // ─── Typography ──────────────────────────────────────────────

  /// Editorial serif for headings, section titles, brand identity
  static TextStyle displaySerif({
    double fontSize = 24,
    FontWeight fontWeight = FontWeight.bold,
    Color? color,
    double? height,
    double? letterSpacing,
    BuildContext? context,
  }) {
    final defaultColor = context != null ? getHeadingColor(context) : deepForest;
    return GoogleFonts.lora(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? defaultColor,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  /// Clean sans-serif for body text, labels, UI controls
  static TextStyle bodySans({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.normal,
    Color? color,
    double? height,
    double? letterSpacing,
    BuildContext? context,
  }) {
    final defaultColor = context != null ? getTextPrimary(context) : charcoal;
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? defaultColor,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  /// Monospaced for currency, percentages, financial figures
  static TextStyle monoNumeric({
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.bold,
    Color? color,
    BuildContext? context,
  }) {
    final defaultColor = context != null ? getHeadingColor(context) : deepForest;
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? defaultColor,
    );
  }

  /// Uppercase overline for section labels and metadata
  static TextStyle overline({Color? color, BuildContext? context}) {
    final defaultColor = context != null ? getTextSecondary(context) : ashGrey;
    return GoogleFonts.plusJakartaSans(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.4,
      color: color ?? defaultColor,
    );
  }

  // ─── Shared Decorations ──────────────────────────────────────

  static BoxDecoration cardDecoration({Color? borderColor, Color? bgColor, BuildContext? context}) {
    final isDark = context != null ? Theme.of(context).brightness == Brightness.dark : false;
    return BoxDecoration(
      color: bgColor ?? (isDark ? darkSurface : cardWhite),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: borderColor ?? (isDark ? darkBorder : borderWarm), width: 1.0),
      boxShadow: [
        BoxShadow(
          color: isDark ? Colors.black.withValues(alpha: 0.35) : const Color(0x0A1A3A2A),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  static BoxDecoration heroCardDecoration({BuildContext? context, bool isPositive = true}) {
    final isDark = context != null ? Theme.of(context).brightness == Brightness.dark : false;
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? [
                const Color(0xFF14261D),
                const Color(0xFF0E1A14),
              ]
            : [
                const Color(0xFFFFFFFF),
                const Color(0xFFFAFAF7),
              ],
      ),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: isDark
            ? (isPositive ? const Color(0xFF1F3D2C) : const Color(0xFF3D201A))
            : (isPositive ? const Color(0xFFD2E4D6) : const Color(0xFFF1D8CF)),
        width: 1.2,
      ),
      boxShadow: [
        BoxShadow(
          color: isDark
              ? Colors.black.withValues(alpha: 0.4)
              : (isPositive ? const Color(0x121A3A2A) : const Color(0x129C5035)),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    );
  }

  static BoxDecoration pillDecoration({
    required Color bgColor,
    Color? borderColor,
  }) {
    return BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(20),
      border: borderColor != null
          ? Border.all(color: borderColor, width: 0.8)
          : null,
    );
  }

  // ─── Legacy/Viksit Compatibility Tokens ─────────────────────────
  static const Color forestLight = forestMist;
  static const Color terracottaLight = terracottaWash;
  static const Color forestCanopy = deepForest;
  static const Color terracottaEarth = terracotta;
  static const Color textMuted = ashGrey;
  static const Color rawLinen = parchment;
  static const Color ochreLight = ochreWash;
  static const Color ochreSand = ochreAmber;
}

/// Backward compatibility typedef
typedef ViksitTheme = SovereignTheme;
