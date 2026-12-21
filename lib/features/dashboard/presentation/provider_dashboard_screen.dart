import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/provider_bottom_nav.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_pills.dart';
import '../../../core/widgets/provider_product_thumb.dart';
import '../../../routes/app_router.dart';
import '../../earnings/providers/earnings_provider.dart';
import '../../listings/providers/listings_provider.dart';
import '../../notifications/providers/provider_notifications_provider.dart';
import '../../orders/models/provider_order.dart';
import '../../orders/providers/orders_provider.dart';
import '../../profile/providers/profile_provider.dart';

/// 01 Provider Dashboard: Earnings summary, quick metrics, and recent request.
class ProviderDashboardScreen extends ConsumerWidget {
  const ProviderDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final earnings = ref.watch(earningsProvider);
    final ordersState = ref.watch(ordersProvider);
    final listingsCount = ref.watch(listingsProvider).items.length;
    final unreadNotifications = (ref.watch(providerNotificationsProvider).value ?? const [])
        .where((n) => !n.isRead)
        .length;
    final recentRequest = ordersState.requests
        .where((r) => r.status == RentalRequestStatus.pending)
        .firstOrNull;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.pageBg,
        body: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Signature Provider Navy rounded header wrapping top bar & earnings hero
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: AppColors.providerHeaderNavy,
                  borderRadius: AppRadius.headerBottom,
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: AppSpacing.screenPadding
                        .copyWith(top: 10, bottom: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DashboardTopBar(
                          businessName: profile.businessName.isNotEmpty
                              ? profile.businessName
                              : 'Rentiq Provider',
                          kycBadge: profile.kycBadge,
                          unreadCount: unreadNotifications,
                          onProfileTap: () => navigateProviderTab(
                            context,
                            AppRoutes.providerProfile,
                          ),
                          onBellTap: () =>
                              context.push(AppRoutes.providerNotifications),
                        ),
                        const SizedBox(height: 16),
                        _TotalEarningsHeroCard(
                          amount: earnings.totalEarnings,
                          onWithdrawTap: () =>
                              context.push(AppRoutes.providerWithdraw),
                          onAnalyticsTap: () =>
                              context.push(AppRoutes.providerAnalytics),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: AppSpacing.screenPadding.copyWith(top: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
              _MetricsGrid(
                activeRentals: ordersState.activeOrderCount,
                pendingRequests: ordersState.pendingRequestCount,
                totalListings: listingsCount,
                rating: profile.rating,
                onActiveTap: () =>
                    navigateProviderTab(context, AppRoutes.providerOrders),
                onPendingTap: () => context.push(AppRoutes.providerRequests),
                onListingsTap: () =>
                    navigateProviderTab(context, AppRoutes.providerListings),
                onRatingTap: () => context.push(AppRoutes.providerReviews),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recent Request',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.sectionTitle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    label: 'View All Requests',
                    child: InkWell(
                      onTap: () => context.push(AppRoutes.providerRequests),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 14,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('View All', style: AppTextStyles.subtitle),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.arrow_forward,
                              size: 14,
                              color: AppColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (recentRequest != null)
                _RecentRequestCard(
                  request: recentRequest,
                  onAccept: () async {
                    try {
                      await ref
                          .read(ordersProvider.notifier)
                          .updateRequestStatus(
                            recentRequest.id,
                            RentalRequestStatus.approved,
                          );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Approved request from ${recentRequest.renterName}',
                          ),
                        ),
                      );
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(e.toString())),
                      );
                    }
                  },
                  onDecline: () async {
                    try {
                      await ref
                          .read(ordersProvider.notifier)
                          .updateRequestStatus(
                            recentRequest.id,
                            RentalRequestStatus.declined,
                          );
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(e.toString())),
                      );
                    }
                  },
                  onTap: () => context.push(AppRoutes.providerRequests),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.brLg,
                    border: Border.all(color: AppColors.borderLight),
                    boxShadow: AppShadows.cardSubtle,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        color: AppColors.mintDeep,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'All incoming rental requests reviewed.',
                          style: AppTextStyles.bodyRegular,
                        ),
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
      bottomNavigationBar: ProviderBottomNav(
        variant: ProviderNavVariant.dashboardTabs,
        activeIndex: 0,
        onSelectRoute: (route) => navigateProviderTab(context, route),
      ),
      ),
    );
  }
}

class _DashboardTopBar extends StatelessWidget {
  const _DashboardTopBar({
    required this.businessName,
    required this.kycBadge,
    required this.unreadCount,
    required this.onProfileTap,
    required this.onBellTap,
  });

  final String businessName;
  final String kycBadge;
  final int unreadCount;
  final VoidCallback onProfileTap;
  final VoidCallback onBellTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(
          onTap: onProfileTap,
          child: const ProviderBrandAvatar(size: 42),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                businessName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.sectionTitle
                    .copyWith(color: AppColors.surface),
              ),
              const SizedBox(height: 4),
              ProviderStatusPill(
                label: kycBadge,
                leadingIcon: Icons.check_circle_outline,
                backgroundColor: AppColors.walletBadgeFill,
                textColor: AppColors.walletBadgeAccent,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: 'Notifications',
          child: Material(
            color: AppColors.surface.withValues(alpha: 0.14),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onBellTap,
              child: SizedBox(
                width: AppSpacing.minTapTarget,
                height: AppSpacing.minTapTarget,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(
                      Icons.notifications_none_rounded,
                      color: AppColors.surface,
                      size: 22,
                    ),
                    if (unreadCount > 0)
                      Positioned(
                        top: 10,
                        right: 11,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.promiseIconLime,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TotalEarningsHeroCard extends StatelessWidget {
  const _TotalEarningsHeroCard({
    required this.amount,
    required this.onWithdrawTap,
    required this.onAnalyticsTap,
  });

  final int amount;
  final VoidCallback onWithdrawTap;
  final VoidCallback onAnalyticsTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.promiseNavyStart,
            AppColors.promiseNavyEnd,
          ],
        ),
        borderRadius: AppRadius.brXl,
        border: Border.all(
          color: AppColors.surface.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total Earnings',
            style: AppTextStyles.subtitle.copyWith(
              color: AppColors.textOnDarkMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            CurrencyFormatter.format(amount),
            style: AppTextStyles.heroAmount,
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: onAnalyticsTap,
            child: const ProviderStatusPill(
              label: 'View Analytics →',
              backgroundColor: AppColors.mintSoft,
              textColor: AppColors.mintDeep,
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            ),
          ),
          const SizedBox(height: 14),
          ProviderPrimaryButton(
            label: 'Withdraw',
            showArrow: true,
            fullWidth: false,
            height: 36,
            horizontalPadding: 18,
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.textPrimary,
            onPressed: onWithdrawTap,
          ),
        ],
      ),
    );
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({
    required this.activeRentals,
    required this.pendingRequests,
    required this.totalListings,
    required this.rating,
    required this.onActiveTap,
    required this.onPendingTap,
    required this.onListingsTap,
    required this.onRatingTap,
  });

  final int activeRentals;
  final int pendingRequests;
  final int totalListings;
  final double rating;
  final VoidCallback onActiveTap;
  final VoidCallback onPendingTap;
  final VoidCallback onListingsTap;
  final VoidCallback onRatingTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                value: '$activeRentals',
                label: 'Active Rentals',
                backgroundColor: AppColors.mintSoft,
                labelColor: AppColors.mintDeep,
                onTap: onActiveTap,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MetricTile(
                value: '$pendingRequests',
                label: 'Pending Requests',
                backgroundColor: AppColors.lavenderSoft,
                labelColor: AppColors.lavenderDeep,
                onTap: onPendingTap,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                value: '$totalListings',
                label: 'Total Listings',
                backgroundColor: AppColors.surface,
                borderColor: AppColors.border,
                labelColor: AppColors.textSecondary,
                onTap: onListingsTap,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MetricTile(
                value: rating.toStringAsFixed(1),
                label: 'Rating',
                backgroundColor: AppColors.surface,
                borderColor: AppColors.border,
                labelColor: AppColors.textSecondary,
                trailingStar: true,
                onTap: onRatingTap,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.value,
    required this.label,
    required this.backgroundColor,
    required this.labelColor,
    required this.onTap,
    this.borderColor,
    this.trailingStar = false,
  });

  final String value;
  final String label;
  final Color backgroundColor;
  final Color labelColor;
  final Color? borderColor;
  final bool trailingStar;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        side: borderColor == null
            ? BorderSide.none
            : BorderSide(color: borderColor!, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(value, style: AppTextStyles.metricValue),
                  if (trailingStar) ...[
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.star,
                      size: 19,
                      color: AppColors.textPrimary,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.subtitle.copyWith(color: labelColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentRequestCard extends StatelessWidget {
  const _RecentRequestCard({
    required this.request,
    required this.onAccept,
    required this.onDecline,
    required this.onTap,
  });

  final RentalRequestItem request;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        side: const BorderSide(color: AppColors.border, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ProviderProductThumb(
                assetPath: request.productImage,
                size: 62,
                padding: 6,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.productTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.cardTitle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${request.renterName} • ${request.days} Days • ${CurrencyFormatter.format(request.payoutAmount)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                    const SizedBox(height: 8),
                    ProviderDecisionButtonPair(
                      primaryLabel: 'Accept',
                      secondaryLabel: 'Decline',
                      height: 32,
                      onPrimary: onAccept,
                      onSecondary: onDecline,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
