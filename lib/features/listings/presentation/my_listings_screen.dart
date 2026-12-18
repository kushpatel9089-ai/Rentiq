import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/provider_bottom_nav.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_input_field.dart';
import '../../../core/widgets/provider_pills.dart';
import '../../../core/widgets/provider_product_thumb.dart';
import '../../../core/widgets/provider_switch.dart';
import '../../../core/widgets/state_views.dart';
import '../../../routes/app_router.dart';
import '../models/provider_listing.dart';
import '../providers/listings_provider.dart';

/// 02 My Listings: Searchable inventory with status pills & availability switches.
class MyListingsScreen extends ConsumerStatefulWidget {
  const MyListingsScreen({
    super.key,
    this.openedFromProfile = false,
  });

  final bool openedFromProfile;

  @override
  ConsumerState<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends ConsumerState<MyListingsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  int _selectedFilter = 0;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listingsState = ref.watch(listingsProvider);
    final query = _searchCtrl.text.trim().toLowerCase();

    final filtered = listingsState.items.where((item) {
      if (_selectedFilter == 1 && item.status != ListingStatus.available) {
        return false;
      }
      if (_selectedFilter == 2 && item.status != ListingStatus.rented) {
        return false;
      }
      if (_selectedFilter == 3 && item.status != ListingStatus.draft) {
        return false;
      }
      if (query.isNotEmpty &&
          !item.title.toLowerCase().contains(query) &&
          !item.category.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();

    return RootTabPopScope(
      isRootTab: !widget.openedFromProfile,
      child: Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'My Listings',
              onBack: () {
                if (widget.openedFromProfile) {
                  popOrGo(context, AppRoutes.providerProfile);
                } else {
                  navigateProviderTab(context, AppRoutes.providerDashboard);
                }
              },
              trailing: ProviderPrimaryButton(
                label: '+ Add',
                fullWidth: false,
                height: 36,
                horizontalPadding: 14,
                onPressed: () => context.push(AppRoutes.providerAddProduct),
              ),
            ),
            Expanded(
              child: listingsState.isLoading && listingsState.items.isEmpty
                  ? const ListSkeletonView(itemCount: 4, itemHeight: 92)
                  : listingsState.errorMessage != null &&
                          listingsState.items.isEmpty
                      ? ErrorStateView(
                          message: listingsState.errorMessage!,
                          onRetry: () =>
                              ref.read(listingsProvider.notifier).retry(),
                        )
                      : ListView(
                padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 20),
                children: [
                  ProviderSearchField(
                    hint: 'Search your products...',
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  ProviderFilterChipRow(
                    labels: const ['All', 'Active', 'Rented', 'Draft'],
                    selectedIndex: _selectedFilter,
                    onSelected: (i) => setState(() => _selectedFilter = i),
                  ),
                  const SizedBox(height: 14),
                  if (listingsState.items.isEmpty)
                    EmptyStateView(
                      icon: Icons.inventory_2_outlined,
                      title: 'No listings yet',
                      subtitle:
                          'Add your first product to start receiving rental requests.',
                      actionLabel: 'Add Product',
                      onAction: () =>
                          context.push(AppRoutes.providerAddProduct),
                    )
                  else if (filtered.isEmpty)
                    EmptyStateView(
                      icon: Icons.search_off_rounded,
                      title: 'No matching listings found',
                      subtitle: 'Try clearing your search or status filter.',
                      actionLabel: 'Clear filters',
                      onAction: () {
                        _searchCtrl.clear();
                        setState(() => _selectedFilter = 0);
                      },
                    )
                  else
                    for (final item in filtered) ...[
                      _ListingCard(
                        listing: item,
                        onToggle: (v) async {
                          if (!item.canToggleAvailability) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  item.status == ListingStatus.pendingReview
                                      ? 'Listing is pending admin approval.'
                                      : 'Rejected listings cannot be activated.',
                                ),
                              ),
                            );
                            return;
                          }
                          try {
                            await ref
                                .read(listingsProvider.notifier)
                                .toggleEnabled(item.id, v);
                          } catch (e) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(e.toString())),
                            );
                          }
                        },
                        onTap: () {
                          ref
                              .read(listingsProvider.notifier)
                              .selectCalendarListing(item.id);
                          context.push(AppRoutes.providerCalendar);
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ProviderBottomNav(
        variant: ProviderNavVariant.dashboardTabs,
        activeIndex: widget.openedFromProfile ? 3 : 1,
        onSelectRoute: (route) => navigateProviderTab(context, route),
      ),
      ),
    );
  }
}

class _ListingCard extends StatelessWidget {
  const _ListingCard({
    required this.listing,
    required this.onToggle,
    required this.onTap,
  });

  final ProviderListing listing;
  final ValueChanged<bool> onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (badgeText, bgColor, txtColor) = switch (listing.status) {
      ListingStatus.available => (
          'Available',
          AppColors.mintSoft,
          AppColors.mintDeep,
        ),
      ListingStatus.rented => (
          'Rented',
          AppColors.lavenderSoft,
          AppColors.lavenderDeep,
        ),
      ListingStatus.pendingReview => (
          'Pending Review',
          AppColors.lavenderSoft,
          AppColors.lavenderDeep,
        ),
      ListingStatus.rejected => (
          'Rejected',
          AppColors.dangerSoft,
          AppColors.danger,
        ),
      ListingStatus.draft => (
          'Draft',
          AppColors.surfaceThumb,
          AppColors.textSecondary,
        ),
    };

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        side: const BorderSide(color: AppColors.border, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ProviderProductThumb(
                assetPath: listing.imageAsset,
                imageBytes: listing.coverPhotoBytes,
                size: 66,
                padding: 6,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listing.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.cardTitle,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${CurrencyFormatter.format(listing.dailyRate)}/day',
                      style: AppTextStyles.subtitle,
                    ),
                    const SizedBox(height: 6),
                    ProviderStatusPill(
                      label: badgeText,
                      backgroundColor: bgColor,
                      textColor: txtColor,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ProviderSwitch(
                value: listing.isEnabled,
                onChanged: onToggle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
