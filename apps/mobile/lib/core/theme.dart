// ignore: deprecated_member_use
import 'package:flutter/material.dart';

class AppColors {
  static const primary = Color(0xFFE23744); // Coral vibrante estilo Toastr
  static const primarySoft = Color(0xFFFFF1F2);
  static const secondary = Color(0xFFF59E0B);
  static const success = Color(0xFF16A34A);
  static const successSoft = Color(0xFFECFDF5);
  static const couponBg = Color(0xFF111827);
  static const background = Color(0xFFF6F7F9);
  static const surface = Colors.white;
  static const border = Color(0xFFE5E7EB);
  static const textPrimary = Color(0xFF111827);
  static const textMuted = Color(0xFF6B7280);

  // Cores identificadoras das plataformas comparadas
  static const ifood = Color(0xFFEA1D2C);
  static const ninetyNineFood = Color(0xFFEA580C);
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
    primary: AppColors.primary,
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
      scrolledUnderElevation: 0.5,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    ),
  );
}
