import 'package:flutter/material.dart';

/// 淡い青灰色の背景、白いカード、濃紺の文字を基調とする配色。
class AppColors {
  static const background = Color(0xFFEDF1F6);
  static const surface = Colors.white;
  static const navy = Color(0xFF1B2A41);
  static const primary = Color(0xFF2C5C8F);
  static const muted = Color(0xFF5E6E82);
  static const subtle = Color(0xFF8A97A8);
  static const grid = Color(0xFFE3E8EF);
  static const highlight = Color(0xFFE4EEF9);
  static const danger = Color(0xFFC62E3A);
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    primary: AppColors.primary,
    background: AppColors.background,
    surface: AppColors.surface,
    onSurface: AppColors.navy,
    onBackground: AppColors.navy,
    error: AppColors.danger,
  );

  const radius = BorderRadius.all(Radius.circular(12));

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.navy,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: AppColors.navy,
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: const CardThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16))),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.highlight,
      labelTextStyle: MaterialStateProperty.all(
        const TextStyle(fontSize: 12, color: AppColors.navy),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(borderRadius: radius),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.grid),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.navy,
        side: const BorderSide(color: AppColors.grid),
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.grid, space: 1),
  );
}
