import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/services/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_validators.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_pills.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../models/provider_profile.dart';
import '../providers/profile_provider.dart';

/// Bank & Payout Account management screen shared with Withdraw Funds.
/// Account numbers are encrypted server-side (AES-256-GCM) and displayed masked.
/// Editing an existing saved account requires OTP re-verification.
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
  bool _isRequestingOtp = false;
  bool _editUnlocked = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    final p = ref.read(profileProvider);
    _bankCtrl = TextEditingController(text: p.bankName);
    _holderCtrl = TextEditingController(text: p.accountHolderName);
    _accCtrl = TextEditingController();
    _ifscCtrl = TextEditingController(text: p.ifscCode);
    _upiCtrl = TextEditingController(text: p.upiId);
    _editUnlocked = !p.hasBankAccount;
  }

  void _syncFromProfileIfEmpty(ProviderProfile p) {
    if (_bankCtrl.text.isEmpty && p.bankName.isNotEmpty) {
      _bankCtrl.text = p.bankName;
    }
    if (_holderCtrl.text.isEmpty && p.accountHolderName.isNotEmpty) {
      _holderCtrl.text = p.accountHolderName;
    }
    if (_ifscCtrl.text.isEmpty && p.ifscCode.isNotEmpty) {
      _ifscCtrl.text = p.ifscCode;
    }
    if (_upiCtrl.text.isEmpty && p.upiId.isNotEmpty) {
      _upiCtrl.text = p.upiId;
    }
    if (!p.hasBankAccount && !_editUnlocked) {
      _editUnlocked = true;
    }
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

  Future<void> _unlockWithOtp() async {
    if (_isRequestingOtp) return;
    final email = ref.read(authProvider).currentUser.email.trim();
    if (email.isEmpty) {
      setState(() => _editUnlocked = true);
      return;
    }
    setState(() {
      _isRequestingOtp = true;
      _saveError = null;
    });
    try {
      await ref.read(apiClientProvider).post(
        '/auth/send-otp',
        body: {'email': email, 'role': 'provider'},
      );
      if (!mounted) return;
      final otpCtrl = TextEditingController();
      var verifying = false;
      String? otpError;
      final verified = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: AppColors.surface,
            title: const Text('Verify Identity'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Enter the 5-digit OTP sent to $email to replace your saved bank account.',
                  style: AppTextStyles.subtitle,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: otpCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 5,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    hintText: '5-digit OTP',
                    errorText: otpError,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: verifying ? null : () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: verifying
                    ? null
                    : () async {
                        final code = otpCtrl.text.trim();
                        if (code.length != 5) {
                          setDialogState(() => otpError = 'Enter 5-digit OTP');
                          return;
                        }
                        setDialogState(() {
                          verifying = true;
                          otpError = null;
                        });
                        try {
                          await ref.read(apiClientProvider).post(
                            '/auth/verify-otp',
                            body: {
                              'email': email,
                              'otp': code,
                              'role': 'provider',
                            },
                          );
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop(true);
                        } catch (e) {
                          setDialogState(() {
                            verifying = false;
                            otpError = 'Invalid or expired OTP';
                          });
                        }
                      },
                child: const Text('Verify'),
              ),
            ],
          ),
        ),
      );
      otpCtrl.dispose();
      if (verified == true && mounted) {
        setState(() => _editUnlocked = true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saveError = 'Could not send OTP for verification: $e');
    } finally {
      if (mounted) setState(() => _isRequestingOtp = false);
    }
  }

  Future<void> _save() async {
    if (_isSaving || !_editUnlocked || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    try {
      await ref.read(profileProvider.notifier).updateBankAccount(
            bankName: _bankCtrl.text.trim(),
            holderName: _holderCtrl.text.trim(),
            accountDigits: _accCtrl.text.trim(),
            ifscCode: _ifscCtrl.text.trim().toUpperCase(),
            upiId: _upiCtrl.text.trim(),
          );
      if (!mounted) return;
      setState(() => _editUnlocked = false);
      _accCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payout account saved securely.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saveError = 'Failed to save bank account: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ProviderProfile>(profileProvider, (_, next) {
      if (mounted) {
        setState(() => _syncFromProfileIfEmpty(next));
      }
    });
    final p = ref.watch(profileProvider);
    final isLocked = p.hasBankAccount && !_editUnlocked;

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
                                    p.hasBankAccount
                                        ? p.accountNumberMasked
                                        : 'No Bank Account Linked',
                                    style: AppTextStyles.cardTitle,
                                  ),
                                ),
                                ProviderStatusPill(
                                  label: p.hasBankAccount
                                      ? 'Primary Payout'
                                      : 'Required for Payout',
                                  backgroundColor: p.hasBankAccount
                                      ? AppColors.mintSoft
                                      : AppColors.accentOrangeTint,
                                  textColor: p.hasBankAccount
                                      ? AppColors.mintDeep
                                      : AppColors.accentOrange,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              p.hasBankAccount
                                  ? '${p.bankName} • IFSC: ${p.ifscCode}${p.upiId.isNotEmpty ? ' • UPI: ${p.upiId}' : ''}'
                                  : 'Add your bank account to receive withdrawals securely.',
                              style: AppTextStyles.subtitle.copyWith(
                                color: AppColors.lavenderDeep,
                              ),
                            ),
                            if (isLocked) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed:
                                    _isRequestingOtp ? null : _unlockWithOtp,
                                icon: _isRequestingOtp
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.edit_outlined, size: 16),
                                label: Text(
                                  _isRequestingOtp
                                      ? 'Sending OTP...'
                                      : 'Edit / Replace Account',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (_saveError != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.dangerSoft,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: AppColors.dangerRed,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _saveError!,
                                  style: AppTextStyles.subtitle.copyWith(
                                    color: AppColors.dangerRed,
                                  ),
                                ),
                              ),
                              if (!isLocked)
                                TextButton(
                                  onPressed: _isSaving ? null : _save,
                                  child: const Text('Retry'),
                                ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Text('Bank Name', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      CustomTextField(
                        controller: _bankCtrl,
                        focusNode: _bankFocus,
                        readOnly: isLocked,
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
                        readOnly: isLocked,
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
                        readOnly: isLocked,
                        hintText: isLocked
                            ? p.accountNumberMasked
                            : 'Account number (9–18 digits)',
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(18),
                        ],
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _ifscFocus.requestFocus(),
                        validator: (v) {
                          if (isLocked) return null;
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
                        readOnly: isLocked,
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
                        readOnly: isLocked,
                        hintText: 'business@bank',
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _save(),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (t.isEmpty) return null;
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
            if (!isLocked)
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
