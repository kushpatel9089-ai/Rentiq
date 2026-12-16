import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/provider_bottom_nav.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_pills.dart';
import '../../../core/widgets/provider_product_thumb.dart';
import '../../../core/widgets/state_views.dart';
import '../../../routes/app_router.dart';
import '../models/provider_order.dart';
import '../providers/orders_provider.dart';

/// 04 Rental Requests: Pending/Approved/Declined bookings with KYC badges.
class RentalRequestsScreen extends ConsumerStatefulWidget {
  const RentalRequestsScreen({super.key});

  @override
  ConsumerState<RentalRequestsScreen> createState() =>
      _RentalRequestsScreenState();
}

class _RentalRequestsScreenState extends ConsumerState<RentalRequestsScreen> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final ordersState = ref.watch(ordersProvider);
    final targetStatus = switch (_selectedTab) {
      0 => RentalRequestStatus.pending,
      1 => RentalRequestStatus.approved,
      _ => RentalRequestStatus.declined,
    };

    final filtered = ordersState.requests
        .where((r) => r.status == targetStatus)
        .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Rental Requests',
              onBack: () => popOrGo(context, AppRoutes.providerDashboard),
            ),
            Expanded(
              child: ordersState.isLoading && ordersState.requests.isEmpty
                  ? const ListSkeletonView(itemCount: 3, itemHeight: 148)
                  : ordersState.errorMessage != null &&
                          ordersState.requests.isEmpty
                      ? ErrorStateView(
                          message: ordersState.errorMessage!,
                          onRetry: () =>
                              ref.read(ordersProvider.notifier).retry(),
                        )
                      : ListView(
                padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 20),
                children: [
                  ProviderFilterChipRow(
                    labels: [
                      'Pending (${ordersState.pendingRequestCount})',
                      'Approved',
                      'Declined',
                    ],
                    selectedIndex: _selectedTab,
                    onSelected: (i) => setState(() => _selectedTab = i),
                  ),
                  const SizedBox(height: 14),
                  if (filtered.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusLg),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Center(
                        child: Text(
                          'No requests in this tab yet.',
                          style: AppTextStyles.subtitle,
                        ),
                      ),
                    )
                  else
                    for (final req in filtered) ...[
                      _RequestCard(
                        request: req,
                        onApprove: () async {
                          try {
                            await ref
                                .read(ordersProvider.notifier)
                                .updateRequestStatus(
                                  req.id,
                                  RentalRequestStatus.approved,
                                );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Approved ${req.renterName} for ${req.productTitle}',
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
                                  req.id,
                                  RentalRequestStatus.declined,
                                );
                          } catch (e) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(e.toString())),
                            );
                          }
                        },
                        onOpenOrders: () => navigateProviderTab(
                          context,
                          AppRoutes.providerOrders,
                        ),
                        onReopenPending: () {},
                      ),
                      const SizedBox(height: 12),
                    ],
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ProviderBottomNav(
        variant: ProviderNavVariant.dashboardTabs,
        activeIndex: 2,
        onSelectRoute: (route) => navigateProviderTab(context, route),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.onApprove,
    required this.onDecline,
    required this.onOpenOrders,
    required this.onReopenPending,
  });

  final RentalRequestItem request;
  final VoidCallback onApprove;
  final VoidCallback onDecline;
  final VoidCallback onOpenOrders;
  final VoidCallback onReopenPending;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProviderAvatar(
                assetPath: request.renterAvatar,
                size: 36,
                nameFallback: request.renterName,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  request.renterName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.cardTitle,
                ),
              ),
              if (request.kycVerified)
                const ProviderStatusPill(
                  label: 'KYC Verified',
                  leadingIcon: Icons.check_circle_outline,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ProviderProductThumb(
                assetPath: request.productImage,
                size: 56,
                padding: 5,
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
                      '${request.dateRange} • ${request.days} Days',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Payout: ${CurrencyFormatter.format(request.payoutAmount)} • Deposit: ${CurrencyFormatter.format(request.depositAmount)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (request.status == RentalRequestStatus.pending)
            ProviderDecisionButtonPair(
              primaryLabel: 'Approve',
              secondaryLabel: 'Decline',
              height: 36,
              onPrimary: onApprove,
              onSecondary: onDecline,
            )
          else if (request.status == RentalRequestStatus.approved)
            ProviderPrimaryButton(
              label: 'View in Orders',
              showArrow: true,
              height: 36,
              onPressed: onOpenOrders,
            )
          else
            ProviderStatusPill(
              label: 'Declined',
              backgroundColor: AppColors.dangerSoft,
              textColor: AppColors.danger,
            ),
        ],
      ),
    );
  }
}
