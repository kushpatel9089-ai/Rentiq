import 'package:material_ui/material_ui.dart';
import '../constants/app_assets.dart';
import '../constants/app_spacing.dart';
import '../constants/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Displays the official Rentiq logo mark + wordmark and tagline on Auth/Splash headers.
class RentBrandLogo extends StatelessWidget {
  const RentBrandLogo({
    super.key,
    required this.tagline,
    this.darkBackground = false,
    this.circleSize = 54,
    this.titleSize = 30,
  });

  final String tagline;
  final bool darkBackground;
  final double circleSize;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final taglineColor =
        darkBackground ? AppColors.textMutedOnDark : AppColors.textSecondary;
    final logoDimension = circleSize + titleSize + 10;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (darkBackground)
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg + 2),
              border: Border.all(
                color: AppColors.textOnDark.withValues(alpha: 0.16),
                width: 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg + 1),
              child: Image.asset(
                AppAssets.rentiqLogo,
                width: logoDimension * 0.88,
                height: logoDimension * 0.88,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.high,
                semanticLabel: AppStrings.appTitle,
              ),
            ),
          )
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            child: Image.asset(
              AppAssets.rentiqLogo,
              width: logoDimension,
              height: logoDimension,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.high,
              semanticLabel: AppStrings.appTitle,
            ),
          ),
        const SizedBox(height: 8),
        Text(
          tagline,
          style: AppTypography.bodySmall(color: taglineColor).copyWith(
            fontSize: 12.5,
          ),
        ),
      ],
    );
  }
}
