import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const night = Color(0xFF0F3D4C);
const rice = Color(0xFFFFF6E6);
const gold = Color(0xFFFFB320);
const pink = Color(0xFFE23D6D);
const mist = Color(0xFFEFF4F5);

/// A steady pastel colour for each name.
Color colorFor(String name) => const [
  Color(0xFFFFD98A),
  Color(0xFFA9DCEB),
  Color(0xFFD3C5F0),
  Color(0xFFAEDFC6),
  Color(0xFFF7B4C7),
][name.codeUnits.fold(0, (sum, unit) => sum + unit) % 5];

TextStyle heading(double size, [Color color = night]) => TextStyle(
  fontFamily: 'Baloo2',
  fontSize: size,
  height: 1.15,
  fontWeight: FontWeight.w700,
  color: color,
);

ThemeData buildTheme() {
  final colors = ColorScheme.fromSeed(seedColor: night).copyWith(
    primary: night,
    onPrimary: Colors.white,
    surface: mist,
    secondaryContainer: const Color(0xFFDCEAED),
    onSecondaryContainer: night,
    primaryContainer: const Color(0xFFFFE3AC),
    onPrimaryContainer: const Color(0xFF3A2A00),
    surfaceContainerHighest: Colors.white,
  );
  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color, width: width),
  );
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const line = Color(0xFFC9D7DB);

  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: mist,
    textTheme: TextTheme(
      titleLarge: heading(23),
      titleMedium: heading(18),
      titleSmall: heading(16),
      bodyMedium: const TextStyle(fontSize: 15, height: 1.45, color: Color(0xFF263238)),
      bodySmall: const TextStyle(fontSize: 13, height: 1.35, color: Color(0xFF4A5D64)),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: night,
      foregroundColor: rice,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: heading(26, rice),
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: border(line),
      enabledBorder: border(line),
      focusedBorder: border(night, 2),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: gold,
      checkmarkColor: night,
      side: const BorderSide(color: line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: const TextStyle(color: night, fontSize: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        shape: buttonShape,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        shape: buttonShape,
        side: const BorderSide(color: line),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.white, indicatorColor: gold),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: night,
      contentTextStyle: TextStyle(color: rice, fontSize: 15),
    ),
  );
}
