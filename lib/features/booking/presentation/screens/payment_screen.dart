import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/app_validators.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../routes.dart';
import '../../../account/domain/account_models.dart';
import '../../../account/presentation/providers/account_provider.dart';
import '../../domain/booking.dart';
import '../providers/booking_provider.dart';

/// Screen 11: Payment Screen matching `sheet_09_12_booking.jpg` Col 3.
class PaymentScreen extends ConsumerStatefulWidget {
  const PaymentScreen({super.key});

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  late final TextEditingController _upiController;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    final primaryUpi = ref
        .read(paymentMethodsProvider)
        .where((m) => m.isPrimary && m.kind == SavedPaymentKind.upi)
        .firstOrNull;
    final draftUpi = ref.read(bookingDraftProvider).upiId;
    _upiController = TextEditingController(
      text: primaryUpi != null ? primaryUpi.title : draftUpi,
    );
  }

  @override
  void dispose() {
    _upiController.dispose();
    super.dispose();
  }

  Future<void> _payNow(BookingDraft draft) async {
    if (_isProcessing) return;
    if (draft.address.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or add a delivery address first.'),
        ),
      );
      return;
    }
    if (draft.paymentMethod == PaymentMethodType.upi) {
      final upiErr = AppValidators.upi(_upiController.text);
      if (upiErr != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(upiErr)),
        );
        return;
      }
      final upiText = _upiController.text.trim();
      final existing = ref.read(paymentMethodsProvider);
      if (!existing.any((m) =>
          m.kind == SavedPaymentKind.upi &&
          m.title.toLowerCase() == upiText.toLowerCase())) {
        try {
          await ref.read(paymentMethodsProvider.notifier).addMethod(
                SavedPaymentMethod(
                  id: 'pm_${DateTime.now().millisecondsSinceEpoch}',
                  title: upiText,
                  subtitle: 'Saved UPI ID',
                  kind: SavedPaymentKind.upi,
                  isPrimary: true,
                ),
              );
        } catch (_) {
          // Non-fatal during checkout; user can still save via Payment Methods screen.
        }
      }
    }
    setState(() => _isProcessing = true);
    try {
      final created =
          await ref.read(bookingsProvider.notifier).completeCheckout(draft);

      // Razorpay order creation hook: attempts gateway order if server keys are set,
      // otherwise preserves server-validated booking ready for gateway completion.
      try {
        await ref.read(paymentRepositoryProvider).createOrder(bookingId: created.id);
      } on ApiException catch (e) {
        if (e.statusCode != 503) rethrow;
      }

      if (!mounted) return;
      context.go('/confirmation/${Uri.encodeComponent(created.id)}');
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Booking could not be completed. Please try again.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(bookingDraftProvider);
    final isWakingServer = ref.watch(serverWakeupProvider);
    final runtimeCfg =
        ref.watch(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
    if (draft.product == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: AppSpacing.screenPadding,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No active booking draft found.'),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: () => context.go(AppRoutes.home),
                    child: const Text('Back to Home'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final effectiveDraft = draft;

    final totalText = CurrencyFormatter.format(effectiveDraft.totalPayable);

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
                  title: 'Payment',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.checkout);
                    }
                  },
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      6,
                      AppSpacing.screenHorizontal,
                      16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 18,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.lavenderPayable,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Total Payable',
                                style: AppTypography.cardTitle().copyWith(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                totalText,
                                style: AppTypography.priceHero().copyWith(
                                  fontSize: 30,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Select Payment Method',
                          style: AppTypography.sectionTitle().copyWith(
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _PaymentMethodCard(
                          selected: effectiveDraft.paymentMethod ==
                              PaymentMethodType.upi,
                          onTap: () => ref
                              .read(bookingDraftProvider.notifier)
                              .setPaymentMethod(PaymentMethodType.upi),
                          leading: SvgPicture.asset(
                            AppAssets.upiLogoSvg,
                            width: 22,
                            height: 18,
                          ),
                          title: 'UPI',
                          expandedContent: effectiveDraft.paymentMethod ==
                                  PaymentMethodType.upi
                              ? Padding(
                                  padding: const EdgeInsets.only(
                                    left: 26,
                                    top: 10,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceSubtle,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _upiController,
                                            onChanged: (v) => ref
                                                .read(
                                                  bookingDraftProvider.notifier,
                                                )
                                                .setUpiId(v),
                                            style: AppTypography.body().copyWith(
                                              fontSize: 13.5,
                                            ),
                                            decoration: const InputDecoration(
                                              border: InputBorder.none,
                                              isDense: true,
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                vertical: 10,
                                              ),
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          AppValidators.upi(_upiController.text) ==
                                                  null
                                              ? Icons.check_circle_rounded
                                              : Icons.error_outline_rounded,
                                          size: 20,
                                          color: AppValidators.upi(
                                                      _upiController.text) ==
                                                  null
                                              ? AppColors.tealAccent
                                              : AppColors.textMuted,
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(height: 10),
                        _PaymentMethodCard(
                          selected: effectiveDraft.paymentMethod ==
                              PaymentMethodType.card,
                          onTap: () => ref
                              .read(bookingDraftProvider.notifier)
                              .setPaymentMethod(PaymentMethodType.card),
                          leading: const Icon(
                            Icons.credit_card_outlined,
                            size: 20,
                            color: AppColors.primaryDark,
                          ),
                          title: 'Credit / Debit Card',
                        ),
                        const SizedBox(height: 10),
                        _PaymentMethodCard(
                          selected: effectiveDraft.paymentMethod ==
                              PaymentMethodType.netBanking,
                          onTap: () => ref
                              .read(bookingDraftProvider.notifier)
                              .setPaymentMethod(PaymentMethodType.netBanking),
                          leading: const Icon(
                            Icons.account_balance_outlined,
                            size: 20,
                            color: AppColors.primaryDark,
                          ),
                          title: 'Net Banking',
                        ),
                        const SizedBox(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.lock_outline_rounded,
                              size: 15,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '100% Secure Payment',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodySmall(
                                  color: AppColors.textSecondary,
                                ).copyWith(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    8,
                    AppSpacing.screenHorizontal,
                    16,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isProcessing && isWakingServer) ...[
                        Text(
                          'Confirming booking with secure server...',
                          style: AppTypography.caption(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      PrimaryPillButton(
                        label: runtimeCfg.instantUpiCheckout
                            ? 'Pay $totalText'
                            : 'Confirm Booking $totalText',
                        showTrailingArrow: true,
                        isLoading: _isProcessing,
                        onPressed: effectiveDraft.product == null
                            ? null
                            : () => _payNow(effectiveDraft),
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
  }
}

class _PaymentMethodCard extends StatelessWidget {
  const _PaymentMethodCard({
    required this.selected,
    required this.onTap,
    required this.leading,
    required this.title,
    this.expandedContent,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final Widget? expandedContent;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.primaryBlue : AppColors.borderLight,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _RadioCircle(selected: selected),
                const SizedBox(width: 10),
                leading,
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.cardTitle().copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            ?expandedContent,
          ],
        ),
      ),
    );
  }
}

class _RadioCircle extends StatelessWidget {
  const _RadioCircle({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? AppColors.primaryDark : AppColors.textMuted,
          width: 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: selected
          ? Container(
              width: 9,
              height: 9,
              decoration: const BoxDecoration(
                color: AppColors.primaryDark,
                shape: BoxShape.circle,
              ),
            )
          : null,
    );
  }
}
