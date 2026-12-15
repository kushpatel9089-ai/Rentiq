import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../utils/app_validators.dart';

/// White system status bar icons for screens with a dark header (`#1A1B1D`).
const SystemUiOverlayStyle kLightStatusBarOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: AppColors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
);

/// Shows a high-contrast error SnackBar with a single [Retry] action.
void showRetryErrorSnackBar(
  BuildContext context, {
  required String message,
  required VoidCallback onRetry,
}) {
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

/// Prompts the user to verify OTP once to link an existing email account with Google.
/// Returns the confirmed email address to send the OTP to, or `null` if cancelled.
Future<String?> showGoogleAccountLinkDialog(
  BuildContext context, {
  required String email,
  required String message,
}) async {
  final controller = TextEditingController(text: email.trim());
  final formKey = GlobalKey<FormState>();
  try {
    return await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Link Google Account', style: AppTypography.headlineMedium()),
        content: Form(
          key: formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message,
                style: AppTypography.bodySmall(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: controller,
                keyboardType: TextInputType.emailAddress,
                validator: AppValidators.email,
                decoration: const InputDecoration(
                  labelText: 'Registered Email',
                  hintText: 'Enter your account email',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
            child: const Text('Verify & Link'),
          ),
        ],
      ),
    );
  } finally {
    controller.dispose();
  }
}
