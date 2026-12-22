import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/app_update_service.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/settings_menu_group.dart';
import '../../../../routes.dart';
import '../../../auth/domain/auth_state.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Reads the live installed version and build number from the platform bundle.
final appPackageVersionProvider = FutureProvider<String>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    final ver = info.version.trim();
    final build = info.buildNumber.trim();
    if (ver.isNotEmpty) {
      return build.isNotEmpty ? '$ver+$build' : ver;
    }
  } catch (_) {
    // Headless test environments do not register package_info_plus channel.
  }
  return '';
});

/// Shared About Rentiq screen showing logo, live package version, description, & support/legal links.
class AboutRentiqScreen extends ConsumerWidget {
  const AboutRentiqScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(authProvider.select((s) => s.currentUser.role));
    final runtimeCfg =
        ref.watch(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
    final bundleVersion = ref.watch(appPackageVersionProvider).value ?? '';
    final version = bundleVersion.isNotEmpty
        ? bundleVersion
        : runtimeCfg.appVersion;
    final description = runtimeCfg.aboutDescription.trim().isNotEmpty
        ? runtimeCfg.aboutDescription.trim()
        : AppStrings.aboutDescription;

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
                  onBack: () => popOrGoRoleProfile(context, role),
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
                          color: AppColors.surface,
                          borderRadius: AppRadius.brLg,
                          border: Border.all(color: AppColors.borderLight),
                          boxShadow: AppShadows.cardSubtle,
                        ),
                        child: Column(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: const HighQualityImage(
                                source: AppAssets.rentiqLogo,
                                width: 68,
                                height: 68,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              AppStrings.appTitle,
                              style: AppTypography.headlineMedium(),
                            ),
                            if (version.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Version $version',
                                style: AppTypography.bodySmall(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Text(
                              description,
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
                            icon: Icons.system_update_rounded,
                            label: ref.watch(appUpdateInfoProvider).hasUpdate
                                ? 'Update Available (v${ref.watch(appUpdateInfoProvider).latestVersion})'
                                : 'Check for Updates',
                            onTap: () {
                              final info = ref.read(appUpdateInfoProvider);
                              if (info.hasUpdate) {
                                launchAppUpdateUrl(context, info.downloadUrl);
                              } else {
                                runManualUpdateCheck(context, ref);
                              }
                            },
                          ),
                          SettingsMenuItem(
                            icon: Icons.headset_mic_outlined,
                            label: 'Help & Support',
                            onTap: () => context.push(AppRoutes.aboutSupport),
                          ),
                          SettingsMenuItem(
                            icon: Icons.description_outlined,
                            label: 'Terms & Conditions',
                            onTap: () => context.push(AppRoutes.aboutTerms),
                          ),
                          SettingsMenuItem(
                            icon: Icons.privacy_tip_outlined,
                            label: 'Privacy Policy',
                            onTap: () => context.push(AppRoutes.aboutPrivacy),
                          ),
                          if (role == UserRole.provider)
                            SettingsMenuItem(
                              icon: Icons.policy_outlined,
                              label: 'Rental Terms & Policies',
                              onTap: () =>
                                  context.push(AppRoutes.aboutRentalTerms),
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
