import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/order_summary_card.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../providers/booking_provider.dart';

/// Screen 12: Booking Confirmation matching `sheet_09_12_booking.jpg` Col 4.
class BookingConfirmationScreen extends ConsumerWidget {
  const BookingConfirmationScreen({
    super.key,
    required this.orderId,
  });

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookingsAsync = ref.watch(bookingsProvider);
    final decodedId = Uri.decodeComponent(orderId);

    return bookingsAsync.when(
      data: (bookings) {
        if (bookings.isEmpty) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: EmptyStateView(
                icon: Icons.check_circle_outline_rounded,
                title: 'No booking found',
                subtitle: 'Return home to browse rentals.',
                actionLabel: 'Back to Home',
                onAction: () => context.go(AppRoutes.home),
              ),
            ),
          );
        }
        final booking = bookings.firstWhere(
          (b) => b.id == decodedId,
          orElse: () => bookings.first,
        );
        final startStr = DateFormat('dd MMM').format(booking.startDate);
        final endStr = DateFormat('dd MMM, yyyy').format(booking.endDate);

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) context.go(AppRoutes.home);
          },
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
                        onBack: () => context.go(AppRoutes.home),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            return SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: IntrinsicHeight(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.screenHorizontal,
                                    ),
                                    child: Column(
                                      children: [
                            const Spacer(flex: 2),
                            SizedBox(
                              width: 120,
                              height: 100,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Container(
                                    width: 78,
                                    height: 78,
                                    decoration: const BoxDecoration(
                                      color: AppColors.mintCalendarRange,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.check_rounded,
                                      size: 40,
                                      color: AppColors.deepMint,
                                    ),
                                  ),
                                  const Positioned(
                                    top: 6,
                                    right: 12,
                                    child: Icon(
                                      Icons.auto_awesome,
                                      size: 18,
                                      color: AppColors.mintCalendarRange,
                                    ),
                                  ),
                                  const Positioned(
                                    bottom: 8,
                                    left: 14,
                                    child: Icon(
                                      Icons.auto_awesome,
                                      size: 14,
                                      color: AppColors.mintCalendarRange,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'Booking Confirmed!',
                              textAlign: TextAlign.center,
                              style: AppTypography.headlineLarge().copyWith(
                                fontSize: 23,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Your rental is confirmed and scheduled\nfor delivery.',
                              textAlign: TextAlign.center,
                              style: AppTypography.body(
                                color: AppColors.textSecondary,
                              ).copyWith(fontSize: 13.5, height: 1.4),
                            ),
                            const SizedBox(height: 24),
                            OrderSummaryCard(
                              imageAsset: booking.product.imageAsset,
                              details: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    booking.product.name,
                                    style: AppTypography.cardTitle().copyWith(
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Booking ID: ${booking.id}',
                                    style: AppTypography.bodySmall(
                                      color: AppColors.textSecondary,
                                    ).copyWith(fontSize: 12.5),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$startStr - $endStr',
                                    style: AppTypography.bodySmall(
                                      color: AppColors.textSecondary,
                                    ).copyWith(fontSize: 12.5),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Total Paid: ${CurrencyFormatter.format(booking.totalPaid)}',
                                    style: AppTypography.cardTitle().copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(flex: 3),
                            PrimaryPillButton(
                              label: 'Track Delivery',
                              showTrailingArrow: true,
                              onPressed: () => context.push(
                                '/tracking/${Uri.encodeComponent(booking.id)}',
                              ),
                            ),
                            const SizedBox(height: 10),
                            OutlinedPillButton(
                              label: 'Back to Home',
                              onPressed: () => context.go(AppRoutes.home),
                            ),
                            const SizedBox(height: 16),
                          ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, st) => const Scaffold(
        body: Center(child: Text('Unable to load confirmation')),
      ),
    );
  }
}
