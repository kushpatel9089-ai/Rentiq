import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/provider_bottom_nav.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_pills.dart';
import '../../../core/widgets/provider_product_thumb.dart';
import '../../../core/widgets/provider_switch.dart';
import '../../../routes/app_router.dart';
import '../../auth/domain/auth_state.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../listings/providers/listings_provider.dart';
import '../../orders/providers/orders_provider.dart';
import '../providers/profile_provider.dart';

/// 12 Provider Profile & KYC: Camera/Gallery avatar, dedicated screens for every menu item & Logout.
class ProviderProfileScreen extends ConsumerWidget {
  const ProviderProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final auth = ref.watch(authProvider);
    final listingsCount = ref.watch(listingsProvider).items.length;
    final ordersCount = ref.watch(ordersProvider).orders.length;

    final activeEmail = auth.isAuthenticated && auth.currentUser.email.isNotEmpty
        ? auth.currentUser.email
        : profile.email;
    final activeOwner = auth.isAuthenticated && auth.currentUser.name.isNotEmpty
        ? auth.currentUser.name
        : profile.ownerName;
    final activeBusiness =
        (auth.isAuthenticated && (auth.currentUser.companyName ?? '').isNotEmpty)
            ? auth.currentUser.companyName!
            : profile.businessName;

    return RootTabPopScope(
      isRootTab: true,
      child: Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Provider Profile',
              onBack: () =>
                  navigateProviderTab(context, AppRoutes.providerDashboard),
            ),
            Expanded(
              child: ListView(
                padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 16),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: () => _pickAvatarSourceSheet(context, ref),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            const ProviderBrandAvatar(size: 64),
                            Positioned(
                              right: -2,
                              bottom: 0,
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: AppColors.primaryDark,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.background,
                                    width: 1.5,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.camera_alt_outlined,
                                  size: 12,
                                  color: AppColors.textOnDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              activeBusiness,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.screenTitle.copyWith(
                                fontSize: 17,
                                fontVariations: const [
                                  FontVariation('wght', 700),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              activeOwner,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.subtitle,
                            ),
                            Text(
                              activeEmail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption,
                            ),
                            const SizedBox(height: 6),
                            ProviderStatusPill(
                              label: profile.kycBadge,
                              leadingIcon: Icons.check_circle_outline,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusLg),
                      border: Border.all(color: AppColors.border, width: 1),
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        children: [
                          Expanded(
                            child: _StatCell(
                              value: '$listingsCount',
                              label: 'Listings',
                            ),
                          ),
                          const VerticalDivider(
                            width: 1,
                            color: AppColors.border,
                          ),
                          Expanded(
                            child: _StatCell(
                              value: '$ordersCount',
                              label: 'Orders',
                            ),
                          ),
                          const VerticalDivider(
                            width: 1,
                            color: AppColors.border,
                          ),
                          Expanded(
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    profile.rating.toStringAsFixed(1),
                                    style: AppTextStyles.screenTitle.copyWith(
                                      fontVariations: const [
                                        FontVariation('wght', 700),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  const Icon(
                                    Icons.star,
                                    size: 17,
                                    color: AppColors.textPrimary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusLg),
                      border: Border.all(color: AppColors.border, width: 1),
                    ),
                    child: Column(
                      children: [
                        _MenuRow(
                          icon: Icons.work_outline,
                          label: 'Business Details & GSTIN',
                          onTap: () =>
                              context.push(AppRoutes.providerBusinessDetails),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MenuRow(
                          icon: Icons.account_balance_outlined,
                          label: 'Bank & Payout Accounts',
                          onTap: () =>
                              context.push(AppRoutes.providerBankAccount),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MenuRow(
                          icon: Icons.inventory_2_outlined,
                          label: 'My Listings',
                          onTap: () =>
                              context.push(AppRoutes.providerProfileListings),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MenuRow(
                          icon: Icons.account_balance_wallet_outlined,
                          label: 'Earnings & Wallet',
                          onTap: () =>
                              context.push(AppRoutes.providerProfileEarnings),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MenuRow(
                          icon: Icons.settings_outlined,
                          label: 'Settings',
                          onTap: () => context.push(AppRoutes.settings),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MenuRow(
                          icon: Icons.star_outline_rounded,
                          label: 'Renter Reviews',
                          onTap: () => context.push(AppRoutes.providerReviews),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MenuRow(
                          icon: Icons.location_on_outlined,
                          label: 'Pickup & Delivery Zones',
                          onTap: () => context.push(AppRoutes.providerZones),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MenuRow(
                          icon: Icons.notifications_active_outlined,
                          label: 'Notification Settings',
                          onTap: () =>
                              context.push(AppRoutes.notificationSettings),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MenuRow(
                          icon: Icons.description_outlined,
                          label: 'Rental Terms & Policies',
                          onTap: () => context.push('/legal/rentalTerms'),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 4,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.groups_outlined,
                                size: 20,
                                color: AppColors.textPrimary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Switch to User Mode',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodyMedium,
                                ),
                              ),
                              ProviderSwitch(
                                value: profile.userModeSwitch,
                                onChanged: (next) async {
                                  ref
                                      .read(profileProvider.notifier)
                                      .setUserModeSwitch(next);
                                  if (next) {
                                    await ref
                                        .read(authProvider.notifier)
                                        .switchRole(UserRole.user);
                                    if (!context.mounted) return;
                                    ref
                                        .read(profileProvider.notifier)
                                        .setUserModeSwitch(false);
                                    context.go(AppRoutes.home);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MenuRow(
                          icon: Icons.help_outline,
                          label: 'Help & Support',
                          onTap: () => context.push(AppRoutes.support),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MenuRow(
                          icon: Icons.info_outline_rounded,
                          label: 'About Rentiq',
                          onTap: () => context.push(AppRoutes.about),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusLg),
                      border: Border.all(color: AppColors.border, width: 1),
                    ),
                    child: InkWell(
                      onTap: () => _confirmLogout(context, ref),
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusLg),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.logout_rounded,
                              size: 20,
                              color: AppColors.danger,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Log Out',
                                style: AppTextStyles.bodyMedium.copyWith(
                                  color: AppColors.danger,
                                  fontVariations: const [
                                    FontVariation('wght', 600),
                                  ],
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              size: 19,
                              color: AppColors.danger,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ProviderBottomNav(
        variant: ProviderNavVariant.walletTabs,
        activeIndex: 3,
        onSelectRoute: (route) => navigateProviderTab(context, route),
      ),
      ),
    );
  }

  Future<void> _pickAvatarSourceSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take Photo (Camera)'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _captureAvatar(context, ref, ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from Gallery'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _captureAvatar(context, ref, ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _captureAvatar(
    BuildContext context,
    WidgetRef ref,
    ImageSource source,
  ) async {
    final picker = ImagePicker();
    try {
      final picked = await picker.pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 1024,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      await ref.read(profileProvider.notifier).updateAvatar(bytes);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Provider avatar updated.')),
      );
    } on PlatformException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Camera/Gallery permission denied. Allow access in Settings.',
          ),
        ),
      );
    } on MissingPluginException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Photo picker unavailable here.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to upload avatar: $e')),
      );
    }
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        ),
        title: Text('Log Out', style: AppTextStyles.screenTitle),
        content: Text(
          'Are you sure you want to log out?',
          style: AppTextStyles.bodyRegular,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancel',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Logout',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.danger,
                fontVariations: const [FontVariation('wght', 600)],
              ),
            ),
          ),
        ],
      ),
    );

    if (shouldLogout != true) return;
    await ref.read(authProvider.notifier).logout();
    if (!context.mounted) return;
    context.go(AppRoutes.login);
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          value,
          style: AppTextStyles.screenTitle.copyWith(
            fontVariations: const [FontVariation('wght', 700)],
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: AppTextStyles.caption),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.textPrimary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyMedium,
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 19,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
