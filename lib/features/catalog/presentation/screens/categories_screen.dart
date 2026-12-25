import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/firestore_quota_guard.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/accent_gradient_background.dart';
import '../../../../core/widgets/filter_chip_pill.dart';
import '../../../../core/widgets/floating_bottom_nav.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/segmented_pill_toggle.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../../booking/presentation/providers/booking_provider.dart';
import '../../domain/category.dart';
import '../../domain/product.dart';
import '../providers/catalog_provider.dart';
import '../widgets/home_redesign_widgets.dart';

/// Redesigned Categories Screen with left vertical category rail, smooth accent-tinted
/// background gradient, 2-column sub-category/item grid, pull-to-refresh spinner,
/// preserved filter icon (`Icons.tune_rounded`), Cart button, and FloatingRentiqNav.
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  String? _selectedCategoryId;

  void _onNavTap(int index) {
    if (index == 1) return;
    if (index == 0) {
      navigateCustomerTab(context, 0);
      return;
    }
    navigateCustomerTab(context, 3);
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(providerCategoryOptionsProvider);
    final productsAsync = ref.watch(productsProvider);
    final activeBookingsCount =
        (ref.watch(bookingsProvider).value ?? const [])
            .where((b) => b.isActive)
            .length;

    final rawCategories = categoriesAsync.value ?? const <CategoryItem>[];
    final categories = rawCategories.where((c) => !c.isMoreTile).toList();
    final activeCategory = categories.isEmpty
        ? null
        : (categories
                .where((c) => c.id == _selectedCategoryId)
                .firstOrNull ??
            categories.first);
    final activeAccent = activeCategory?.accentColor ?? AppColors.accentPurple;
    final topTint = AppColors.tintForAccent(activeAccent, strength: 0.22);

    return Scaffold(
      backgroundColor: AppColors.pageBg,
      body: AccentGradientBackground(
        tintColor: topTint,
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: Responsive.clampWidth(context),
              ),
              child: Stack(
                children: [
                  Column(
                    children: [
                      // Header: "Categories" left, Filter + Cart icons right
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenH,
                          10,
                          AppSpacing.screenH,
                          12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Categories',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.headlineLarge(
                                  color: AppColors.textPrimary,
                                ).copyWith(fontSize: 23),
                              ),
                            ),
                            HomeCircleAction(
                              icon: Icons.tune_rounded,
                              semanticLabel: 'Filter rentals',
                              onTap: () => _openFilterSheet(context),
                            ),
                            const SizedBox(width: 8),
                            HomeCircleAction(
                              icon: Icons.shopping_cart_outlined,
                              semanticLabel: 'My orders and cart',
                              badgeCount: activeBookingsCount,
                              onTap: () => navigateCustomerTab(context, 1),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: categoriesAsync.when(
                          loading: () => const Padding(
                            padding: AppSpacing.screenPadding,
                            child: ListSkeletonView(itemCount: 5),
                          ),
                          error: (e, _) {
                            debugPrint('CategoriesScreen error: $e');
                            return ErrorStateView(
                              message: 'Unable to load categories.',
                              onRetry: () => ref
                                  .invalidate(providerCategoryOptionsProvider),
                            );
                          },
                          data: (_) {
                            if (categories.isEmpty || activeCategory == null) {
                              return const EmptyStateView(
                                icon: Icons.category_outlined,
                                title: 'No categories available',
                                subtitle:
                                    'Categories will appear here once added.',
                              );
                            }

                            final allProducts =
                                productsAsync.value ?? const <Product>[];
                            final matchingProducts = allProducts
                                .where(
                                  (p) =>
                                      p.categoryId.toLowerCase() ==
                                          activeCategory.id.toLowerCase() ||
                                      p.category.toLowerCase() ==
                                          activeCategory.name.toLowerCase(),
                                )
                                .toList();
                            final hasSubs =
                                activeCategory.subCategories.isNotEmpty;
                            final itemCount = hasSubs
                                ? activeCategory.subCategories.length
                                : matchingProducts.length;

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Left vertical category rail
                                SizedBox(
                                  width: 92,
                                  child: ListView.separated(
                                    padding: const EdgeInsets.fromLTRB(
                                      10,
                                      4,
                                      6,
                                      AppSpacing.bottomNavClearance,
                                    ),
                                    itemCount: categories.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 12),
                                    itemBuilder: (context, idx) {
                                      final cat = categories[idx];
                                      final selected =
                                          cat.id == activeCategory.id;
                                      return _RailCategoryTile(
                                        category: cat,
                                        selected: selected,
                                        onTap: () => setState(
                                          () => _selectedCategoryId = cat.id,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                // Right 2-column sub-category / live items grid with pull-to-refresh
                                Expanded(
                                  child: RefreshIndicator(
                                    color: activeAccent,
                                    onRefresh: () async {
                                      await Future.wait([
                                        FirestoreQuotaGuard.invalidate('categories_active'),
                                        FirestoreQuotaGuard.invalidate('products_150'),
                                      ]);
                                      ref.invalidate(
                                        providerCategoryOptionsProvider,
                                      );
                                      ref.invalidate(productsProvider);
                                    },
                                    child: AnimatedSwitcher(
                                      duration:
                                          const Duration(milliseconds: 240),
                                      child: itemCount == 0
                                          ? ListView(
                                              key: ValueKey(
                                                'empty_${activeCategory.id}',
                                              ),
                                              physics:
                                                  const AlwaysScrollableScrollPhysics(),
                                              padding: const EdgeInsets.fromLTRB(
                                                8,
                                                40,
                                                AppSpacing.screenH,
                                                AppSpacing.bottomNavClearance,
                                              ),
                                              children: [
                                                EmptyStateView(
                                                  icon: activeCategory.icon,
                                                  title:
                                                      'No items in ${activeCategory.name} yet',
                                                  subtitle:
                                                      'Pull down to refresh or browse all rentals.',
                                                  actionLabel: 'Browse All',
                                                  onAction: () {
                                                    ref
                                                        .read(
                                                          searchFilterProvider
                                                              .notifier,
                                                        )
                                                        .applyCategoryRoute(
                                                          activeCategory.name,
                                                        );
                                                    context.push(
                                                      AppRoutes.search,
                                                    );
                                                  },
                                                ),
                                              ],
                                            )
                                          : GridView.builder(
                                              key: ValueKey(
                                                'grid_${activeCategory.id}',
                                              ),
                                              physics:
                                                  const AlwaysScrollableScrollPhysics(),
                                              padding: const EdgeInsets.fromLTRB(
                                                6,
                                                4,
                                                AppSpacing.screenH,
                                                AppSpacing.bottomNavClearance,
                                              ),
                                              itemCount: itemCount,
                                              gridDelegate:
                                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                                crossAxisCount: 2,
                                                crossAxisSpacing: 10,
                                                mainAxisSpacing: 10,
                                                childAspectRatio: 0.78,
                                              ),
                                              itemBuilder: (context, idx) {
                                                if (hasSubs) {
                                                  final sub = activeCategory
                                                      .subCategories[idx];
                                                  return _RightSubCategoryCard(
                                                    title: sub.name,
                                                    imageUrl: sub.imageUrl,
                                                    fallbackIcon:
                                                        activeCategory.icon,
                                                    accent: activeAccent,
                                                    onTap: () {
                                                      ref
                                                          .read(
                                                            searchFilterProvider
                                                                .notifier,
                                                          )
                                                          .applyCategoryRoute(
                                                            activeCategory.name,
                                                          );
                                                      context.push(
                                                        AppRoutes.search,
                                                      );
                                                    },
                                                  );
                                                }
                                                final prod =
                                                    matchingProducts[idx];
                                                return _RightSubCategoryCard(
                                                  title: prod.shortName,
                                                  imageUrl: prod.imageAsset,
                                                  fallbackIcon:
                                                      activeCategory.icon,
                                                  accent: activeAccent,
                                                  onTap: () => context.push(
                                                    '/product/${Uri.encodeComponent(prod.id)}',
                                                  ),
                                                );
                                              },
                                            ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: FloatingRentiqNav(
                      currentIndex: 1,
                      onTap: _onNavTap,
                      onSearchTap: () {
                        ref
                            .read(searchFilterProvider.notifier)
                            .applyCategoryRoute(null);
                        context.push(AppRoutes.search);
                      },
                      items: const [
                        FloatingNavItem(
                          label: 'Home',
                          icon: Icons.home_outlined,
                          activeIcon: Icons.home_rounded,
                        ),
                        FloatingNavItem(
                          label: 'Category',
                          icon: Icons.grid_view_outlined,
                          activeIcon: Icons.grid_view_rounded,
                        ),
                        FloatingNavItem(
                          label: 'Account',
                          icon: Icons.person_outline_rounded,
                          activeIcon: Icons.person_rounded,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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

    String selectedCat = categoryNames.contains(current.selectedCategory)
        ? current.selectedCategory
        : 'All';
    final bounds = ref.read(dynamicPriceBoundsProvider);
    RangeValues priceRange = RangeValues(
      (current.minPrice ?? bounds.min).clamp(bounds.min, bounds.max),
      (current.maxPrice ?? bounds.max).clamp(bounds.min, bounds.max),
    );
    int durationIndex = (current.rentalDuration ?? RentalPlanType.days).index;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.screenH,
                  14,
                  AppSpacing.screenH,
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
                        decoration: const BoxDecoration(
                          color: AppColors.borderSubtle,
                          borderRadius: AppRadius.brPill,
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
                      activeColor: AppColors.primaryBlue,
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

class _RailCategoryTile extends StatelessWidget {
  const _RailCategoryTile({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final CategoryItem category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = category.accentColor;
    return Semantics(
      selected: selected,
      button: true,
      label: category.name,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? accent : AppColors.policyCardBorder,
                  width: selected ? 3.0 : 1.4,
                ),
                boxShadow: selected ? AppShadows.cardSubtle : null,
              ),
              clipBehavior: Clip.antiAlias,
              child: category.imageAsset != null
                  ? HighQualityImage(
                      source: category.imageAsset!,
                      fit: BoxFit.contain,
                      backgroundColor: AppColors.surface,
                    )
                  : Icon(
                      category.icon,
                      size: 28,
                      color: selected ? accent : AppColors.textSecondary,
                    ),
            ),
            const SizedBox(height: 5),
            Text(
              category.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTypography.caption(
                color: selected ? accent : AppColors.textInk,
              ).copyWith(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RightSubCategoryCard extends StatelessWidget {
  const _RightSubCategoryCard({
    required this.title,
    required this.imageUrl,
    required this.fallbackIcon,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String? imageUrl;
  final IconData fallbackIcon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: AppRadius.brLg,
      child: InkWell(
        borderRadius: AppRadius.brLg,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.brLg,
            boxShadow: AppShadows.cardSubtle,
            border: Border.all(
              color: AppColors.policyCardBorder,
              width: 1.4,
            ),
          ),
          child: Column(
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.brMd,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: (imageUrl != null && imageUrl!.trim().isNotEmpty)
                      ? HighQualityImage(
                          source: imageUrl!,
                          fit: BoxFit.contain,
                          backgroundColor: AppColors.surface,
                        )
                      : Icon(fallbackIcon, size: 32, color: accent),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTypography.cardTitle(
                  color: AppColors.textPrimary,
                ).copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
