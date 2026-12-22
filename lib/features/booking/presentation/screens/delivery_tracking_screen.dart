import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/circle_icon_button.dart';
import '../../../../core/widgets/rentiq_loader.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_timeline.dart';
import '../../../../routes.dart';
import '../providers/booking_provider.dart';

/// Screen 17: Server-driven Delivery Tracking with lazy API sync on open.
class DeliveryTrackingScreen extends ConsumerStatefulWidget {
  const DeliveryTrackingScreen({
    super.key,
    required this.orderId,
  });

  final String orderId;

  @override
  ConsumerState<DeliveryTrackingScreen> createState() =>
      _DeliveryTrackingScreenState();
}

class _DeliveryTrackingScreenState
    extends ConsumerState<DeliveryTrackingScreen> {
  @override
  void initState() {
    super.initState();
    // Ask the Render server to perform a safe lazy tracking check (no client timers).
    final cleanId = Uri.decodeComponent(widget.orderId);
    if (cleanId.isNotEmpty) {
      unawaited(
        ref
            .read(apiClientProvider)
            .get('/bookings/${Uri.encodeComponent(cleanId)}/live')
            .catchError((_) => <String, dynamic>{}),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookingsAsync = ref.watch(bookingsProvider);
    final decodedId = Uri.decodeComponent(widget.orderId);

    return bookingsAsync.when(
      data: (bookings) {
        if (bookings.isEmpty) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: Column(
                children: [
                  AppHeaderBar(
                    title: 'Delivery Tracking',
                    onBack: () => popOrGo(context, AppRoutes.bookings),
                  ),
                  const Expanded(
                    child: EmptyStateView(
                      icon: Icons.local_shipping_outlined,
                      title: 'No active deliveries',
                      subtitle: 'Place a rental booking to track delivery live.',
                    ),
                  ),
                ],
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

        return Scaffold(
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
                      title: 'Delivery Tracking',
                      onBack: () => popOrGo(context, AppRoutes.bookings),
                      trailing: CircleIconButton(
                        icon: Icons.notifications_none_rounded,
                        onTap: () => context.push(AppRoutes.notifications),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          4,
                          AppSpacing.screenHorizontal,
                          16,
                        ),
                        child: Column(
                          children: [
                            Container(
                              height: 186,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: AppColors.surfaceSubtle,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: AppColors.border),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: HighQualityImage(
                                      source: AppAssets.trackingMap,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  Positioned(
                                    top: 10,
                                    right: 10,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.surface,
                                        borderRadius: BorderRadius.circular(
                                          AppSpacing.radiusPill,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AppColors.primaryDark
                                                .withValues(alpha: 0.08),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Text(
                                        'Arriving in 15 mins',
                                        style: AppTypography.caption(
                                          color: AppColors.textPrimary,
                                        ).copyWith(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.borderLight),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      color: AppColors.surfaceTile,
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: const Center(
                                      child: Icon(
                                        Icons.delivery_dining_rounded,
                                        size: 24,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          booking.deliveryPartnerName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.cardTitle()
                                              .copyWith(fontSize: 14.5),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          'Delivery Partner',
                                          style: AppTypography.bodySmall(
                                            color: AppColors.textSecondary,
                                          ).copyWith(fontSize: 12),
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            Text(
                                              booking.deliveryPartnerRating
                                                  .toStringAsFixed(1),
                                              style: AppTypography.caption(
                                                color: AppColors.textPrimary,
                                              ).copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(width: 3),
                                            const Icon(
                                              Icons.star_rounded,
                                              size: 14,
                                              color: AppColors.starGold,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  _PartnerActionButton(
                                    icon: Icons.call_rounded,
                                    onTap: () {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Calling ${booking.deliveryPartnerName}...',
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  _PartnerActionButton(
                                    icon: Icons.chat_bubble_rounded,
                                    onTap: () {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Chat opened with ${booking.deliveryPartnerName}',
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            if (booking.isCancelled) ...[
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.dangerSoft,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppColors.dangerRed
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.cancel_outlined,
                                      color: AppColors.dangerRed,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        booking.cancellationReason.isNotEmpty
                                            ? 'Order Cancelled · ${booking.cancellationReason}'
                                            : 'This order was cancelled. No further delivery steps will occur.',
                                        style: AppTypography.bodySmall(
                                          color: AppColors.dangerRed,
                                        ).copyWith(fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: StatusTimeline(
                                steps: booking.trackingSteps,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenHorizontal,
                        14,
                        AppSpacing.screenHorizontal,
                        16,
                      ),
                      decoration: const BoxDecoration(
                        color: AppColors.surface,
                        border: Border(
                          top: BorderSide(color: AppColors.borderLight),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${booking.product.name} • ${booking.id}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.cardTitle().copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$startStr - $endStr',
                            style: AppTypography.bodySmall(
                              color: AppColors.textSecondary,
                            ).copyWith(fontSize: 12),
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
      },
      loading: () => const Scaffold(
        body: RentiqLoader.fullScreen(message: 'Loading live tracking...'),
      ),
      error: (e, st) => const Scaffold(
        body: Center(child: Text('Unable to load delivery tracking')),
      ),
    );
  }
}

class _PartnerActionButton extends StatelessWidget {
  const _PartnerActionButton({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 38,
      height: 38,
      child: Material(
        color: AppColors.primaryDark,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Icon(
            icon,
            size: 17,
            color: AppColors.textOnDark,
          ),
        ),
      ),
    );
  }
}
