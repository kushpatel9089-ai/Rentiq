import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'app_colors.dart';
import 'app_radius.dart';
import 'app_text_styles.dart';

/// Application-wide Material light theme using sampled royal-blue & clean-card tokens.
abstract final class AppTheme {
  static ThemeData get light {
    return ThemeData(
      useMaterial3: false,
      fontFamily: AppTextStyles.fontFamily,
      scaffoldBackgroundColor: AppColors.pageBg,
      canvasColor: AppColors.pageBg,
      cardColor: AppColors.surface,
      dividerColor: AppColors.borderLight,
      primaryColor: AppColors.primaryBlue,
      colorScheme: const ColorScheme.light(
        primary: AppColors.primaryBlue,
        onPrimary: AppColors.surface,
        secondary: AppColors.walletBadgeAccent,
        onSecondary: AppColors.surface,
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
        error: AppColors.dangerRed,
        onError: AppColors.surface,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.transparent,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.brLg),
      ),
      textTheme: TextTheme(
        headlineMedium: AppTextStyles.heroAmount,
        titleLarge: AppTextStyles.screenTitle,
        titleMedium: AppTextStyles.sectionTitle,
        bodyLarge: AppTextStyles.bodyRegular,
        bodyMedium: AppTextStyles.subtitle,
        labelLarge: AppTextStyles.buttonPrimary,
        labelSmall: AppTextStyles.caption,
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: AppColors.primaryBlue.withValues(alpha: 0.06),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.brXl),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.promiseNavyEnd,
        contentTextStyle: AppTextStyles.bodyRegular.copyWith(
          color: AppColors.textOnDark,
          fontSize: 13,
        ),
        actionTextColor: AppColors.highlightPurpleSoft,
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.brMd,
        ),
      ),
    );
  }
}
