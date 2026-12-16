import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'app_colors.dart';

/// Typography tokens using bundled `Inter` variable font matching the mockups.
abstract final class AppTextStyles {
  static const String fontFamily = 'Inter';

  static TextStyle _inter(
    double size,
    int weight, {
    Color color = AppColors.textPrimary,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      fontVariations: [FontVariation('wght', weight.toDouble())],
    );
  }

  static TextStyle get heroAmount =>
      _inter(30, 700, color: AppColors.surface, letterSpacing: -0.7, height: 1.15);

  static TextStyle get revenueHeadline =>
      _inter(26, 700, color: AppColors.textPrimary, letterSpacing: -0.6, height: 1.15);

  static TextStyle get metricValue =>
      _inter(23, 700, color: AppColors.textPrimary, letterSpacing: -0.4, height: 1.15);

  static TextStyle get screenTitle =>
      _inter(18, 600, color: AppColors.textPrimary, letterSpacing: -0.3, height: 1.2);

  static TextStyle get sectionTitle =>
      _inter(16, 600, color: AppColors.textPrimary, letterSpacing: -0.2, height: 1.25);

  static TextStyle get cardTitle =>
      _inter(15, 600, color: AppColors.textPrimary, letterSpacing: -0.15, height: 1.28);

  static TextStyle get bodyMedium =>
      _inter(13.5, 500, color: AppColors.textPrimary, height: 1.35);

  static TextStyle get bodyRegular =>
      _inter(13.5, 400, color: AppColors.textPrimary, height: 1.4);

  static TextStyle get subtitle =>
      _inter(12.5, 400, color: AppColors.textSecondary, height: 1.35);

  static TextStyle get caption =>
      _inter(11.5, 400, color: AppColors.textMuted, height: 1.3);

  static TextStyle get pillLabel =>
      _inter(12.5, 500, color: AppColors.textPrimary, height: 1.2);

  static TextStyle get statusBadge =>
      _inter(11, 600, color: AppColors.mintDeep, height: 1.15);

  static TextStyle get buttonPrimary =>
      _inter(14.5, 600, color: AppColors.surface, letterSpacing: -0.1, height: 1.2);

  static TextStyle get buttonCompact =>
      _inter(12.5, 600, color: AppColors.surface, height: 1.2);

  static TextStyle get fieldLabel =>
      _inter(13, 600, color: AppColors.textPrimary, height: 1.25);

  // Onboarding typography built directly on Google Fonts Inter.
  static TextStyle onboardingTitle({double fontSize = 32}) => GoogleFonts.inter(
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        color: AppColors.textOnDark,
        letterSpacing: -0.6,
        height: 1.15,
      );

  static TextStyle onboardingSubtitle({double fontSize = 18}) =>
      GoogleFonts.inter(
        fontSize: fontSize,
        fontWeight: FontWeight.w400,
        color: AppColors.onboardingSubtitleDark,
        height: 1.38,
      );

  static TextStyle onboardingCta({double fontSize = 16}) => GoogleFonts.inter(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        color: AppColors.textOnDark,
        height: 1.2,
      );

  static TextStyle onboardingSkip({double fontSize = 14}) => GoogleFonts.inter(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
        height: 1.2,
      );
}
