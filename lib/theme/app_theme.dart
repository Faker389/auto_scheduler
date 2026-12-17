import 'package:flutter/material.dart';

class AppTheme {
  static ThemeData get darkTheme => ThemeData.dark().copyWith(
    primaryColor: const Color(0xFF1E1E2E),
    scaffoldBackgroundColor: const Color(0xFF0F0F1A),
    colorScheme: ColorScheme.dark(
      primary: const Color(0xFF6E6ED7),
      secondary: const Color(0xFF4E4E8F),
      surface: const Color(0xFF1E1E2E),
      background: const Color(0xFF0F0F1A),
      error: Colors.red.shade800,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF1E1E2E),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF6E6ED7), width: 2),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF6E6ED7),
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(vertical: 16),
      ),
    ),
  );
}
