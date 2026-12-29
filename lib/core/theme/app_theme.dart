import 'package:flutter/material.dart';

class AppTheme {
  static const yellow = Color(0xFFF5C518);
  static const green = Color(0xFF4CAF50);

  static ThemeData get dark => _build(Brightness.dark, const Color(defaultAccent));
  static ThemeData get light => _build(Brightness.light, const Color(defaultAccent));
  static const defaultAccent = 0xFFE53935;
  static ThemeData darkFor(Color seed) => _build(Brightness.dark, seed);
  static ThemeData lightFor(Color seed) => _build(Brightness.light, seed);

  static ThemeData _build(Brightness brightness, Color seed) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      surface: isDark ? const Color(0xFF161616) : Colors.white,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? const Color(0xFF0A0A0A) : Colors.white,
        foregroundColor: isDark ? Colors.white : Colors.black,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: isDark ? const Color(0xFF161616) : Colors.white,
        elevation: 3,
        shadowColor: seed.withValues(alpha: .18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        backgroundColor: seed, foregroundColor: Colors.white, elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      )),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        side: BorderSide(color: seed.withValues(alpha: .65)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      )),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: isDark ? const Color(0xFF1B1B24) : const Color(0xFFF0F0F5),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: seed, width: 1.6)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? const Color(0xFF111111) : Colors.white,
        indicatorColor: seed.withValues(alpha: .22),
        labelTextStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 11)),
      ),
    );
  }
}
