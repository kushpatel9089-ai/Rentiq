import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../domain/booking_actions.dart';
import '../providers/booking_provider.dart';

/// Compact Return Request screen:
/// - Smaller, crisp typography sized for small phones.
/// - Disables dates before the booking's delivery/start date.
/// - Allows selecting any date from delivery date onward (early returns keep
///   original booked end date with ₹0 fee / ₹0 refund; late returns charge
///   50% of daily rental rate per calendar day after booked end date).
class ReturnRequestScreen extends ConsumerStatefulWidget {
  const ReturnRequestScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<ReturnRequestScreen> createState() =>
      _ReturnRequestScreenState();
}

class _ReturnRequestScreenState extends ConsumerState<ReturnRequestScreen> {
  DateTime? _selectedReturnDate;
  String _returnMode = 'provider_pickup';
  String _timeSlot = '10:00 AM - 02:00 PM';
  final _reasonCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  Future<void> _submit(DateTime returnDate) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      final dateIso = DateFormat('yyyy-MM-dd').format(returnDate);
      await ref.read(apiClientProvider).post(
        '/bookings/${Uri.encodeComponent(widget.orderId)}/return-request',
        body: {
          'returnDate': dateIso,
          'returnTimeSlot': _timeSlot,
          'returnMode': _returnMode,
          'reason': _reasonCtrl.text.trim(),
          'conditionNotes': _notesCtrl.text.trim(),
        },
      );
      ref.invalidate(bookingsStreamProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Return request submitted!')),
      );
      popOrGo(context, AppRoutes.bookings);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not submit return request: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final policy =
        ref.watch(runtimeAppConfigProvider).value?.returnPolicy ?? const {};
    final latePct = (policy['lateFeePercentOfDailyRate'] as num?)?.toInt() ?? 50;
    final maxWindowDays =
        (policy['maxReturnWindowDays'] as num?)?.toInt() ?? 15;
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
            message: 'Unable to load booking.',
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
                    title: 'Request Return',
                    onBack: () => popOrGo(context, AppRoutes.bookings),
                  ),
                  const Expanded(
                    child: EmptyStateView(
                      icon: Icons.assignment_return_outlined,
                      title: 'Order not found',
                      subtitle: 'Could not find this booking.',
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final minDate = _dateOnly(booking.startDate);
        final bookedEnd = _dateOnly(booking.endDate);
        final maxDate = bookedEnd.add(Duration(days: maxWindowDays));
        final today = _dateOnly(DateTime.now());
        final windowClosed = today.isAfter(maxDate);
        final defaultReturn = today.isBefore(minDate)
            ? minDate
            : (today.isAfter(maxDate) ? maxDate : today);
        final returnDate = _selectedReturnDate != null &&
                !_selectedReturnDate!.isBefore(minDate) &&
                !_selectedReturnDate!.isAfter(maxDate)
            ? _selectedReturnDate!
            : defaultReturn;

        final adj = computeReturnAdjustmentClient(
          rentalEndDate: bookedEnd,
          returnDate: returnDate,
          dailyRate: booking.product.dailyPrice,
          lateFeePercentOfDailyRate: latePct,
        );

        final labelStyle = AppTypography.bodySmall(
          color: AppColors.textPrimary,
        ).copyWith(fontSize: 12.5, fontWeight: FontWeight.w600);
        final subStyle = AppTypography.caption(
          color: AppColors.textSecondary,
        ).copyWith(fontSize: 11.5);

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
                      title: 'Request Return',
                      onBack: () => popOrGo(context, AppRoutes.bookings),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.screenHorizontal,
                          vertical: 8,
                        ),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: AppRadius.brLg,
                              border: Border.all(color: AppColors.borderLight),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  booking.product.name,
                                  style: labelStyle.copyWith(fontSize: 13.5),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Booked: ${DateFormat('dd MMM yyyy').format(minDate)} – ${DateFormat('dd MMM yyyy').format(bookedEnd)}',
                                  style: subStyle,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Daily rate: ${CurrencyFormatter.format(booking.product.dailyPrice)}/day',
                                  style: subStyle,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (windowClosed) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: AppColors.dangerSoft,
                                borderRadius: AppRadius.brLg,
                                border: Border.all(
                                  color: AppColors.dangerRed.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                'The $maxWindowDays-day return window ended on ${DateFormat('dd MMM yyyy').format(maxDate)}. Please contact support to arrange return.',
                                style: subStyle.copyWith(
                                  color: AppColors.dangerRed,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          ListTile(
                            dense: true,
                            enabled: !windowClosed,
                            tileColor: AppColors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.brLg,
                              side: const BorderSide(color: AppColors.borderLight),
                            ),
                            leading: const Icon(
                              Icons.calendar_today_rounded,
                              size: 18,
                              color: AppColors.primaryBlue,
                            ),
                            title: Text('Return date', style: labelStyle),
                            subtitle: Text(
                              DateFormat('dd MMM yyyy').format(returnDate),
                              style: subStyle.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                            ),
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: returnDate,
                                firstDate: minDate,
                                lastDate: maxDate,
                              );
                              if (picked != null) {
                                setState(
                                  () => _selectedReturnDate = _dateOnly(picked),
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 10),
                          Text('Handover option', style: labelStyle),
                          const SizedBox(height: 4),
                          RadioGroup<String>(
                            groupValue: _returnMode,
                            onChanged: (v) {
                              if (v != null) setState(() => _returnMode = v);
                            },
                            child: Column(
                              children: [
                                RadioListTile<String>(
                                  dense: true,
                                  tileColor: AppColors.surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: AppRadius.brLg,
                                  ),
                                  value: 'provider_pickup',
                                  title: Text(
                                    'Provider pickup',
                                    style: labelStyle.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                RadioListTile<String>(
                                  dense: true,
                                  tileColor: AppColors.surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: AppRadius.brLg,
                                  ),
                                  value: 'self_handover',
                                  title: Text(
                                    'Self handover to provider',
                                    style: labelStyle.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            initialValue: _timeSlot,
                            style: labelStyle.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: 'Preferred time slot',
                              labelStyle: subStyle,
                              filled: true,
                              fillColor: AppColors.surface,
                              border: OutlineInputBorder(
                                borderRadius: AppRadius.brLg,
                              ),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: '10:00 AM - 02:00 PM',
                                child: Text('10:00 AM - 02:00 PM'),
                              ),
                              DropdownMenuItem(
                                value: '02:00 PM - 06:00 PM',
                                child: Text('02:00 PM - 06:00 PM'),
                              ),
                              DropdownMenuItem(
                                value: '06:00 PM - 09:00 PM',
                                child: Text('06:00 PM - 09:00 PM'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _timeSlot = v);
                            },
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _reasonCtrl,
                            style: labelStyle.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: 'Reason (optional)',
                              labelStyle: subStyle,
                              filled: true,
                              fillColor: AppColors.surface,
                              border: OutlineInputBorder(
                                borderRadius: AppRadius.brLg,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _notesCtrl,
                            maxLines: 2,
                            style: labelStyle.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: 'Product condition notes',
                              labelStyle: subStyle,
                              filled: true,
                              fillColor: AppColors.surface,
                              border: OutlineInputBorder(
                                borderRadius: AppRadius.brLg,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: adj.isLate
                                  ? AppColors.dangerSoft
                                  : AppColors.mintSoft,
                              borderRadius: AppRadius.brLg,
                              border: Border.all(
                                color: adj.isLate
                                    ? AppColors.dangerRed.withValues(alpha: 0.35)
                                    : AppColors.borderLight,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (adj.isLate) ...[
                                  Text(
                                    'Late return: ${adj.lateDays} day${adj.lateDays == 1 ? '' : 's'} after ${DateFormat('dd MMM').format(bookedEnd)}',
                                    style: labelStyle.copyWith(
                                      color: AppColors.dangerRed,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Late fee ($latePct% of daily rate/day): ${CurrencyFormatter.format(adj.lateFeeAmount)}',
                                    style: subStyle.copyWith(
                                      color: AppColors.dangerRed,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ] else ...[
                                  Text(
                                    'No late fee (${DateFormat('dd MMM').format(returnDate)} is within your booked period)',
                                    style: labelStyle.copyWith(
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Your original booked end date (${DateFormat('dd MMM yyyy').format(bookedEnd)}) and rental pricing remain unchanged.',
                                    style: subStyle,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenHorizontal,
                        10,
                        AppSpacing.screenHorizontal,
                        12,
                      ),
                      decoration: const BoxDecoration(
                        color: AppColors.surface,
                        border: Border(
                          top: BorderSide(color: AppColors.borderLight),
                        ),
                      ),
                      child: PrimaryPillButton(
                        label: _submitting
                            ? 'Submitting...'
                            : (windowClosed
                                ? 'Return Window Closed'
                                : (adj.isLate
                                    ? 'Confirm Return · Fee ${CurrencyFormatter.format(adj.lateFeeAmount)}'
                                    : 'Confirm Return Request')),
                        isLoading: _submitting,
                        onPressed: (_submitting || windowClosed)
                            ? null
                            : () => _submit(returnDate),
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
