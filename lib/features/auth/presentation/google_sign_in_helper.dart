import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../routes.dart';
import '../domain/auth_state.dart';
import 'providers/auth_provider.dart';
import 'screens/otp_screen.dart';

/// Shared one-tap Google Sign-In / Sign-Up coordinator for Login & Registration screens.
Future<void> runGoogleSignInFlow({
  required BuildContext context,
  required WidgetRef ref,
  required UserRole role,
}) async {
  Future<void> retry() => runGoogleSignInFlow(
        context: context,
        ref: ref,
        role: role,
      );

  try {
    await ref.read(authProvider.notifier).signInWithGoogle(role: role);
    if (!context.mounted) return;
    context.go(resolvePostAuthRoute(ref.read(authProvider)));
  } on AuthGoogleCancelledException {
    // User dismissed the account chooser; stop silently with no error Banner/SnackBar.
    return;
  } on AuthGoogleRedirectStartedException {
    // iOS / standalone web initiated signInWithRedirect; browser navigates cleanly.
    return;
  } on AuthLinkAccountException catch (e) {
    if (!context.mounted) return;
    final confirmedEmail = await showGoogleAccountLinkDialog(
      context,
      email: e.email,
      message: e.message,
    );
    if (!context.mounted) return;
    if (confirmedEmail == null || confirmedEmail.isEmpty) {
      ref.read(authProvider.notifier).clearPendingGoogleLink();
      return;
    }
    try {
      await ref.read(authProvider.notifier).sendOtp(
            email: confirmedEmail,
            role: role,
          );
      if (!context.mounted) return;
      await context.push(
        AppRoutes.otp,
        extra: OtpRouteArgs(email: confirmedEmail, role: role),
      );
    } on AuthOtpException catch (otpErr) {
      if (!context.mounted) return;
      showRetryErrorSnackBar(
        context,
        message: otpErr.message,
        onRetry: retry,
      );
    } catch (_) {
      if (!context.mounted) return;
      showRetryErrorSnackBar(
        context,
        message: AppStrings.authFailedFallback,
        onRetry: retry,
      );
    }
  } on AuthOtpException catch (e) {
    if (!context.mounted) return;
    showRetryErrorSnackBar(
      context,
      message: e.message,
      onRetry: retry,
    );
  } catch (_) {
    if (!context.mounted) return;
    showRetryErrorSnackBar(
      context,
      message: AppStrings.authFailedFallback,
      onRetry: retry,
    );
  }
}
