import 'package:flutter/material.dart';

/// Ek Boond visual language.
///
/// Deep green wordmark, light paper background, black rounded tiles with a
/// bright green glyph. High contrast on purpose: the app is used outdoors in
/// direct sunlight with a dusty screen, where mid-tone greys disappear.
class AppColors {
  AppColors._();

  static const Color darkGreen = Color(0xFF1B5E42);
  static const Color leafGreen = Color(0xFF7ED957);
  static const Color leafGreenDim = Color(0xFF4E8F37);
  static const Color tile = Color(0xFF0A0A0A);
  static const Color tileBorder = Color(0xFF1F1F1F);
  static const Color paper = Color(0xFFF4F4EF);
  static const Color ink = Color(0xFF14160F);
  static const Color inkSoft = Color(0xFF6B6F63);
  static const Color warning = Color(0xFFE0A33A);
  static const Color danger = Color(0xFFD9483B);
}

class AppTheme {
  AppTheme._();

  static ThemeData light() {
    final ThemeData base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.paper,
      colorScheme: base.colorScheme.copyWith(
        primary: AppColors.darkGreen,
        secondary: AppColors.leafGreen,
        surface: AppColors.paper,
        error: AppColors.danger,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.paper,
        foregroundColor: AppColors.ink,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.ink,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.ink,
        displayColor: AppColors.ink,
      ),
      // Every primary control is at least 60dp tall: these are pressed with
      // a work-gloved thumb, not a fingertip.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.darkGreen,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(60),
          textStyle: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.darkGreen,
          minimumSize: const Size.fromHeight(60),
          side: const BorderSide(color: AppColors.darkGreen, width: 2),
          textStyle: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.ink,
        contentTextStyle: TextStyle(color: Colors.white, fontSize: 16),
      ),
    );
  }
}
