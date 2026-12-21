import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Two-tone section header (dark primary word + accent colored word) with an
/// optional right-aligned blue action link (e.g. "View All").
class SectionHeaderTwoTone extends StatelessWidget {
  const SectionHeaderTwoTone({
    super.key,
    required this.leadingText,
    required this.accentText,
    this.accentColor = AppColors.primaryBlue,
    this.actionLabel,
    this.onActionTap,
    this.showArrow = false,
    this.fontSize = 20,
    this.trailing,
  });

  final String leadingText;
  final String accentText;
  final Color accentColor;
  final String? actionLabel;
  final VoidCallback? onActionTap;
  final bool showArrow;
  final double fontSize;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              text: leadingText.isEmpty ? '' : '$leadingText ',
              style: AppTypography.headlineMedium(
                color: AppColors.textPrimary,
              ).copyWith(fontSize: fontSize, fontWeight: FontWeight.w800),
              children: [
                TextSpan(
                  text: accentText,
                  style: TextStyle(color: accentColor),
                ),
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ?trailing,
        if (trailing == null && actionLabel != null && onActionTap != null)
          Semantics(
            button: true,
            label: actionLabel,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              onTap: onActionTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSpacing.minTapTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        actionLabel!,
                        style: AppTypography.cardTitle(
                          color: AppColors.primaryBlue,
                        ).copyWith(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      if (showArrow) ...[
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 16,
                          color: AppColors.primaryBlue,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
