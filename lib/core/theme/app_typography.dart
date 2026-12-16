import 'package:material_ui/material_ui.dart';
import 'app_colors.dart';

/// Typography styles built on bundled variable Inter font (`assets/fonts/Inter.ttf`)
/// so weights and glyphs (including ₹) render crisply online and offline.
abstract final class AppTypography {
  static const String fontFamily = 'Inter';
  static const List<String> fontFallback = [
    'Segoe UI',
    'Roboto',
    'Noto Sans',
    'Segoe UI Emoji',
    'Apple Color Emoji',
    'Noto Color Emoji',
  ];

  static TextStyle _inter({
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontVariations: [FontVariation.weight(fontWeight.value.toDouble())],
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  static TextTheme get textTheme => const TextTheme().apply(
        fontFamily: fontFamily,
        bodyColor: AppColors.textPrimary,
        displayColor: AppColors.textPrimary,
      );

  static TextStyle brandTitle({Color color = AppColors.textPrimary}) =>
      _inter(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        color: color,
        height: 1.15,
      );

  static TextStyle headlineLarge({Color color = AppColors.textPrimary}) =>
      _inter(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: color,
        height: 1.2,
      );

  static TextStyle headlineMedium({Color color = AppColors.textPrimary}) =>
      _inter(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: color,
        height: 1.25,
      );

  static TextStyle appBarTitle({Color color = AppColors.textPrimary}) =>
      _inter(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: color,
      );

  static TextStyle sectionTitle({Color color = AppColors.textPrimary}) =>
      _inter(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: color,
      );

  static TextStyle cardTitle({Color color = AppColors.textPrimary}) => _inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: color,
        height: 1.3,
      );

  static TextStyle body({Color color = AppColors.textPrimary}) => _inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: color,
        height: 1.45,
      );

  static TextStyle bodySmall({Color color = AppColors.textSecondary}) => _inter(
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        color: color,
        height: 1.4,
      );

  static TextStyle button({Color color = AppColors.textOnDark}) => _inter(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: color,
      );

  static TextStyle caption({Color color = AppColors.textSecondary}) => _inter(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: color,
      );

  static TextStyle priceHero({Color color = AppColors.textPrimary}) => _inter(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        color: color,
      );
}
