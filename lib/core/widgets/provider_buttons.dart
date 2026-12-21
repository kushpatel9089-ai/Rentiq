import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Full-width or compact primary dark pill CTA (`#1B1C20`).
class ProviderPrimaryButton extends StatelessWidget {
  const ProviderPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.showArrow = false,
    this.height = 48,
    this.backgroundColor = AppColors.providerHeaderNavy,
    this.foregroundColor = AppColors.surface,
    this.fullWidth = true,
    this.horizontalPadding = 20,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool showArrow;
  final double height;
  final Color backgroundColor;
  final Color foregroundColor;
  final bool fullWidth;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final child = Material(
      color: onPressed == null
          ? backgroundColor.withValues(alpha: 0.45)
          : backgroundColor,
      borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: Row(
            mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (height <= 38
                          ? AppTextStyles.buttonCompact
                          : AppTextStyles.buttonPrimary)
                      .copyWith(color: foregroundColor),
                ),
              ),
              if (showArrow) ...[
                const SizedBox(width: 6),
                Icon(Icons.arrow_forward, size: 16, color: foregroundColor),
              ],
            ],
          ),
        ),
      ),
    );

    if (fullWidth) {
      return SizedBox(width: double.infinity, child: child);
    }
    return child;
  }
}

/// Outlined pill button (`#FFFFFF` background, hairline `#D8D8DF` or `#1B1C20` border).
class ProviderOutlinedButton extends StatelessWidget {
  const ProviderOutlinedButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.height = 42,
    this.borderColor = AppColors.providerHeaderNavy,
    this.fullWidth = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;
  final Color borderColor;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final child = Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        side: BorderSide(color: borderColor, width: 1),
      ),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        child: SizedBox(
          height: height,
          width: fullWidth ? double.infinity : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (height <= 38
                        ? AppTextStyles.buttonCompact
                        : AppTextStyles.buttonPrimary)
                    .copyWith(color: AppColors.textPrimary),
              ),
            ),
          ),
        ),
      ),
    );

    return child;
  }
}

/// Paired Accept/Approve and Decline pill buttons for request cards.
class ProviderDecisionButtonPair extends StatelessWidget {
  const ProviderDecisionButtonPair({
    super.key,
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.onPrimary,
    required this.onSecondary,
    this.height = 36,
  });

  final String primaryLabel;
  final String secondaryLabel;
  final VoidCallback onPrimary;
  final VoidCallback onSecondary;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ProviderPrimaryButton(
            label: primaryLabel,
            onPressed: onPrimary,
            height: height,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ProviderOutlinedButton(
            label: secondaryLabel,
            onPressed: onSecondary,
            height: height,
            borderColor: AppColors.borderSubtle,
          ),
        ),
      ],
    );
  }
}
