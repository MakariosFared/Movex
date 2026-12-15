import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Monochrome OLED Carbon & Clean Paper design system with single Signal Green accent.
abstract final class AppTheme {
  // Dark palette (Pure OLED Carbon)
  static const Color darkBg = Color(0xFF000000);
  static const Color darkSidebar = Color(0xFF121212);
  static const Color darkSurface = Color(0xFF181818);
  static const Color darkElevated = Color(0xFF1F1F1F);
  static const Color darkInteractive = Color(0xFF272727);
  static const Color darkHairline = Color(0x16FFFFFF);

  // Light palette (Crisp Paper)
  static const Color lightBg = Color(0xFFFFFFFF);
  static const Color lightSidebar = Color(0xFFF5F5F7);
  static const Color lightSurface = Color(0xFFF4F4F5);
  static const Color lightElevated = Color(0xFFEBEBED);
  static const Color lightInteractive = Color(0xFFE4E4E7);
  static const Color lightHairline = Color(0x14000000);

  // Single Considered Accent + Semantics
  static const Color signalGreen = Color(0xFF10B981);
  static const Color signalGreenLight = Color(0xFF059669);
  static const Color amberWarning = Color(0xFFF59E0B);
  static const Color roseDanger = Color(0xFFEF4444);
  static const Color slateMuted = Color(0xFF71717A);

  static const Curve easeOutExpo = Cubic(0.22, 1, 0.36, 1);

  static Color accentOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? signalGreen
          : signalGreenLight;

  static Color sidebarOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSidebar
          : lightSidebar;

  static Color surfaceOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurface
          : lightSurface;

  static Color elevatedOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkElevated
          : lightElevated;

  static Color interactiveOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkInteractive
          : lightInteractive;

  static Color hairlineOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkHairline
          : lightHairline;

  static ThemeData darkTheme() {
    final base = ThemeData.dark(useMaterial3: true);
    final textTheme = _buildTextTheme(base.textTheme, Brightness.dark);
    return base.copyWith(
      scaffoldBackgroundColor: darkBg,
      dividerColor: darkHairline,
      colorScheme: const ColorScheme.dark(
        primary: Colors.white,
        onPrimary: darkBg,
        secondary: signalGreen,
        onSecondary: Color(0xFF022C22),
        surface: darkSurface,
        onSurface: Color(0xFFFAFAFA),
        error: roseDanger,
        onError: Colors.white,
        outline: darkHairline,
      ),
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: darkBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: const CardThemeData(
        color: darkSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: darkBg,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFE4E4E7),
          backgroundColor: darkSurface,
          side: const BorderSide(color: darkHairline),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFFA1A1AA),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: darkElevated,
        contentTextStyle: const TextStyle(color: Color(0xFFFAFAFA)),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white24, width: 1),
        ),
      ),
    );
  }

  static ThemeData lightTheme() {
    final base = ThemeData.light(useMaterial3: true);
    final textTheme = _buildTextTheme(base.textTheme, Brightness.light);
    return base.copyWith(
      scaffoldBackgroundColor: lightBg,
      dividerColor: lightHairline,
      colorScheme: const ColorScheme.light(
        primary: Colors.black,
        onPrimary: Colors.white,
        secondary: signalGreenLight,
        onSecondary: Colors.white,
        surface: lightSurface,
        onSurface: Colors.black,
        error: roseDanger,
        onError: Colors.white,
        outline: lightHairline,
      ),
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: lightBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: const CardThemeData(
        color: lightSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.black,
          backgroundColor: lightSurface,
          side: const BorderSide(color: lightHairline),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF52525B),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: lightBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: lightBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: Colors.black,
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: lightSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.black26, width: 1),
        ),
      ),
    );
  }

  static TextTheme _buildTextTheme(TextTheme base, Brightness brightness) {
    final text = GoogleFonts.readexProTextTheme(base);
    final primaryColor = brightness == Brightness.dark
        ? const Color(0xFFFAFAFA)
        : const Color(0xFF09090B);
    final mutedColor = brightness == Brightness.dark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF52525B);

    return text.copyWith(
      headlineLarge: text.headlineLarge?.copyWith(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        height: 1.28,
        letterSpacing: -0.6,
        color: primaryColor,
      ),
      headlineMedium: text.headlineMedium?.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.32,
        letterSpacing: -0.4,
        color: primaryColor,
      ),
      titleLarge: text.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.35,
        letterSpacing: -0.25,
        color: primaryColor,
      ),
      titleMedium: text.titleMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: primaryColor,
      ),
      bodyLarge: text.bodyLarge?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        height: 1.5,
        color: primaryColor,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      bodyMedium: text.bodyMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: mutedColor,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      bodySmall: text.bodySmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: mutedColor,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      labelSmall: text.labelSmall?.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
