import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/circle_icon_button.dart';
import '../../../../core/widgets/rentiq_free_map.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_timeline.dart';
import '../../../../routes.dart';
import '../../domain/booking.dart';
import '../../domain/booking_actions.dart';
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
  bool _isCancelling = false;
  bool _openingChat = false;
  Map<String, dynamic>? _contact;

  static const List<String> _cancelReasons = [
    'Changed my mind',
    'Found a better option',
    'Ordered by mistake',
    'Delivery taking too long',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    // Ask the Render server to perform a safe lazy tracking check (no client timers)
    // and load privacy-scoped provider contact info for this order.
    final cleanId = Uri.decodeComponent(widget.orderId);
    if (cleanId.isNotEmpty) {
      unawaited(
        ref
            .read(apiClientProvider)
            .get('/bookings/${Uri.encodeComponent(cleanId)}/live')
            .catchError((_) => <String, dynamic>{}),
      );
      unawaited(_loadContact(cleanId));
    }
  }

  Future<void> _loadContact(String cleanId) async {
    try {
      final res = await ref
          .read(apiClientProvider)
          .get('/bookings/${Uri.encodeComponent(cleanId)}/contact');
      if (mounted) {
        setState(() => _contact = res);
      }
    } catch (_) {}
  }

  Future<void> _callPhone(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    await launchUrl(
      Uri(scheme: 'tel', path: cleaned),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _openProviderChat(RentalBooking booking) async {
    if (_openingChat || booking.providerId.isEmpty) return;
    setState(() => _openingChat = true);
    try {
      final res = await ref.read(apiClientProvider).post(
        '/chats/start',
        body: {
          'providerId': booking.providerId,
          'productId': booking.product.id,
          'productTitle': booking.product.name,
          'bookingId': booking.id,
        },
      );
      if (!mounted) return;
      final chatId = res['id']?.toString() ?? '';
      if (chatId.isNotEmpty) {
        context.push('/chat/${Uri.encodeComponent(chatId)}');
      } else {
        context.push(AppRoutes.chats);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open chat: $e')),
      );
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  Future<void> _confirmCancelOrder(RentalBooking booking) async {
    if (_isCancelling || !booking.canCancel) return;
    String selectedReason = _cancelReasons.first;
    final noteCtrl = TextEditingController();
    var submitting = false;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: !submitting,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(
            'Cancel Order ${booking.orderCode.isNotEmpty ? booking.orderCode : booking.id}?',
            style: AppTypography.cardTitle().copyWith(fontSize: 16),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.lavenderPayable,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cancellation Fee: ₹0',
                        style: AppTypography.caption(
                          color: AppColors.primaryBlue,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        booking.totalPaid > 0
                            ? 'Refund summary: ${CurrencyFormatter.format(booking.totalPaid)} will be initiated to your original payment method.'
                            : 'No payment refund is required for this order.',
                        style: AppTypography.caption(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Select a reason:',
                  style: AppTypography.caption(color: AppColors.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final reason in _cancelReasons)
                      ChoiceChip(
                        label: Text(reason),
                        selected: selectedReason == reason,
                        onSelected: submitting
                            ? null
                            : (_) =>
                                setDialogState(() => selectedReason = reason),
                        selectedColor: AppColors.lavenderPayable,
                        labelStyle: AppTypography.caption(
                          color: selectedReason == reason
                              ? AppColors.primaryBlue
                              : AppColors.textPrimary,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  enabled: !submitting,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Optional note...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Keep Order'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.dangerRed,
                foregroundColor: AppColors.textOnDark,
              ),
              onPressed: submitting
                  ? null
                  : () {
                      setDialogState(() => submitting = true);
                      Navigator.of(ctx).pop(true);
                    },
              child: const Text('Confirm Cancel'),
            ),
          ],
        ),
      ),
    );

    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (confirmed != true || !mounted) return;

    final fullReason =
        note.isNotEmpty ? '$selectedReason — $note' : selectedReason;
    setState(() => _isCancelling = true);
    try {
      await ref.read(apiClientProvider).patch(
        '/bookings/${Uri.encodeComponent(booking.id)}/status',
        body: {
          'action': 'cancel',
          'reason': fullReason,
        },
      );
      ref.invalidate(bookingsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Order cancelled successfully. Refund status updated on your timeline.',
          ),
        ),
      );
    } catch (e) {
      ref.invalidate(bookingsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to cancel order: $e')),
      );
    } finally {
      if (mounted) setState(() => _isCancelling = false);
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
        final booking = bookings.where((b) => b.id == decodedId).firstOrNull;
        if (booking == null) {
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
                      title: 'Order not found',
                      subtitle: 'This booking was not found in your recent orders.',
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        final startStr = DateFormat('dd MMM').format(booking.startDate);
        final endStr = DateFormat('dd MMM, yyyy').format(booking.endDate);
        final actions = resolveActionsForBooking(booking);
        final providerName = (_contact?['providerName']?.toString() ?? '')
                .trim()
                .isNotEmpty
            ? _contact!['providerName'].toString().trim()
            : (booking.product.ownerName.isNotEmpty
                ? booking.product.ownerName
                : 'Rentiq Provider');
        final rawRating = _contact?['providerRating'];
        final providerRating =
            rawRating is num && rawRating > 0 ? rawRating.toDouble() : null;
        final providerPhone = actions.showProviderPhone
            ? (_contact?['providerPhone']?.toString().trim() ?? '')
            : '';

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
                      title: actions.showTrackReturn
                          ? 'Return Tracking'
                          : 'Delivery Tracking',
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
                            // Show map ONLY while active; never mount map/tiles after Return, Complete, or Cancelled.
                            if (actions.showMap)
                              Container(
                                height: 210,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: AppColors.policyCardBorder,
                                    width: 1.4,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: Builder(
                                        builder: (_) {
                                          const origin =
                                              LatLng(19.0760, 72.8777);
                                          const dest =
                                              LatLng(19.1197, 72.8464);
                                          const poly = [origin, dest];
                                          final progress =
                                              computeEstimatedRouteProgress(
                                            confirmedAt: booking.startDate,
                                            etaAt: booking.endDate,
                                            isCancelled: booking.isCancelled,
                                          );
                                          final estPoint =
                                              interpolatePolyline(poly, progress);
                                          return RentiqFreeMap(
                                            center: estPoint,
                                            zoom: 12,
                                            showEstimatedBadge:
                                                actions.showMovingMarker,
                                            fitPolylineBounds: true,
                                            polylinePoints: poly,
                                            markers: [
                                              const Marker(
                                                point: origin,
                                                width: 28,
                                                height: 28,
                                                child: Icon(
                                                  Icons.storefront_rounded,
                                                  color: AppColors.accentPurple,
                                                  size: 24,
                                                ),
                                              ),
                                              const Marker(
                                                point: dest,
                                                width: 30,
                                                height: 30,
                                                child: Icon(
                                                  Icons.home_rounded,
                                                  color: AppColors.walletBadgeAccent,
                                                  size: 26,
                                                ),
                                              ),
                                              if (actions.showMovingMarker)
                                                Marker(
                                                  point: estPoint,
                                                  width: 32,
                                                  height: 32,
                                                  child: Container(
                                                    decoration: BoxDecoration(
                                                      color: AppColors.primaryBlue,
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: AppColors.surface,
                                                        width: 2.5,
                                                      ),
                                                    ),
                                                    child: const Icon(
                                                      Icons.local_shipping_rounded,
                                                      color: AppColors.surface,
                                                      size: 16,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          );
                                        },
                                      ),
                                    ),
                                    if (booking.status ==
                                        BookingStatus.outForDelivery)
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
                                            'Out for delivery',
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
                              )
                            else
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: booking.isCancelled
                                      ? AppColors.dangerSoft
                                      : AppColors.surface,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: booking.isCancelled
                                        ? AppColors.dangerRed.withValues(alpha: 0.35)
                                        : AppColors.borderLight,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      booking.isCancelled
                                          ? 'Order Cancelled'
                                          : (actions.showTrackReturn
                                              ? 'Return in Progress'
                                              : 'Order Completed'),
                                      style: AppTypography.sectionTitle(
                                        color: booking.isCancelled
                                            ? AppColors.dangerRed
                                            : AppColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      booking.isCancelled &&
                                              booking.cancellationReason.isNotEmpty
                                          ? 'Reason: ${booking.cancellationReason}'
                                          : 'Rental window: $startStr – $endStr',
                                      style: AppTypography.bodySmall(
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    if (booking.refundStatus.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        'Refund status: ${booking.refundStatus.replaceAll('_', ' ')}',
                                        style: AppTypography.caption(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            const SizedBox(height: 14),
                            // Privacy-scoped Provider contact card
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
                                    alignment: Alignment.center,
                                    child: Text(
                                      providerName.isNotEmpty
                                          ? providerName[0].toUpperCase()
                                          : 'P',
                                      style: AppTypography.sectionTitle(
                                        color: AppColors.primaryBlue,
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
                                          providerName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.cardTitle()
                                              .copyWith(fontSize: 14.5),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          'Rental Provider',
                                          style: AppTypography.bodySmall(
                                            color: AppColors.textSecondary,
                                          ).copyWith(fontSize: 12),
                                        ),
                                        if (providerRating != null) ...[
                                          const SizedBox(height: 2),
                                          Row(
                                            children: [
                                              Text(
                                                providerRating.toStringAsFixed(1),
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
                                      ],
                                    ),
                                  ),
                                  if (providerPhone.isNotEmpty) ...[
                                    _PartnerActionButton(
                                      icon: Icons.call_rounded,
                                      onTap: () => _callPhone(providerPhone),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  _PartnerActionButton(
                                    icon: Icons.chat_bubble_rounded,
                                    onTap: () => _openProviderChat(booking),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            if (booking.isFutureScheduled) ...[
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceTile,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppColors.borderLight,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.schedule_rounded,
                                      color: AppColors.primaryBlue,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Scheduled · Delivery starts on ${DateFormat('dd MMM yyyy').format(booking.startDate)}',
                                        style: AppTypography.bodySmall(
                                          color: AppColors.textPrimary,
                                        ).copyWith(fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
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
                            if (!booking.isCancelled)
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
                      child: Row(
                        children: [
                          Expanded(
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
                          if (booking.canCancel && !booking.isCancelled) ...[
                            const SizedBox(width: 12),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.dangerRed,
                                side: const BorderSide(
                                  color: AppColors.dangerRed,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                              onPressed: _isCancelling
                                  ? null
                                  : () => _confirmCancelOrder(booking),
                              child: _isCancelling
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.dangerRed,
                                      ),
                                    )
                                  : const Text('Cancel Order'),
                            ),
                          ],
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
        backgroundColor: AppColors.background,
        body: TrackingSkeletonView(),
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
