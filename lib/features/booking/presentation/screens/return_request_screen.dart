import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/date_input_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../domain/booking_actions.dart';
import '../providers/booking_provider.dart';

/// Compact Request Return screen:
/// - Accessible ONLY when order is Delivered/Active (friendly guard otherwise).
/// - Uses AppTextStyles compact scale so everything fits cleanly on small phones.
/// - Two-way synced calendar + auto-formatted typed date (`d/M/yyyy`).
/// - Selectable from max(today, deliveryDate) up to bookedEnd + maxLateDays (default 7).
/// - Live whole-rupee late fee (50% of booking's daily rate snapshot).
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
  final _dateCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String? _dateError;
  bool _submitting = false;

  @override
  void dispose() {
    _dateCtrl.dispose();
    _reasonCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  String _formatTypedDate(DateTime dt) => DateFormat('d/M/yyyy').format(dt);

  String _friendlyError(Object err) {
    final raw = err.toString().toLowerCase();
    if (raw.contains('409') || raw.contains('while order is')) {
      return 'Returns can only be requested after your order is delivered.';
    }
    if (raw.contains('within') && raw.contains('days')) {
      return 'Please pick a return date within the allowed return window.';
    }
    if (raw.contains('before the delivery')) {
      return 'Return date cannot be before your delivery date.';
    }
    if (raw.contains('socket') || raw.contains('timeout') || raw.contains('network')) {
      return 'No internet connection. Please check your network and try again.';
    }
    return 'Could not submit your return request right now. Please try again.';
  }

  Future<void> _submit(DateTime returnDate) async {
    if (_submitting || _dateError != null) return;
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
        SnackBar(content: Text(_friendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _onTypedDateChanged(
    String raw, {
    required DateTime minDate,
    required DateTime maxDate,
  }) {
    final parsed = parseSmartDate(raw);
    if (raw.trim().isEmpty) {
      setState(() => _dateError = 'Enter a return date.');
      return;
    }
    if (!parsed.isValid || parsed.date == null) {
      setState(
        () => _dateError =
            parsed.error ?? 'Enter a valid date (e.g. 16/1/2027).',
      );
      return;
    }
    final d = _dateOnly(parsed.date!);
    if (d.isBefore(minDate)) {
      setState(
        () => _dateError =
            'Date cannot be before ${DateFormat('dd MMM yyyy').format(minDate)}.',
      );
      return;
    }
    if (d.isAfter(maxDate)) {
      setState(
        () => _dateError =
            'Date cannot be after ${DateFormat('dd MMM yyyy').format(maxDate)}.',
      );
      return;
    }
    setState(() {
      _dateError = null;
      _selectedReturnDate = d;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(runtimeAppConfigProvider).value;
    final legacyPol = cfg?.returnPolicy ?? const {};
    final latePct = (legacyPol['lateFeePercentOfDailyRate'] as num?)?.toInt() ?? 50;
    final maxLateDays =
        (legacyPol['maxLateDays'] as num?)?.toInt() ??
            (legacyPol['maxReturnWindowDays'] as num?)?.toInt() ??
            7;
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

        final actions = resolveActionsForBooking(booking);
        if (!actions.showReturn) {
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
                      icon: Icons.schedule_rounded,
                      title: 'Return not available yet',
                      subtitle:
                          'Returns can only be requested once your order has been delivered.',
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final deliveryDay = _dateOnly(booking.startDate);
        final today = _dateOnly(DateTime.now());
        final minDate = today.isAfter(deliveryDay) ? today : deliveryDay;
        final bookedEnd = _dateOnly(booking.endDate);
        final maxDate = bookedEnd.add(Duration(days: maxLateDays));
        final windowClosed = today.isAfter(maxDate);
        final defaultReturn = today.isBefore(minDate)
            ? minDate
            : (today.isAfter(maxDate) ? maxDate : today);
        final returnDate = _selectedReturnDate != null &&
                !_selectedReturnDate!.isBefore(minDate) &&
                !_selectedReturnDate!.isAfter(maxDate)
            ? _selectedReturnDate!
            : defaultReturn;

        if (_dateCtrl.text.isEmpty && _dateError == null) {
          _dateCtrl.text = _formatTypedDate(returnDate);
        }

        final adj = computeReturnAdjustmentClient(
          rentalEndDate: bookedEnd,
          returnDate: returnDate,
          dailyRate: booking.product.dailyPrice,
          lateFeePercentOfDailyRate: latePct,
        );

        final labelStyle = AppTextStyles.bodyMedium.copyWith(fontSize: 12);
        final subStyle = AppTextStyles.caption.copyWith(fontSize: 11);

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
                          vertical: 6,
                        ),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: AppRadius.brMd,
                              border: Border.all(color: AppColors.borderLight),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  booking.product.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.cardTitle
                                      .copyWith(fontSize: 13),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Booked: ${DateFormat('dd MMM yyyy').format(deliveryDay)} – ${DateFormat('dd MMM yyyy').format(bookedEnd)}',
                                  style: subStyle,
                                ),
                                Text(
                                  'Daily rate: ${CurrencyFormatter.format(booking.product.dailyPrice)}/day',
                                  style: subStyle,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (windowClosed) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.dangerSoft,
                                borderRadius: AppRadius.brMd,
                                border: Border.all(
                                  color:
                                      AppColors.dangerRed.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                'The $maxLateDays-day late return window ended on ${DateFormat('dd MMM yyyy').format(maxDate)}. Please contact support.',
                                style: subStyle.copyWith(
                                  color: AppColors.dangerRed,
                                ),
                              ),
                            ),
                          ],
                          Text('Return date', style: labelStyle),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _dateCtrl,
                                  enabled: !windowClosed,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    SmartDateInputFormatter(),
                                  ],
                                  onChanged: (v) => _onTypedDateChanged(
                                    v,
                                    minDate: minDate,
                                    maxDate: maxDate,
                                  ),
                                  style: labelStyle,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    hintText: 'd/M/yyyy',
                                    errorText: _dateError,
                                    filled: true,
                                    fillColor: AppColors.surface,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: AppRadius.brMd,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: 'Pick return date',
                                onPressed: windowClosed
                                    ? null
                                    : () async {
                                        final picked = await showDatePicker(
                                          context: context,
                                          initialDate: returnDate,
                                          firstDate: minDate,
                                          lastDate: maxDate,
                                        );
                                        if (picked != null) {
                                          final d = _dateOnly(picked);
                                          setState(() {
                                            _selectedReturnDate = d;
                                            _dateError = null;
                                            _dateCtrl.text =
                                                _formatTypedDate(d);
                                          });
                                        }
                                      },
                                icon: const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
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
                                  contentPadding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  tileColor: AppColors.surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: AppRadius.brMd,
                                  ),
                                  value: 'provider_pickup',
                                  title: Text('Provider pickup', style: labelStyle),
                                ),
                                const SizedBox(height: 4),
                                RadioListTile<String>(
                                  dense: true,
                                  contentPadding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  tileColor: AppColors.surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: AppRadius.brMd,
                                  ),
                                  value: 'self_handover',
                                  title: Text(
                                    'Self handover to provider',
                                    style: labelStyle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: _timeSlot,
                            style: labelStyle,
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: 'Preferred time slot',
                              labelStyle: subStyle,
                              filled: true,
                              fillColor: AppColors.surface,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: AppRadius.brMd,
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
                          const SizedBox(height: 8),
                          TextField(
                            controller: _reasonCtrl,
                            style: labelStyle,
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: 'Reason (optional)',
                              labelStyle: subStyle,
                              filled: true,
                              fillColor: AppColors.surface,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: AppRadius.brMd,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _notesCtrl,
                            maxLines: 2,
                            style: labelStyle,
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: 'Product condition notes',
                              labelStyle: subStyle,
                              filled: true,
                              fillColor: AppColors.surface,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: AppRadius.brMd,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: adj.isLate
                                  ? AppColors.dangerSoft
                                  : AppColors.mintSoft,
                              borderRadius: AppRadius.brMd,
                              border: Border.all(
                                color: adj.isLate
                                    ? AppColors.dangerRed.withValues(alpha: 0.3)
                                    : AppColors.borderLight,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (adj.isLate) ...[
                                  Text(
                                    'Late fee: ${adj.lateDays} day${adj.lateDays == 1 ? '' : 's'} × ${CurrencyFormatter.format(adj.perDayLateFee)} = ${CurrencyFormatter.format(adj.lateFeeAmount)}',
                                    style: labelStyle.copyWith(
                                      color: AppColors.dangerRed,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Calculated at $latePct% of daily rate/day after ${DateFormat('dd MMM yyyy').format(bookedEnd)} (deducted from deposit refund).',
                                    style: subStyle.copyWith(
                                      color: AppColors.dangerRed,
                                    ),
                                  ),
                                ] else ...[
                                  Text(
                                    'No late fee (${DateFormat('dd MMM yyyy').format(returnDate)} is within your booked period)',
                                    style: labelStyle,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Original booked end date (${DateFormat('dd MMM yyyy').format(bookedEnd)}) and rental pricing remain unchanged.',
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
                        8,
                        AppSpacing.screenHorizontal,
                        10,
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
                        onPressed:
                            (_submitting || windowClosed || _dateError != null)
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
