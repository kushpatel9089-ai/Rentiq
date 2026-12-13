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
import '../../../../core/widgets/segmented_pill_toggle.dart';
import '../../../../routes.dart';
import '../../domain/auth_state.dart';
import '../providers/auth_provider.dart';
import 'otp_screen.dart';

/// Screen 03: Email + OTP Login Screen with Google Sign-In for User and Provider.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _emailFocus = FocusNode();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _emailController.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  String _dashboardRouteForCurrentUser() {
    final role = ref.read(authProvider).currentUser.role;
    return role == UserRole.provider
        ? AppRoutes.providerDashboard
        : AppRoutes.home;
  }

  Future<void> _sendOtp() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final email = _emailController.text.trim();
    final role = ref.read(authProvider).selectedRole;
    try {
      await ref.read(authProvider.notifier).sendOtp(email: email, role: role);
      if (!mounted) return;
      context.push(
        AppRoutes.otp,
        extra: OtpRouteArgs(email: email, role: role),
      );
    } on AuthOtpException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.authFailedFallback)),
      );
    }
  }

  Future<void> _submitGoogle() async {
    try {
      await ref.read(authProvider.notifier).signInWithGoogle();
      if (!mounted) return;
      context.go(_dashboardRouteForCurrentUser());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.authFailedFallback)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final isWakingServer = ref.watch(serverWakeupProvider);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isUserRole = auth.selectedRole == UserRole.user;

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
                    vertical: screenHeight < 700 ? 16 : 24,
                  ),
                  child: RentBrandLogo(
                    tagline: isUserRole
                        ? AppStrings.loginTagline
                        : AppStrings.providerTagline,
                    darkBackground: true,
                    circleSize: 48,
                    titleSize: 26,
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
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight - 44,
                            ),
                            child: IntrinsicHeight(
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    SegmentedPillToggle(
                                      options: const [
                                        AppStrings.userRoleLabel,
                                        AppStrings.providerRoleLabel,
                                      ],
                                      selectedIndex: isUserRole ? 0 : 1,
                                      onChanged: auth.isLoading
                                          ? (_) {}
                                          : (index) {
                                              ref
                                                  .read(authProvider.notifier)
                                                  .setRole(
                                                    index == 0
                                                        ? UserRole.user
                                                        : UserRole.provider,
                                                  );
                                            },
                                    ),
                                    const SizedBox(height: 22),
                                    CustomTextField(
                                      controller: _emailController,
                                      focusNode: _emailFocus,
                                      hintText: AppStrings.emailHint,
                                      prefixIcon: Icons.mail_outline_rounded,
                                      keyboardType: TextInputType.emailAddress,
                                      textInputAction: TextInputAction.done,
                                      onFieldSubmitted: (_) => _sendOtp(),
                                      validator: AppValidators.email,
                                    ),
                                    const SizedBox(height: 22),
                                    PrimaryPillButton(
                                      label: AppStrings.sendOtp,
                                      height: 50,
                                      isLoading: auth.isLoading,
                                      onPressed:
                                          auth.isLoading ? null : _sendOtp,
                                    ),
                                    if (auth.isLoading && isWakingServer) ...[
                                      const SizedBox(height: 10),
                                      Text(
                                        'Waking up secure server, please wait...',
                                        textAlign: TextAlign.center,
                                        style: AppTypography.caption(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 18),
                                    Row(
                                      children: [
                                        const Expanded(
                                          child: Divider(
                                            color: AppColors.border,
                                          ),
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
                                          child: Divider(
                                            color: AppColors.border,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 18),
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
                                    const Spacer(),
                                    const SizedBox(height: 24),
                                    Center(
                                      child: TextButton(
                                        onPressed: () {
                                          final mode = isUserRole
                                              ? 'user'
                                              : 'provider';
                                          context.push(
                                            '${AppRoutes.register}?mode=$mode',
                                          );
                                        },
                                        style: TextButton.styleFrom(
                                          minimumSize: const Size(120, 48),
                                        ),
                                        child: RichText(
                                          text: TextSpan(
                                            text: AppStrings.dontHaveAccount,
                                            style: AppTypography.bodySmall(
                                              color: AppColors.textSecondary,
                                            ),
                                            children: [
                                              TextSpan(
                                                text: AppStrings.signUp,
                                                style: AppTypography.bodySmall(
                                                  color: AppColors.textPrimary,
                                                ).copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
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
