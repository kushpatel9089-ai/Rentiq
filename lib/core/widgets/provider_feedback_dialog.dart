import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'provider_buttons.dart';

/// Clean bottom sheet helper for secondary mock actions & dialogs.
Future<void> showProviderInfoSheet(
  BuildContext context, {
  required String title,
  required Widget body,
  String primaryButtonLabel = 'Done',
  VoidCallback? onPrimaryPressed,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            left: AppSpacing.screenH,
            right: AppSpacing.screenH,
            top: 12,
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderSubtle,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(title, style: AppTextStyles.screenTitle),
                const SizedBox(height: 12),
                body,
                const SizedBox(height: 18),
                ProviderPrimaryButton(
                  label: primaryButtonLabel,
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    onPrimaryPressed?.call();
                  },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
