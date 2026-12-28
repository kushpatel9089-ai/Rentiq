import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/services/runtime_config_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/high_quality_image.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/state_views.dart';
import '../../../routes/app_router.dart';
import '../domain/provider_notification.dart';
import '../providers/provider_notifications_provider.dart';

/// Provider Notification Center — strictly read-only cards when
/// `notificationNavigationEnabled` is false (default), auto-marked read on open.
class ProviderNotificationsScreen extends ConsumerStatefulWidget {
  const ProviderNotificationsScreen({super.key});

  @override
  ConsumerState<ProviderNotificationsScreen> createState() =>
      _ProviderNotificationsScreenState();
}

class _ProviderNotificationsScreenState
    extends ConsumerState<ProviderNotificationsScreen> {
  bool _autoMarkedRead = false;

  @override
  Widget build(BuildContext context) {
    final notificationsAsync = ref.watch(providerNotificationsProvider);
    final navEnabled = ref
            .watch(runtimeAppConfigProvider)
            .value
            ?.notificationNavigationEnabled ??
        false;

    final currentItems = notificationsAsync.value;
    if (!_autoMarkedRead &&
        currentItems != null &&
        currentItems.any((n) => !n.isRead)) {
      _autoMarkedRead = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(providerNotificationsProvider.notifier).markAllRead();
        }
      });
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Notifications',
              onBack: () => popOrGo(context, AppRoutes.providerDashboard),
              trailing: TextButton(
                onPressed: () => ref
                    .read(providerNotificationsProvider.notifier)
                    .markAllRead(),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(48, 40),
                ),
                child: Text(
                  'Mark all read',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontVariations: const [FontVariation('wght', 600)],
                  ),
                ),
              ),
            ),
            Expanded(
              child: notificationsAsync.when(
                data: (items) {
                  if (items.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 68,
                              height: 68,
                              padding: const EdgeInsets.all(12),
                              decoration: const BoxDecoration(
                                color: AppColors.surfaceMuted,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: const HighQualityImage(
                                source: AppAssets.rentiqLogo,
                                fit: BoxFit.contain,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'No notifications yet',
                              style: AppTextStyles.sectionTitle,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Rental requests, payouts, reviews, and listing updates will appear here.',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.subtitle,
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final today = items.where((n) => n.isToday).toList();
                  final earlier = items.where((n) => !n.isToday).toList();

                  return ListView(
                    padding: AppSpacing.screenPadding.copyWith(
                      top: 8,
                      bottom: 20,
                    ),
                    children: [
                      if (today.isNotEmpty) ...[
                        Text('Today', style: AppTextStyles.cardTitle),
                        const SizedBox(height: 10),
                        for (final n in today)
                          _buildDismissible(context, ref, n, navEnabled),
                        const SizedBox(height: 10),
                      ],
                      if (earlier.isNotEmpty) ...[
                        Text('Earlier', style: AppTextStyles.cardTitle),
                        const SizedBox(height: 10),
                        for (final n in earlier)
                          _buildDismissible(context, ref, n, navEnabled),
                      ],
                    ],
                  );
                },
                loading: () => const ListSkeletonView(
                  itemCount: 4,
                  itemHeight: 84,
                ),
                error: (_, _) => ErrorStateView(
                  message: 'Unable to load provider notifications.',
                  onRetry: () => ref.invalidate(providerNotificationsProvider),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDismissible(
    BuildContext context,
    WidgetRef ref,
    ProviderNotification n,
    bool navEnabled,
  ) {
    final (icon, bgColor) = switch (n.type) {
      ProviderNotificationType.bookingRequest => (
          Icons.calendar_today_outlined,
          AppColors.mintSoft,
        ),
      ProviderNotificationType.paymentReceived => (
          Icons.currency_rupee_rounded,
          AppColors.mintSoft,
        ),
      ProviderNotificationType.reviewReceived => (
          Icons.star_outline_rounded,
          AppColors.lavenderSoft,
        ),
      ProviderNotificationType.productApproved => (
          Icons.verified_outlined,
          AppColors.mintSoft,
        ),
      ProviderNotificationType.withdrawalUpdate => (
          Icons.account_balance_outlined,
          AppColors.lavenderSoft,
        ),
    };

    final cardBody = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 19, color: AppColors.primaryDark),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (!n.isRead) ...[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.emerald,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        n.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.cardTitle.copyWith(
                          fontVariations: [
                            FontVariation('wght', n.isRead ? 500 : 700),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(n.timeLabel, style: AppTextStyles.caption),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  n.message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.subtitle,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Dismissible(
        key: ValueKey(n.id),
        direction: DismissDirection.endToStart,
        background: Container(
          decoration: BoxDecoration(
            color: AppColors.dangerSoft,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          ),
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 18),
          child: const Icon(
            Icons.delete_outline_rounded,
            color: AppColors.danger,
          ),
        ),
        onDismissed: (_) =>
            ref.read(providerNotificationsProvider.notifier).dismiss(n.id),
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            side: const BorderSide(color: AppColors.border, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: navEnabled
              ? InkWell(
                  onTap: () {
                    ref
                        .read(providerNotificationsProvider.notifier)
                        .markRead(n.id);
                    if (n.targetRoute.isNotEmpty) {
                      const shellPaths = {
                        AppRoutes.providerDashboard,
                        AppRoutes.providerListings,
                        AppRoutes.providerOrders,
                        AppRoutes.providerEarnings,
                        AppRoutes.providerMessages,
                        AppRoutes.providerProfile,
                      };
                      if (shellPaths.contains(n.targetRoute)) {
                        context.go(n.targetRoute);
                      } else {
                        context.push(n.targetRoute);
                      }
                    }
                  },
                  child: cardBody,
                )
              : cardBody,
        ),
      ),
    );
  }
}
