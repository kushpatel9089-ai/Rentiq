import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

enum StatusBadgeTone { mint, lavender, neutral }

/// Compact status pill badge (`In Stock`, `Active`, `Completed`, `Pending`, `Cancelled`).
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.tone = StatusBadgeTone.mint,
    this.showCheckIcon = false,
  });

  final String label;
  final StatusBadgeTone tone;
  final bool showCheckIcon;

  @override
  Widget build(BuildContext context) {
    final (bgColor, fgColor, iconColor) = switch (tone) {
      StatusBadgeTone.mint => (
          AppColors.mintSoft,
          AppColors.deepMint,
          AppColors.tealAccent,
        ),
      StatusBadgeTone.lavender => (
          AppColors.lavenderSoft,
          AppColors.lavenderDeep,
          AppColors.lavenderDeep,
        ),
      StatusBadgeTone.neutral => (
          AppColors.cancelledSurface,
          AppColors.textSecondary,
          AppColors.textSecondary,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showCheckIcon) ...[
            Icon(
              Icons.check_circle_rounded,
              size: 13,
              color: iconColor,
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption(color: fgColor).copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
