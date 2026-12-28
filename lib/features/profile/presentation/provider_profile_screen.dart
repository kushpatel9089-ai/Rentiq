import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/provider_bottom_nav.dart';
import '../../../core/widgets/provider_pills.dart';
import '../../../core/widgets/provider_product_thumb.dart';
import '../../../routes/app_router.dart';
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
      backgroundColor: AppColors.pageBg,
      body: Column(
        children: [
          // Signature Provider Navy rounded header matching renter Profile hierarchy
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: AppColors.providerHeaderNavy,
              borderRadius: AppRadius.headerBottom,
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 16, 22),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Semantics(
                          button: true,
                          label: 'Back',
                          child: InkWell(
                            borderRadius: AppRadius.brPill,
                            onTap: () => navigateProviderTab(
                              context,
                              AppRoutes.providerDashboard,
                            ),
                            child: const SizedBox(
                              width: AppSpacing.minTapTarget,
                              height: AppSpacing.minTapTarget,
                              child: Icon(
                                Icons.chevron_left_rounded,
                                color: AppColors.surface,
                                size: 28,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Provider Profile',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.screenTitle.copyWith(
                              color: AppColors.surface,
                              fontSize: 19,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.minTapTarget),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          GestureDetector(
                            onTap: () => _pickAvatarSourceSheet(context, ref),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                const ProviderBrandAvatar(size: 62),
                                Positioned(
                                  right: -2,
                                  bottom: -2,
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryBlue,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppColors.providerHeaderNavy,
                                        width: 1.5,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.camera_alt_outlined,
                                      size: 12,
                                      color: AppColors.surface,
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
                                    color: AppColors.surface,
                                    fontSize: 18,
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
                                  style: AppTextStyles.subtitle.copyWith(
                                    color: AppColors.surface
                                        .withValues(alpha: 0.9),
                                  ),
                                ),
                                Text(
                                  activeEmail,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption.copyWith(
                                    color: AppColors.surface
                                        .withValues(alpha: 0.78),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                ProviderStatusPill(
                                  label: profile.kycBadge,
                                  leadingIcon: profile.isKycApproved
                                      ? Icons.verified_rounded
                                      : (profile.isKycRejected
                                          ? Icons.error_outline_rounded
                                          : (profile.isKycPending
                                              ? Icons.schedule_rounded
                                              : Icons.upload_file_outlined)),
                                  backgroundColor: profile.isKycApproved
                                      ? AppColors.walletBadgeFill
                                      : (profile.isKycRejected
                                          ? AppColors.dangerSoft
                                          : (profile.isKycPending
                                              ? AppColors.accentOrangeTint
                                              : AppColors.surfaceTile)),
                                  textColor: profile.isKycApproved
                                      ? AppColors.walletBadgeAccent
                                      : (profile.isKycRejected
                                          ? AppColors.dangerRed
                                          : (profile.isKycPending
                                              ? AppColors.accentOrange
                                              : AppColors.textSecondary)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: AppSpacing.screenPadding.copyWith(top: 16, bottom: 20),
              children: [
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppRadius.brLg,
                      border: Border.all(
                        color: AppColors.borderLight,
                        width: 1,
                      ),
                      boxShadow: AppShadows.cardSubtle,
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
                            color: AppColors.borderLight,
                          ),
                          Expanded(
                            child: _StatCell(
                              value: '$ordersCount',
                              label: 'Orders',
                            ),
                          ),
                          const VerticalDivider(
                            width: 1,
                            color: AppColors.borderLight,
                          ),
                          Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        profile.rating.toStringAsFixed(1),
                                        style:
                                            AppTextStyles.screenTitle.copyWith(
                                          fontVariations: const [
                                            FontVariation('wght', 700),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 3),
                                      const Icon(
                                        Icons.star_rounded,
                                        size: 18,
                                        color: AppColors.starGold,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (profile.isKycRejected) ...[
                    Material(
                      color: AppColors.dangerSoft,
                      borderRadius: AppRadius.brLg,
                      child: InkWell(
                        borderRadius: AppRadius.brLg,
                        onTap: () =>
                            context.push(AppRoutes.providerBusinessDetails),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            borderRadius: AppRadius.brLg,
                            border: Border.all(
                              color: AppColors.dangerRed.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: AppColors.dangerRed,
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'KYC Rejected — Action Required',
                                      style: AppTextStyles.cardTitle.copyWith(
                                        color: AppColors.dangerRed,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      profile.kycRejectedReason.trim().isNotEmpty
                                          ? 'Reason: ${profile.kycRejectedReason.trim()}'
                                          : 'Please review your GSTIN and bank details and resubmit.',
                                      style: AppTextStyles.caption.copyWith(
                                        color: AppColors.dangerRed,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Tap to update & resubmit →',
                                      style: AppTextStyles.caption.copyWith(
                                        color: AppColors.dangerRed,
                                        fontVariations: const [
                                          FontVariation('wght', 700),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppRadius.brLg,
                      border: Border.all(
                        color: AppColors.borderLight,
                        width: 1,
                      ),
                      boxShadow: AppShadows.cardSubtle,
                    ),
                    clipBehavior: Clip.antiAlias,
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
                          icon: Icons.star_outline_rounded,
                          label: 'Renter Reviews',
                          onTap: () => context.push(AppRoutes.providerReviews),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MenuRow(
                          icon: Icons.chat_bubble_outline_rounded,
                          label: 'Renter Messages',
                          onTap: () => context.go(AppRoutes.providerMessages),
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
                          icon: Icons.info_outline_rounded,
                          label: 'About Rentiq',
                          onTap: () => context.push(AppRoutes.about),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppUpdateCard(
                    info: ref.watch(appUpdateInfoProvider),
                    onUpdateTap: () => launchAppUpdateUrl(
                      context,
                      ref.read(appUpdateInfoProvider).downloadUrl,
                    ),
                    onCheckTap: () => runManualUpdateCheck(context, ref),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppRadius.brLg,
                      border: Border.all(
                        color: AppColors.borderLight,
                        width: 1,
                      ),
                      boxShadow: AppShadows.cardSubtle,
                    ),
                    child: InkWell(
                      onTap: () => _confirmLogout(context, ref),
                      borderRadius: AppRadius.brLg,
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: AppTextStyles.screenTitle.copyWith(
                fontVariations: const [FontVariation('wght', 700)],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption,
          ),
        ],
      ),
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
