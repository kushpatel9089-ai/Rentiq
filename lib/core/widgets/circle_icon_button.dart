import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';

/// 40x40 circular outlined button used in app bars across Screens 02 and 05–20.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    this.icon,
    this.onTap,
    this.size = AppSpacing.circleIconSize,
    this.iconSize = 19,
    this.iconColor = AppColors.textPrimary,
    this.borderColor = AppColors.borderLight,
    this.backgroundColor = AppColors.surface,
  });

  final IconData? icon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final Color iconColor;
  final Color borderColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Material(
        color: backgroundColor,
        shape: CircleBorder(
          side: BorderSide(color: borderColor, width: 1.1),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: icon != null
              ? Icon(icon, size: iconSize, color: iconColor)
              : const SizedBox.shrink(),
        ),
      ),
    );
  }
}
