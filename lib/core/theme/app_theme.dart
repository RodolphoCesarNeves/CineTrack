import 'package:flutter/material.dart';

class AppTheme {
  static const red = Color(0xFFC9363E);
  static const redBright = Color(0xFFE0444D);
  static const yellow = Color(0xFFF3C84B);
  static const green = Color(0xFF56B58A);
  static const background = Color(0xFF101315);
  static const surface = Color(0xFF1E2025);
  static const surfaceRaised = Color(0xFF292A30);
  static const muted = Color(0xFF9A9BA3);

  static ThemeData get dark => _build(Brightness.dark);
  static ThemeData get light => _build(Brightness.light);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: red,
      brightness: brightness,
      primary: redBright,
      secondary: yellow,
      surface: isDark ? surface : Colors.white,
      error: const Color(0xFFEF5350),
    );
    final foreground = isDark ? const Color(0xFFF5F3F4) : const Color(0xFF202127);
    final mutedText = isDark ? muted : const Color(0xFF686A72);
    final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(22));
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? background : const Color(0xFFF4F2F3),
      fontFamily: 'Roboto',
      textTheme: Typography.material2021().white.apply(
        bodyColor: foreground,
        displayColor: foreground,
      ).copyWith(
        headlineLarge: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: foreground, letterSpacing: -.6),
        headlineMedium: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: foreground),
        titleLarge: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: foreground),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: foreground),
        bodyMedium: TextStyle(fontSize: 14, color: foreground),
        bodySmall: TextStyle(fontSize: 12, color: mutedText),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? background : Colors.white,
        foregroundColor: foreground,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(color: foreground, fontSize: 22, fontWeight: FontWeight.w800),
      ),
      cardTheme: CardThemeData(
        color: isDark ? surface : Colors.white,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 7),
        shape: rounded,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? surfaceRaised : const Color(0xFFEAE8EA),
        hintStyle: TextStyle(color: mutedText),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 17),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: const BorderSide(color: redBright, width: 1.5)),
      ),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        backgroundColor: red,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      )),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
        foregroundColor: foreground,
        minimumSize: const Size(44, 48),
        side: BorderSide(color: isDark ? const Color(0xFF4A4B52) : const Color(0xFFCAC8CC)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      )),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? surface : Colors.white,
        indicatorColor: red.withValues(alpha: .22),
        labelTextStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? surfaceRaised : const Color(0xFFE9E6E8),
        selectedColor: red,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        labelStyle: TextStyle(color: foreground, fontWeight: FontWeight.w600),
      ),
      dividerColor: isDark ? Colors.white10 : Colors.black12,
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: redBright, linearTrackColor: Color(0xFF3A3A40)),
    );
  }
}
