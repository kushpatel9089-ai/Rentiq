import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';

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
