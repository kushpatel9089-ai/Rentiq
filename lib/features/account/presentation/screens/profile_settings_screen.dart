import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_bottom_nav.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/settings_menu_group.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../booking/presentation/providers/booking_provider.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../../domain/account_models.dart';
import '../providers/account_provider.dart';

/// Screen 15: Customer Profile with dedicated screens for every menu item & Logout CTA.
class ProfileSettingsScreen extends ConsumerWidget {
  const ProfileSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final user = auth.currentUser;
    final avatarBytes = auth.avatarBytes;
    final wishlistCount = ref.watch(wishlistProvider).length;
    final kyc = ref.watch(kycProvider);
    final bookings = ref.watch(bookingsProvider).value ?? const [];
    final activeDeposit = bookings
        .where((b) => b.isActive)
        .fold<int>(0, (sum, b) => sum + b.securityDeposit);
    final isVerified = kyc.status == KycVerificationStatus.verified;

    return RootTabPopScope(
      isRootTab: true,
      child: Scaffold(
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
                  title: 'Profile & Settings',
                  onBack: () => navigateCustomerTab(context, 0),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      8,
                      AppSpacing.screenHorizontal,
                      16,
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () => _pickProfilePhotoSheet(context, ref),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    width: 72,
                                    height: 72,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppColors.surfaceTile,
                                      border: Border.all(
                                        color: AppColors.border,
                                        width: 1,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: avatarBytes != null
                                        ? Image.memory(
                                            Uint8List.fromList(avatarBytes),
                                            fit: BoxFit.cover,
                                            filterQuality: FilterQuality.high,
                                            errorBuilder: (_, _, _) =>
                                                _InitialAvatar(
                                              name: user.name,
                                            ),
                                          )
                                        : (user.avatarPath != null &&
                                                user.avatarPath!.isNotEmpty)
                                            ? HighQualityImage(
                                                source: user.avatarPath!,
                                                width: 72,
                                                height: 72,
                                                fit: BoxFit.cover,
                                              )
                                            : _InitialAvatar(name: user.name),
                                  ),
                                  Positioned(
                                    right: -2,
                                    bottom: 0,
                                    child: Container(
                                      width: 24,
                                      height: 24,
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
                                        size: 13,
                                        color: AppColors.textOnDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    user.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        AppTypography.headlineMedium().copyWith(
                                      fontSize: 19,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    user.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.bodySmall(
                                      color: AppColors.textSecondary,
                                    ).copyWith(fontSize: 12.5),
                                  ),
                                  const SizedBox(height: 7),
                                  StatusBadge(
                                    label: isVerified
                                        ? 'Verified Member'
                                        : 'KYC ${kyc.statusLabel}',
                                    tone: isVerified
                                        ? StatusBadgeTone.mint
                                        : StatusBadgeTone.lavender,
                                    showCheckIcon: isVerified,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _ProfileStatColumn(
                                  value: '${bookings.length}',
                                  label: 'Rentals',
                                ),
                              ),
                              const SizedBox(
                                height: 32,
                                child: VerticalDivider(
                                  color: AppColors.border,
                                  width: 1,
                                ),
                              ),
                              Expanded(
                                child: _ProfileStatColumn(
                                  value: '$wishlistCount',
                                  label: 'Wishlist',
                                ),
                              ),
                              const SizedBox(
                                height: 32,
                                child: VerticalDivider(
                                  color: AppColors.border,
                                  width: 1,
                                ),
                              ),
                              Expanded(
                                child: _ProfileStatColumn(
                                  value: CurrencyFormatter.format(activeDeposit),
                                  label: 'Deposit',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        SettingsMenuGroup(
                          items: [
                            SettingsMenuItem(
                              icon: Icons.person_outline_rounded,
                              label: 'Edit Profile',
                              onTap: () => context.push(AppRoutes.editProfile),
                            ),
                            SettingsMenuItem(
                              icon: Icons.location_on_outlined,
                              label: 'Manage Addresses',
                              onTap: () =>
                                  context.push(AppRoutes.manageAddresses),
                            ),
                            SettingsMenuItem(
                              icon: Icons.calendar_today_outlined,
                              label: 'My Bookings',
                              onTap: () =>
                                  context.push(AppRoutes.profileBookings),
                            ),
                            SettingsMenuItem(
                              icon: Icons.favorite_border_rounded,
                              label: 'Wishlist',
                              onTap: () =>
                                  context.push(AppRoutes.profileWishlist),
                            ),
                            SettingsMenuItem(
                              icon: Icons.credit_card_outlined,
                              label: 'Payment Methods',
                              onTap: () =>
                                  context.push(AppRoutes.paymentMethods),
                            ),
                            SettingsMenuItem(
                              icon: Icons.badge_outlined,
                              label: 'KYC Verification (${kyc.statusLabel})',
                              onTap: () =>
                                  context.push(AppRoutes.kycVerification),
                            ),
                            SettingsMenuItem(
                              icon: Icons.history_rounded,
                              label: 'Rental History',
                              onTap: () =>
                                  context.push(AppRoutes.rentalHistory),
                            ),
                            SettingsMenuItem(
                              icon: Icons.notifications_active_outlined,
                              label: 'Notification Settings',
                              onTap: () =>
                                  context.push(AppRoutes.notificationSettings),
                            ),
                            SettingsMenuItem(
                              icon: Icons.headset_mic_outlined,
                              label: 'Help & Support',
                              onTap: () => context.push(AppRoutes.support),
                            ),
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
                              icon: Icons.info_outline_rounded,
                              label: 'About Rentiq',
                              onTap: () => context.push(AppRoutes.about),
                            ),
                            SettingsMenuItem(
                              icon: Icons.settings_outlined,
                              label: 'Settings',
                              onTap: () => context.push(AppRoutes.settings),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: InkWell(
                            onTap: () => _confirmLogout(context, ref),
                            borderRadius: BorderRadius.circular(16),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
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
                                      style: AppTypography.cardTitle().copyWith(
                                        color: AppColors.danger,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 20,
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
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: AppBottomNav(
        currentIndex: 3,
        onTap: (index) => navigateCustomerTab(context, index),
      ),
      ),
    );
  }

  Future<void> _pickProfilePhotoSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.background,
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
                  _captureAndCropAvatar(context, ref, ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from Gallery'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _captureAndCropAvatar(context, ref, ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _captureAndCropAvatar(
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
      if (!context.mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dCtx) => AlertDialog(
          backgroundColor: AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text('Preview Photo', style: AppTypography.sectionTitle()),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipOval(
                child: SizedBox(
                  width: 180,
                  height: 180,
                  child: InteractiveViewer(
                    minScale: 1.0,
                    maxScale: 3.0,
                    child: Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.high,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Pinch or drag to inspect fit before saving',
                style: AppTypography.caption(color: AppColors.textSecondary),
              ),
            ],
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedPillButton(
                    label: 'Cancel',
                    height: 40,
                    onPressed: () => Navigator.of(dCtx).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryPillButton(
                    label: 'Use Photo',
                    height: 40,
                    onPressed: () => Navigator.of(dCtx).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      if (confirmed == true) {
        try {
          await ref
              .read(authProvider.notifier)
              .updateAvatarBytes(bytes, path: picked.path);
        } catch (e) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to upload avatar: $e')),
          );
        }
      }
    } on PlatformException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Permission denied for Camera/Photos. Please allow access in Settings.',
          ),
        ),
      );
    } on MissingPluginException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Photo picker is unavailable on this device.'),
        ),
      );
    }
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Log Out', style: AppTypography.sectionTitle()),
        content: Text(
          'Are you sure you want to log out?',
          style: AppTypography.body(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: Text(
              'Cancel',
              style: AppTypography.bodySmall(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: Text(
              'Logout',
              style: AppTypography.bodySmall(color: AppColors.danger)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(authProvider.notifier).logout();
    if (!context.mounted) return;
    context.go(AppRoutes.login);
  }
}

class _ProfileStatColumn extends StatelessWidget {
  const _ProfileStatColumn({
    required this.value,
    required this.label,
  });

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.headlineMedium().copyWith(fontSize: 18),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.caption(color: AppColors.textSecondary)
              .copyWith(fontSize: 11.5),
        ),
      ],
    );
  }
}

class _InitialAvatar extends StatelessWidget {
  const _InitialAvatar({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final initial = trimmed.isNotEmpty ? trimmed[0].toUpperCase() : 'R';
    return Container(
      width: 72,
      height: 72,
      color: AppColors.lavenderSoft,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: AppTypography.headlineLarge().copyWith(
          color: AppColors.primaryDark,
          fontSize: 26,
        ),
      ),
    );
  }
}
