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

/// Return Request screen supporting early returns, handover mode choice,
/// condition notes, and % of daily rate adjustment preview.
class ReturnRequestScreen extends ConsumerStatefulWidget {
  const ReturnRequestScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<ReturnRequestScreen> createState() =>
      _ReturnRequestScreenState();
}

class _ReturnRequestScreenState extends ConsumerState<ReturnRequestScreen> {
  DateTime _returnDate = DateTime.now();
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

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      final dateIso = DateFormat('yyyy-MM-dd').format(_returnDate);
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
    final earlyPct = (policy['earlyReturnRefundPercent'] as num?)?.toInt() ?? 0;
    final latePct = (policy['lateFeePercentOfDailyRate'] as num?)?.toInt() ?? 100;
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

        final adj = computeReturnAdjustmentClient(
          rentalEndDate: booking.endDate,
          returnDate: _returnDate,
          dailyRate: booking.product.dailyPrice,
          earlyReturnRefundPercent: earlyPct,
          lateFeePercentOfDailyRate: latePct,
        );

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
                        padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
                        children: [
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
                                Text(booking.product.name, style: AppTypography.cardTitle()),
                                const SizedBox(height: 4),
                                Text(
                                  'Scheduled end: ${DateFormat('dd MMM yyyy').format(booking.endDate)}',
                                  style: AppTypography.caption(color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          ListTile(
                            tileColor: AppColors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.brLg,
                              side: const BorderSide(color: AppColors.borderLight),
                            ),
                            leading: const Icon(Icons.calendar_today_rounded, color: AppColors.primaryBlue),
                            title: Text('Return date', style: AppTypography.cardTitle()),
                            subtitle: Text(DateFormat('dd MMM yyyy').format(_returnDate)),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _returnDate,
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now().add(const Duration(days: 60)),
                              );
                              if (picked != null) setState(() => _returnDate = picked);
                            },
                          ),
                          const SizedBox(height: 14),
                          Text('Handover option', style: AppTypography.cardTitle()),
                          const SizedBox(height: 6),
                          RadioGroup<String>(
                            groupValue: _returnMode,
                            onChanged: (v) {
                              if (v != null) setState(() => _returnMode = v);
                            },
                            child: Column(
                              children: [
                                RadioListTile<String>(
                                  tileColor: AppColors.surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: AppRadius.brLg,
                                  ),
                                  value: 'provider_pickup',
                                  title: const Text('Provider pickup'),
                                ),
                                const SizedBox(height: 6),
                                RadioListTile<String>(
                                  tileColor: AppColors.surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: AppRadius.brLg,
                                  ),
                                  value: 'self_handover',
                                  title: const Text('Self handover to provider'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          DropdownButtonFormField<String>(
                            initialValue: _timeSlot,
                            decoration: InputDecoration(
                              labelText: 'Preferred time slot',
                              filled: true,
                              fillColor: AppColors.surface,
                              border: OutlineInputBorder(borderRadius: AppRadius.brLg),
                            ),
                            items: const [
                              DropdownMenuItem(value: '10:00 AM - 02:00 PM', child: Text('10:00 AM - 02:00 PM')),
                              DropdownMenuItem(value: '02:00 PM - 06:00 PM', child: Text('02:00 PM - 06:00 PM')),
                              DropdownMenuItem(value: '06:00 PM - 09:00 PM', child: Text('06:00 PM - 09:00 PM')),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _timeSlot = v);
                            },
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _reasonCtrl,
                            decoration: InputDecoration(
                              labelText: 'Reason (optional)',
                              filled: true,
                              fillColor: AppColors.surface,
                              border: OutlineInputBorder(borderRadius: AppRadius.brLg),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _notesCtrl,
                            maxLines: 3,
                            decoration: InputDecoration(
                              labelText: 'Product condition notes',
                              filled: true,
                              fillColor: AppColors.surface,
                              border: OutlineInputBorder(borderRadius: AppRadius.brLg),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: adj.isLate ? AppColors.dangerSoft : AppColors.mintSoft,
                              borderRadius: AppRadius.brLg,
                            ),
                            child: Text(
                              adj.isLate
                                  ? 'Late return (${adj.daysDelta} day(s)) · Estimated late fee: ${CurrencyFormatter.format(adj.lateFeeAmount)} ($latePct% of daily rate/day)'
                                  : (adj.isEarly
                                      ? 'Early return (${adj.daysDelta.abs()} day(s) early) · Estimated refund: ${CurrencyFormatter.format(adj.earlyRefundAmount)} ($earlyPct% of daily rate/day)'
                                      : 'On-time return · ₹0 late fee.'),
                              style: AppTypography.bodySmall(
                                color: adj.isLate ? AppColors.dangerRed : AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
                      decoration: const BoxDecoration(
                        color: AppColors.surface,
                        border: Border(top: BorderSide(color: AppColors.borderLight)),
                      ),
                      child: PrimaryPillButton(
                        label: _submitting ? 'Submitting...' : 'Confirm Return Request',
                        isLoading: _submitting,
                        onPressed: _submitting ? null : _submit,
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
