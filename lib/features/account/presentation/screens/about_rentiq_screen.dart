import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/settings_menu_group.dart';
import '../../../../routes.dart';

/// Shared About Rentiq screen showing logo, dynamic app version, legal shortcuts, and helpline.
class AboutRentiqScreen extends ConsumerWidget {
  const AboutRentiqScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final runtimeCfg =
        ref.watch(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
    final version = runtimeCfg.appVersion.isNotEmpty
        ? runtimeCfg.appVersion
        : AppConstants.appVersion;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: Column(
              children: [
                AppHeaderBar(
                  title: 'About ${AppStrings.appTitle}',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.profile);
                    }
                  },
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      12,
                      AppSpacing.screenHorizontal,
                      24,
                    ),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          children: [
                            const HighQualityImage(
                              source: AppAssets.rentiqLogo,
                              height: 68,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              AppStrings.appTitle,
                              style: AppTypography.headlineMedium(),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Version $version',
                              style: AppTypography.bodySmall(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Rent luxury cameras, electronics, consoles, furniture, and vehicles for a day, a week, or a month with refundable security deposits.',
                              textAlign: TextAlign.center,
                              style: AppTypography.body(
                                color: AppColors.textSecondary,
                              ).copyWith(fontSize: 13.5),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      SettingsMenuGroup(
                        items: [
                          SettingsMenuItem(
                            icon: Icons.description_outlined,
                            label: 'Terms & Conditions',
                            onTap: () => context.push('/legal/terms'),
                          ),
                          SettingsMenuItem(
                            icon: Icons.privacy_tip_outlined,
                            label: 'Privacy Policy',
                            onTap: () => context.push('/legal/privacy'),
                          ),
                          SettingsMenuItem(
                            icon: Icons.headset_mic_outlined,
                            label: 'Help & Support',
                            onTap: () => context.push(AppRoutes.support),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
