import 'package:flutter/material.dart';

/// Placeholder palette (warm, calm companion) until the new Nia identity is chosen.
class NiaColors {
  static const ink = Color(0xFF1F1B16);
  static const cream = Color(0xFFFBF6EE);
  static const sand = Color(0xFFF1E7D8);
  static const accent = Color(0xFFE2724A);
  static const moss = Color(0xFF5C7A5A);
}

class NiaTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: NiaColors.accent,
      primary: NiaColors.ink,
      secondary: NiaColors.accent,
      surface: NiaColors.cream,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: NiaColors.cream,
      appBarTheme: const AppBarTheme(
        backgroundColor: NiaColors.cream,
        foregroundColor: NiaColors.ink,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'serif',
          fontSize: 26,
          fontWeight: FontWeight.w700,
          color: NiaColors.ink,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: NiaColors.sand),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: NiaColors.sand,
      ),
    );
  }
}
