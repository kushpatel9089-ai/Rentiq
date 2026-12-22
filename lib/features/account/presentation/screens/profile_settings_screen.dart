import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/floating_bottom_nav.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../booking/presentation/providers/booking_provider.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../../domain/account_models.dart';
import '../providers/account_provider.dart';
import 'about_rentiq_screen.dart';

/// Redesigned Customer Profile / Account screen matching the royal blue rounded
/// header (`#1945E6`), grouped crisp white cards, Rentiq Wallet pill badge,
/// logged-out & logged-in layouts, live version/update card, and FloatingRentiqNav.
class ProfileSettingsScreen extends ConsumerWidget {
  const ProfileSettingsScreen({super.key});

  String _firstNameOf(String fullName) {
    final trimmed = fullName.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.split(RegExp(r'\s+')).first;
  }

  String _initialsOf(String fullName) {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'R';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  void _onNavTap(BuildContext context, int index) {
    if (index == 2) return;
    if (index == 0) {
      navigateCustomerTab(context, 0);
      return;
    }
    context.push(AppRoutes.categories);
  }

  Future<void> _openUpdateLink(BuildContext context, String apkUrl) async {
    final cleaned = apkUrl.trim();
    if (cleaned.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No update link is configured yet. Check back soon.'),
        ),
      );
      return;
    }
    final uri = Uri.tryParse(cleaned);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open the update link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final isLoggedIn = auth.isAuthenticated;
    final user = auth.currentUser;
    final avatarBytes = auth.avatarBytes;
    final kyc = ref.watch(kycProvider);
    final bookings = ref.watch(bookingsProvider).value ?? const [];
    final activeBookingsCount = bookings.where((b) => b.isActive).length;
    final runtimeCfg =
        ref.watch(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
    final bundleVersion = ref.watch(appPackageVersionProvider).value ?? '';
    final displayVersion =
        bundleVersion.isNotEmpty ? bundleVersion : runtimeCfg.appVersion;
    final hasUpdate = RuntimeAppConfig.isVersionNewer(
      runtimeCfg.latestVersion,
      displayVersion,
    );
    final isVerified = kyc.status == KycVerificationStatus.verified;
    final isPending = kyc.status == KycVerificationStatus.pending;
    final firstName = _firstNameOf(user.name);
    final formattedVersion = displayVersion.contains('+')
        ? '${displayVersion.split('+').first} (${displayVersion.split('+').last})'
        : displayVersion;

    return RootTabPopScope(
      isRootTab: true,
      child: Scaffold(
        backgroundColor: AppColors.pageBg,
        body: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: Stack(
              children: [
                Column(
                  children: [
                    // Solid royal blue header with rounded bottom corners
                    Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryBlue,
                        borderRadius: AppRadius.headerBottom,
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.screenH,
                            8,
                            AppSpacing.screenH,
                            22,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Profile',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.headlineLarge(
                                        color: AppColors.surface,
                                      ).copyWith(fontSize: 23),
                                    ),
                                  ),
                                  Semantics(
                                    button: true,
                                    label: 'My orders and cart',
                                    child: InkWell(
                                      borderRadius: AppRadius.brPill,
                                      onTap: () =>
                                          navigateCustomerTab(context, 1),
                                      child: SizedBox(
                                        width: AppSpacing.minTapTarget,
                                        height: AppSpacing.minTapTarget,
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            const Icon(
                                              Icons.shopping_cart_outlined,
                                              color: AppColors.surface,
                                              size: 24,
                                            ),
                                            if (activeBookingsCount > 0)
                                              Positioned(
                                                right: 6,
                                                top: 6,
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets
                                                          .symmetric(
                                                    horizontal: 4,
                                                    vertical: 1,
                                                  ),
                                                  decoration:
                                                      const BoxDecoration(
                                                    color: AppColors
                                                        .ordersAccentOrange,
                                                    borderRadius:
                                                        AppRadius.brPill,
                                                  ),
                                                  child: Text(
                                                    activeBookingsCount > 9
                                                        ? '9+'
                                                        : '$activeBookingsCount',
                                                    style:
                                                        AppTypography.caption(
                                                      color: AppColors.surface,
                                                    ).copyWith(
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  GestureDetector(
                                    onTap: isLoggedIn
                                        ? () => _pickProfilePhotoSheet(
                                              context,
                                              ref,
                                            )
                                        : null,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Container(
                                          width: 58,
                                          height: 58,
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: AppColors.surface,
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          alignment: Alignment.center,
                                          child: !isLoggedIn
                                              ? const Icon(
                                                  Icons.person_rounded,
                                                  size: 32,
                                                  color: AppColors.primaryBlue,
                                                )
                                              : avatarBytes != null
                                                  ? Image.memory(
                                                      Uint8List.fromList(
                                                        avatarBytes,
                                                      ),
                                                      width: 58,
                                                      height: 58,
                                                      fit: BoxFit.cover,
                                                      filterQuality:
                                                          FilterQuality.high,
                                                      errorBuilder: (_, _, _) =>
                                                          _InitialAvatar(
                                                        initials: _initialsOf(
                                                          user.name,
                                                        ),
                                                      ),
                                                    )
                                                  : (user.avatarPath != null &&
                                                          user.avatarPath!
                                                              .isNotEmpty)
                                                      ? HighQualityImage(
                                                          source:
                                                              user.avatarPath!,
                                                          width: 58,
                                                          height: 58,
                                                          fit: BoxFit.cover,
                                                        )
                                                      : _InitialAvatar(
                                                          initials: _initialsOf(
                                                            user.name,
                                                          ),
                                                        ),
                                        ),
                                        if (isLoggedIn)
                                          Positioned(
                                            right: -2,
                                            bottom: -2,
                                            child: Container(
                                              width: 22,
                                              height: 22,
                                              decoration: BoxDecoration(
                                                color: AppColors
                                                    .providerHeaderNavy,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: AppColors.primaryBlue,
                                                  width: 1.5,
                                                ),
                                              ),
                                              alignment: Alignment.center,
                                              child: const Icon(
                                                Icons.camera_alt_outlined,
                                                size: 11,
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isLoggedIn
                                              ? (firstName.isNotEmpty
                                                  ? 'Hi, $firstName'
                                                  : 'Hi there')
                                              : 'Hi there',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.headlineMedium(
                                            color: AppColors.surface,
                                          ).copyWith(fontSize: 20),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          isLoggedIn
                                              ? 'View and manage your account'
                                              : 'Log in to view and manage your account',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.bodySmall(
                                            color: AppColors.surface
                                                .withValues(alpha: 0.9),
                                          ).copyWith(fontSize: 13),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isLoggedIn) ...[
                                    const SizedBox(width: 8),
                                    Semantics(
                                      button: true,
                                      label: 'Notification settings',
                                      child: Material(
                                        color: AppColors.headerControlOverlay,
                                        shape: const CircleBorder(),
                                        child: InkWell(
                                          customBorder: const CircleBorder(),
                                          onTap: () => context.push(
                                            AppRoutes.notificationSettings,
                                          ),
                                          child: const SizedBox(
                                            width: AppSpacing.minTapTarget,
                                            height: AppSpacing.minTapTarget,
                                            child: Icon(
                                              Icons.settings_outlined,
                                              color: AppColors.surface,
                                              size: 22,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (!isLoggedIn) ...[
                                const SizedBox(height: 18),
                                SizedBox(
                                  width: double.infinity,
                                  height: 48,
                                  child: ElevatedButton(
                                    onPressed: () =>
                                        context.push(AppRoutes.login),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.surface,
                                      foregroundColor: AppColors.primaryBlue,
                                      elevation: 0,
                                      shape: const RoundedRectangleBorder(
                                        borderRadius: AppRadius.brPill,
                                      ),
                                    ),
                                    child: Text(
                                      'Log in or Sign up',
                                      style: AppTypography.button(
                                        color: AppColors.primaryBlue,
                                      ).copyWith(fontSize: 15),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Scrollable menu groups
                    Expanded(
                      child: RefreshIndicator(
                        color: AppColors.primaryBlue,
                        onRefresh: () async {
                          ref.invalidate(bookingsProvider);
                          ref.invalidate(runtimeAppConfigProvider);
                          ref.invalidate(appPackageVersionProvider);
                        },
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.screenH,
                            18,
                            AppSpacing.screenH,
                            AppSpacing.bottomNavClearance,
                          ),
                          children: [
                            if (isLoggedIn) ...[
                              _MenuCardGroup(
                                rows: [
                                  _ProfileMenuRow(
                                    icon: Icons.inventory_2_outlined,
                                    label: 'My Orders',
                                    onTap: () => context
                                        .push(AppRoutes.profileBookings),
                                  ),
                                  _ProfileMenuRow(
                                    icon: Icons.favorite_border_rounded,
                                    label: 'My Wishlist',
                                    onTap: () => context
                                        .push(AppRoutes.profileWishlist),
                                  ),
                                  _ProfileMenuRow(
                                    icon: Icons.location_on_outlined,
                                    label: 'Address Book',
                                    onTap: () => context
                                        .push(AppRoutes.manageAddresses),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              _MenuCardGroup(
                                rows: [
                                  _ProfileMenuRow(
                                    icon: Icons.person_outline_rounded,
                                    label: 'Profile Details',
                                    onTap: () =>
                                        context.push(AppRoutes.editProfile),
                                  ),
                                  _ProfileMenuRow(
                                    icon: Icons.verified_user_outlined,
                                    label: 'Verification',
                                    trailingWidget: isVerified || isPending
                                        ? _KycMiniBadge(
                                            label: isVerified
                                                ? 'Verified'
                                                : 'Pending',
                                            isVerified: isVerified,
                                          )
                                        : null,
                                    onTap: () => context
                                        .push(AppRoutes.kycVerification),
                                  ),
                                  _ProfileMenuRow(
                                    icon: Icons.help_outline_rounded,
                                    label: 'Help & Support',
                                    onTap: () =>
                                        context.push(AppRoutes.support),
                                  ),
                                  _ProfileMenuRow(
                                    icon: Icons.confirmation_number_outlined,
                                    label: 'My Tickets',
                                    onTap: () =>
                                        context.push(AppRoutes.support),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              _MenuCardGroup(
                                rows: [
                                  _ProfileMenuRow(
                                    icon: Icons.notifications_none_rounded,
                                    label: 'Notifications',
                                    onTap: () =>
                                        context.push(AppRoutes.notifications),
                                  ),
                                  _ProfileMenuRow(
                                    icon: Icons.description_outlined,
                                    label: 'Terms & Conditions',
                                    onTap: () => context.push('/legal/terms'),
                                  ),
                                  _ProfileMenuRow(
                                    icon: Icons.lock_outline_rounded,
                                    label: 'Privacy Policy',
                                    onTap: () =>
                                        context.push('/legal/privacy'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              _MenuCardGroup(
                                rows: [
                                  _ProfileMenuRow(
                                    icon: Icons.logout_rounded,
                                    label: 'Logout',
                                    color: AppColors.dangerRed,
                                    showChevron: false,
                                    onTap: () => _confirmLogout(context, ref),
                                  ),
                                  _ProfileMenuRow(
                                    icon: Icons.delete_forever_outlined,
                                    label: 'Delete Account',
                                    color: AppColors.dangerRed,
                                    showChevron: false,
                                    onTap: () => _confirmDeleteAccount(
                                      context,
                                      ref,
                                      activeBookingsCount: activeBookingsCount,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 20),
                            ] else ...[
                              // Logged-out short menu cards (1 row per rounded card matching reference)
                              _MenuCardGroup(
                                rows: [
                                  _ProfileMenuRow(
                                    icon: Icons.help_outline_rounded,
                                    label: 'Help & Support',
                                    onTap: () =>
                                        context.push(AppRoutes.support),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              _MenuCardGroup(
                                rows: [
                                  _ProfileMenuRow(
                                    icon: Icons.notifications_none_rounded,
                                    label: 'Notifications',
                                    onTap: () =>
                                        context.push(AppRoutes.notifications),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              _MenuCardGroup(
                                rows: [
                                  _ProfileMenuRow(
                                    icon: Icons.description_outlined,
                                    label: 'Terms & Conditions',
                                    onTap: () => context.push('/legal/terms'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              _MenuCardGroup(
                                rows: [
                                  _ProfileMenuRow(
                                    icon: Icons.lock_outline_rounded,
                                    label: 'Privacy Policy',
                                    onTap: () =>
                                        context.push('/legal/privacy'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 22),
                            ],

                            // Update ready card OR latest-version note
                            if (hasUpdate) ...[
                              _UpdateReadyCard(
                                onAction: () => _openUpdateLink(
                                  context,
                                  runtimeCfg.apkUrl,
                                ),
                              ),
                              const SizedBox(height: 14),
                            ] else ...[
                              Center(
                                child: Text(
                                  "You're on the latest version",
                                  style: AppTypography.bodySmall(
                                    color: AppColors.textMuted,
                                  ).copyWith(fontSize: 13),
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            Center(
                              child: InkWell(
                                borderRadius: AppRadius.brSm,
                                onTap: () => context.push(AppRoutes.about),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    '${AppStrings.appTitle} v$formattedVersion',
                                    style: AppTypography.caption(
                                      color: AppColors.textMuted,
                                    ).copyWith(fontSize: 12.5),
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

                // Floating bottom pill navigation bar (Account selected) + Search button
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: FloatingRentiqNav(
                    currentIndex: 2,
                    onTap: (index) => _onNavTap(context, index),
                    onSearchTap: () {
                      ref
                          .read(searchFilterProvider.notifier)
                          .applyCategoryRoute(null);
                      context.push(AppRoutes.search);
                    },
                    items: const [
                      FloatingNavItem(
                        label: 'Home',
                        icon: Icons.home_outlined,
                        activeIcon: Icons.home_rounded,
                      ),
                      FloatingNavItem(
                        label: 'Category',
                        icon: Icons.grid_view_outlined,
                        activeIcon: Icons.grid_view_rounded,
                      ),
                      FloatingNavItem(
                        label: 'Account',
                        icon: Icons.person_outline_rounded,
                        activeIcon: Icons.person_rounded,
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

  Future<void> _pickProfilePhotoSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.camera_alt_outlined,
                  color: AppColors.textPrimary,
                ),
                title: const Text('Take Photo (Camera)'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _captureAndCropAvatar(context, ref, ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.textPrimary,
                ),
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
          backgroundColor: AppColors.surface,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.brLg),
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
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.brLg),
        title: Text('Logout', style: AppTypography.sectionTitle()),
        content: Text(
          'Are you sure you want to log out?',
          style: AppTypography.body(color: AppColors.textSecondary),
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
              style: AppTypography.bodySmall(color: AppColors.dangerRed)
                  .copyWith(fontWeight: FontWeight.w700),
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

  Future<void> _confirmDeleteAccount(
    BuildContext context,
    WidgetRef ref, {
    required int activeBookingsCount,
  }) async {
    if (activeBookingsCount > 0) {
      await showDialog<void>(
        context: context,
        builder: (dCtx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.brLg),
          title: Text(
            'Cannot Delete Account',
            style: AppTypography.sectionTitle(),
          ),
          content: Text(
            'You currently have $activeBookingsCount active or pending order(s). Please complete or cancel them before deleting your account.',
            style: AppTypography.body(color: AppColors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final confirmCtrl = TextEditingController();
    var deleting = false;
    String? errorMsg;

    await showDialog<void>(
      context: context,
      barrierDismissible: !deleting,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDialogState) {
          final canDelete =
              confirmCtrl.text.trim().toUpperCase() == 'DELETE' && !deleting;
          return AlertDialog(
            backgroundColor: AppColors.surface,
            shape: const RoundedRectangleBorder(borderRadius: AppRadius.brLg),
            title: Text(
              'Delete Account',
              style: AppTypography.sectionTitle(color: AppColors.dangerRed),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'This permanently removes your profile, saved addresses, wishlist, and notification tokens. Past invoices are anonymized for legal records.\n\nType DELETE below to confirm.',
                    style: AppTypography.bodySmall(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: confirmCtrl,
                    enabled: !deleting,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      hintText: 'Type DELETE',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (_) => setDialogState(() => errorMsg = null),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: AppTypography.caption(color: AppColors.dangerRed),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: deleting ? null : () => Navigator.of(dCtx).pop(),
                child: Text(
                  'Cancel',
                  style: AppTypography.bodySmall(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.dangerRed,
                  foregroundColor: AppColors.surface,
                ),
                onPressed: !canDelete
                    ? null
                    : () async {
                        setDialogState(() {
                          deleting = true;
                          errorMsg = null;
                        });
                        try {
                          await ref
                              .read(apiClientProvider)
                              .delete('/users/me');
                          await ref.read(authProvider.notifier).logout();
                          if (dCtx.mounted) Navigator.of(dCtx).pop();
                          if (context.mounted) context.go(AppRoutes.login);
                        } catch (e) {
                          setDialogState(() {
                            deleting = false;
                            errorMsg = e.toString();
                          });
                        }
                      },
                child: Text(deleting ? 'Deleting...' : 'Delete'),
              ),
            ],
          );
        },
      ),
    );
    confirmCtrl.dispose();
  }
}

class _MenuCardGroup extends StatelessWidget {
  const _MenuCardGroup({required this.rows});

  final List<_ProfileMenuRow> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.brLg,
        boxShadow: AppShadows.cardSubtle,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            rows[i],
            if (i != rows.length - 1)
              const Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                endIndent: 16,
                color: AppColors.borderLight,
              ),
          ],
        ],
      ),
    );
  }
}

class _ProfileMenuRow extends StatelessWidget {
  const _ProfileMenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = AppColors.textPrimary,
    this.trailingWidget,
    this.showChevron = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  final Widget? trailingWidget;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 22, color: color),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cardTitle(color: color).copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (trailingWidget != null) ...[
                  const SizedBox(width: 8),
                  trailingWidget!,
                ],
                if (showChevron) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppColors.textMuted,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KycMiniBadge extends StatelessWidget {
  const _KycMiniBadge({
    required this.label,
    required this.isVerified,
  });

  final String label;
  final bool isVerified;

  @override
  Widget build(BuildContext context) {
    final bg = isVerified
        ? AppColors.walletBadgeFill
        : AppColors.lavenderPayable;
    final fg = isVerified
        ? AppColors.walletBadgeAccent
        : AppColors.primaryBlue;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.brPill,
      ),
      child: Text(
        label,
        style: AppTypography.caption(color: fg).copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _UpdateReadyCard extends StatelessWidget {
  const _UpdateReadyCard({required this.onAction});

  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.brLg,
        boxShadow: AppShadows.cardSubtle,
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(
              color: AppColors.primaryAction,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.refresh_rounded,
              size: 18,
              color: AppColors.surface,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Update ready',
                  style: AppTypography.cardTitle(
                    color: AppColors.textPrimary,
                  ).copyWith(fontSize: 14.5),
                ),
                const SizedBox(height: 2),
                Text(
                  'Install the latest update for new improvements.',
                  style: AppTypography.caption(color: AppColors.textMuted)
                      .copyWith(fontSize: 12, height: 1.3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primaryAction,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, AppSpacing.minTapTarget),
            ),
            child: Text(
              'Update now',
              style: AppTypography.button(color: AppColors.primaryAction)
                  .copyWith(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _InitialAvatar extends StatelessWidget {
  const _InitialAvatar({required this.initials});

  final String initials;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 58,
      height: 58,
      color: AppColors.surface,
      alignment: Alignment.center,
      child: Text(
        initials,
        style: AppTypography.headlineMedium(color: AppColors.primaryBlue)
            .copyWith(fontSize: 20, fontWeight: FontWeight.w800),
      ),
    );
  }
}
