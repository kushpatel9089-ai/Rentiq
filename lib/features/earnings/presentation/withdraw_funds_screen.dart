import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/services/api_client.dart';
import '../../../core/services/runtime_config_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_input_field.dart';
import '../../../core/widgets/provider_pills.dart';
import '../../../routes/app_router.dart';
import '../../profile/providers/profile_provider.dart';
import '../domain/withdrawal_models.dart';
import '../providers/earnings_provider.dart';

/// Withdraw Funds screen with balance cards, destination selector, validation & history.
class WithdrawFundsScreen extends ConsumerStatefulWidget {
  const WithdrawFundsScreen({super.key});

  @override
  ConsumerState<WithdrawFundsScreen> createState() =>
      _WithdrawFundsScreenState();
}

class _WithdrawFundsScreenState extends ConsumerState<WithdrawFundsScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _amountCtrl = TextEditingController();
  final FocusNode _amountFocus = FocusNode();

  PayoutDestinationKind _destinationKind = PayoutDestinationKind.bank;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    // Warm up Render server early to avoid cold-start delay on Withdraw tap.
    if (Firebase.apps.isNotEmpty) {
      unawaited(
        ref
            .read(apiClientProvider)
            .get('/health')
            .timeout(const Duration(seconds: 8))
            .catchError((_) => <String, dynamic>{}),
      );
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _onWithdrawTap(int availableBalance, String destination) async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final amount =
        int.tryParse(_amountCtrl.text.replaceAll(RegExp('[^0-9]'), '')) ?? 0;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Confirm Withdrawal', style: AppTextStyles.screenTitle),
        content: Text(
          'Transfer ${CurrencyFormatter.format(amount)} to $destination?',
          style: AppTextStyles.bodyRegular,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(
              'Cancel',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(
              'Confirm Withdraw',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.primaryDark,
                fontVariations: const [FontVariation('wght', 700)],
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSubmitting = true);
    try {
      final created = await ref.read(withdrawalHistoryProvider.notifier).withdraw(
            amount: amount,
            destination: destination,
            kind: _destinationKind,
          );
      if (!mounted) return;
      _amountCtrl.clear();
      await _showSuccessSheet(created);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _showSuccessSheet(WithdrawalRecord record) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderSubtle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: AppColors.mintSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 30,
                  color: AppColors.mintDeep,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Withdrawal Initiated!',
                style: AppTextStyles.screenTitle,
              ),
              const SizedBox(height: 4),
              Text(
                '${CurrencyFormatter.format(record.amount)} to ${record.destination}',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyRegular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    _DetailKvRow(
                      label: 'Transaction ID',
                      value: record.transactionId,
                    ),
                    const SizedBox(height: 8),
                    _DetailKvRow(
                      label: 'Estimated Arrival',
                      value: record.estimatedArrival,
                    ),
                    const SizedBox(height: 8),
                    _DetailKvRow(
                      label: 'Status',
                      value: record.statusLabel,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              ProviderPrimaryButton(
                label: 'Done',
                onPressed: () => Navigator.of(sheetCtx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showRecordDetailSheet(WithdrawalRecord record) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.borderSubtle,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      CurrencyFormatter.format(record.amount),
                      style: AppTextStyles.screenTitle.copyWith(fontSize: 22),
                    ),
                  ),
                  _WithdrawalStatusChip(status: record.status),
                ],
              ),
              const SizedBox(height: 14),
              _DetailKvRow(label: 'Transaction ID', value: record.transactionId),
              const SizedBox(height: 8),
              _DetailKvRow(label: 'Destination', value: record.destination),
              const SizedBox(height: 8),
              _DetailKvRow(label: 'Requested On', value: record.dateLabel),
              const SizedBox(height: 8),
              _DetailKvRow(label: 'Arrival Info', value: record.estimatedArrival),
              if (record.failureReason != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.dangerSoft,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                  child: Text(
                    record.failureReason!,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              ProviderPrimaryButton(
                label: 'Close',
                onPressed: () => Navigator.of(sheetCtx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final earnings = ref.watch(earningsProvider);
    final profile = ref.watch(profileProvider);
    final historyAsync = ref.watch(withdrawalHistoryProvider);
    final minWithdrawal =
        ref.watch(runtimeAppConfigProvider).value?.minWithdrawalAmount ??
            AppConstants.minWithdrawalAmount;

    final activeDestination = _destinationKind == PayoutDestinationKind.bank
        ? profile.bankSummary
        : (profile.upiId.isNotEmpty ? profile.upiId : 'UPI not linked');

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Withdraw Funds',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go(AppRoutes.providerEarnings),
            ),
            Expanded(
              child: ListView(
                padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 24),
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.heroDark,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusHero),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Available Balance',
                          style: AppTextStyles.subtitle.copyWith(
                            color: AppColors.textOnDarkMuted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          CurrencyFormatter.format(earnings.availableBalance),
                          style: AppTextStyles.heroAmount,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _MiniDarkStat(
                                label: 'Pending Balance',
                                value: CurrencyFormatter.format(
                                  earnings.inEscrowAmount,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _MiniDarkStat(
                                label: 'Total Earned',
                                value: CurrencyFormatter.format(
                                  earnings.totalEarnings,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Form(
                    key: _formKey,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ProviderLabeledField(
                          label:
                              'Withdrawal Amount (Min ${CurrencyFormatter.format(minWithdrawal)})',
                          controller: _amountCtrl,
                          focusNode: _amountFocus,
                          prefixText: '₹',
                          hint: 'e.g. 5000',
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          onFieldSubmitted: (_) => _onWithdrawTap(
                            earnings.availableBalance,
                            activeDestination,
                          ),
                          validator: (v) => validateWithdrawalAmount(
                            v,
                            earnings.availableBalance,
                            minAmount: minWithdrawal,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Payout Destination',
                                style: AppTextStyles.cardTitle,
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  context.push(AppRoutes.providerBankAccount),
                              child: Text(
                                'Change',
                                style: AppTextStyles.bodyMedium.copyWith(
                                  color: AppColors.mintDeep,
                                  fontVariations: const [
                                    FontVariation('wght', 600),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _DestinationTile(
                          icon: Icons.account_balance_outlined,
                          title: profile.bankSummary,
                          subtitle:
                              '${profile.accountHolderName} • ${profile.ifscCode}',
                          selected:
                              _destinationKind == PayoutDestinationKind.bank,
                          onTap: () => setState(
                            () => _destinationKind = PayoutDestinationKind.bank,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _DestinationTile(
                          icon: Icons.qr_code_2_rounded,
                          title: profile.upiId.isNotEmpty
                              ? profile.upiId
                              : 'No UPI ID linked',
                          subtitle: 'Instant UPI Payout',
                          selected:
                              _destinationKind == PayoutDestinationKind.upi,
                          onTap: () => setState(
                            () => _destinationKind = PayoutDestinationKind.upi,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if ((_destinationKind == PayoutDestinationKind.bank &&
                          (profile.bankName.trim().isEmpty ||
                              profile.accountHolderName.trim().isEmpty ||
                              profile.ifscCode.trim().isEmpty)) ||
                      (_destinationKind == PayoutDestinationKind.upi &&
                          profile.upiId.trim().isEmpty)) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.lavenderSoft,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _destinationKind == PayoutDestinationKind.upi
                                ? 'Please add your UPI ID before requesting a payout.'
                                : 'Please add your bank account details before requesting a payout.',
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: () =>
                                context.push(AppRoutes.providerBankAccount),
                            icon: const Icon(
                              Icons.account_balance_outlined,
                              size: 18,
                            ),
                            label: const Text('Add Bank Details'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  ProviderPrimaryButton(
                    label: _isSubmitting ? 'Processing Withdrawal...' : 'Withdraw',
                    showArrow: !_isSubmitting,
                    onPressed: (_isSubmitting ||
                            (_destinationKind == PayoutDestinationKind.bank &&
                                (profile.bankName.trim().isEmpty ||
                                    profile.accountHolderName.trim().isEmpty ||
                                    profile.ifscCode.trim().isEmpty)) ||
                            (_destinationKind == PayoutDestinationKind.upi &&
                                profile.upiId.trim().isEmpty))
                        ? null
                        : () => _onWithdrawTap(
                              earnings.availableBalance,
                              activeDestination,
                            ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'Withdrawal History',
                    style: AppTextStyles.sectionTitle,
                  ),
                  const SizedBox(height: 10),
                  historyAsync.when(
                    loading: () => const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                    error: (_, _) => Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusLg),
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text('Could not load withdrawal history.'),
                          ),
                          TextButton(
                            onPressed: () =>
                                ref.invalidate(withdrawalHistoryProvider),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                    data: (records) {
                      if (records.isEmpty) {
                        return Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceMuted,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusLg),
                          ),
                          child: Center(
                            child: Text(
                              'No withdrawals made yet.',
                              style: AppTextStyles.subtitle,
                            ),
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (final record in records) ...[
                            _WithdrawalHistoryTile(
                              record: record,
                              onTap: () => _showRecordDetailSheet(record),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniDarkStat extends StatelessWidget {
  const _MiniDarkStat({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textOnDarkMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.cardTitle.copyWith(
              color: AppColors.textOnDark,
            ),
          ),
        ],
      ),
    );
  }
}

class _DestinationTile extends StatelessWidget {
  const _DestinationTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.mintSoft : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(
          color: selected ? AppColors.mintBannerBorder : AppColors.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 20, color: AppColors.primaryDark),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium,
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: selected ? AppColors.mintDeep : AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WithdrawalHistoryTile extends StatelessWidget {
  const _WithdrawalHistoryTile({
    required this.record,
    required this.onTap,
  });

  final WithdrawalRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      CurrencyFormatter.format(record.amount),
                      style: AppTextStyles.cardTitle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${record.transactionId} • ${record.dateLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _WithdrawalStatusChip(status: record.status),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WithdrawalStatusChip extends StatelessWidget {
  const _WithdrawalStatusChip({required this.status});

  final WithdrawalStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = switch (status) {
      WithdrawalStatus.pending => (
          'Pending',
          AppColors.surfaceThumb,
          AppColors.textSecondary,
        ),
      WithdrawalStatus.processing => (
          'Processing',
          AppColors.lavenderSoft,
          AppColors.lavenderDeep,
        ),
      WithdrawalStatus.completed => (
          'Completed',
          AppColors.mintSoft,
          AppColors.mintDeep,
        ),
      WithdrawalStatus.failed => (
          'Failed',
          AppColors.dangerSoft,
          AppColors.danger,
        ),
    };
    return ProviderStatusPill(
      label: label,
      backgroundColor: bg,
      textColor: fg,
    );
  }
}

class _DetailKvRow extends StatelessWidget {
  const _DetailKvRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: AppTextStyles.subtitle,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: AppTextStyles.bodyMedium,
          ),
        ),
      ],
    );
  }
}
