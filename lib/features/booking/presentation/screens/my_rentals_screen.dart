import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_bottom_nav.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/filter_chip_pill.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/order_summary_card.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../domain/booking.dart';
import '../../domain/booking_actions.dart';
import '../providers/booking_provider.dart';

enum _RentalsFilter { active, completed, cancelled }

/// Screen 13: My Rentals matching `sheet_13_16_account.jpg` Col 1.
class MyRentalsScreen extends ConsumerStatefulWidget {
  const MyRentalsScreen({
    super.key,
    this.openedFromProfile = false,
  });

  final bool openedFromProfile;

  @override
  ConsumerState<MyRentalsScreen> createState() => _MyRentalsScreenState();
}

class _MyRentalsScreenState extends ConsumerState<MyRentalsScreen> {
  _RentalsFilter _selectedFilter = _RentalsFilter.active;

  @override
  Widget build(BuildContext context) {
    final bookingsAsync = ref.watch(bookingsProvider);

    return RootTabPopScope(
      isRootTab: !widget.openedFromProfile,
      child: Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppHeaderBar(
                  title: 'My Rentals',
                  onBack: () {
                    if (widget.openedFromProfile) {
                      popOrGo(context, AppRoutes.profile);
                    } else {
                      navigateCustomerTab(context, 0);
                    }
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    4,
                    AppSpacing.screenHorizontal,
                    14,
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChipPill(
                          label: 'Active',
                          selected: _selectedFilter == _RentalsFilter.active,
                          onTap: () => setState(
                            () => _selectedFilter = _RentalsFilter.active,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChipPill(
                          label: 'Completed',
                          selected: _selectedFilter == _RentalsFilter.completed,
                          onTap: () => setState(
                            () => _selectedFilter = _RentalsFilter.completed,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChipPill(
                          label: 'Cancelled',
                          selected: _selectedFilter == _RentalsFilter.cancelled,
                          onTap: () => setState(
                            () => _selectedFilter = _RentalsFilter.cancelled,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: bookingsAsync.when(
                    data: (bookings) {
                      final filtered = bookings.where((b) {
                        switch (_selectedFilter) {
                          case _RentalsFilter.active:
                            return b.isActive;
                          case _RentalsFilter.completed:
                            return b.isCompleted;
                          case _RentalsFilter.cancelled:
                            return b.isCancelled;
                        }
                      }).toList();

                      if (filtered.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const HighQualityImage(
                                source: AppAssets.rentiqLogo,
                                height: 52,
                                fit: BoxFit.contain,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No rentals in this category',
                                style: AppTypography.body(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          0,
                          AppSpacing.screenHorizontal,
                          16,
                        ),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (context, index) {
                          final booking = filtered[index];
                          return _RentalItemCard(booking: booking);
                        },
                      );
                    },
                    loading: () => const ListSkeletonView(itemCount: 3),
                    error: (e, st) => ErrorStateView(
                      message: 'Unable to load your rentals.',
                      onRetry: () => ref.invalidate(bookingsStreamProvider),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: widget.openedFromProfile
          ? null
          : AppBottomNav(
              currentIndex: 1,
              onTap: (index) => navigateCustomerTab(context, index),
            ),
      ),
    );
  }
}

class _RentalItemCard extends ConsumerWidget {
  const _RentalItemCard({required this.booking});

  final RentalBooking booking;

  Future<void> _confirmCancel(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Cancel Order?', style: AppTypography.sectionTitle()),
        content: Text(
          'Are you sure you want to cancel this order? The provider will be notified and booked dates will be released. Refunds are processed manually because automated gateway refunds are not configured.',
          style: AppTypography.bodySmall(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(
              'Keep Order',
              style: AppTypography.bodySmall(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(
              'Cancel Order',
              style: AppTypography.bodySmall(color: AppColors.danger)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(bookingsProvider.notifier).cancelBooking(
            booking.id,
            reason: 'Cancelled by renter',
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Order cancelled.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to cancel order: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final startStr = DateFormat('dd MMM').format(booking.startDate);
    final endStr = DateFormat('dd MMM, yyyy').format(booking.endDate);
    final rawUnitPrice = booking.product.priceForPlan(booking.planType);
    final safeUnits = booking.durationUnits > 0 ? booking.durationUnits : 1;
    final safeQty = booking.quantity > 0 ? booking.quantity : 1;
    final unitPrice = rawUnitPrice > 0
        ? rawUnitPrice
        : (booking.subtotal > 0
            ? (booking.subtotal / (safeUnits * safeQty)).round()
            : 0);
    final unitName = booking.product.unitForPlan(booking.planType);
    final unitLabel = '${unitName[0].toUpperCase()}${unitName.substring(1)}';
    final durationText =
        '${booking.durationUnits} ${booking.durationUnits == 1 ? unitLabel : '${unitLabel}s'}';

    final String statusLabel;
    final StatusBadgeTone tone;
    if (booking.isFutureScheduled) {
      statusLabel = 'Scheduled (${DateFormat('dd MMM').format(booking.startDate)})';
      tone = StatusBadgeTone.neutral;
    } else if (booking.isActive) {
      statusLabel = 'Active';
      tone = StatusBadgeTone.mint;
    } else if (booking.isCompleted) {
      statusLabel = 'Completed';
      tone = StatusBadgeTone.mint;
    } else {
      statusLabel = 'Cancelled';
      tone = StatusBadgeTone.neutral;
    }

    final actions = resolveActionsForBooking(booking);
    final encodedId = Uri.encodeComponent(booking.id);

    return GestureDetector(
      onTap: () => context.push('/rental-details/$encodedId'),
      child: OrderSummaryCard(
        imageAsset: booking.product.imageAsset,
        details: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              booking.product.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.cardTitle().copyWith(fontSize: 14.5),
            ),
            const SizedBox(height: 2),
            RichText(
              text: TextSpan(
                text: '$durationText  •  ',
                style: AppTypography.bodySmall(
                  color: AppColors.textSecondary,
                ).copyWith(fontSize: 12.5),
                children: [
                  TextSpan(
                    text: CurrencyFormatter.format(unitPrice),
                    style: AppTypography.cardTitle().copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(
                    text: '/$unitName',
                    style: AppTypography.bodySmall(
                      color: AppColors.textSecondary,
                    ).copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            StatusBadge(
              label: statusLabel,
              tone: tone,
              showCheckIcon: booking.isActive,
            ),
            const SizedBox(height: 6),
            Text(
              '$startStr - $endStr',
              style: AppTypography.caption(
                color: AppColors.textSecondary,
              ).copyWith(fontSize: 11.5),
            ),
          ],
        ),
        footer: Row(
          children: [
            Expanded(
              child: OutlinedPillButton(
                label: 'View Details',
                height: 40,
                borderRadius: 10,
                onPressed: () => context.push('/rental-details/$encodedId'),
              ),
            ),
            if (actions.showTrack) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedPillButton(
                  label: 'Track',
                  height: 40,
                  borderRadius: 10,
                  onPressed: () => context.push('/tracking/$encodedId'),
                ),
              ),
            ],
            if (actions.showTrackReturn) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedPillButton(
                  label: 'Track Return',
                  height: 40,
                  borderRadius: 10,
                  onPressed: () => context.push('/tracking/$encodedId'),
                ),
              ),
            ],
            if (actions.showReturn) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedPillButton(
                  label: 'Return',
                  height: 40,
                  borderRadius: 10,
                  onPressed: () => context.push('/return/$encodedId'),
                ),
              ),
            ],
            if (actions.showCancel) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _confirmCancel(context, ref),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                    minimumSize: const Size(0, 40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Cancel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
