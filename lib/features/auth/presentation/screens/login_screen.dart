import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/config/app_backend_config.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/app_validators.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/rent_brand_logo.dart';
import '../../../../core/widgets/segmented_pill_toggle.dart';
import '../../../../routes.dart';
import '../../domain/auth_state.dart';
import '../google_sign_in_helper.dart';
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

  void _showErrorWithRetry(String message, VoidCallback onRetry) {
    showRetryErrorSnackBar(context, message: message, onRetry: onRetry);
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
      _showErrorWithRetry(e.message, _sendOtp);
    } catch (_) {
      if (!mounted) return;
      _showErrorWithRetry(AppStrings.authFailedFallback, _sendOtp);
    }
  }

  Future<void> _submitGoogle() => runGoogleSignInFlow(
        context: context,
        ref: ref,
        role: ref.read(authProvider).selectedRole,
      );

  void _openDebugDiagnostics() {
    if (!kDebugMode) return;
    showDialog<void>(
      context: context,
      builder: (_) => const _DebugBackendDiagnosticsDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final isWakingServer = ref.watch(serverWakeupProvider);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isUserRole = auth.selectedRole == UserRole.user;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kLightStatusBarOverlayStyle,
      child: Scaffold(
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
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      RentBrandLogo(
                        tagline: isUserRole
                            ? AppStrings.loginTagline
                            : AppStrings.providerTagline,
                        darkBackground: true,
                        circleSize: 48,
                        titleSize: 26,
                      ),
                      if (kDebugMode)
                        Positioned(
                          right: 12,
                          top: 0,
                          child: IconButton(
                            tooltip: 'Debug Backend Diagnostics',
                            onPressed: _openDebugDiagnostics,
                            icon: const Icon(
                              Icons.bug_report_outlined,
                              color: AppColors.textMuted,
                              size: 20,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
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
                                autovalidateMode:
                                    AutovalidateMode.onUserInteraction,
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
                                          (auth.isLoading || auth.isGoogleLoading)
                                              ? null
                                              : _sendOtp,
                                    ),
                                    if (auth.isLoading && isWakingServer) ...[
                                      const SizedBox(height: 12),
                                      const LinearProgressIndicator(
                                        minHeight: 3,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Waking up the server, please wait...',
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
                                      isLoading: auth.isGoogleLoading,
                                      leading: SvgPicture.asset(
                                        AppAssets.googleGSvg,
                                        width: 20,
                                        height: 20,
                                      ),
                                      onPressed:
                                          (auth.isLoading || auth.isGoogleLoading)
                                              ? null
                                              : _submitGoogle,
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
                                    const SizedBox(height: 2),
                                    Center(
                                      child: TextButton.icon(
                                        onPressed: () async {
                                          final cfgUrl = ref
                                              .read(runtimeAppConfigProvider)
                                              .value
                                              ?.adminApkUrl
                                              .trim();
                                          final rawUrl =
                                              (cfgUrl != null && cfgUrl.isNotEmpty)
                                                  ? cfgUrl
                                                  : kDefaultAdminApkUrl;
                                          final uri = Uri.tryParse(rawUrl);
                                          if (uri == null) return;
                                          final opened = await launchUrl(
                                            uri,
                                            mode: LaunchMode.externalApplication,
                                          );
                                          if (!opened && context.mounted) {
                                            ScaffoldMessenger.of(context)
                                              ..hideCurrentSnackBar()
                                              ..showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Could not open the Admin App download link.',
                                                  ),
                                                ),
                                              );
                                          }
                                        },
                                        style: TextButton.styleFrom(
                                          foregroundColor: AppColors.textMuted,
                                          minimumSize: const Size(120, 44),
                                        ),
                                        icon: const Icon(
                                          Icons.admin_panel_settings_outlined,
                                          size: 16,
                                        ),
                                        label: Text(
                                          'Download Admin App',
                                          style: AppTypography.caption(
                                            color: AppColors.textMuted,
                                          ).copyWith(
                                            fontWeight: FontWeight.w600,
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
      ),
    );
  }
}

class _DebugBackendDiagnosticsDialog extends StatefulWidget {
  const _DebugBackendDiagnosticsDialog();

  @override
  State<_DebugBackendDiagnosticsDialog> createState() =>
      _DebugBackendDiagnosticsDialogState();
}

class _DebugBackendDiagnosticsDialogState
    extends State<_DebugBackendDiagnosticsDialog> {
  bool _checking = false;
  String _result = 'Tap "Test /health" to verify backend reachability.';

  Future<void> _runHealthCheck() async {
    setState(() {
      _checking = true;
      _result = 'Calling ${AppBackendConfig.healthUrl}...';
    });
    try {
      final res = await ApiClient().checkHealth();
      if (!mounted) return;
      setState(() => _result = res.toString());
    } catch (e) {
      if (!mounted) return;
      setState(() => _result = 'Error: $e');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Debug API Diagnostics'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText('ENV: ${AppBackendConfig.appEnv}'),
            const SizedBox(height: 6),
            SelectableText('API_BASE_URL:\n${AppBackendConfig.apiBaseUrl}'),
            const SizedBox(height: 6),
            SelectableText('HEALTH_URL:\n${AppBackendConfig.healthUrl}'),
            const SizedBox(height: 12),
            SelectableText(
              _result,
              style: AppTypography.caption(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _checking ? null : _runHealthCheck,
          child: Text(_checking ? 'Checking...' : 'Test /health'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
