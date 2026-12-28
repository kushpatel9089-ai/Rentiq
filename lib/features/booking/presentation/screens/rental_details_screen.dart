import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../routes.dart';
import '../../domain/booking.dart';
import '../../domain/booking_actions.dart';
import '../providers/booking_provider.dart';

/// Server-driven Rental Details page rendering from the booking snapshot so it
/// never blanks or crashes even if the original product was deleted.
class RentalDetailsScreen extends ConsumerStatefulWidget {
  const RentalDetailsScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<RentalDetailsScreen> createState() =>
      _RentalDetailsScreenState();
}

class _RentalDetailsScreenState extends ConsumerState<RentalDetailsScreen> {
  Map<String, dynamic>? _contact;
  bool _openingChat = false;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadContact);
  }

  Future<void> _loadContact() async {
    try {
      final res = await ref
          .read(apiClientProvider)
          .get('/bookings/${Uri.encodeComponent(widget.orderId)}/contact');
      if (mounted) {
        setState(() => _contact = res);
      }
    } catch (_) {}
  }

  Future<void> _callPhone(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openChat(RentalBooking booking) async {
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

  Future<void> _cancelOrder(RentalBooking booking) async {
    if (_cancelling) return;
    String reason = 'Changed my mind';
    const reasons = [
      'Changed my mind',
      'Found a better option',
      'Dates no longer work',
      'Ordered by mistake',
      'Other',
    ];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setModalState) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.brLg),
          title: Text('Cancel Order?', style: AppTypography.sectionTitle()),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Booked dates will be released and eligible refunds will be initiated.',
                style: AppTypography.bodySmall(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              RadioGroup<String>(
                groupValue: reason,
                onChanged: (val) {
                  if (val != null) setModalState(() => reason = val);
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final r in reasons)
                      RadioListTile<String>(
                        value: r,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(r, style: AppTypography.bodySmall()),
                      ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Keep Order'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(
                'Cancel Order',
                style: AppTypography.button(color: AppColors.dangerRed),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await ref
          .read(bookingsProvider.notifier)
          .cancelBooking(booking.id, reason: reason);
      await _loadContact();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Order cancelled.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to cancel: $e')),
      );
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookingsAsync = ref.watch(bookingsProvider);
    return bookingsAsync.when(
      loading: () => const Scaffold(
        backgroundColor: AppColors.background,
        body: ProductDetailSkeletonView(),
      ),
      error: (_, _) => Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: ErrorStateView(
            message: 'Unable to load rental details.',
            onRetry: () => ref.invalidate(bookingsStreamProvider),
          ),
        ),
      ),
      data: (list) {
        final booking = list.where((b) => b.id == widget.orderId).firstOrNull;
        if (booking == null) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: Column(
                children: [
                  AppHeaderBar(
                    title: 'Rental Details',
                    onBack: () => popOrGo(context, AppRoutes.bookings),
                  ),
                  const Expanded(
                    child: EmptyStateView(
                      icon: Icons.inventory_2_outlined,
                      title: 'Booking not found',
                      subtitle: 'This order may have been removed or belongs to another account.',
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final actions = resolveActionsForBooking(booking);
        final encodedId = Uri.encodeComponent(booking.id);
        final encodedProd = Uri.encodeComponent(booking.product.id);
        final startStr = DateFormat('dd MMM yyyy').format(booking.startDate);
        final endStr = DateFormat('dd MMM yyyy').format(booking.endDate);
        final providerName = (_contact?['providerName']?.toString() ?? '')
                .trim()
                .isNotEmpty
            ? _contact!['providerName'].toString().trim()
            : booking.product.ownerName;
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
                      title: 'Rental Details',
                      onBack: () => popOrGo(context, AppRoutes.bookings),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          4,
                          AppSpacing.screenHorizontal,
                          24,
                        ),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: AppRadius.brLg,
                              border: Border.all(color: AppColors.borderLight),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: SizedBox(
                                    width: 78,
                                    height: 78,
                                    child: HighQualityImage(
                                      source: booking.product.imageAsset,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        booking.product.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.cardTitle(),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '$startStr – $endStr',
                                        style: AppTypography.caption(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      StatusBadge(
                                        label: booking.rawStage.isNotEmpty
                                            ? booking.rawStage
                                                .replaceAll('_', ' ')
                                                .toUpperCase()
                                            : booking.status.name.toUpperCase(),
                                        tone: booking.isCancelled
                                            ? StatusBadgeTone.neutral
                                            : StatusBadgeTone.mint,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (booking.product.id.isNotEmpty)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () =>
                                    context.push('/product/$encodedProd'),
                                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                                label: const Text('View product'),
                              ),
                            ),
                          if (booking.isCancelled) ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.dangerSoft,
                                borderRadius: AppRadius.brLg,
                                border: Border.all(
                                  color: AppColors.dangerRed.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Order Cancelled',
                                    style: AppTypography.cardTitle(
                                      color: AppColors.dangerRed,
                                    ),
                                  ),
                                  if (booking.cancellationReason.isNotEmpty)
                                    Text(
                                      'Reason: ${booking.cancellationReason}',
                                      style: AppTypography.bodySmall(
                                        color: AppColors.dangerRed,
                                      ),
                                    ),
                                  if (booking.refundStatus.isNotEmpty)
                                    Text(
                                      'Refund: ${booking.refundStatus.replaceAll('_', ' ')}',
                                      style: AppTypography.caption(
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          // Provider card (privacy scoped)
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: AppRadius.brLg,
                              border: Border.all(color: AppColors.borderLight),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: AppColors.surfaceTile,
                                  child: Text(
                                    providerName.isNotEmpty
                                        ? providerName[0].toUpperCase()
                                        : 'P',
                                    style: AppTypography.cardTitle(
                                      color: AppColors.primaryBlue,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        providerName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.cardTitle(),
                                      ),
                                      Text(
                                        'Rental Provider',
                                        style: AppTypography.caption(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (providerPhone.isNotEmpty)
                                  IconButton(
                                    tooltip: 'Call provider',
                                    onPressed: () => _callPhone(providerPhone),
                                    icon: const Icon(
                                      Icons.call_rounded,
                                      color: AppColors.primaryBlue,
                                    ),
                                  ),
                                IconButton(
                                  tooltip: 'Chat with provider',
                                  onPressed: () => _openChat(booking),
                                  icon: const Icon(
                                    Icons.chat_bubble_rounded,
                                    color: AppColors.primaryBlue,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          // Price breakdown
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: AppRadius.brLg,
                              border: Border.all(color: AppColors.borderLight),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Price Breakdown',
                                  style: AppTypography.cardTitle(),
                                ),
                                const SizedBox(height: 10),
                                _PriceRow('Rental', CurrencyFormatter.format(booking.subtotal)),
                                _PriceRow('Security Deposit', CurrencyFormatter.format(booking.securityDeposit)),
                                if (booking.deliveryFee > 0)
                                  _PriceRow('Delivery', CurrencyFormatter.format(booking.deliveryFee)),
                                if (booking.taxAmount > 0)
                                  _PriceRow('Taxes', CurrencyFormatter.format(booking.taxAmount)),
                                if (booking.discountAmount > 0)
                                  _PriceRow('Discount', '-${CurrencyFormatter.format(booking.discountAmount)}'),
                                const Divider(height: 20),
                                _PriceRow(
                                  'Total',
                                  CurrencyFormatter.format(booking.totalPaid),
                                  bold: true,
                                ),
                                const SizedBox(height: 6),
                                _PriceRow(
                                  'Payment Status',
                                  booking.resolvedPaymentStatus.label,
                                ),
                              ],
                            ),
                          ),
                          if (booking.address.addressLine.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: AppRadius.brLg,
                                border: Border.all(color: AppColors.borderLight),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Delivery Address',
                                    style: AppTypography.cardTitle(),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    booking.address.addressLine,
                                    style: AppTypography.bodySmall(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    // Action bar strictly driven by resolveActionsForBooking
                    if (actions.showTrack ||
                        actions.showTrackReturn ||
                        actions.showCancel ||
                        actions.showReturn ||
                        actions.showInvoice)
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
                        decoration: const BoxDecoration(
                          color: AppColors.surface,
                          border: Border(top: BorderSide(color: AppColors.borderLight)),
                        ),
                        child: Row(
                          children: [
                            if (actions.showTrack || actions.showTrackReturn)
                              Expanded(
                                child: PrimaryPillButton(
                                  label: actions.showTrackReturn
                                      ? 'Track Return'
                                      : 'Track',
                                  onPressed: () =>
                                      context.push('/tracking/$encodedId'),
                                ),
                              ),
                            if (actions.showInvoice)
                              Expanded(
                                child: PrimaryPillButton(
                                  label: 'View Invoice',
                                  onPressed: () =>
                                      context.push('/invoice/$encodedId'),
                                ),
                              ),
                            if (actions.showReturn) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedPillButton(
                                  label: 'Return',
                                  onPressed: () => context.push(
                                    '/return/$encodedId',
                                  ),
                                ),
                              ),
                            ],
                            if (actions.showCancel) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.dangerRed,
                                    side: const BorderSide(
                                      color: AppColors.dangerRed,
                                    ),
                                    minimumSize: const Size(0, 48),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                  onPressed: _cancelling
                                      ? null
                                      : () => _cancelOrder(booking),
                                  child: const Text('Cancel'),
                                ),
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
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: bold
                ? AppTypography.cardTitle()
                : AppTypography.bodySmall(color: AppColors.textSecondary),
          ),
          Text(
            value,
            style: bold
                ? AppTypography.cardTitle(color: AppColors.primaryBlue)
                : AppTypography.bodySmall(),
          ),
        ],
      ),
    );
  }
}
