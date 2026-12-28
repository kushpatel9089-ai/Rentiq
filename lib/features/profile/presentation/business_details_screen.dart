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
import '../../../routes/app_router.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../providers/profile_provider.dart';

/// Editable Business Details & GSTIN screen synced with ProviderProfile.
class BusinessDetailsScreen extends ConsumerStatefulWidget {
  const BusinessDetailsScreen({super.key});

  @override
  ConsumerState<BusinessDetailsScreen> createState() =>
      _BusinessDetailsScreenState();
}

class _BusinessDetailsScreenState
    extends ConsumerState<BusinessDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _bizCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _gstinCtrl;

  final _bizFocus = FocusNode();
  final _ownerFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _gstinFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final p = ref.read(profileProvider);
    final authUser = ref.read(authProvider).currentUser;
    _bizCtrl = TextEditingController(
      text: (authUser.companyName ?? '').isNotEmpty
          ? authUser.companyName!
          : p.businessName,
    );
    _ownerCtrl = TextEditingController(
      text: authUser.name.isNotEmpty ? authUser.name : p.ownerName,
    );
    _emailCtrl = TextEditingController(
      text: authUser.email.isNotEmpty ? authUser.email : p.email,
    );
    _gstinCtrl = TextEditingController(
      text: (authUser.gstin ?? '').isNotEmpty
          ? authUser.gstin!
          : p.gstinNumber,
    );
  }

  @override
  void dispose() {
    _bizCtrl.dispose();
    _ownerCtrl.dispose();
    _emailCtrl.dispose();
    _gstinCtrl.dispose();
    _bizFocus.dispose();
    _ownerFocus.dispose();
    _emailFocus.dispose();
    _gstinFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final biz = _bizCtrl.text.trim();
    final owner = _ownerCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final gstin = _gstinCtrl.text.trim().toUpperCase();

    try {
      await ref.read(profileProvider.notifier).updateBusinessDetails(
            businessName: biz,
            ownerName: owner,
            email: email,
            gstinNumber: gstin,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Business details saved.')),
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(resolvePostAuthRoute(ref.read(authProvider)));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final isGstinLocked = profile.isKycApproved || profile.isKycPending;

    final bannerBg = profile.isKycApproved
        ? AppColors.mintSoft
        : (profile.isKycRejected
            ? AppColors.dangerSoft
            : (profile.isKycPending
                ? AppColors.accentOrangeTint
                : AppColors.surfaceTile));
    final bannerAccent = profile.isKycApproved
        ? AppColors.mintDeep
        : (profile.isKycRejected
            ? AppColors.dangerRed
            : (profile.isKycPending
                ? AppColors.accentOrange
                : AppColors.textSecondary));
    final bannerIcon = profile.isKycApproved
        ? Icons.verified_rounded
        : (profile.isKycRejected
            ? Icons.error_outline_rounded
            : (profile.isKycPending
                ? Icons.schedule_rounded
                : Icons.upload_file_outlined));
    final bannerHelper = profile.isKycApproved
        ? 'Your KYC verification is approved and permanently locked. You will not be asked to submit documents again.'
        : (profile.isKycPending
            ? 'Your KYC application is currently under admin review. Duplicate submissions are disabled.'
            : (profile.isKycRejected
                ? 'Please fix the issue mentioned below and resubmit your KYC details for review.'
                : 'Submit your 15-character GSTIN once for admin verification.'));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Business Details',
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
                          color: bannerBg,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusLg),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Verification Status',
                                  style: AppTextStyles.cardTitle,
                                ),
                                ProviderStatusPill(
                                  label: profile.isKycApproved
                                      ? 'KYC Approved & Permanently Locked'
                                      : profile.kycBadge,
                                  backgroundColor: AppColors.surface,
                                  textColor: bannerAccent,
                                  leadingIcon: bannerIcon,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              bannerHelper,
                              style: AppTextStyles.caption.copyWith(
                                color: bannerAccent,
                                height: 1.35,
                              ),
                            ),
                            if (profile.isKycRejected) ...[
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius:
                                      BorderRadius.circular(AppSpacing.radiusMd),
                                  border: Border.all(
                                    color: AppColors.dangerRed
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Rejection Reason',
                                      style: AppTextStyles.caption.copyWith(
                                        color: AppColors.dangerRed,
                                        fontVariations: const [
                                          FontVariation('wght', 700),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      profile.kycRejectedReason.trim().isNotEmpty
                                          ? profile.kycRejectedReason.trim()
                                          : 'Your submitted KYC details need correction.',
                                      style: AppTextStyles.bodyRegular.copyWith(
                                        color: AppColors.textPrimary,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text('Business Name', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      CustomTextField(
                        controller: _bizCtrl,
                        focusNode: _bizFocus,
                        hintText: 'Company / Store Name',
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _ownerFocus.requestFocus(),
                        validator: (v) => AppValidators.requiredField(
                          v,
                          'Enter business name',
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text('Proprietor Name', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      CustomTextField(
                        controller: _ownerCtrl,
                        focusNode: _ownerFocus,
                        hintText: 'Full Name',
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _emailFocus.requestFocus(),
                        validator: (v) => AppValidators.requiredField(
                          v,
                          'Enter owner name',
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text('Business Email', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      CustomTextField(
                        controller: _emailCtrl,
                        focusNode: _emailFocus,
                        hintText: 'Email Address',
                        suffix: const Icon(
                          Icons.lock_outline_rounded,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                        readOnly: true,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _gstinFocus.requestFocus(),
                      ),
                      const SizedBox(height: 14),
                      Text('GSTIN Number', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      CustomTextField(
                        controller: _gstinCtrl,
                        focusNode: _gstinFocus,
                        hintText: '15-character GSTIN',
                        readOnly: isGstinLocked,
                        suffix: isGstinLocked
                            ? const Icon(
                                Icons.lock_outline_rounded,
                                size: 18,
                                color: AppColors.textSecondary,
                              )
                            : null,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'[A-Za-z0-9]'),
                          ),
                          LengthLimitingTextInputFormatter(15),
                        ],
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _save(),
                        validator: (v) {
                          if (isGstinLocked) return null;
                          final t = (v ?? '').trim();
                          if (profile.isKycRejected && t.isEmpty) {
                            return 'Enter your 15-character GSTIN to resubmit';
                          }
                          if (t.isNotEmpty && t.length != 15) {
                            return 'GSTIN must be 15 alphanumeric characters';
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
                label: profile.isKycRejected
                    ? 'Resubmit for KYC Verification'
                    : 'Save Business Details',
                onPressed: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
