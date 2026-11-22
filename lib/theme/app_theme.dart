import 'package:flutter/material.dart';

/// Colores fijos de cada métrica, iguales en tema claro y oscuro para que
/// el usuario los reconozca siempre (lista, formulario y gráfico).
class AppColors {
  static const Color sistole = Color(0xFF4F46E5); // Indigo 600
  static const Color diastole = Color(0xFF10B981); // Emerald 500
  static const Color ritmo = Color(0xFFF43F5E); // Rose 500

  static const Color background = Color(0xFFF8FAFC);
  static const Color backgroundDark = Color(0xFF0F172A);
  static const Color surfaceDark = Color(0xFF1E293B);
  static const Color borderLight = Color(0xFFE2E8F0);
  static const Color borderDark = Color(0xFF334155);
}

class AppTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;
    final Color background = isDark ? AppColors.backgroundDark : AppColors.background;
    final Color surface = isDark ? AppColors.surfaceDark : Colors.white;
    final Color border = isDark ? AppColors.borderDark : AppColors.borderLight;

    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: Colors.indigo,
      brightness: brightness,
      primary: isDark ? Colors.indigo.shade300 : Colors.indigo,
      surface: background,
    );

    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? AppColors.surfaceDark : Colors.indigo,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: isDark ? 0 : 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: isDark ? BorderSide(color: border) : BorderSide.none,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.indigo,
          foregroundColor: Colors.white,
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
    );
  }
}

/// Atajos para los colores de superficie que antes estaban fijos en blanco.
extension AppThemeContext on BuildContext {
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;

  /// Fondo de cajas y tarjetas sueltas (blanco en claro).
  Color get surfaceColor => isDarkMode ? AppColors.surfaceDark : Colors.white;

  /// Borde suave de cajas y tarjetas sueltas.
  Color get borderColor => isDarkMode ? AppColors.borderDark : AppColors.borderLight;

  /// Texto secundario (gris).
  Color get mutedTextColor => isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600;
}
