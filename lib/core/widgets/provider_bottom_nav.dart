import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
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

  List<_NavItemSpec> get _items {
    switch (variant) {
      case ProviderNavVariant.dashboardTabs:
        return const [
          _NavItemSpec(
            label: 'Dashboard',
            icon: Icons.grid_view_outlined,
            activeIcon: Icons.grid_view_rounded,
            route: '/dashboard',
          ),
          _NavItemSpec(
            label: 'Listings',
            icon: Icons.dashboard_outlined,
            activeIcon: Icons.dashboard_rounded,
            route: '/listings',
          ),
          _NavItemSpec(
            label: 'Orders',
            icon: Icons.shopping_cart_outlined,
            activeIcon: Icons.shopping_cart,
            route: '/orders',
          ),
          _NavItemSpec(
            label: 'Profile',
            icon: Icons.person_outline,
            activeIcon: Icons.person,
            route: '/provider-profile',
          ),
        ];
      case ProviderNavVariant.orderTabs:
        return const [
          _NavItemSpec(
            label: 'Orders',
            icon: Icons.assignment_outlined,
            activeIcon: Icons.assignment,
            route: '/orders',
          ),
          _NavItemSpec(
            label: 'Inventory',
            icon: Icons.inventory_2_outlined,
            activeIcon: Icons.inventory_2,
            route: '/listings',
          ),
          _NavItemSpec(
            label: 'Earnings',
            icon: Icons.monetization_on_outlined,
            activeIcon: Icons.monetization_on,
            route: '/earnings',
          ),
          _NavItemSpec(
            label: 'Profile',
            icon: Icons.person_outline,
            activeIcon: Icons.person,
            route: '/provider-profile',
          ),
        ];
      case ProviderNavVariant.walletTabs:
        return const [
          _NavItemSpec(
            label: 'Dashboard',
            icon: Icons.home_outlined,
            activeIcon: Icons.home,
            route: '/dashboard',
          ),
          _NavItemSpec(
            label: 'Earnings',
            icon: Icons.bar_chart_outlined,
            activeIcon: Icons.bar_chart_rounded,
            route: '/earnings',
          ),
          _NavItemSpec(
            label: 'Messages',
            icon: Icons.chat_bubble_outline,
            activeIcon: Icons.chat_bubble,
            route: '/messages',
          ),
          _NavItemSpec(
            label: 'Profile',
            icon: Icons.person_outline,
            activeIcon: Icons.person,
            route: '/provider-profile',
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: AppSpacing.bottomNavHeight,
          child: Row(
            children: List.generate(items.length, (i) {
              final item = items[i];
              final isSelected = i == activeIndex;
              final color =
                  isSelected ? AppColors.primaryDark : AppColors.textMuted;
              return Expanded(
                child: InkWell(
                  onTap: () => onSelectRoute(item.route),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isSelected ? item.activeIcon : item.icon,
                        size: 22,
                        color: color,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: isSelected
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                          fontVariations: [
                            FontVariation('wght', isSelected ? 600 : 400),
                          ],
                        ),
                      ),
                    ],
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
