import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/circle_icon_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/rent_brand_logo.dart';
import '../../../../routes.dart';
import '../../domain/auth_state.dart';
import '../providers/auth_provider.dart';

/// Arguments passed when navigating to [OtpScreen].
class OtpRouteArgs {
  const OtpRouteArgs({
    required this.email,
    required this.role,
    this.registration,
  });

  final String email;
  final UserRole role;
  final PendingRegistrationData? registration;
}

/// 5-digit OTP verification screen supporting Login and Sign Up for both roles.
class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({
    super.key,
    required this.args,
  });

  final OtpRouteArgs args;

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;
  Timer? _resendTimer;
  int _secondsRemaining = AppConstants.otpResendSeconds;
  bool _isVerifying = false;
  bool _isResending = false;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(
      AppConstants.otpLength,
      (_) => TextEditingController(),
    );
    _focusNodes = List.generate(
      AppConstants.otpLength,
      (index) => FocusNode(
        onKeyEvent: (_, event) => _handleKeyEvent(index, event),
      ),
    );
    _startResendTimer();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    for (final c in _controllers) {
      c.dispose();
    }
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _secondsRemaining = AppConstants.otpResendSeconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
      } else {
        setState(() => _secondsRemaining -= 1);
      }
    });
  }

  KeyEventResult _handleKeyEvent(int index, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.backspace &&
        _controllers[index].text.isEmpty &&
        index > 0) {
      _controllers[index - 1].clear();
      _focusNodes[index - 1].requestFocus();
      if (_inlineError != null) {
        setState(() => _inlineError = null);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  String get _otpCode => _controllers.map((c) => c.text.trim()).join();

  void _onBoxChanged(int index, String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (_inlineError != null) {
      setState(() => _inlineError = null);
    }

    if (digits.isEmpty) {
      _controllers[index].clear();
      setState(() {});
      return;
    }

    if (digits.length > 1) {
      // Distribute pasted digits cleanly across boxes.
      final startBox = digits.length >= AppConstants.otpLength ? 0 : index;
      int cursorBox = startBox;
      for (int i = 0; i < digits.length; i++) {
        final target = startBox + i;
        if (target >= AppConstants.otpLength) break;
        _controllers[target].text = digits[i];
        _controllers[target].selection = const TextSelection.collapsed(offset: 1);
        cursorBox = target;
      }
      final nextEmpty = _controllers.indexWhere((c) => c.text.isEmpty);
      if (nextEmpty != -1) {
        _focusNodes[nextEmpty].requestFocus();
      } else {
        _focusNodes[cursorBox].requestFocus();
      }
      setState(() {});
      _checkAutoSubmit();
      return;
    }

    // Keep only the single latest digit in this box.
    final single = digits[digits.length - 1];
    _controllers[index].text = single;
    _controllers[index].selection = const TextSelection.collapsed(offset: 1);
    setState(() {});

    if (index < AppConstants.otpLength - 1) {
      _focusNodes[index + 1].requestFocus();
    }
    _checkAutoSubmit();
  }

  void _checkAutoSubmit() {
    final allSingleDigits = _controllers.every((c) => c.text.trim().length == 1);
    if (allSingleDigits && !_isVerifying) {
      _verifyOtp();
    }
  }

  Future<void> _verifyOtp() async {
    if (_isVerifying) return;
    final code = _otpCode;
    if (code.length < AppConstants.otpLength) {
      setState(() => _inlineError = AppStrings.enterAllOtpError);
      return;
    }

    setState(() {
      _isVerifying = true;
      _inlineError = null;
    });

    try {
      await ref.read(authProvider.notifier).verifyOtp(
            email: widget.args.email,
            otp: code,
            role: widget.args.role,
            registration: widget.args.registration,
          );
      if (!mounted) return;
      final role = ref.read(authProvider).currentUser.role;
      context.go(
        role == UserRole.provider ? AppRoutes.providerDashboard : AppRoutes.home,
      );
    } on AuthOtpException catch (e) {
      if (!mounted) return;
      setState(() => _inlineError = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _inlineError = AppStrings.invalidOtpError);
    } finally {
      if (mounted) {
        setState(() => _isVerifying = false);
      }
    }
  }

  Future<void> _resendOtp() async {
    if (_secondsRemaining > 0 || _isResending || _isVerifying) return;
    setState(() {
      _isResending = true;
      _inlineError = null;
    });
    try {
      await ref.read(authProvider.notifier).sendOtp(
            email: widget.args.email,
            role: widget.args.role,
          );
      if (!mounted) return;
      for (final c in _controllers) {
        c.clear();
      }
      _focusNodes.first.requestFocus();
      _startResendTimer();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text(AppStrings.otpSentMessage)),
        );
    } on AuthOtpException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message),
            action: SnackBarAction(label: 'Retry', onPressed: _resendOtp),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text(AppStrings.authFailedFallback),
            action: SnackBarAction(label: 'Retry', onPressed: _resendOtp),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isResending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWakingServer = ref.watch(serverWakeupProvider);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isProvider = widget.args.role == UserRole.provider;
    final countdownStr = '00:${_secondsRemaining.toString().padLeft(2, '0')}';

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
                    vertical: screenHeight < 700 ? 14 : 22,
                  ),
                  child: RentBrandLogo(
                    tagline: isProvider
                        ? AppStrings.providerTagline
                        : AppStrings.loginTagline,
                    darkBackground: true,
                    circleSize: 46,
                    titleSize: 25,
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
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              CircleIconButton(
                                icon: Icons.arrow_back_rounded,
                                onTap: () {
                                  if (context.canPop()) {
                                    context.pop();
                                  } else {
                                    context.go(AppRoutes.login);
                                  }
                                },
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  AppStrings.otpHeaderTitle,
                                  style: AppTypography.headlineMedium()
                                      .copyWith(fontSize: 20),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '${AppStrings.otpSubtitlePrefix} ${widget.args.email}',
                            style: AppTypography.body(
                              color: AppColors.textSecondary,
                            ).copyWith(fontSize: 13.5),
                          ),
                          const SizedBox(height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: List.generate(
                              AppConstants.otpLength,
                              (index) => Expanded(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: index == 0 ||
                                            index == AppConstants.otpLength - 1
                                        ? 2
                                        : 4,
                                  ),
                                  child: _OtpDigitBox(
                                    controller: _controllers[index],
                                    focusNode: _focusNodes[index],
                                    hasError: _inlineError != null,
                                    enabled: !_isVerifying,
                                    onChanged: (v) => _onBoxChanged(index, v),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (_inlineError != null) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _inlineError!,
                                    style: AppTypography.caption(
                                      color: AppColors.danger,
                                    ).copyWith(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed:
                                      _isVerifying ? null : _verifyOtp,
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 22),
                          PrimaryPillButton(
                            label: AppStrings.verifyOtp,
                            height: 50,
                            isLoading: _isVerifying,
                            onPressed: _isVerifying ? null : _verifyOtp,
                          ),
                          if ((_isVerifying || _isResending) && isWakingServer) ...[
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
                          Center(
                            child: _secondsRemaining > 0
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Text(
                                      'Resend OTP in $countdownStr',
                                      style: AppTypography.bodySmall(
                                        color: AppColors.textMuted,
                                      ).copyWith(fontWeight: FontWeight.w500),
                                    ),
                                  )
                                : TextButton(
                                    onPressed: _isResending || _isVerifying
                                        ? null
                                        : _resendOtp,
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(120, 48),
                                    ),
                                    child: Text(
                                      _isResending
                                          ? 'Sending...'
                                          : AppStrings.resendOtp,
                                      style: AppTypography.cardTitle(
                                        color: AppColors.primaryDark,
                                      ).copyWith(fontSize: 14),
                                    ),
                                  ),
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
    );
  }
}

class _OtpDigitBox extends StatelessWidget {
  const _OtpDigitBox({
    required this.controller,
    required this.focusNode,
    required this.hasError,
    required this.enabled,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool hasError;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final borderColor = hasError
        ? AppColors.danger
        : (focusNode.hasFocus ? AppColors.primaryDark : AppColors.border);

    return AspectRatio(
      aspectRatio: 0.92,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: AppTypography.headlineMedium().copyWith(fontSize: 20),
        onChanged: onChanged,
        decoration: InputDecoration(
          filled: true,
          fillColor: AppColors.surfaceSubtle,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            borderSide: BorderSide(color: borderColor, width: 1.2),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            borderSide: BorderSide(
              color: hasError ? AppColors.danger : AppColors.border,
              width: 1.1,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            borderSide: BorderSide(
              color: hasError ? AppColors.danger : AppColors.primaryDark,
              width: 1.5,
            ),
          ),
        ),
      ),
    );
  }
}
