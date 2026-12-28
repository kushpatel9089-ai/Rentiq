import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/maintenance_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/rent_brand_logo.dart';

/// Full-screen lock shown to both Customer and Provider users while Maintenance Mode is ON.
/// Blocks back navigation, drawers, bottom nav bars, and deep-link screens.
class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({
    super.key,
    required this.state,
    required this.onRetry,
  });

  final MaintenanceState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: AppColors.transparent,
      ),
      child: PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenHorizontal,
                  vertical: 28,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: Responsive.clampWidth(context).clamp(0, 440.0),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const RentBrandLogo(
                        tagline: AppStrings.splashTagline,
                        circleSize: 48,
                        titleSize: 26,
                      ),
                      const SizedBox(height: 28),
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: AppColors.lavenderTint,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.primaryBlue.withValues(alpha: 0.16),
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.construction_rounded,
                          size: 46,
                          color: AppColors.primaryBlue,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Under Maintenance',
                        textAlign: TextAlign.center,
                        style: AppTypography.headlineMedium().copyWith(
                          fontSize: 26,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        state.message,
                        textAlign: TextAlign.center,
                        style: AppTypography.body(
                          color: AppColors.textSecondary,
                        ).copyWith(
                          height: 1.5,
                        ),
                      ),
                      if (state.feedbackMessage != null &&
                          state.feedbackMessage!.trim().isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: state.offlineError
                                ? AppColors.dangerSoft
                                : AppColors.accentOrangeTint,
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusMd,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                state.offlineError
                                    ? Icons.wifi_off_rounded
                                    : Icons.schedule_rounded,
                                size: 16,
                                color: state.offlineError
                                    ? AppColors.dangerRed
                                    : AppColors.accentOrange,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  state.feedbackMessage!,
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodySmall(
                                    color: state.offlineError
                                        ? AppColors.dangerRed
                                        : AppColors.accentOrange,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 28),
                      PrimaryPillButton(
                        label: state.isChecking ? 'Checking...' : 'Retry',
                        isLoading: state.isChecking,
                        onPressed: state.isChecking ? null : onRetry,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
