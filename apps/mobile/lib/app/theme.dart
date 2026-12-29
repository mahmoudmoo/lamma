import 'package:flutter/material.dart';

/// Colour tokens from the approved prototype (`docs/design/README.md`). Widgets read colours from
/// the theme; these constants exist for the few brand surfaces the Material scheme has no slot
/// for (the felt table, the gold accent).
abstract final class LammaColors {
  static const ground = Color(0xFFF5F1E8);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF1B1F1D);
  static const muted = Color(0xFF5B635F);
  static const line = Color(0xFFE3DDD0);

  /// Card-table green: the brand accent and primary action colour.
  static const felt = Color(0xFF0F5A43);
  static const feltDark = Color(0xFF0B4635);
  static const feltLight = Color(0xFF136B50);
  static const gold = Color(0xFFE2A33B);

  /// The player's partner and team, on the felt.
  static const partner = Color(0xFFA9D1C1);
  static const redSuit = Color(0xFFC2332B);
  static const success = Color(0xFF0F7A4F);

  /// The ring around a player who is talking in the voice call.
  static const speaking = Color(0xFF5BE39A);
}

/// Corner radii from the prototype: 12–16 px controls and cards, 24 px sheets.
abstract final class LammaRadii {
  static const control = 14.0;
  static const card = 16.0;
  static const sheet = 24.0;
}

OutlineInputBorder _inputBorder(Color color, {double width = 1}) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(12),
  borderSide: BorderSide(color: color, width: width),
);

/// Builds the light Material 3 theme for [locale].
///
/// The primary font follows the language (IBM Plex Sans Arabic for Arabic, Inter otherwise) with
/// the other as fallback, so mixed text such as an English username inside Arabic copy still
/// renders in a designed face. Fonts are bundled assets, never fetched at runtime.
ThemeData buildAppTheme(Locale locale) {
  final isArabic = locale.languageCode == 'ar';
  final fontFamily = isArabic ? 'IBMPlexSansArabic' : 'Inter';
  final fallback = [if (isArabic) 'Inter' else 'IBMPlexSansArabic'];

  final scheme = ColorScheme.fromSeed(
    seedColor: LammaColors.felt,
    primary: LammaColors.felt,
    onPrimary: Colors.white,
    secondary: LammaColors.gold,
    onSecondary: LammaColors.ink,
    error: LammaColors.redSuit,
    surface: LammaColors.surface,
    onSurface: LammaColors.ink,
    onSurfaceVariant: LammaColors.muted,
    outline: LammaColors.line,
    outlineVariant: LammaColors.line,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: fontFamily,
    fontFamilyFallback: fallback,
    scaffoldBackgroundColor: LammaColors.ground,
    // 48 dp minimum touch targets everywhere (Standards §11).
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
  );

  // Component styles that set a TextStyle of their own do not inherit ThemeData.fontFamily, so
  // they name the bundled faces too (otherwise buttons and tabs fall back to the platform font).
  TextStyle font({double? fontSize, FontWeight? fontWeight, Color? color}) => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fallback,
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
  );

  const minButtonSize = WidgetStatePropertyAll(Size(48, 48));
  final controlShape = WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(LammaRadii.control)),
  );

  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: LammaColors.ground,
      foregroundColor: LammaColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(48, 52)),
        shape: controlShape,
        textStyle: WidgetStatePropertyAll(font(fontSize: 16, fontWeight: FontWeight.w600)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(48, 52)),
        shape: controlShape,
        // A disabled button must look disabled (e.g. Google sign-in without a client id): it sinks
        // into the ground and its label fades, instead of staying identical to an enabled one.
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? Colors.transparent : LammaColors.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled)
                  ? LammaColors.muted.withValues(alpha: 0.6)
                  : LammaColors.ink,
        ),
        side: const WidgetStatePropertyAll(BorderSide(color: LammaColors.line)),
      ),
    ),
    textButtonTheme: const TextButtonThemeData(style: ButtonStyle(minimumSize: minButtonSize)),
    iconButtonTheme: const IconButtonThemeData(style: ButtonStyle(minimumSize: minButtonSize)),
    cardTheme: CardThemeData(
      color: LammaColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LammaRadii.card),
        side: const BorderSide(color: LammaColors.line),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: LammaColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(LammaRadii.sheet)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: LammaColors.surface,
      contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 14),
      border: _inputBorder(LammaColors.line),
      enabledBorder: _inputBorder(LammaColors.line),
      focusedBorder: _inputBorder(LammaColors.felt, width: 2),
      errorBorder: _inputBorder(LammaColors.redSuit),
      focusedErrorBorder: _inputBorder(LammaColors.redSuit, width: 2),
      errorStyle: font(color: LammaColors.redSuit, fontSize: 13),
    ),
    dividerTheme: const DividerThemeData(color: LammaColors.line),
    tabBarTheme: TabBarThemeData(
      labelStyle: font(fontSize: 14, fontWeight: FontWeight.w700),
      unselectedLabelStyle: font(fontSize: 14),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: LammaColors.ink,
      contentTextStyle: font(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LammaRadii.control)),
    ),
  );
}
