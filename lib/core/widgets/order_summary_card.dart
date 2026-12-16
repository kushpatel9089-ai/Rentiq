import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import 'high_quality_image.dart';

/// Shared white rounded summary card with product thumbnail used across Screens 09, 10, 12, 13, 18, 20.
class OrderSummaryCard extends StatelessWidget {
  const OrderSummaryCard({
    super.key,
    required this.imageAsset,
    required this.details,
    this.trailing,
    this.footer,
    this.padding = const EdgeInsets.all(14),
  });

  final String imageAsset;
  final Widget details;
  final Widget? trailing;
  final Widget? footer;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ColoredBox(
                  color: AppColors.surfaceTile,
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: HighQualityImage(
                      source: imageAsset,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      fallbackIcon: Icons.inventory_2_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: details),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          ),
          if (footer != null) ...[
            const SizedBox(height: 12),
            footer!,
          ],
        ],
      ),
    );
  }
}
