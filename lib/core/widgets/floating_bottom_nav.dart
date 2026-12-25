import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import '../constants/app_assets.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_typography.dart';

/// Item descriptor for [FloatingRentiqNav].
class FloatingNavItem {
  const FloatingNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final int badgeCount;
}

/// Floating pill bottom navigation matching the reference redesign:
/// rounded white pill with tabs + detached circular white Search button on the right.
class FloatingRentiqNav extends StatelessWidget {
  const FloatingRentiqNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    required this.onSearchTap,
    this.activeColor = AppColors.navActiveBlue,
    this.searchSemanticLabel = 'Rentiq AI assistant',
  });

  final List<FloatingNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onSearchTap;
  final Color activeColor;
  final String searchSemanticLabel;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.floatingNavMargin,
          0,
          AppSpacing.floatingNavMargin,
          AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Container(
                height: AppSpacing.floatingNavHeight,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadius.brPill,
                  boxShadow: AppShadows.floatingNav,
                  border: Border.all(
                    color: AppColors.borderLight.withValues(alpha: 0.7),
                  ),
                ),
                child: Row(
                  children: List.generate(items.length, (index) {
                    final item = items[index];
                    final isSelected = index == currentIndex;
                    final fgColor =
                        isSelected ? activeColor : AppColors.textInk;

                    return Expanded(
                      child: Semantics(
                        selected: isSelected,
                        button: true,
                        label: item.label,
                        child: InkWell(
                          borderRadius: AppRadius.brPill,
                          onTap: () => onTap(index),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            constraints: const BoxConstraints(
                              minHeight: AppSpacing.minTapTarget,
                              minWidth: AppSpacing.minTapTarget,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.navActivePillBg
                                  : AppColors.transparent,
                              borderRadius: AppRadius.brPill,
                            ),
                            alignment: Alignment.center,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Icon(
                                      isSelected
                                          ? item.activeIcon
                                          : item.icon,
                                      size: 22,
                                      color: fgColor,
                                    ),
                                    if (item.badgeCount > 0)
                                      Positioned(
                                        right: -6,
                                        top: -4,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 1,
                                          ),
                                          decoration: const BoxDecoration(
                                            color: AppColors.dangerRed,
                                            borderRadius: AppRadius.brPill,
                                          ),
                                          child: Text(
                                            item.badgeCount > 9
                                                ? '9+'
                                                : '${item.badgeCount}',
                                            style: AppTypography.caption(
                                              color: AppColors.surface,
                                            ).copyWith(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.caption(color: fgColor)
                                      .copyWith(
                                    fontSize: 11,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Semantics(
              button: true,
              label: searchSemanticLabel,
              child: Container(
                width: AppSpacing.floatingNavHeight,
                height: AppSpacing.floatingNavHeight,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  shape: BoxShape.circle,
                  boxShadow: AppShadows.floatingNav,
                  border: Border.all(
                    color: AppColors.borderLight.withValues(alpha: 0.7),
                  ),
                ),
                child: Material(
                  color: AppColors.transparent,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onSearchTap,
                    child: Center(
                      child: SvgPicture.asset(
                        AppAssets.aiSparkleSvg,
                        width: 28,
                        height: 28,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
