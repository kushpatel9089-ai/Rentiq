import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/app_validators.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/rent_brand_logo.dart';
import '../../../../routes.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../../domain/auth_state.dart';
import '../providers/auth_provider.dart';
import 'otp_screen.dart';

/// Screen 04: Passwordless Provider / User Registration flowing into 5-digit OTP.
class RegistrationScreen extends ConsumerStatefulWidget {
  const RegistrationScreen({
    super.key,
    this.isProvider = true,
  });

  final bool isProvider;

  @override
  ConsumerState<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends ConsumerState<RegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _companyController = TextEditingController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _gstinController = TextEditingController();

  final _companyFocus = FocusNode();
  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _gstinFocus = FocusNode();

  String? _selectedCategory;
  bool _agreed = true;

  @override
  void dispose() {
    _companyController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _gstinController.dispose();
    _companyFocus.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _phoneFocus.dispose();
    _gstinFocus.dispose();
    super.dispose();
  }

  void _showErrorWithRetry(String message, VoidCallback onRetry) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: onRetry,
          ),
        ),
      );
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_agreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.termsRequiredError)),
      );
      return;
    }

    final role = widget.isProvider ? UserRole.provider : UserRole.user;
    final email = _emailController.text.trim();
    final registration = PendingRegistrationData(
      fullName: _nameController.text.trim(),
      email: email,
      phone: _phoneController.text.trim(),
      role: role,
      companyName: widget.isProvider ? _companyController.text.trim() : null,
      rentalCategory: widget.isProvider ? _selectedCategory : null,
      gstin: widget.isProvider ? _gstinController.text.trim() : null,
    );

    try {
      await ref.read(authProvider.notifier).sendOtp(email: email, role: role);
      if (!mounted) return;
      context.push(
        AppRoutes.otp,
        extra: OtpRouteArgs(
          email: email,
          role: role,
          registration: registration,
        ),
      );
    } on AuthOtpException catch (e) {
      if (!mounted) return;
      _showErrorWithRetry(e.message, _submit);
    } catch (_) {
      if (!mounted) return;
      _showErrorWithRetry(AppStrings.authFailedFallback, _submit);
    }
  }

  Future<void> _submitGoogle() async {
    final role = widget.isProvider ? UserRole.provider : UserRole.user;
    try {
      await ref.read(authProvider.notifier).signInWithGoogle(role: role);
      if (!mounted) return;
      context.go(
        role == UserRole.provider ? AppRoutes.providerDashboard : AppRoutes.home,
      );
    } on AuthOtpException catch (e) {
      if (!mounted) return;
      _showErrorWithRetry(e.message, _submitGoogle);
    } catch (_) {
      if (!mounted) return;
      _showErrorWithRetry(AppStrings.authFailedFallback, _submitGoogle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final categoriesAsync = ref.watch(providerCategoryOptionsProvider);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isProvider = widget.isProvider;

    return Scaffold(
      backgroundColor: AppColors.authHeaderDark,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: screenHeight < 700 ? 12 : 18,
                  ),
                  child: RentBrandLogo(
                    tagline: isProvider
                        ? AppStrings.providerTagline
                        : AppStrings.loginTagline,
                    darkBackground: true,
                    circleSize: 44,
                    titleSize: 24,
                  ),
                ),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(AppSpacing.radiusSheet),
                      ),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              isProvider
                                  ? AppStrings.becomeProvider
                                  : AppStrings.createAccount,
                              style: AppTypography.headlineMedium().copyWith(
                                fontSize: 20,
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (isProvider) ...[
                              CustomTextField(
                                controller: _companyController,
                                focusNode: _companyFocus,
                                hintText: AppStrings.companyNameHint,
                                prefixIcon: Icons.apartment_rounded,
                                textInputAction: TextInputAction.next,
                                onFieldSubmitted: (_) =>
                                    _nameFocus.requestFocus(),
                                verticalPadding: 12,
                                validator: (v) => AppValidators.requiredField(
                                  v,
                                  'Enter business name',
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            CustomTextField(
                              controller: _nameController,
                              focusNode: _nameFocus,
                              hintText: isProvider
                                  ? AppStrings.contactPersonHint
                                  : AppStrings.fullNameHint,
                              prefixIcon: Icons.person_outline_rounded,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) =>
                                  _emailFocus.requestFocus(),
                              verticalPadding: 12,
                              validator: (v) => AppValidators.requiredField(
                                v,
                                'Enter full name',
                              ),
                            ),
                            const SizedBox(height: 10),
                            CustomTextField(
                              controller: _emailController,
                              focusNode: _emailFocus,
                              hintText: AppStrings.emailHint,
                              prefixIcon: Icons.mail_outline_rounded,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) =>
                                  _phoneFocus.requestFocus(),
                              verticalPadding: 12,
                              validator: AppValidators.email,
                            ),
                            const SizedBox(height: 10),
                            CustomTextField(
                              controller: _phoneController,
                              focusNode: _phoneFocus,
                              hintText: AppStrings.phoneHint,
                              prefixIcon: Icons.phone_outlined,
                              keyboardType: TextInputType.phone,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[\d\s+\-]'),
                                ),
                                LengthLimitingTextInputFormatter(15),
                              ],
                              textInputAction: isProvider
                                  ? TextInputAction.next
                                  : TextInputAction.done,
                              onFieldSubmitted: (_) {
                                if (!isProvider) _submit();
                              },
                              verticalPadding: 12,
                              validator: AppValidators.phone,
                            ),
                            if (isProvider) ...[
                              const SizedBox(height: 10),
                              categoriesAsync.when(
                                data: (categories) =>
                                    DropdownButtonFormField<String>(
                                  initialValue: _selectedCategory,
                                  isExpanded: true,
                                  dropdownColor: AppColors.background,
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: AppColors.textSecondary,
                                  ),
                                  style: AppTypography.body(
                                    color: AppColors.textPrimary,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: AppStrings.selectCategoryHint,
                                    hintStyle: AppTypography.body(
                                      color: AppColors.textMuted,
                                    ),
                                    filled: true,
                                    fillColor: AppColors.surfaceSubtle,
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.work_outline_rounded,
                                      size: 19,
                                      color: AppColors.textSecondary,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusMd,
                                      ),
                                      borderSide: const BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusMd,
                                      ),
                                      borderSide: const BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusMd,
                                      ),
                                      borderSide: const BorderSide(
                                        color: AppColors.primaryDark,
                                        width: 1.3,
                                      ),
                                    ),
                                    errorBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusMd,
                                      ),
                                      borderSide: const BorderSide(
                                        color: AppColors.danger,
                                        width: 1.2,
                                      ),
                                    ),
                                  ),
                                  items: categories
                                      .map(
                                        (cat) => DropdownMenuItem<String>(
                                          value: cat.name,
                                          child: Text(cat.name),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (value) =>
                                      setState(() => _selectedCategory = value),
                                  validator: (value) =>
                                      (value == null || value.isEmpty)
                                          ? 'Please select a rental category'
                                          : null,
                                ),
                                loading: () => const LinearProgressIndicator(
                                  color: AppColors.primaryDark,
                                ),
                                error: (_, _) => const Text(
                                  'Unable to load categories',
                                ),
                              ),
                              const SizedBox(height: 10),
                              CustomTextField(
                                controller: _gstinController,
                                focusNode: _gstinFocus,
                                hintText: AppStrings.gstinHint,
                                prefixIcon: Icons.description_outlined,
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'[A-Za-z0-9]'),
                                  ),
                                  LengthLimitingTextInputFormatter(15),
                                ],
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => _submit(),
                                verticalPadding: 12,
                              ),
                            ],
                            const SizedBox(height: 14),
                            InkWell(
                              onTap: () => setState(() => _agreed = !_agreed),
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: Checkbox(
                                        value: _agreed,
                                        onChanged: (val) => setState(
                                          () => _agreed = val ?? false,
                                        ),
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        isProvider
                                            ? AppStrings.providerTerms
                                            : AppStrings.userTerms,
                                        style: AppTypography.bodySmall(
                                          color: AppColors.textPrimary,
                                        ).copyWith(fontSize: 12.5),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            PrimaryPillButton(
                              label: AppStrings.sendOtp,
                              height: 50,
                              isLoading: auth.isLoading,
                              onPressed: auth.isLoading ? null : _submit,
                            ),
                            if (auth.isLoading &&
                                ref.watch(serverWakeupProvider)) ...[
                              const SizedBox(height: 12),
                              const LinearProgressIndicator(minHeight: 3),
                              const SizedBox(height: 8),
                              Text(
                                'Waking up the server, please wait...',
                                textAlign: TextAlign.center,
                                style: AppTypography.caption(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                const Expanded(
                                  child: Divider(color: AppColors.border),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text(
                                    AppStrings.orSeparator,
                                    style: AppTypography.bodySmall(
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ),
                                const Expanded(
                                  child: Divider(color: AppColors.border),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            OutlinedPillButton(
                              label: AppStrings.continueWithGoogle,
                              borderRadius: AppSpacing.radiusMd,
                              leading: SvgPicture.asset(
                                AppAssets.googleGSvg,
                                width: 20,
                                height: 20,
                              ),
                              onPressed:
                                  auth.isLoading ? null : _submitGoogle,
                            ),
                            const SizedBox(height: 12),
                            Center(
                              child: TextButton(
                                onPressed: () => context.go(AppRoutes.login),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(120, 48),
                                ),
                                child: RichText(
                                  text: TextSpan(
                                    text: isProvider
                                        ? AppStrings.alreadyProvider
                                        : AppStrings.alreadyAccount,
                                    style: AppTypography.bodySmall(
                                      color: AppColors.textSecondary,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: AppStrings.signIn,
                                        style: AppTypography.bodySmall(
                                          color: AppColors.textPrimary,
                                        ).copyWith(fontWeight: FontWeight.w700),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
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
