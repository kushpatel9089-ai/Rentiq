import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/services/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/provider_bottom_nav.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_feedback_dialog.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_pills.dart';
import '../../../core/widgets/provider_product_thumb.dart';
import '../../../core/widgets/state_views.dart';
import '../../../routes/app_router.dart';
import '../models/provider_order.dart';
import '../providers/orders_provider.dart';

/// 05 Order Management: Active, Upcoming & Completed rental orders with actions.
class OrderManagementScreen extends ConsumerStatefulWidget {
  const OrderManagementScreen({super.key});

  @override
  ConsumerState<OrderManagementScreen> createState() =>
      _OrderManagementScreenState();
}

class _OrderManagementScreenState extends ConsumerState<OrderManagementScreen> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final ordersState = ref.watch(ordersProvider);
    final orders = ordersState.orders.where((o) {
      return switch (_selectedTab) {
        0 =>
          o.stage == OrderStage.readyForHandover || o.stage == OrderStage.inUse,
        1 => o.stage == OrderStage.upcoming,
        _ => o.stage == OrderStage.completed,
      };
    }).toList();

    return RootTabPopScope(
      isRootTab: true,
      child: Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Order Management',
              onBack: () =>
                  navigateProviderTab(context, AppRoutes.providerDashboard),
              trailing: ProviderCircleIconButton(
                icon: Icons.more_horiz,
                tooltip: 'Order Options',
                onTap: () => showProviderInfoSheet(
                  context,
                  title: 'Order Shortcuts',
                  body: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.inbox_outlined,
                          color: AppColors.textPrimary,
                        ),
                        title: Text(
                          'Pending Rental Requests (${ordersState.pendingRequestCount})',
                          style: AppTextStyles.cardTitle,
                        ),
                        subtitle: Text(
                          'Approve or decline new renter bookings',
                          style: AppTextStyles.subtitle,
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          Navigator.of(context).pop();
                          context.push(AppRoutes.providerRequests);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: ordersState.isLoading && ordersState.orders.isEmpty
                  ? const ListSkeletonView(itemCount: 3, itemHeight: 132)
                  : ordersState.errorMessage != null &&
                          ordersState.orders.isEmpty
                      ? ErrorStateView(
                          message: ordersState.errorMessage!,
                          onRetry: () =>
                              ref.read(ordersProvider.notifier).retry(),
                        )
                      : ListView(
                padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 20),
                children: [
                  ProviderFilterChipRow(
                    labels: const ['Active', 'Upcoming', 'Completed'],
                    selectedIndex: _selectedTab,
                    onSelected: (i) => setState(() => _selectedTab = i),
                  ),
                  const SizedBox(height: 14),
                  if (orders.isEmpty)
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
                          'No orders under this status.',
                          style: AppTextStyles.subtitle,
                        ),
                      ),
                    )
                  else
                    for (final order in orders) ...[
                      _OrderCard(
                        order: order,
                        onActionTap: () {
                          if (order.stage == OrderStage.readyForHandover ||
                              order.stage == OrderStage.upcoming) {
                            context.push('/handover/${order.id}');
                          } else {
                            context.push('/inspection/${order.id}');
                          }
                        },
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
        variant: ProviderNavVariant.orderTabs,
        activeIndex: 0,
        onSelectRoute: (route) => navigateProviderTab(context, route),
      ),
      ),
    );
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({
    required this.order,
    required this.onActionTap,
  });

  final ProviderOrder order;
  final VoidCallback onActionTap;

  Future<void> _callRenter(BuildContext context, WidgetRef ref) async {
    try {
      final res = await ref
          .read(apiClientProvider)
          .get('/bookings/${Uri.encodeComponent(order.id)}/contact');
      final phone = res['renterPhone']?.toString().trim() ?? '';
      if (phone.isEmpty) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Renter phone is hidden for this status.')),
        );
        return;
      }
      final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
      await launchUrl(
        Uri(scheme: 'tel', path: cleaned),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to fetch contact number.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showContactRow = order.stage != OrderStage.completed;
    final isMint = order.stage == OrderStage.readyForHandover ||
        order.stage == OrderStage.completed;
    final badgeBg = isMint ? AppColors.mintSoft : AppColors.lavenderSoft;
    final badgeText = isMint ? AppColors.mintDeep : AppColors.lavenderDeep;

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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ProviderProductThumb(
                assetPath: order.productImage,
                size: 62,
                padding: 6,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${order.code} •\n${order.productTitle}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.cardTitle,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Renter: ${order.renterName} • ${order.dateRangeShort}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        ProviderStatusPill(
                          label: order.isFutureScheduled
                              ? 'Scheduled (${order.startDateIso.length >= 10 ? order.startDateIso.substring(0, 10) : order.dateRangeShort})'
                              : order.statusLabel,
                          backgroundColor: badgeBg,
                          textColor: badgeText,
                        ),
                        if (showContactRow) ...[
                          const Spacer(),
                          IconButton(
                            tooltip: 'Call renter',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _callRenter(context, ref),
                            icon: const Icon(
                              Icons.call_outlined,
                              size: 18,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Chat with renter',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => context.push(AppRoutes.providerMessages),
                            icon: const Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 18,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (order.stage == OrderStage.readyForHandover ||
              order.stage == OrderStage.upcoming)
            ProviderPrimaryButton(
              label: order.isFutureScheduled
                  ? 'Scheduled (${order.startDateIso.length >= 10 ? order.startDateIso.substring(0, 10) : order.dateRangeShort})'
                  : (order.stage == OrderStage.upcoming
                      ? 'Prepare Handover'
                      : 'Verify Handover'),
              showArrow: !order.isFutureScheduled,
              height: 40,
              onPressed: order.isFutureScheduled ? null : onActionTap,
            )
          else if (order.canStartReturnPickup)
            ProviderPrimaryButton(
              label: 'Start Pickup',
              showArrow: true,
              height: 40,
              onPressed: () async {
                try {
                  await ref.read(apiClientProvider).post(
                    '/bookings/${Uri.encodeComponent(order.id)}/return-action',
                    body: const {'action': 'start_pickup'},
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Return pickup started.'),
                    ),
                  );
                  ref.read(ordersProvider.notifier).retry();
                } catch (_) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not start pickup right now.'),
                    ),
                  );
                }
              },
            )
          else if (order.stage == OrderStage.inUse)
            ProviderOutlinedButton(
              label: 'Inspect Return',
              height: 40,
              borderColor: AppColors.primaryDark,
              onPressed: onActionTap,
            )
          else
            ProviderOutlinedButton(
              label: 'View Inspection Report',
              height: 40,
              borderColor: AppColors.borderSubtle,
              onPressed: onActionTap,
            ),
        ],
      ),
    );
  }
}
