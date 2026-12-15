import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';
import 'app_text_styles.dart';

/// Application-wide Material theme configured with Provider design tokens.
abstract final class AppTheme {
  static ThemeData get light {
    return ThemeData(
      useMaterial3: false,
      fontFamily: AppTextStyles.fontFamily,
      scaffoldBackgroundColor: AppColors.background,
      canvasColor: AppColors.background,
      cardColor: AppColors.surface,
      dividerColor: AppColors.border,
      primaryColor: AppColors.primaryDark,
      colorScheme: const ColorScheme.light(
        primary: AppColors.primaryDark,
        onPrimary: AppColors.surface,
        secondary: AppColors.mintDeep,
        onSecondary: AppColors.surface,
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
        error: AppColors.danger,
        onError: AppColors.surface,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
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
      highlightColor: AppColors.surfaceMuted.withValues(alpha: 0.4),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.primaryDark,
        contentTextStyle: AppTextStyles.bodyRegular.copyWith(
          color: AppColors.textOnDark,
          fontSize: 13,
        ),
        actionTextColor: AppColors.tealAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}
