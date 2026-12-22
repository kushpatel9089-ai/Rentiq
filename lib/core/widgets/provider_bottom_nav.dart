import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_text_styles.dart';

/// Bottom navigation configurations matching the three bar variants in the design sheets.
enum ProviderNavVariant {
  /// Dashboard | Listings | Orders | Profile (Screens 01, 02, 04)
  dashboardTabs,

  /// Orders | Inventory | Earnings | Profile (Screen 05)
  orderTabs,

  /// Dashboard | Earnings | Messages | Profile (Screens 09, 10, 11, 12)
  walletTabs,
}

class _NavItemSpec {
  const _NavItemSpec({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.route,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final String route;
}

/// Reusable 4-tab bottom navigation bar styled to match the Provider mockups.
class ProviderBottomNav extends StatelessWidget {
  const ProviderBottomNav({
    super.key,
    required this.variant,
    required this.activeIndex,
    required this.onSelectRoute,
  });

  final ProviderNavVariant variant;
  final int activeIndex;
  final ValueChanged<String> onSelectRoute;

  /// Unified persistent 4-tab bar across every Provider screen so labels,
  /// height, and spacing never jump between Dashboard, Orders, Inventory, Earnings, or Profile.
  List<_NavItemSpec> get _items => const [
        _NavItemSpec(
          label: 'Dashboard',
          icon: Icons.grid_view_outlined,
          activeIcon: Icons.grid_view_rounded,
          route: '/dashboard',
        ),
        _NavItemSpec(
          label: 'Listings',
          icon: Icons.inventory_2_outlined,
          activeIcon: Icons.inventory_2_rounded,
          route: '/listings',
        ),
        _NavItemSpec(
          label: 'Orders',
          icon: Icons.shopping_cart_outlined,
          activeIcon: Icons.shopping_cart_rounded,
          route: '/orders',
        ),
        _NavItemSpec(
          label: 'Profile',
          icon: Icons.person_outline_rounded,
          activeIcon: Icons.person_rounded,
          route: '/provider-profile',
        ),
      ];

  int get _resolvedActiveIndex {
    return switch (variant) {
      ProviderNavVariant.dashboardTabs => activeIndex.clamp(0, 3),
      ProviderNavVariant.orderTabs => switch (activeIndex) {
          0 => 2, // Orders
          1 => 1, // Inventory/Listings
          2 => 3, // Earnings lives inside Profile
          _ => 3, // Profile
        },
      ProviderNavVariant.walletTabs => switch (activeIndex) {
          0 => 0, // Dashboard
          1 || 2 || 3 => 3, // Earnings / Messages / Profile
          _ => 0,
        },
    };
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.floatingNavMargin,
          4,
          AppSpacing.floatingNavMargin,
          AppSpacing.sm,
        ),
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
            children: List.generate(items.length, (i) {
              final item = items[i];
              final isSelected = i == _resolvedActiveIndex;
              final color = isSelected
                  ? AppColors.providerHeaderNavy
                  : AppColors.textInk;
              return Expanded(
                child: Semantics(
                  selected: isSelected,
                  button: true,
                  label: item.label,
                  child: InkWell(
                    borderRadius: AppRadius.brPill,
                    onTap: () => onSelectRoute(item.route),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      constraints: const BoxConstraints(
                        minHeight: AppSpacing.minTapTarget,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.navActivePillBg
                            : AppColors.transparent,
                        borderRadius: AppRadius.brPill,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isSelected ? item.activeIcon : item.icon,
                            size: 22,
                            color: color,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 10.5,
                              color: color,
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
    );
  }
}
