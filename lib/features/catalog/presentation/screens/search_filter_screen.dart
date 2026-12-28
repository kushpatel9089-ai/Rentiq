import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/filter_chip_pill.dart';
import '../../../../core/widgets/product_cards.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../providers/catalog_provider.dart';

/// Screen 07: Search & Filter with dynamic DB price bounds, animated expandable
/// price range section, and all-selected-by-default multi-category filters.
class SearchFilterScreen extends ConsumerStatefulWidget {
  const SearchFilterScreen({super.key});

  @override
  ConsumerState<SearchFilterScreen> createState() => _SearchFilterScreenState();
}

class _SearchFilterScreenState extends ConsumerState<SearchFilterScreen> {
  late final TextEditingController _searchController;
  late final TextEditingController _minPriceCtrl;
  late final TextEditingController _maxPriceCtrl;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(searchFilterProvider).query,
    );
    _minPriceCtrl = TextEditingController();
    _maxPriceCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _minPriceCtrl.dispose();
    _maxPriceCtrl.dispose();
    super.dispose();
  }

  void _syncPriceControllers(double minVal, double maxVal) {
    final minStr = minVal.round().toString();
    final maxStr = maxVal.round().toString();
    if (_minPriceCtrl.text != minStr) _minPriceCtrl.text = minStr;
    if (_maxPriceCtrl.text != maxStr) _maxPriceCtrl.text = maxStr;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<SearchFilterState>(searchFilterProvider, (_, next) {
      if (_searchController.text != next.query) {
        _searchController.text = next.query;
      }
    });

    final filter = ref.watch(searchFilterProvider);
    final productsAsync = ref.watch(productsProvider);
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final allCategoryNames = categories.map((c) => c.name).toList();
    final bounds = ref.watch(dynamicPriceBoundsProvider);
    final effectiveMin = (filter.minPrice ?? bounds.min).clamp(bounds.min, bounds.max);
    final effectiveMax = (filter.maxPrice ?? bounds.max).clamp(effectiveMin, bounds.max);
    _syncPriceControllers(effectiveMin, effectiveMax);

    final products = ref.watch(filteredProductsProvider);
    final wishlist = ref.watch(wishlistProvider);

    final isAllActive = filter.isAllCategoriesSelected &&
        !filter.sortByPriceAsc &&
        !filter.rating45Plus &&
        !filter.inStockOnly &&
        filter.minPrice == null &&
        filter.maxPrice == null;
    final activeCount = filter.activeFilterCount;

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
                  title: 'Search & Filter',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.home);
                    }
                  },
                  trailing: activeCount > 0
                      ? TextButton(
                          onPressed: () {
                            _searchController.clear();
                            ref
                                .read(searchFilterProvider.notifier)
                                .resetFilters();
                          },
                          child: Text(
                            'Reset ($activeCount)',
                            style: AppTypography.bodySmall(
                              color: AppColors.primaryBlue,
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                        )
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenHorizontal,
                  ),
                  child: CustomTextField(
                    controller: _searchController,
                    hintText: 'Search products...',
                    prefixIcon: Icons.search_rounded,
                    verticalPadding: 13,
                    onChanged: (value) {
                      ref.read(searchFilterProvider.notifier).setQuery(value);
                    },
                    suffix: IconButton(
                      tooltip: 'Toggle price filter',
                      icon: Badge(
                        isLabelVisible: activeCount > 0,
                        label: Text('$activeCount'),
                        backgroundColor: AppColors.primaryBlue,
                        child: const Icon(
                          Icons.tune_rounded,
                          size: 19,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      onPressed: () => ref
                          .read(searchFilterProvider.notifier)
                          .togglePriceSlider(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 38),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.screenHorizontal,
                    ),
                    child: Row(
                      children: [
                        FilterChipPill(
                          label: filter.categoriesCleared
                              ? 'Select all'
                              : (isAllActive ? 'All (Clear all)' : 'All'),
                          selected: isAllActive,
                          onTap: () {
                            if (filter.categoriesCleared || !isAllActive) {
                              ref
                                  .read(searchFilterProvider.notifier)
                                  .selectAll();
                            } else {
                              ref
                                  .read(searchFilterProvider.notifier)
                                  .clearAllOptions();
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                        FilterChipPill(
                          label: 'Price',
                          trailingIcon: filter.showPriceSlider
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          selected: filter.showPriceSlider ||
                              filter.minPrice != null ||
                              filter.maxPrice != null,
                          onTap: () => ref
                              .read(searchFilterProvider.notifier)
                              .togglePriceSlider(),
                        ),
                        const SizedBox(width: 8),
                        FilterChipPill(
                          label: 'Rating 4.5+',
                          selected: filter.rating45Plus,
                          onTap: () => ref
                              .read(searchFilterProvider.notifier)
                              .toggleRatingFilter(),
                        ),
                        const SizedBox(width: 8),
                        FilterChipPill(
                          label: 'In Stock',
                          selected: filter.inStockOnly,
                          onTap: () => ref
                              .read(searchFilterProvider.notifier)
                              .toggleInStockFilter(),
                        ),
                        for (final catName in allCategoryNames) ...[
                          const SizedBox(width: 8),
                          FilterChipPill(
                            label: catName,
                            selected: filter.isAllCategoriesSelected ||
                                filter.selectedCategory.toLowerCase() ==
                                    catName.toLowerCase() ||
                                filter.selectedCategories.contains(catName),
                            onTap: () => ref
                                .read(searchFilterProvider.notifier)
                                .toggleCategory(catName, allCategoryNames),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeInOut,
                  child: !filter.showPriceSlider
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.screenHorizontal,
                            12,
                            AppSpacing.screenHorizontal,
                            0,
                          ),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.borderLight,
                                width: 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Price Range (per day)',
                                      style: AppTypography.cardTitle().copyWith(
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    if (filter.minPrice != null ||
                                        filter.maxPrice != null)
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          padding: EdgeInsets.zero,
                                          minimumSize: const Size(48, 28),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () => ref
                                            .read(searchFilterProvider.notifier)
                                            .clearPriceRange(),
                                        child: Text(
                                          'Reset',
                                          style: AppTypography.caption(
                                            color: AppColors.primaryBlue,
                                          ).copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                RichText(
                                  text: TextSpan(
                                    text:
                                        '${CurrencyFormatter.format(effectiveMin.round())} - ${CurrencyFormatter.format(effectiveMax.round())}',
                                    style: AppTypography.cardTitle().copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: '/day',
                                        style: AppTypography.caption(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    activeTrackColor: AppColors.tealAccent,
                                    inactiveTrackColor: AppColors.border,
                                    trackHeight: 3.5,
                                    rangeTickMarkShape:
                                        const RoundRangeSliderTickMarkShape(
                                      tickMarkRadius: 0,
                                    ),
                                    rangeThumbShape:
                                        const _MintBorderedRangeThumbShape(),
                                    overlayShape:
                                        SliderComponentShape.noOverlay,
                                  ),
                                  child: RangeSlider(
                                    values:
                                        RangeValues(effectiveMin, effectiveMax),
                                    min: bounds.min,
                                    max: bounds.max,
                                    divisions:
                                        ((bounds.max - bounds.min) >= 100)
                                            ? 20
                                            : null,
                                    onChanged: (values) => ref
                                        .read(searchFilterProvider.notifier)
                                        .setPriceRange(
                                          values.start,
                                          values.end,
                                        ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _minPriceCtrl,
                                        keyboardType: TextInputType.number,
                                        inputFormatters: [
                                          FilteringTextInputFormatter.digitsOnly,
                                          LengthLimitingTextInputFormatter(6),
                                        ],
                                        decoration: const InputDecoration(
                                          labelText: 'Min (₹)',
                                          isDense: true,
                                          border: OutlineInputBorder(),
                                        ),
                                        onSubmitted: (val) {
                                          final parsed = double.tryParse(val);
                                          if (parsed == null) return;
                                          final clampedMin = parsed.clamp(
                                            bounds.min,
                                            effectiveMax,
                                          );
                                          ref
                                              .read(
                                                searchFilterProvider.notifier,
                                              )
                                              .setPriceRange(
                                                clampedMin,
                                                effectiveMax,
                                              );
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: TextField(
                                        controller: _maxPriceCtrl,
                                        keyboardType: TextInputType.number,
                                        inputFormatters: [
                                          FilteringTextInputFormatter.digitsOnly,
                                          LengthLimitingTextInputFormatter(6),
                                        ],
                                        decoration: const InputDecoration(
                                          labelText: 'Max (₹)',
                                          isDense: true,
                                          border: OutlineInputBorder(),
                                        ),
                                        onSubmitted: (val) {
                                          final parsed = double.tryParse(val);
                                          if (parsed == null) return;
                                          final clampedMax = parsed.clamp(
                                            effectiveMin,
                                            bounds.max,
                                          );
                                          ref
                                              .read(
                                                searchFilterProvider.notifier,
                                              )
                                              .setPriceRange(
                                                effectiveMin,
                                                clampedMax,
                                              );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: productsAsync.when(
                    data: (_) => products.isEmpty
                        ? EmptyStateView(
                            icon: Icons.search_off_rounded,
                            title: 'No results found',
                            subtitle: 'Try clearing or widening your filters.',
                            actionLabel: 'Clear filters',
                            onAction: () {
                              _searchController.clear();
                              ref
                                  .read(searchFilterProvider.notifier)
                                  .resetFilters();
                            },
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final crossAxisCount =
                                  constraints.maxWidth >= 600 ? 3 : 2;
                              return GridView.builder(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.screenHorizontal,
                                  0,
                                  AppSpacing.screenHorizontal,
                                  18,
                                ),
                                itemCount: products.length,
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                  childAspectRatio: 0.70,
                                ),
                                itemBuilder: (context, index) {
                                  final product = products[index];
                                  return ProductGridCard(
                                    product: product,
                                    isWishlisted: wishlist.contains(product.id),
                                    onTap: () =>
                                        context.push('/product/${product.id}'),
                                    onToggleWishlist: () => ref
                                        .read(wishlistProvider.notifier)
                                        .toggle(product.id),
                                  );
                                },
                              );
                            },
                          ),
                    loading: () => const ProductGridSkeletonView(itemCount: 6),
                    error: (e, _) => ErrorStateView(
                      message: 'Failed to load products.',
                      onRetry: () => ref.invalidate(productsProvider),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MintBorderedRangeThumbShape extends RangeSliderThumbShape {
  const _MintBorderedRangeThumbShape();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size(20, 20);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    bool isDiscrete = false,
    bool isEnabled = false,
    bool? isOnTop,
    TextDirection? textDirection,
    required SliderThemeData sliderTheme,
    Thumb? thumb,
    bool? isPressed,
  }) {
    final canvas = context.canvas;
    final fill = Paint()..color = AppColors.mintSoft;
    final border = Paint()
      ..color = AppColors.tealAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawCircle(center, 8.5, fill);
    canvas.drawCircle(center, 8.5, border);
  }
}
