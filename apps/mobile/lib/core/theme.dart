// ignore: deprecated_member_use
import 'package:flutter/material.dart';

class AppColors {
  static const primary = Color(0xFF0F766E); // Verde-petróleo moderno
  static const secondary = Color(0xFFF59E0B);
  static const background = Color(0xFFF8FAFC);
  static const surface = Colors.white;
  static const textPrimary = Color(0xFF0F172A);
  static const textMuted = Color(0xFF64748B);

  // Cores identificadoras das plataformas comparadas
  static const ifood = Color(0xFFEA1D2C);
  static const ninetyNineFood = Color(0xFFD97706);
  static const keeta = Color(0xFF00A878);

  static Color forPlatform(String platform) {
    switch (platform) {
      case 'ifood':
        return ifood;
      case '99food':
        return ninetyNineFood;
      case 'keeta':
        return keeta;
      default:
        return primary;
    }
  }

  static String labelForPlatform(String platform) {
    switch (platform) {
      case 'ifood':
        return 'iFood';
      case '99food':
        return '99 Food';
      case 'keeta':
        return 'Keeta';
      default:
        return platform;
    }
  }
}

ThemeData buildComparaFoodTheme() {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    surface: AppColors.surface,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
    ),
  );
}
