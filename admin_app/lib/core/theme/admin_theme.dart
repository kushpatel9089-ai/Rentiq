import 'package:material_ui/material_ui.dart';

abstract final class AdminColors {
  static const Color primary = Color(0xFF1945E6);
  static const Color primaryHover = Color(0xFF1144EF);
  static const Color primarySoft = Color(0xFFE8EEFF);
  static const Color navyTop = Color(0xFF0B1F5C);
  static const Color navyBottom = Color(0xFF041034);
  static const Color pageBg = Color(0xFFF5F6F8);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFDDE1EB);
  static const Color borderLight = Color(0xFFECEEF2);
  static const Color textPrimary = Color(0xFF041034);
  static const Color textSecondary = Color(0xFF4D4E52);
  static const Color textMuted = Color(0xFF6B6B73);

  static const Color success = Color(0xFF169150);
  static const Color successBg = Color(0xFFE0F8EA);
  static const Color warning = Color(0xFFA16207);
  static const Color warningBg = Color(0xFFFFF7E0);
  static const Color danger = Color(0xFFC82D2B);
  static const Color dangerBg = Color(0xFFFDECEC);
  static const Color neutral = Color(0xFF4D4E52);
  static const Color neutralBg = Color(0xFFECEEF0);
}

abstract final class AdminTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AdminColors.primary,
      primary: AdminColors.primary,
      surface: AdminColors.surface,
      error: AdminColors.danger,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AdminColors.pageBg,
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: AdminColors.textPrimary,
          letterSpacing: -0.3,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: AdminColors.textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
          color: AdminColors.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          height: 1.45,
          color: AdminColors.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 15,
          height: 1.4,
          color: AdminColors.textSecondary,
        ),
        labelLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: AdminColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AdminColors.borderLight),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AdminColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AdminColors.textPrimary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: const BorderSide(color: AdminColors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AdminColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AdminColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AdminColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AdminColors.primary, width: 1.8),
        ),
      ),
    );
  }
}
