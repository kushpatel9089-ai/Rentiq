import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'app_colors.dart';

/// Typography styles built on **Plus Jakarta Sans** with bundled `Inter` fallback
/// so geometric headings and `₹` glyphs render crisply online and offline.
abstract final class AppTypography {
  static const String fontFamily = 'Inter';
  static const List<String> fontFallback = [
    'Inter',
    'Segoe UI',
    'Roboto',
    'Noto Sans',
    'Segoe UI Emoji',
    'Apple Color Emoji',
    'Noto Color Emoji',
  ];

  static TextStyle _style({
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    double? letterSpacing,
    double? height,
  }) {
    try {
      return GoogleFonts.plusJakartaSans(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: letterSpacing,
        height: height,
      ).copyWith(fontFamilyFallback: fontFallback);
    } catch (_) {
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
  }

  static TextTheme get textTheme => const TextTheme().apply(
        fontFamily: fontFamily,
        bodyColor: AppColors.textPrimary,
        displayColor: AppColors.textPrimary,
      );

  static TextStyle brandTitle({Color color = AppColors.textPrimary}) => _style(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.7,
        color: color,
        height: 1.12,
      );

  static TextStyle headlineLarge({Color color = AppColors.textPrimary}) =>
      _style(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        color: color,
        height: 1.18,
      );

  static TextStyle headlineMedium({Color color = AppColors.textPrimary}) =>
      _style(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.35,
        color: color,
        height: 1.22,
      );

  static TextStyle appBarTitle({Color color = AppColors.textPrimary}) => _style(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: color,
      );

  static TextStyle sectionTitle({Color color = AppColors.textPrimary}) =>
      _style(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: color,
        height: 1.22,
      );

  static TextStyle cardTitle({Color color = AppColors.textPrimary}) => _style(
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: -0.15,
        height: 1.28,
      );

  static TextStyle body({Color color = AppColors.textPrimary}) => _style(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: color,
        height: 1.45,
      );

  static TextStyle bodySmall({Color color = AppColors.textSecondary}) => _style(
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        color: color,
        height: 1.4,
      );

  static TextStyle button({Color color = AppColors.textOnDark}) => _style(
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
        color: color,
      );

  static TextStyle caption({Color color = AppColors.textMuted}) => _style(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: color,
      );

  static TextStyle priceHero({Color color = AppColors.textPrimary}) => _style(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6,
        color: color,
      );
}
