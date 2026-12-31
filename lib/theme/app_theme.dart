import 'package:flutter/material.dart';

class AppTheme {
  static const Color primaryGold = Color(0xFFB86B14);
  static const Color deepCocoa = Color(0xFF3A2318);
  static const Color warmCream = Color(0xFFFFFBF4);
  static const Color cardSurface = Color(0xFFFFFFFF);
  static const Color softSand = Color(0xFFF6ECDD);
  static const Color borderWarm = Color(0xFFE7D7C1);

  // Colores semánticos para estados de pedido
  static const Color statusWaitingBg = Color(0xFFF1F5F9);
  static const Color statusWaitingFg = Color(0xFF475569);
  static const Color statusPreparingBg = Color(0xFFFFF3DC);
  static const Color statusPreparingFg = Color(0xFFB45309);
  static const Color statusReadyBg = Color(0xFFE0F2FE);
  static const Color statusReadyFg = Color(0xFF0369A1);
  static const Color statusOnRouteBg = Color(0xFFEDE9FE);
  static const Color statusOnRouteFg = Color(0xFF6D28D9);
  static const Color statusDeliveredBg = Color(0xFFDCFCE7);
  static const Color statusDeliveredFg = Color(0xFF15803D);

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryGold,
      brightness: Brightness.light,
      primary: primaryGold,
      onPrimary: Colors.white,
      secondary: const Color(0xFF7C3F19),
      surface: warmCream,
      onSurface: deepCocoa,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: warmCream,
      appBarTheme: const AppBarTheme(
        backgroundColor: warmCream,
        foregroundColor: deepCocoa,
        elevation: 0,
        scrolledUnderElevation: 1,
        surfaceTintColor: softSand,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: deepCocoa,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderWarm),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: borderWarm),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: borderWarm),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primaryGold, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFDC2626)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: const Color(0xFFFDE6C4),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? deepCocoa : const Color(0xFF7A6354),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? primaryGold : const Color(0xFF7A6354),
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryGold,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: deepCocoa,
          side: const BorderSide(color: borderWarm),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: softSand,
        selectedColor: const Color(0xFFFDE6C4),
        side: const BorderSide(color: borderWarm),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: const TextStyle(
          color: deepCocoa,
          fontWeight: FontWeight.w500,
        ),
      ),
      dividerTheme: const DividerThemeData(color: borderWarm, thickness: 1),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primaryGold,
        foregroundColor: Colors.white,
      ),
    );
  }
}
