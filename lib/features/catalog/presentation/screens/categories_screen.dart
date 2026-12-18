import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_bottom_nav.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/circle_icon_button.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/filter_chip_pill.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/product_cards.dart';
import '../../../../core/widgets/segmented_pill_toggle.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../domain/product.dart';
import '../providers/catalog_provider.dart';

/// Screen 06: Categories Screen with filter sheet, transparent cards & larger images.
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(providerCategoryOptionsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: Column(
              children: [
                AppHeaderBar(
                  title: 'Categories',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.home);
                    }
                  },
                  trailing: CircleIconButton(
                    icon: Icons.tune_rounded,
                    onTap: () => _openFilterSheet(context),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    4,
                    AppSpacing.screenHorizontal,
                    14,
                  ),
                  child: CustomTextField(
                    hintText: 'Search categories...',
                    prefixIcon: Icons.search_rounded,
                    verticalPadding: 13,
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
                Expanded(
                  child: categoriesAsync.when(
                    data: (categories) {
                      final nonMore =
                          categories.where((c) => !c.isMoreTile).toList();
                      final q = _query.trim().toLowerCase();
                      final filtered = q.isEmpty
                          ? nonMore
                          : nonMore
                              .where((c) => c.name.toLowerCase().contains(q))
                              .toList();
                      if (filtered.isEmpty) {
                        return EmptyStateView(
                          icon: Icons.category_outlined,
                          title: q.isEmpty
                              ? 'No categories yet'
                              : 'No matching categories',
                          subtitle: q.isEmpty
                              ? 'Categories will appear here once added.'
                              : 'Try clearing your search query.',
                          actionLabel: q.isEmpty ? null : 'Clear search',
                          onAction: q.isEmpty
                              ? null
                              : () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                        );
                      }
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          2,
                          AppSpacing.screenHorizontal,
                          16,
                        ),
                        itemCount: filtered.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: 1.04,
                        ),
                        itemBuilder: (context, index) {
                          final category = filtered[index];
                          return CategoryGridCard(
                            category: category,
                            onTap: () {
                              ref
                                  .read(searchFilterProvider.notifier)
                                  .applyCategoryRoute(category.name);
                              context.push(AppRoutes.search);
                            },
                          );
                        },
                      );
                    },
                    loading: () => GridView.builder(
                      padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
                      itemCount: 6,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        childAspectRatio: 1.04,
                      ),
                      itemBuilder: (_, _) => const SkeletonBox(height: 140),
                    ),
                    error: (e, st) => ErrorStateView(
                      message: 'Unable to load categories.',
                      onRetry: () => ref.invalidate(providerCategoryOptionsProvider),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: AppBottomNav(
        currentIndex: 0,
        onTap: (index) => navigateCustomerTab(context, index),
      ),
    );
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    final current = ref.read(searchFilterProvider);
    final categories =
        ref.read(providerCategoryOptionsProvider).asData?.value ?? [];
    final categoryNames = [
      'All',
      ...categories.where((c) => !c.isMoreTile).map((c) => c.name),
    ];

    String selectedCat =
        categoryNames.contains(current.selectedCategory)
            ? current.selectedCategory
            : 'All';
    RangeValues priceRange = RangeValues(current.minPrice, current.maxPrice);
    int durationIndex = (current.rentalDuration ?? RentalPlanType.days).index;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  14,
                  AppSpacing.screenHorizontal,
                  MediaQuery.viewInsetsOf(ctx).bottom + 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.borderSubtle,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Filter Rentals',
                      style: AppTypography.headlineMedium().copyWith(
                        fontSize: 19,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('Category Type', style: AppTypography.sectionTitle()),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: categoryNames.map((cat) {
                        return FilterChipPill(
                          label: cat,
                          selected: selectedCat == cat,
                          onTap: () => setSheetState(() => selectedCat = cat),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Price Range',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.sectionTitle(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${CurrencyFormatter.format(priceRange.start.round())} - ${CurrencyFormatter.format(priceRange.end.round())}/day',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: AppTypography.cardTitle().copyWith(
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    RangeSlider(
                      values: RangeValues(
                        priceRange.start.clamp(100, 25000),
                        priceRange.end.clamp(100, 25000),
                      ),
                      min: 100,
                      max: 25000,
                      divisions: 49,
                      activeColor: AppColors.primaryDark,
                      inactiveColor: AppColors.border,
                      onChanged: (next) =>
                          setSheetState(() => priceRange = next),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Rental Duration',
                      style: AppTypography.sectionTitle(),
                    ),
                    const SizedBox(height: 10),
                    SegmentedPillToggle(
                      options: const ['Daily', 'Weekly', 'Monthly'],
                      selectedIndex: durationIndex,
                      onChanged: (i) => setSheetState(() => durationIndex = i),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedPillButton(
                            label: 'Reset',
                            height: 46,
                            onPressed: () {
                              ref
                                  .read(searchFilterProvider.notifier)
                                  .resetFilters();
                              setSheetState(() {
                                selectedCat = 'All';
                                priceRange = const RangeValues(100, 25000);
                                durationIndex = 0;
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: PrimaryPillButton(
                            label: 'Apply',
                            height: 46,
                            onPressed: () {
                              ref
                                  .read(searchFilterProvider.notifier)
                                  .applyFilterSheet(
                                    category: selectedCat,
                                    minPrice: priceRange.start,
                                    maxPrice: priceRange.end,
                                    rentalDuration:
                                        RentalPlanType.values[durationIndex],
                                  );
                              Navigator.of(sheetContext).pop();
                              context.push(AppRoutes.search);
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
