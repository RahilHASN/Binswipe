import 'package:flutter/material.dart';

class AppTheme {
  static const brand = Color(0xFF0F766E);
  static const keepColor = Color(0xFF2E9E5B);
  static const deleteColor = Color(0xFFD9363E);
  static const favoriteColor = Color(0xFFF5A623);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: b);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      appBarTheme: const AppBarTheme(centerTitle: false),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}
