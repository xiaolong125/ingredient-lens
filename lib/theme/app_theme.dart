import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppColors {
  static const Color background = Color(0xFFF5F7F4);
  static const Color headerMintStart = Color(0xFFE7F5EB);
  static const Color headerMintEnd = Color(0xFFF5F7F4);
  static const Color surface = Colors.white;
  static const Color surfaceSubtle = Color(0xFFF2F4F1);
  static const Color border = Color(0xFFE6EBE4);

  static const Color textPrimary = Color(0xFF1A221C);
  static const Color textSecondary = Color(0xFF5D6A60);
  static const Color textMuted = Color(0xFF8C978E);

  static const Color primary = Color(0xFF2E9E5B);
  static const Color primarySoft = Color(0xFFE6F6EC);

  // Rating / risk semantic colors
  static const Color safe = Color(0xFF2B9348);
  static const Color safeBg = Color(0xFFE7F6EC);

  static const Color general = Color(0xFFB7861B);
  static const Color generalBg = Color(0xFFFCF4DF);

  static const Color caution = Color(0xFFD96B27);
  static const Color cautionBg = Color(0xFFFDEEE4);

  static const Color danger = Color(0xFFD64545);
  static const Color dangerBg = Color(0xFFFDEAEA);

  static const Color fabDark = Color(0xFF232924);
}

class AppTheme {
  static const SystemUiOverlayStyle lightSystemUiOverlayStyle =
      SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: AppColors.background,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarDividerColor: Colors.transparent,
  );

  static ThemeData build() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        surface: AppColors.surface,
      ),
      scaffoldBackgroundColor: AppColors.background,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.textPrimary,
        systemOverlayStyle: lightSystemUiOverlayStyle,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceSubtle,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: const BorderSide(color: AppColors.border),
      ),
    );
  }
}
