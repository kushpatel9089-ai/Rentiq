import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/accent_gradient_background.dart';
import '../../../../core/widgets/floating_bottom_nav.dart';
import '../../../../core/widgets/section_header_two_tone.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../../booking/presentation/providers/booking_provider.dart';
import '../../domain/product.dart';
import '../providers/catalog_provider.dart';
import '../widgets/home_redesign_widgets.dart';

/// Redesigned Renter Home Screen matching the reference layout & dynamic accent
/// tint system while keeping all data live from Firestore & existing routes.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final ScrollController _scrollCtrl = ScrollController();
  bool _isCompactHeader = false;
  int _activeBannerIndex = 0;
  String? _selectedCategoryId;

  static const List<Color> _bannerAccentCycle = [
    AppColors.accentPurple,
    AppColors.accentPink,
    AppColors.accentOrange,
    AppColors.accentGreen,
  ];

  bool _cityPromptScheduled = false;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _cityPromptScheduled) return;
      _cityPromptScheduled = true;
      if (!ref.read(hasSavedCityProvider)) {
        _openCityPicker();
      }
    });
  }

  void _onScroll() {
    final nextCompact = _scrollCtrl.hasClients && _scrollCtrl.offset > 64;
    if (nextCompact != _isCompactHeader) {
      setState(() => _isCompactHeader = nextCompact);
    }
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  Color _bannerAccentAt(int index, BannerItem slide) {
    final fallback = _bannerAccentCycle[index % _bannerAccentCycle.length];
    return AppColors.fromHex(slide.accentColorHex, fallback);
  }

  Future<void> _pickRentalDates() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = ref.read(selectedHomeDateRangeProvider);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: current ??
          DateTimeRange(
            start: today.add(const Duration(days: 1)),
            end: today.add(const Duration(days: 3)),
          ),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
                primary: AppColors.primaryBlue,
                onPrimary: AppColors.surface,
              ),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked == null) return;
    final start = DateTime(picked.start.year, picked.start.month, picked.start.day);
    final rawEnd = DateTime(picked.end.year, picked.end.month, picked.end.day);
    final safeEnd = rawEnd.isAfter(start)
        ? rawEnd
        : start.add(const Duration(days: 1));
    ref
        .read(selectedHomeDateRangeProvider.notifier)
        .setRange(DateTimeRange(start: start, end: safeEnd));
  }

  Future<void> _openCityPicker() async {
    final current = ref.read(selectedCityProvider);
    final picked = await showCityPickerSheet(context, currentCity: current);
    if (picked != null) {
      ref.read(selectedCityProvider.notifier).setCity(picked);
    }
  }

  void _handleBannerTap(BannerItem banner) {
    final target = banner.resolveNavigationTarget();
    switch (target.type) {
      case BannerNavType.product:
        context.push('/product/${Uri.encodeComponent(target.value)}');
      case BannerNavType.category:
        ref.read(searchFilterProvider.notifier).applyCategoryRoute(target.value);
        context.push(AppRoutes.search);
      case BannerNavType.sale:
        context.push(
          target.value == 'top_value' ? '/deals/topValue' : '/deals/flashSale',
        );
      case BannerNavType.external:
        final uri = Uri.tryParse(target.value);
        if (uri != null) {
          launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      case BannerNavType.none:
        break;
    }
  }

  void _onNavTap(int index) {
    if (index == 0) return;
    if (index == 1) {
      context.push(AppRoutes.categories);
      return;
    }
    navigateCustomerTab(context, 3);
  }

  @override
  Widget build(BuildContext context) {
    final runtimeConfig =
        ref.watch(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
    final selectedCity = ref.watch(selectedCityProvider);
    final dateRange = ref.watch(selectedHomeDateRangeProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final bannersAsync = ref.watch(bannersProvider);
    final productsAsync = ref.watch(productsProvider);
    final popularRentals = ref.watch(popularRentalsProvider);
    final wishlist = ref.watch(wishlistProvider);
    final topReviews = ref.watch(topReviewsProvider).value ?? const [];
    final activeBookingsCount =
        (ref.watch(bookingsProvider).value ?? const [])
            .where((b) => b.isActive)
            .length;

    final banners = bannersAsync.value ?? const <BannerItem>[];
    final slides = banners.isNotEmpty
        ? banners
        : popularRentals
            .take(5)
            .map(
              (p) => BannerItem(
                id: p.id,
                title: p.name,
                subtitle: p.category,
                pricePerDayLabel:
                    'from ${CurrencyFormatter.format(p.dailyPrice)}/day',
                imageUrl: p.imageAsset,
                productId: p.id,
              ),
            )
            .toList();

    final activeBannerAccent = slides.isEmpty
        ? AppColors.accentPurple
        : _bannerAccentAt(
            _activeBannerIndex.clamp(0, slides.length - 1),
            slides[_activeBannerIndex.clamp(0, slides.length - 1)],
          );
    final topTint = AppColors.tintForAccent(activeBannerAccent, strength: 0.22);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) SystemNavigator.pop();
      },
      child: Scaffold(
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
                    RefreshIndicator(
                      color: AppColors.primaryBlue,
                      onRefresh: () async {
                        ref.invalidate(bannersProvider);
                        ref.invalidate(categoriesProvider);
                        ref.invalidate(productsProvider);
                        ref.invalidate(topReviewsProvider);
                      },
                      child: CustomScrollView(
                        controller: _scrollCtrl,
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          // Sticky header bar collapsing smoothly on scroll
                          SliverAppBar(
                            pinned: true,
                            floating: false,
                            elevation: 0,
                            automaticallyImplyLeading: false,
                            toolbarHeight: 62,
                            backgroundColor: _isCompactHeader
                                ? AppColors.surface.withValues(alpha: 0.96)
                                : AppColors.transparent,
                            surfaceTintColor: AppColors.transparent,
                            titleSpacing: AppSpacing.screenH,
                            title: _isCompactHeader
                                ? Row(
                                    children: [
                                      Flexible(
                                        child: HomeLocationPill(
                                          city: selectedCity,
                                          onTap: _openCityPicker,
                                          compact: true,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: HomeDateSelectorCard(
                                          dateRange: dateRange,
                                          onTap: _pickRentalDates,
                                          compact: true,
                                        ),
                                      ),
                                    ],
                                  )
                                : Row(
                                    children: [
                                      Flexible(
                                        child: HomeLocationPill(
                                          city: selectedCity,
                                          onTap: _openCityPicker,
                                        ),
                                      ),
                                      const Spacer(),
                                      HomeCircleAction(
                                        icon: Icons.search_rounded,
                                        semanticLabel: 'Search rentals',
                                        onTap: () {
                                          ref
                                              .read(
                                                searchFilterProvider.notifier,
                                              )
                                              .applyCategoryRoute(null);
                                          context.push(AppRoutes.search);
                                        },
                                      ),
                                      const SizedBox(width: 8),
                                      HomeCircleAction(
                                        icon: Icons.shopping_cart_outlined,
                                        semanticLabel: 'My orders and cart',
                                        badgeCount: activeBookingsCount,
                                        onTap: () =>
                                            navigateCustomerTab(context, 1),
                                      ),
                                    ],
                                  ),
                          ),
                          SliverToBoxAdapter(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 6),
                                // Full-width "Select rental dates" card
                                Padding(
                                  padding: AppSpacing.screenPadding,
                                  child: HomeDateSelectorCard(
                                    dateRange: dateRange,
                                    onTap: _pickRentalDates,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                // Auto-advancing banner carousel with next-slide peek
                                if (bannersAsync.isLoading && slides.isEmpty)
                                  const Padding(
                                    padding: AppSpacing.screenPadding,
                                    child: SkeletonBox(
                                      height: 186,
                                      borderRadius: AppSpacing.radiusXl,
                                    ),
                                  )
                                else if (slides.isNotEmpty)
                                  HomeBannerCarousel(
                                    slides: slides,
                                    autoAdvanceDuration:
                                        runtimeConfig.carouselDuration,
                                    slideAccentAt: _bannerAccentAt,
                                    onSlideChanged: (index) {
                                      setState(
                                        () => _activeBannerIndex = index,
                                      );
                                    },
                                    onTapBanner: _handleBannerTap,
                                  ),
                                const SizedBox(height: 20),
                                // 2x2 Category bento grid
                                categoriesAsync.when(
                                  loading: () => Padding(
                                    padding: AppSpacing.screenPadding,
                                    child: GridView.count(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      crossAxisCount: 2,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 12,
                                      childAspectRatio: 0.96,
                                      children: const [
                                        SkeletonBox(height: 160),
                                        SkeletonBox(height: 160),
                                        SkeletonBox(height: 160),
                                        SkeletonBox(height: 160),
                                      ],
                                    ),
                                  ),
                                  error: (e, _) => Padding(
                                    padding: AppSpacing.screenPadding,
                                    child: ErrorStateView(
                                      message: 'Unable to load categories.',
                                      onRetry: () =>
                                          ref.invalidate(categoriesProvider),
                                    ),
                                  ),
                                  data: (categories) {
                                    if (categories.isEmpty) {
                                      return const SizedBox.shrink();
                                    }
                                    final topFour = categories.take(4).toList();
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: AppSpacing.screenPadding,
                                          child: GridView.builder(
                                            shrinkWrap: true,
                                            physics:
                                                const NeverScrollableScrollPhysics(),
                                            itemCount: topFour.length,
                                            gridDelegate:
                                                const SliverGridDelegateWithFixedCrossAxisCount(
                                              crossAxisCount: 2,
                                              crossAxisSpacing: 12,
                                              mainAxisSpacing: 12,
                                              childAspectRatio: 0.84,
                                            ),
                                            itemBuilder: (_, idx) {
                                              final cat = topFour[idx];
                                              return HomeCategoryBentoCard(
                                                category: cat,
                                                onTap: () {
                                                  ref
                                                      .read(
                                                        searchFilterProvider
                                                            .notifier,
                                                      )
                                                      .applyCategoryRoute(
                                                        cat.name,
                                                      );
                                                  context.push(
                                                    AppRoutes.search,
                                                  );
                                                },
                                              );
                                            },
                                          ),
                                        ),
                                        const SizedBox(height: 26),
                                        // "Top Categories" strip + tinted 3-col sub-category panel
                                        HomeTopCategoriesPanel(
                                          categories: categories,
                                          selectedCategoryId:
                                              _selectedCategoryId ??
                                                  categories.first.id,
                                          products: productsAsync.value ??
                                              const <Product>[],
                                          onSelectCategory: (cat) {
                                            setState(
                                              () =>
                                                  _selectedCategoryId = cat.id,
                                            );
                                          },
                                          onViewAll: () => context
                                              .push(AppRoutes.categories),
                                          onTapCategory: (cat) {
                                            ref
                                                .read(
                                                  searchFilterProvider.notifier,
                                                )
                                                .applyCategoryRoute(cat.name);
                                            context.push(AppRoutes.search);
                                          },
                                          onTapProduct: (prod) => context.push(
                                            '/product/${Uri.encodeComponent(prod.id)}',
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 26),
                                // "Trending Items" horizontal carousel
                                Padding(
                                  padding: AppSpacing.screenPadding,
                                  child: SectionHeaderTwoTone(
                                    leadingText: 'Trending',
                                    accentText: 'Items',
                                    accentColor: AppColors.accentPinkActive,
                                    actionLabel: 'View All',
                                    fontSize: 21,
                                    onActionTap: () {
                                      ref
                                          .read(searchFilterProvider.notifier)
                                          .applyCategoryRoute(null);
                                      context.push(AppRoutes.search);
                                    },
                                  ),
                                ),
                                const SizedBox(height: 12),
                                productsAsync.when(
                                  loading: () => const Padding(
                                    padding: AppSpacing.screenPadding,
                                    child: SkeletonBox(height: 230),
                                  ),
                                  error: (_, _) => Padding(
                                    padding: AppSpacing.screenPadding,
                                    child: ErrorStateView(
                                      message: 'Unable to load rentals.',
                                      onRetry: () =>
                                          ref.invalidate(productsProvider),
                                    ),
                                  ),
                                  data: (_) {
                                    if (popularRentals.isEmpty) {
                                      return Padding(
                                        padding: AppSpacing.screenPadding,
                                        child: Text(
                                          'No products published yet.',
                                          style: AppTypography.bodySmall(),
                                        ),
                                      );
                                    }
                                    return SizedBox(
                                      height: 274,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        padding: AppSpacing.screenPadding,
                                        itemCount: popularRentals.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(width: 12),
                                        itemBuilder: (context, index) {
                                          final product = popularRentals[index];
                                          return HomeTrendingItemCard(
                                            product: product,
                                            dateRange: dateRange,
                                            isWishlisted:
                                                wishlist.contains(product.id),
                                            onTap: () => context.push(
                                              '/product/${Uri.encodeComponent(product.id)}',
                                            ),
                                            onAddTap: () => context.push(
                                              '/rental-duration/${Uri.encodeComponent(product.id)}',
                                            ),
                                            onToggleWishlist: () => ref
                                                .read(wishlistProvider.notifier)
                                                .toggle(product.id),
                                          );
                                        },
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(height: 28),
                                // "Transparent prices / Zero Surprises" policy carousel
                                const HomeHighlightCarousel(),
                                if (topReviews.isNotEmpty) ...[
                                  const SizedBox(height: 28),
                                  // "Served more than N orders" + live reviews carousel
                                  HomeReviewsCarousel(
                                    ordersLabel: runtimeConfig.ordersServedLabel,
                                    reviews: topReviews,
                                  ),
                                ],
                                const SizedBox(height: 28),
                                // "Our Impact" stats card
                                const HomeImpactCard(),
                                const SizedBox(height: 20),
                                // "Rent with peace" dark navy gradient promise card
                                const HomePromiseCard(),
                                // Generous bottom clearance so nothing hides behind floating nav
                                const SizedBox(
                                  height: AppSpacing.bottomNavClearance,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Floating bottom pill navigation bar + detached Search button
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: FloatingRentiqNav(
                        currentIndex: 0,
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
      ),
    );
  }
}
