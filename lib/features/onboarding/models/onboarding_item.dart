import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_colors.dart';

/// Immutable slide model for the 3-step Rentiq onboarding showcase.
class OnboardingItem {
  const OnboardingItem({
    required this.title,
    required this.subtitle,
    required this.imageAsset,
    required this.backgroundColor,
    required this.dotColor,
    this.hollowOrbitDots = true,
  });

  final String title;
  final String subtitle;
  final String imageAsset;
  final Color backgroundColor;
  final Color dotColor;
  final bool hollowOrbitDots;

  static const List<OnboardingItem> pages = [
    OnboardingItem(
      title: 'Rent Premium Products',
      subtitle: 'From luxury gadgets to high-end gear, rent what you love.',
      imageAsset: AppAssets.onboardingHeadphones,
      backgroundColor: AppColors.onboardingLavender,
      dotColor: AppColors.onboardingLavender,
      hollowOrbitDots: true,
    ),
    OnboardingItem(
      title: 'Flexible Rental Plans',
      subtitle: 'Choose daily, weekly, or monthly durations with instant savings.',
      imageAsset: AppAssets.onboardingMacbook,
      backgroundColor: AppColors.onboardingMint,
      dotColor: AppColors.mintBorder,
      hollowOrbitDots: false,
    ),
    OnboardingItem(
      title: 'Safe Doorstep Delivery',
      subtitle:
          'Track every order live and get your deposit refunded within 24-48 hours.',
      imageAsset: AppAssets.onboardingCamera,
      backgroundColor: AppColors.onboardingLavender,
      dotColor: AppColors.onboardingLavender,
      hollowOrbitDots: true,
    ),
  ];
}
