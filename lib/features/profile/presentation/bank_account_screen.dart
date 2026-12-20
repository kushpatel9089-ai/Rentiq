import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_validators.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_pills.dart';
import '../providers/profile_provider.dart';

/// Bank & Payout Account management screen shared with Withdraw Funds.
class BankAccountScreen extends ConsumerStatefulWidget {
  const BankAccountScreen({super.key});

  @override
  ConsumerState<BankAccountScreen> createState() => _BankAccountScreenState();
}

class _BankAccountScreenState extends ConsumerState<BankAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _bankCtrl;
  late final TextEditingController _holderCtrl;
  late final TextEditingController _accCtrl;
  late final TextEditingController _ifscCtrl;
  late final TextEditingController _upiCtrl;

  final _bankFocus = FocusNode();
  final _holderFocus = FocusNode();
  final _accFocus = FocusNode();
  final _ifscFocus = FocusNode();
  final _upiFocus = FocusNode();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final p = ref.read(profileProvider);
    _bankCtrl = TextEditingController(text: p.bankName);
    _holderCtrl = TextEditingController(text: p.accountHolderName);
    _accCtrl = TextEditingController();
    _ifscCtrl = TextEditingController(text: p.ifscCode);
    _upiCtrl = TextEditingController(text: p.upiId);
  }

  @override
  void dispose() {
    _bankCtrl.dispose();
    _holderCtrl.dispose();
    _accCtrl.dispose();
    _ifscCtrl.dispose();
    _upiCtrl.dispose();
    _bankFocus.dispose();
    _holderFocus.dispose();
    _accFocus.dispose();
    _ifscFocus.dispose();
    _upiFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSaving = true);
    try {
      await ref.read(profileProvider.notifier).updateBankAccount(
            bankName: _bankCtrl.text.trim(),
            holderName: _holderCtrl.text.trim(),
            accountDigits: _accCtrl.text.trim(),
            ifscCode: _ifscCtrl.text.trim().toUpperCase(),
            upiId: _upiCtrl.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payout account updated.')),
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/provider-profile');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(profileProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Bank & Payout Accounts',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go('/provider-profile'),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: AppSpacing.screenPadding.copyWith(top: 12, bottom: 20),
                child: Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.lavenderSoft,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusLg),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    p.accountNumberMasked,
                                    style: AppTextStyles.cardTitle,
                                  ),
                                ),
                                const ProviderStatusPill(
                                  label: 'Primary Payout',
                                  backgroundColor: AppColors.mintSoft,
                                  textColor: AppColors.mintDeep,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'UPI: ${p.upiId} • Settlement: Mondays & 15th',
                              style: AppTextStyles.subtitle.copyWith(
                                color: AppColors.lavenderDeep,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text('Bank Name', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      CustomTextField(
                        controller: _bankCtrl,
                        focusNode: _bankFocus,
                        hintText: 'e.g. HDFC Bank',
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _holderFocus.requestFocus(),
                        validator: (v) =>
                            AppValidators.requiredField(v, 'Enter bank name'),
                      ),
                      const SizedBox(height: 14),
                      Text('Account Holder Name',
                          style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      CustomTextField(
                        controller: _holderCtrl,
                        focusNode: _holderFocus,
                        hintText: 'Account holder full name',
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _accFocus.requestFocus(),
                        validator: (v) => AppValidators.minLengthField(
                          v,
                          min: 2,
                          emptyMessage: 'Enter account holder name',
                          shortMessage: 'Enter full account holder name',
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text('Account Number', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      CustomTextField(
                        controller: _accCtrl,
                        focusNode: _accFocus,
                        hintText: 'Account number (9–18 digits)',
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(18),
                        ],
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _ifscFocus.requestFocus(),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (t.length < 9 || t.length > 18) {
                            return 'Enter valid 9–18 digit account number';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      Text('IFSC Code', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      CustomTextField(
                        controller: _ifscCtrl,
                        focusNode: _ifscFocus,
                        hintText: 'e.g. SBIN0001234',
                        inputFormatters: [
                          TextInputFormatter.withFunction((oldValue, newValue) {
                            final upper = newValue.text
                                .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
                                .toUpperCase();
                            final clamped =
                                upper.length > 11 ? upper.substring(0, 11) : upper;
                            return TextEditingValue(
                              text: clamped,
                              selection: TextSelection.collapsed(
                                offset: clamped.length,
                              ),
                            );
                          }),
                          LengthLimitingTextInputFormatter(11),
                        ],
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _upiFocus.requestFocus(),
                        validator: AppValidators.ifsc,
                      ),
                      const SizedBox(height: 14),
                      Text('Payout UPI ID', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      CustomTextField(
                        controller: _upiCtrl,
                        focusNode: _upiFocus,
                        hintText: 'business@bank',
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _save(),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (!t.contains('@')) {
                            return 'Enter a valid UPI ID';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: AppSpacing.screenPadding.copyWith(top: 8, bottom: 16),
              child: ProviderPrimaryButton(
                label: _isSaving ? 'Saving...' : 'Save Payout Account',
                onPressed: _isSaving ? null : _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
