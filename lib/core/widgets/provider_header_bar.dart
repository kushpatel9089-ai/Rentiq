import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import '../theme/app_shadows.dart';
import '../theme/app_text_styles.dart';

/// Circular 38dp icon button with hairline border matching Provider headers.
class ProviderCircleIconButton extends StatelessWidget {
  const ProviderCircleIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.badgeCount = 0,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final visual = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.borderLight, width: 1),
        boxShadow: AppShadows.cardSubtle,
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 19, color: AppColors.textPrimary),
    );

    final hitTarget = Semantics(
      button: true,
      label: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(child: visual),
        ),
      ),
    );

    final wrapped = Material(
      color: AppColors.transparent,
      child: hitTarget,
    );

    if (badgeCount <= 0) {
      return tooltip == null ? wrapped : Tooltip(message: tooltip!, child: wrapped);
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        tooltip == null ? wrapped : Tooltip(message: tooltip!, child: wrapped),
        Positioned(
          top: 9,
          right: 10,
          child: IgnorePointer(
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppColors.emerald,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Top header bar with circular back button, crisp centered title, and optional action.
class ProviderHeaderBar extends StatelessWidget {
  const ProviderHeaderBar({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
    this.showBack = true,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: AppSpacing.headerHeight,
      padding: AppSpacing.screenPadding,
      color: AppColors.background,
      child: Row(
        children: [
          if (showBack)
            ProviderCircleIconButton(
              icon: Icons.arrow_back,
              tooltip: 'Back',
              onTap: onBack ?? () => Navigator.of(context).maybePop(),
            )
          else
            const SizedBox(width: 48),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.screenTitle,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (trailing != null)
            trailing!
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }
}
