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

/// Screen 07: Search & Filter matching `sheet_05_08_browse.jpg` Col 3.
class SearchFilterScreen extends ConsumerStatefulWidget {
  const SearchFilterScreen({super.key});

  @override
  ConsumerState<SearchFilterScreen> createState() => _SearchFilterScreenState();
}

class _SearchFilterScreenState extends ConsumerState<SearchFilterScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(searchFilterProvider).query,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
    final products = ref.watch(filteredProductsProvider);
    final wishlist = ref.watch(wishlistProvider);

    final isAllActive = filter.selectedCategory == 'All' &&
        !filter.sortByPriceAsc &&
        !filter.rating45Plus &&
        !filter.inStockOnly;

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
                      final notifier = ref.read(searchFilterProvider.notifier);
                      if (filter.selectedCategory != 'All') {
                        notifier.setCategory('All');
                      }
                      notifier.setQuery(value);
                    },
                    suffix: IconButton(
                      icon: const Icon(
                        Icons.tune_rounded,
                        size: 19,
                        color: AppColors.primaryDark,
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
                          label: 'All',
                          selected: isAllActive,
                          onTap: () {
                            _searchController.clear();
                            ref.read(searchFilterProvider.notifier)
                              ..setQuery('')
                              ..selectAll();
                          },
                        ),
                        const SizedBox(width: 8),
                        FilterChipPill(
                          label: 'Price',
                          trailingIcon: Icons.keyboard_arrow_down_rounded,
                          selected: filter.sortByPriceAsc,
                          onTap: () => ref
                              .read(searchFilterProvider.notifier)
                              .togglePriceSort(),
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
                      ],
                    ),
                  ),
                ),
                if (filter.showPriceSlider) ...[
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.screenHorizontal,
                    ),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border, width: 1),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Price Range',
                            style: AppTypography.cardTitle().copyWith(
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          RichText(
                            text: TextSpan(
                              text:
                                  '${CurrencyFormatter.format(filter.minPrice.round())} - ${CurrencyFormatter.format(filter.maxPrice.round())}',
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
                              overlayShape: SliderComponentShape.noOverlay,
                            ),
                            child: RangeSlider(
                              values: RangeValues(
                                filter.minPrice.clamp(100, 25000),
                                filter.maxPrice.clamp(100, 25000),
                              ),
                              min: 100,
                              max: 25000,
                              divisions: 49,
                              onChanged: (values) => ref
                                  .read(searchFilterProvider.notifier)
                                  .setPriceRange(values.start, values.end),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Expanded(
                  child: productsAsync.when(
                    data: (_) => products.isEmpty
                        ? EmptyStateView(
                            icon: Icons.search_off_rounded,
                            title: 'No matching rentals found',
                            subtitle: 'Try clearing or widening your filters.',
                            actionLabel: 'Reset filters',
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
                    loading: () => const ListSkeletonView(itemCount: 4),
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
