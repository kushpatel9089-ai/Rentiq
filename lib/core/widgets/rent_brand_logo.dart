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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            ),
            child: Image.asset(
              AppAssets.rentiqLogo,
              height: logoDimension * 0.84,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              semanticLabel: AppStrings.appTitle,
            ),
          )
        else
          Image.asset(
            AppAssets.rentiqLogo,
            height: logoDimension,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            semanticLabel: AppStrings.appTitle,
          ),
        const SizedBox(height: 6),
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
