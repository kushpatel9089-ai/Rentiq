import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'app_colors.dart';

/// Typography tokens built on geometric sans-serif **Plus Jakarta Sans**
/// with bundled `Inter` fallback so weights & `₹` render crisply offline too.
abstract final class AppTextStyles {
  static const String fontFamily = 'Inter';
  static const List<String> _fallback = [
    'Inter',
    'Segoe UI',
    'Roboto',
    'Noto Sans',
    'Segoe UI Emoji',
    'Apple Color Emoji',
  ];

  static TextStyle _jakarta(
    double size,
    FontWeight weight, {
    Color color = AppColors.textPrimary,
    double? letterSpacing,
    double? height,
  }) {
    try {
      return GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: letterSpacing,
        height: height,
      ).copyWith(fontFamilyFallback: _fallback);
    } catch (_) {
      return TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: _fallback,
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: letterSpacing,
        height: height,
      );
    }
  }

  static TextStyle get heroAmount => _jakarta(
        30,
        FontWeight.w800,
        color: AppColors.surface,
        letterSpacing: -0.8,
        height: 1.12,
      );

  static TextStyle get revenueHeadline => _jakarta(
        26,
        FontWeight.w800,
        color: AppColors.textPrimary,
        letterSpacing: -0.6,
        height: 1.15,
      );

  static TextStyle get metricValue => _jakarta(
        22,
        FontWeight.w800,
        color: AppColors.textPrimary,
        letterSpacing: -0.4,
        height: 1.15,
      );

  static TextStyle get screenTitle => _jakarta(
        20,
        FontWeight.w700,
        color: AppColors.textPrimary,
        letterSpacing: -0.4,
        height: 1.2,
      );

  static TextStyle get sectionTitle => _jakarta(
        18,
        FontWeight.w700,
        color: AppColors.textPrimary,
        letterSpacing: -0.35,
        height: 1.22,
      );

  static TextStyle get cardTitle => _jakarta(
        15,
        FontWeight.w700,
        color: AppColors.textPrimary,
        letterSpacing: -0.2,
        height: 1.28,
      );

  static TextStyle get bodyMedium => _jakarta(
        13.5,
        FontWeight.w600,
        color: AppColors.textPrimary,
        height: 1.35,
      );

  static TextStyle get bodyRegular => _jakarta(
        13.5,
        FontWeight.w400,
        color: AppColors.textPrimary,
        height: 1.42,
      );

  static TextStyle get subtitle => _jakarta(
        12.5,
        FontWeight.w400,
        color: AppColors.textSecondary,
        height: 1.38,
      );

  static TextStyle get caption => _jakarta(
        11.5,
        FontWeight.w500,
        color: AppColors.textMuted,
        height: 1.3,
      );

  static TextStyle get pillLabel => _jakarta(
        12.5,
        FontWeight.w600,
        color: AppColors.textPrimary,
        height: 1.2,
      );

  static TextStyle get statusBadge => _jakarta(
        11.5,
        FontWeight.w700,
        color: AppColors.walletBadgeAccent,
        height: 1.15,
      );

  static TextStyle get buttonPrimary => _jakarta(
        14.5,
        FontWeight.w700,
        color: AppColors.surface,
        letterSpacing: -0.1,
        height: 1.2,
      );

  static TextStyle get buttonCompact => _jakarta(
        12.5,
        FontWeight.w700,
        color: AppColors.surface,
        height: 1.2,
      );

  static TextStyle get fieldLabel => _jakarta(
        13,
        FontWeight.w600,
        color: AppColors.textPrimary,
        height: 1.25,
      );

  static TextStyle onboardingTitle({double fontSize = 32}) => _jakarta(
        fontSize,
        FontWeight.w800,
        color: AppColors.textOnDark,
        letterSpacing: -0.7,
        height: 1.15,
      );

  static TextStyle onboardingSubtitle({double fontSize = 17}) => _jakarta(
        fontSize,
        FontWeight.w400,
        color: AppColors.onboardingSubtitleDark,
        height: 1.38,
      );

  static TextStyle onboardingCta({double fontSize = 16}) => _jakarta(
        fontSize,
        FontWeight.w700,
        color: AppColors.textOnDark,
        height: 1.2,
      );

  static TextStyle onboardingSkip({double fontSize = 14}) => _jakarta(
        fontSize,
        FontWeight.w600,
        color: AppColors.textPrimary,
        height: 1.2,
      );
}
