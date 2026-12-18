import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_bottom_nav.dart';
import '../../../../core/widgets/circle_icon_button.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/product_cards.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../../account/presentation/providers/account_provider.dart';
import '../../domain/product.dart';
import '../providers/catalog_provider.dart';

/// Screen 05: Home Screen powered by realtime Firestore banners, categories, sales, & products.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String? _selectedCategoryId;

  Future<void> _handleBannerTap(BannerItem banner) async {
    if (!banner.active) return;
    final type = (banner.targetType ?? '').toLowerCase().trim();
    final targetId = (banner.targetId ?? '').trim();

    if (type == 'product' || (type.isEmpty && banner.productId != null)) {
      final pid = targetId.isNotEmpty ? targetId : (banner.productId ?? '');
      if (pid.isEmpty) return;
      context.push('/product/${Uri.encodeComponent(pid)}');
      return;
    }

    if (type == 'category' ||
        (type.isEmpty &&
            (banner.targetCategoryName != null || banner.categoryId != null))) {
      final cat = targetId.isNotEmpty
          ? targetId
          : (banner.targetCategoryName ?? banner.categoryId);
      if (cat == null || cat.isEmpty) return;
      ref.read(searchFilterProvider.notifier).applyCategoryRoute(cat);
      context.push(AppRoutes.search);
      return;
    }

    if (type == 'sale' || type == 'deals') {
      final dealType = targetId == 'top_value' ? 'top_value' : 'flash';
      context.push('/deals/$dealType');
      return;
    }

    if (type == 'url' || type == 'external' || banner.ctaUrl != null) {
      final rawUrl = targetId.isNotEmpty ? targetId : (banner.ctaUrl ?? '');
      final uri = Uri.tryParse(rawUrl);
      if (uri == null || !uri.hasScheme) return;
      try {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        // Safe no-op if URL cannot be launched.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final runtimeConfig =
        ref.watch(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
    final categoriesAsync = ref.watch(categoriesProvider);
    final bannersAsync = ref.watch(bannersProvider);
    final productsAsync = ref.watch(productsProvider);
    final popularRentals = ref.watch(popularRentalsProvider);
    final salesAsync = ref.watch(activeSalesProvider);
    final saleProducts = ref.watch(saleProductsProvider);
    final valueDeals = ref.watch(topValueDealsProvider);
    final wishlist = ref.watch(wishlistProvider);
    final notifications = ref.watch(notificationsProvider).value ?? const [];
    final hasUnread = notifications.any((n) => !n.isRead);

    final activeFlashEndsAt = salesAsync.value
        ?.where((s) => s.type == 'flash_sale')
        .firstOrNull
        ?.endsAt;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                12,
                AppSpacing.screenHorizontal,
                16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: const HighQualityImage(
                          source: AppAssets.rentiqLogo,
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              AppStrings.appTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: AppTypography.headlineMedium().copyWith(
                                fontSize: 21,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Rent what you love',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: AppTypography.bodySmall(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          CircleIconButton(
                            icon: Icons.notifications_none_rounded,
                            onTap: () => context.push(AppRoutes.notifications),
                          ),
                          if (hasUnread)
                            Positioned(
                              top: 6,
                              right: 7,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: AppColors.emerald,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  CustomTextField(
                    hintText: 'Search for products...',
                    prefixIcon: Icons.search_rounded,
                    readOnly: true,
                    verticalPadding: 13,
                    onTap: () {
                      ref
                          .read(searchFilterProvider.notifier)
                          .applyCategoryRoute(null);
                      context.push(AppRoutes.search);
                    },
                  ),
                  const SizedBox(height: 16),
                  bannersAsync.when(
                    data: (banners) {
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
                      if (slides.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return _FeaturedProductCarousel(
                        slides: slides,
                        autoAdvanceDuration: runtimeConfig.carouselDuration,
                        onTapBanner: (banner) => _handleBannerTap(banner),
                      );
                    },
                    loading: () => LayoutBuilder(
                      builder: (context, constraints) {
                        final h = (constraints.maxWidth * 0.54).clamp(180.0, 224.0);
                        return SkeletonBox(
                          height: h,
                          borderRadius: AppSpacing.radiusLg,
                        );
                      },
                    ),
                    error: (_, _) => const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: 'Categories',
                    actionLabel: 'View all',
                    onActionTap: () => context.push(AppRoutes.categories),
                  ),
                  const SizedBox(height: 10),
                  categoriesAsync.when(
                    data: (categories) {
                      if (categories.isEmpty) {
                        return Text(
                          'No categories available yet.',
                          style: AppTypography.bodySmall(
                            color: AppColors.textSecondary,
                          ),
                        );
                      }
                      final selectedId =
                          _selectedCategoryId ?? categories.first.id;
                      return SizedBox(
                        height: 98,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: categories.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (context, index) {
                            final category = categories[index];
                            return HomeCategoryTile(
                              category: category,
                              isSelected: selectedId == category.id,
                              onTap: () {
                                setState(() => _selectedCategoryId = category.id);
                                ref
                                    .read(searchFilterProvider.notifier)
                                    .applyCategoryRoute(category.name);
                                context.push(AppRoutes.search);
                              },
                            );
                          },
                        ),
                      );
                    },
                    loading: () => const SizedBox(
                      height: 98,
                      child: Row(
                        children: [
                          SkeletonBox(width: 76, height: 86),
                          SizedBox(width: 12),
                          SkeletonBox(width: 76, height: 86),
                          SizedBox(width: 12),
                          SkeletonBox(width: 76, height: 86),
                        ],
                      ),
                    ),
                    error: (_, _) => ErrorStateView(
                      message: 'Unable to load categories.',
                      onRetry: () => ref.invalidate(categoriesProvider),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _SectionHeader(
                    title: 'Popular Rentals',
                    actionLabel: 'See all',
                    onActionTap: () {
                      ref
                          .read(searchFilterProvider.notifier)
                          .applyCategoryRoute(null);
                      context.push(AppRoutes.search);
                    },
                  ),
                  const SizedBox(height: 10),
                  productsAsync.when(
                    data: (_) {
                      if (popularRentals.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            'No products published yet.',
                            style: AppTypography.bodySmall(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        );
                      }
                      return SizedBox(
                        height: 108,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: popularRentals.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (context, index) {
                            final product = popularRentals[index];
                            return PopularRentalCard(
                              product: product,
                              isWishlisted: wishlist.contains(product.id),
                              onToggleWishlist: () => ref
                                  .read(wishlistProvider.notifier)
                                  .toggle(product.id),
                              onTap: () =>
                                  context.push('/product/${product.id}'),
                            );
                          },
                        ),
                      );
                    },
                    loading: () => const SkeletonBox(height: 108),
                    error: (_, _) => ErrorStateView(
                      message: 'Unable to load rentals.',
                      onRetry: () => ref.invalidate(productsProvider),
                    ),
                  ),
                  if (saleProducts.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    _SectionHeader(
                      title: 'Lowest Prices: Only Live in Sale',
                      trailingWidget: SaleCountdownChip(
                        endsAt: activeFlashEndsAt,
                        initialDuration: runtimeConfig.saleCountdownDuration,
                      ),
                      actionLabel: 'View all',
                      onActionTap: () => context.push('/deals/flashSale'),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 228,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: saleProducts.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final product = saleProducts[index];
                          return DealProductCard(
                            product: product,
                            isSaleMode: true,
                            isWishlisted: wishlist.contains(product.id),
                            onTap: () => context.push('/product/${product.id}'),
                            onToggleWishlist: () => ref
                                .read(wishlistProvider.notifier)
                                .toggle(product.id),
                          );
                        },
                      ),
                    ),
                  ],
                  if (valueDeals.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    _SectionHeader(
                      title: 'Top Value Deals',
                      actionLabel: 'View all',
                      onActionTap: () => context.push('/deals/topValue'),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 204,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: valueDeals.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final product = valueDeals[index];
                          return DealProductCard(
                            product: product,
                            isSaleMode: false,
                            isWishlisted: wishlist.contains(product.id),
                            onTap: () => context.push('/product/${product.id}'),
                            onToggleWishlist: () => ref
                                .read(wishlistProvider.notifier)
                                .toggle(product.id),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: AppBottomNav(
        currentIndex: 0,
        onTap: (index) {
          if (index == 0) return;
          navigateCustomerTab(context, index);
        },
      ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onActionTap,
    this.trailingWidget,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onActionTap;
  final Widget? trailingWidget;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sectionTitle().copyWith(fontSize: 16),
                ),
              ),
              if (trailingWidget != null) ...[
                const SizedBox(width: 8),
                trailingWidget!,
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          onTap: onActionTap,
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  actionLabel,
                  style: AppTypography.bodySmall(
                    color: AppColors.textSecondary,
                  ).copyWith(fontSize: 12.5, fontWeight: FontWeight.w500),
                ),
                const SizedBox(width: 3),
                const Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FeaturedProductCarousel extends StatefulWidget {
  const _FeaturedProductCarousel({
    required this.slides,
    required this.onTapBanner,
    this.autoAdvanceDuration = AppConstants.carouselAutoAdvanceDuration,
  });

  final List<BannerItem> slides;
  final ValueChanged<BannerItem> onTapBanner;
  final Duration autoAdvanceDuration;

  @override
  State<_FeaturedProductCarousel> createState() =>
      _FeaturedProductCarouselState();
}

class _FeaturedProductCarouselState extends State<_FeaturedProductCarousel> {
  static const int _initialVirtualPage = 5000;
  late final PageController _pageController;
  Timer? _autoPlayTimer;
  int _virtualIndex = _initialVirtualPage;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _initialVirtualPage);
    _startAutoPlay();
  }

  @override
  void didUpdateWidget(covariant _FeaturedProductCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoAdvanceDuration != widget.autoAdvanceDuration ||
        oldWidget.slides.length != widget.slides.length) {
      _startAutoPlay();
    }
  }

  void _startAutoPlay() {
    _autoPlayTimer?.cancel();
    if (widget.slides.length <= 1) return;
    _autoPlayTimer = Timer.periodic(
      widget.autoAdvanceDuration,
      (_) {
        if (!mounted || _isDragging || !_pageController.hasClients) return;
        _pageController.nextPage(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      },
    );
  }

  void _stopAutoPlay() {
    _autoPlayTimer?.cancel();
    _autoPlayTimer = null;
  }

  void _jumpToDot(int targetDot) {
    if (!mounted || !_pageController.hasClients || widget.slides.isEmpty) return;
    final len = widget.slides.length;
    final currentMod = _virtualIndex % len;
    final delta = targetDot - currentMod;
    _pageController.animateToPage(
      _virtualIndex + delta,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _stopAutoPlay();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slides = widget.slides;
    final activeDot = _virtualIndex % slides.length;
    final radius = BorderRadius.circular(AppSpacing.radiusLg);

    return LayoutBuilder(
      builder: (context, outerConstraints) {
        final bannerWidth = outerConstraints.maxWidth;
        final bannerHeight = (bannerWidth * 0.54).clamp(180.0, 224.0);
        final textRightInset = (bannerWidth * 0.30).clamp(72.0, 140.0);

        return ClipRRect(
          borderRadius: radius,
          child: Container(
            height: bannerHeight,
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  AppColors.primaryDark,
                  AppColors.bannerGradientEnd,
                ],
              ),
              borderRadius: radius,
            ),
            child: Stack(
              children: [
                Listener(
                  onPointerDown: (_) {
                    _isDragging = true;
                    _stopAutoPlay();
                  },
                  onPointerUp: (_) {
                    if (_isDragging) {
                      _isDragging = false;
                      _startAutoPlay();
                    }
                  },
                  onPointerCancel: (_) {
                    if (_isDragging) {
                      _isDragging = false;
                      _startAutoPlay();
                    }
                  },
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      if (notification is ScrollStartNotification &&
                          notification.dragDetails != null) {
                        _isDragging = true;
                        _stopAutoPlay();
                      } else if (notification is ScrollEndNotification &&
                          _isDragging) {
                        _isDragging = false;
                        _startAutoPlay();
                      }
                      return false;
                    },
                    child: PageView.builder(
                      controller: _pageController,
                      onPageChanged: (idx) {
                        if (mounted) {
                          setState(() => _virtualIndex = idx);
                        }
                      },
                      itemBuilder: (context, index) {
                        final slide = slides[index % slides.length];
                        final hasImage = slide.imageUrl.trim().isNotEmpty;

                        return GestureDetector(
                          onTap: () => widget.onTapBanner(slide),
                          behavior: HitTestBehavior.opaque,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (hasImage)
                                Positioned.fill(
                                  child: ClipRRect(
                                    borderRadius: radius,
                                    child: HighQualityImage(
                                      source: slide.imageUrl,
                                      width: bannerWidth,
                                      height: bannerHeight,
                                      fit: BoxFit.cover,
                                      backgroundColor: AppColors.bannerGradientEnd,
                                      progressColor: AppColors.mintTint,
                                      errorIconColor: AppColors.mintTint,
                                      fallbackIcon: Icons.devices_other_rounded,
                                    ),
                                  ),
                                )
                              else
                                Positioned(
                                  right: 20,
                                  top: 0,
                                  bottom: 24,
                                  child: Center(
                                    child: Container(
                                      width: 72,
                                      height: 72,
                                      decoration: BoxDecoration(
                                        color: AppColors.textOnDark
                                            .withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: const Icon(
                                        Icons.devices_other_rounded,
                                        size: 34,
                                        color: AppColors.mintTint,
                                      ),
                                    ),
                                  ),
                                ),
                              // Dark gradient scrim keeps white headline and CTA readable over full-bleed photos.
                              Positioned.fill(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.centerLeft,
                                      end: Alignment.centerRight,
                                      stops: const [0.0, 0.52, 1.0],
                                      colors: [
                                        AppColors.primaryDark
                                            .withValues(alpha: 0.94),
                                        AppColors.bannerGradientEnd
                                            .withValues(alpha: 0.72),
                                        AppColors.bannerGradientEnd
                                            .withValues(alpha: hasImage ? 0.16 : 0.0),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                height: 42,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [
                                        AppColors.primaryDark
                                            .withValues(alpha: 0.72),
                                        AppColors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  16,
                                  18,
                                  textRightInset,
                                  34,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      slide.pricePerDayLabel.isNotEmpty
                                          ? '${slide.title}\n${slide.pricePerDayLabel}'
                                          : '${slide.title}\n${slide.subtitle}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.headlineMedium(
                                        color: AppColors.textOnDark,
                                      ).copyWith(
                                        fontSize: bannerWidth < 330
                                            ? 15.5
                                            : 17.5,
                                        height: 1.24,
                                      ),
                                    ),
                                    InkWell(
                                      onTap: () => widget.onTapBanner(slide),
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusPill,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.primaryDark
                                              .withValues(alpha: 0.55),
                                          borderRadius: BorderRadius.circular(
                                            AppSpacing.radiusPill,
                                          ),
                                          border: Border.all(
                                            color: AppColors.textOnDark
                                                .withValues(alpha: 0.5),
                                            width: 1,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                'Rent Now',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.caption(
                                                  color: AppColors.textOnDark,
                                                ).copyWith(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            const Icon(
                                              Icons.arrow_forward_rounded,
                                              size: 13,
                                              color: AppColors.textOnDark,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(slides.length, (i) {
                      final isSelected = i == activeDot;
                      return GestureDetector(
                        onTap: () => _jumpToDot(i),
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 4,
                          ),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: isSelected ? 16 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.mintTint
                                  : AppColors.textOnDark.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
