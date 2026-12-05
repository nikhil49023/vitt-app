import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/vitt_motion.dart';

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
  static const Color parchment = Color(0xFFF3F1E9);

  /// Elevated card surface
  static const Color warmIvory = Color(0xFFEDEBE1);

  /// Standard card surface
  static const Color cardWhite = Color(0xFFFFFEFA);

  /// Primary brand — headings, nav active, key actions
  static const Color deepForest = Color(0xFF203C32);
  static const Color ink = Color(0xFF172B24);
  static const Color citron = Color(0xFFD9ED92);
  static const Color citronWash = Color(0xFFEDF2DB);
  static const Color onInk = Color(0xFFF7F7ED);
  static const Color onInkMuted = Color(0xFFC1CEC5);

  /// Positive signals, success backgrounds
  static const Color forestMist = Color(0xFFE4EBE2);

  /// Warm accent — expense markers, alerts
  static const Color terracotta = Color(0xFFA54E38);

  /// Terracotta wash for backgrounds
  static const Color terracottaWash = Color(0xFFF5E6E0);

  /// Tertiary — warnings, investment/SIP signals
  static const Color ochreAmber = Color(0xFF936526);

  /// Ochre wash for backgrounds
  static const Color ochreWash = Color(0xFFFFF4E1);

  /// Secondary green — savings, goals
  static const Color sageGreen = Color(0xFF47674D);

  /// Primary text
  static const Color charcoal = Color(0xFF202B25);

  /// Secondary text
  static const Color driftwood = Color(0xFF62685F);

  /// Muted text, captions (WCAG AA compliant >= 4.5:1)
  static const Color ashGrey = Color(0xFF60685E);

  /// Card borders, dividers
  static const Color borderWarm = Color(0xFFDADDD0);

  /// Subtle inner dividers
  static const Color borderFaint = Color(0xFFE7E8DE);

  // ─── Dark Mode Tokens (Emerald Accent) ───────────────
  static const Color darkObsidian = Color(0xFF131D18);
  static const Color darkSurface = Color(0xFF1C2821);
  static const Color darkSurfaceRaised = Color(0xFF28342B);
  static const Color darkBorder = Color(0xFF3D493C);
  static const Color darkTextPrimary = onInk;
  static const Color darkTextSecondary = Color(0xFFB5C0B1);
  static const Color darkEmerald = citron;
  static const Color darkForestMist = Color(0xFF293B2E);
  static const Color darkTerracottaWash = Color(0xFF2B1914);

  // ─── Signature Emerald Palette ─────────────────────
  static const Color lotusPink = citron;
  static const Color lotusPinkGlow = Color(0xFFE4F3B8);
  static const Color lotusPinkLight = Color(0xFFE4F3B8);
  static const Color lotusPinkSoft = Color(0x22D9ED92);
  static const Color lotusPinkBorder = Color(0x55D9ED92);
  static const Color lotusPinkDeep = deepForest;

  static Color getPageBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? darkObsidian
      : parchment;

  static Color getCardBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkSurface : cardWhite;

  static Color getCardRaisedBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? darkSurfaceRaised
      : warmIvory;

  static Color getTextPrimary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? darkTextPrimary
      : charcoal;

  static Color getTextSecondary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? darkTextSecondary
      : driftwood;

  static Color getHeadingColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? darkTextPrimary
      : deepForest;

  static Color getBorder(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkBorder : borderWarm;

  // ─── Typography ──────────────────────────────────────────────

  /// Editorial serif for headings, section titles, brand identity
  static TextStyle displaySerif({
    double fontSize = 24,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
    double? height,
    double? letterSpacing,
    BuildContext? context,
  }) {
    final defaultColor = context != null
        ? getHeadingColor(context)
        : deepForest;
    return GoogleFonts.lora(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? defaultColor,
      height: height ?? 1.18,
      letterSpacing: letterSpacing ?? -0.7,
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
      height: height ?? 1.5,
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
    final defaultColor = context != null
        ? getHeadingColor(context)
        : deepForest;
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? defaultColor,
    ).copyWith(
      // JetBrains Mono does not include the Indian rupee glyph. Use the
      // bundled UI face for symbols while keeping every digit monospaced.
      fontFamilyFallback: [
        GoogleFonts.plusJakartaSans(fontWeight: fontWeight).fontFamily!,
      ],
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

  static BoxDecoration cardDecoration({
    Color? borderColor,
    Color? bgColor,
    BuildContext? context,
  }) {
    final isDark = context != null
        ? Theme.of(context).brightness == Brightness.dark
        : false;
    return BoxDecoration(
      color: bgColor ?? (isDark ? darkSurface : cardWhite),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: borderColor ?? (isDark ? darkBorder : borderWarm),
        width: 1.0,
      ),
    );
  }

  static BoxDecoration heroCardDecoration({
    BuildContext? context,
    bool isPositive = true,
  }) {
    final isDark = context != null
        ? Theme.of(context).brightness == Brightness.dark
        : false;
    return BoxDecoration(
      color: isDark ? darkSurfaceRaised : forestMist,
      borderRadius: BorderRadius.circular(28),
      border: Border.all(
        color: isDark ? darkBorder : (isPositive ? borderWarm : terracottaWash),
        width: 1,
      ),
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

  /// The Material layer and all legacy aliases share these brand tokens.
  static ThemeData materialTheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final page = dark ? darkObsidian : parchment;
    final surface = dark ? darkSurface : cardWhite;
    final raised = dark ? darkSurfaceRaised : warmIvory;
    final text = dark ? darkTextPrimary : charcoal;
    final muted = dark ? darkTextSecondary : driftwood;
    final line = dark ? darkBorder : borderWarm;
    final primary = dark ? citron : deepForest;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: deepForest,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: dark ? ink : onInk,
          primaryContainer: dark ? darkForestMist : forestMist,
          onPrimaryContainer: text,
          secondary: dark ? citron : sageGreen,
          onSecondary: dark ? ink : onInk,
          secondaryContainer: dark ? darkSurfaceRaised : citronWash,
          onSecondaryContainer: text,
          surface: surface,
          onSurface: text,
          onSurfaceVariant: muted,
          surfaceContainerLow: page,
          surfaceContainer: surface,
          surfaceContainerHigh: raised,
          outline: line,
          outlineVariant: line,
          error: dark ? const Color(0xFFF2A68D) : terracotta,
          onError: dark ? ink : onInk,
        );
    final textTheme = GoogleFonts.plusJakartaSansTextTheme()
        .apply(
          bodyColor: text,
          displayColor: text,
        )
        .copyWith(
          displayLarge: displaySerif(fontSize: 52, color: text),
          displayMedium: displaySerif(fontSize: 42, color: text),
          displaySmall: displaySerif(fontSize: 36, color: text),
          headlineLarge: displaySerif(fontSize: 32, color: text),
          headlineMedium: displaySerif(fontSize: 28, color: text),
          headlineSmall: displaySerif(fontSize: 24, color: text),
          titleLarge: displaySerif(fontSize: 22, color: text),
          titleMedium: bodySans(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: text,
          ),
          titleSmall: bodySans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: text,
          ),
          bodyLarge: bodySans(fontSize: 16, color: text),
          bodyMedium: bodySans(color: text),
          bodySmall: bodySans(fontSize: 12, color: muted),
          labelLarge: bodySans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: text,
          ),
          labelMedium: bodySans(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: muted,
          ),
          labelSmall: overline(color: muted),
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );
    final button = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 52)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      ),
      shape: WidgetStatePropertyAll(shape),
      textStyle: WidgetStatePropertyAll(bodySans(fontWeight: FontWeight.w600)),
      elevation: const WidgetStatePropertyAll(0),
    );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: line),
    );
    return ThemeData(
      useMaterial3: true,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: VittPageTransitions(),
          TargetPlatform.iOS: VittPageTransitions(),
          TargetPlatform.linux: VittPageTransitions(),
          TargetPlatform.windows: VittPageTransitions(),
          TargetPlatform.macOS: VittPageTransitions(),
        },
      ),
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: page,
      canvasColor: page,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: page,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 72,
        titleSpacing: 20,
        titleTextStyle: displaySerif(fontSize: 25, color: text),
        iconTheme: IconThemeData(color: text, size: 22),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: line),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      filledButtonTheme: FilledButtonThemeData(style: button),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: button.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? raised : primary,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? muted
                : scheme.onPrimary,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: button.copyWith(
          side: WidgetStatePropertyAll(BorderSide(color: line)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: button),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 18,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: scheme.error),
        ),
        hintStyle: bodySans(color: muted),
        labelStyle: bodySans(color: muted),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: citron,
        foregroundColor: ink,
        elevation: 0,
        focusElevation: 2,
        hoverElevation: 2,
        highlightElevation: 2,
        extendedTextStyle: bodySans(fontWeight: FontWeight.w700, color: ink),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: dark ? darkSurfaceRaised : citron,
        elevation: 0,
        height: 76,
        labelTextStyle: WidgetStatePropertyAll(
          bodySans(fontSize: 10, fontWeight: FontWeight.w600, color: text),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: page,
        indicatorColor: dark ? darkSurfaceRaised : citron,
        selectedIconTheme: IconThemeData(color: text),
        unselectedIconTheme: IconThemeData(color: muted),
        selectedLabelTextStyle: bodySans(fontSize: 11, color: text),
        unselectedLabelTextStyle: bodySans(fontSize: 11, color: muted),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: primary,
        unselectedLabelColor: muted,
        labelStyle: bodySans(fontWeight: FontWeight.w600),
        unselectedLabelStyle: bodySans(),
        dividerColor: line,
        indicatorSize: TabBarIndicatorSize.label,
        indicatorColor: primary,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: dark ? darkSurfaceRaised : citron,
        side: BorderSide(color: line),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        labelStyle: bodySans(fontSize: 12, color: text),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: displaySerif(fontSize: 26, color: text),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: line,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: raised,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ink,
        contentTextStyle: bodySans(color: onInk),
        actionTextColor: citron,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      tooltipTheme: TooltipThemeData(
        textStyle: bodySans(fontSize: 12, color: onInk),
      ),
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
