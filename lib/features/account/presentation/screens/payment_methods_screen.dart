import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/app_validators.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/segmented_pill_toggle.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../routes.dart';
import '../../domain/account_models.dart';
import '../providers/account_provider.dart';

/// Dedicated Payment Methods screen allowing selection, addition, and deletion.
class PaymentMethodsScreen extends ConsumerWidget {
  const PaymentMethodsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final methods = ref.watch(paymentMethodsProvider);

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
                  title: 'Payment Methods',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.profile);
                    }
                  },
                ),
                Expanded(
                  child: methods.isEmpty
                      ? Center(
                          child: Text(
                            'No payment methods saved yet.',
                            style: AppTypography.body(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.screenHorizontal,
                            8,
                            AppSpacing.screenHorizontal,
                            18,
                          ),
                          itemCount: methods.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final method = methods[index];
                            final icon = method.kind == SavedPaymentKind.upi
                                ? Icons.account_balance_wallet_outlined
                                : Icons.credit_card_outlined;

                            return InkWell(
                              onTap: () => ref
                                  .read(paymentMethodsProvider.notifier)
                                  .setPrimary(method.id),
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: method.isPrimary
                                        ? AppColors.primaryBlue
                                        : AppColors.borderLight,
                                    width: method.isPrimary ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: const BoxDecoration(
                                        color: AppColors.surfaceSubtle,
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        icon,
                                        size: 20,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  method.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style:
                                                      AppTypography.cardTitle(),
                                                ),
                                              ),
                                              if (method.isPrimary) ...[
                                                const SizedBox(width: 8),
                                                const StatusBadge(
                                                  label: 'Primary',
                                                  showCheckIcon: true,
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            method.subtitle,
                                            style: AppTypography.bodySmall(
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Remove payment method',
                                      onPressed: () => ref
                                          .read(paymentMethodsProvider.notifier)
                                          .removeMethod(method.id),
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 19,
                                        color: AppColors.danger,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    8,
                    AppSpacing.screenHorizontal,
                    16,
                  ),
                  child: PrimaryPillButton(
                    label: '+ Add Payment Method',
                    onPressed: () => _openAddMethodSheet(context, ref),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openAddMethodSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    var selectedKind = 0;
    var isSaving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              16,
              AppSpacing.screenHorizontal,
              MediaQuery.viewInsetsOf(ctx).bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Add Payment Method',
                      style: AppTypography.sectionTitle(),
                    ),
                    const SizedBox(height: 12),
                    SegmentedPillToggle(
                      options: const ['UPI ID', 'Card'],
                      selectedIndex: selectedKind,
                      onChanged: (i) =>
                          setSheetState(() => selectedKind = i),
                    ),
                    const SizedBox(height: 14),
                    CustomTextField(
                      controller: titleCtrl,
                      hintText: selectedKind == 0
                          ? 'yourname@bank'
                          : 'Card Label (e.g. ICICI Mastercard)',
                      validator: (v) {
                        final t = (v ?? '').trim();
                        if (selectedKind == 0) {
                          return AppValidators.upi(t);
                        }
                        if (t.isEmpty) return 'Required';
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    CustomTextField(
                      controller: subCtrl,
                      hintText: selectedKind == 0
                          ? 'Bank / App Name'
                          : 'Last 4 digits / Expiry',
                    ),
                    const SizedBox(height: 16),
                    PrimaryPillButton(
                      label: isSaving ? 'Saving...' : 'Save Payment Method',
                      isLoading: isSaving,
                      onPressed: isSaving
                          ? null
                          : () async {
                              if (!(formKey.currentState?.validate() ?? false)) {
                                return;
                              }
                              setSheetState(() => isSaving = true);
                              try {
                                await ref
                                    .read(paymentMethodsProvider.notifier)
                                    .addMethod(
                                      SavedPaymentMethod(
                                        id: 'pm_${DateTime.now().millisecondsSinceEpoch}',
                                        title: titleCtrl.text.trim(),
                                        subtitle: subCtrl.text.trim().isEmpty
                                            ? (selectedKind == 0
                                                ? 'Verified UPI ID'
                                                : 'Saved Card')
                                            : subCtrl.text.trim(),
                                        kind: selectedKind == 0
                                            ? SavedPaymentKind.upi
                                            : SavedPaymentKind.card,
                                        isPrimary: true,
                                      ),
                                    );
                                if (!ctx.mounted) return;
                                Navigator.of(ctx).pop();
                              } catch (e) {
                                if (!ctx.mounted) return;
                                setSheetState(() => isSaving = false);
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Could not save payment method: $e',
                                    ),
                                  ),
                                );
                              }
                            },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    titleCtrl.dispose();
    subCtrl.dispose();
  }
}
