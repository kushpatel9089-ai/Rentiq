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
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/filter_chip_pill.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/order_summary_card.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../domain/booking.dart';
import '../providers/booking_provider.dart';

enum _HistoryFilter { all, completed, cancelled }

/// Screen 20: Rental History matching `sheet_17_20_post_rental.jpg` Col 4.
class RentalHistoryScreen extends ConsumerStatefulWidget {
  const RentalHistoryScreen({super.key});

  @override
  ConsumerState<RentalHistoryScreen> createState() =>
      _RentalHistoryScreenState();
}

class _RentalHistoryScreenState extends ConsumerState<RentalHistoryScreen> {
  _HistoryFilter _selectedFilter = _HistoryFilter.all;

  @override
  Widget build(BuildContext context) {
    final bookingsAsync = ref.watch(bookingsProvider);

    return Scaffold(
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
                  title: 'Rental History',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.profile);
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
                          label: 'All',
                          selected: _selectedFilter == _HistoryFilter.all,
                          onTap: () => setState(
                            () => _selectedFilter = _HistoryFilter.all,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChipPill(
                          label: 'Completed',
                          selected: _selectedFilter == _HistoryFilter.completed,
                          onTap: () => setState(
                            () => _selectedFilter = _HistoryFilter.completed,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChipPill(
                          label: 'Cancelled',
                          selected: _selectedFilter == _HistoryFilter.cancelled,
                          onTap: () => setState(
                            () => _selectedFilter = _HistoryFilter.cancelled,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: bookingsAsync.when(
                    data: (bookings) {
                      final history = bookings.where((b) {
                        if (_selectedFilter == _HistoryFilter.completed) {
                          return b.isCompleted;
                        }
                        if (_selectedFilter == _HistoryFilter.cancelled) {
                          return b.isCancelled;
                        }
                        return b.isCompleted || b.isCancelled;
                      }).toList();

                      if (history.isEmpty) {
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
                                'No past rentals found',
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
                          18,
                        ),
                        itemCount: history.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (context, index) {
                          final booking = history[index];
                          return _HistoryOrderCard(booking: booking);
                        },
                      );
                    },
                    loading: () => const ListSkeletonView(itemCount: 3),
                    error: (e, st) => ErrorStateView(
                      message: 'Unable to load rental history.',
                      onRetry: () => ref.invalidate(bookingsStreamProvider),
                    ),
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

class _HistoryOrderCard extends StatelessWidget {
  const _HistoryOrderCard({required this.booking});

  final RentalBooking booking;

  @override
  Widget build(BuildContext context) {
    final startStr = DateFormat('dd MMM').format(booking.startDate);
    final endStr = DateFormat('dd MMM').format(booking.endDate);
    final isCompleted = booking.isCompleted;

    return OrderSummaryCard(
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
          Text(
            '$startStr - $endStr • ${CurrencyFormatter.format(booking.subtotal)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySmall(
              color: AppColors.textSecondary,
            ).copyWith(fontSize: 12.5),
          ),
          const SizedBox(height: 6),
          StatusBadge(
            label: isCompleted ? 'Completed' : 'Cancelled',
            tone: isCompleted ? StatusBadgeTone.mint : StatusBadgeTone.neutral,
          ),
        ],
      ),
      footer: isCompleted
          ? Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: Material(
                      color: AppColors.primaryDark,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        onTap: () => context.push(
                          '/rental-duration/${booking.product.id}',
                        ),
                        borderRadius: BorderRadius.circular(10),
                        child: Center(
                          child: Text(
                            'Rent Again',
                            style: AppTypography.button(
                              color: AppColors.textOnDark,
                            ).copyWith(fontSize: 13),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedPillButton(
                    label: 'Invoice',
                    height: 38,
                    borderRadius: 10,
                    onPressed: () => context.push(
                      '/invoice/${Uri.encodeComponent(booking.id)}',
                    ),
                  ),
                ),
              ],
            )
          : OutlinedPillButton(
              label: 'View Details',
              height: 38,
              borderRadius: 10,
              onPressed: () => context.push(
                '/invoice/${Uri.encodeComponent(booking.id)}',
              ),
            ),
    );
  }
}
