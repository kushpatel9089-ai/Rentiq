import 'dart:async';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/rental_pricing.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/product_cards.dart';
import '../../../../core/widgets/section_header_two_tone.dart';
import '../../domain/category.dart';
import '../../domain/product.dart';
import 'location_picker_sheet.dart';

/// Opens Rentiq's full-height themed Location Picker with live GPS detection,
/// Popular cities landmark grid, and searchable All cities list.
Future<String?> showCityPickerSheet(
  BuildContext context, {
  required String currentCity,
}) {
  return showRentiqLocationPicker(context, currentCity: currentCity);
}

/// White pill-shaped location selector (`pin + city + dropdown arrow`).
class HomeLocationPill extends StatelessWidget {
  const HomeLocationPill({
    super.key,
    required this.city,
    required this.onTap,
    this.compact = false,
  });

  final String city;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Change city, currently $city',
      child: Material(
        color: AppColors.surface,
        borderRadius: AppRadius.brPill,
        elevation: 0,
        child: InkWell(
          borderRadius: AppRadius.brPill,
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(
              minHeight: compact ? 42 : 44,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 14,
              vertical: compact ? 8 : 10,
            ),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.brPill,
              boxShadow: AppShadows.cardSubtle,
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 18,
                  color: AppColors.textPrimary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    city,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cardTitle().copyWith(
                      fontSize: compact ? 13 : 14,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Round white elevated header icon button (Search / Cart).
class HomeCircleAction extends StatelessWidget {
  const HomeCircleAction({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              boxShadow: AppShadows.cardSubtle,
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Material(
              color: AppColors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: Icon(icon, size: 22, color: AppColors.textPrimary),
              ),
            ),
          ),
          if (badgeCount > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: const BoxDecoration(
                  color: AppColors.accentPinkActive,
                  borderRadius: AppRadius.brPill,
                ),
                child: Text(
                  badgeCount > 9 ? '9+' : '$badgeCount',
                  style: AppTypography.caption(color: AppColors.surface)
                      .copyWith(fontSize: 9.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// White rounded "Select rental dates" card with calendar icon & blue "Select" action.
class HomeDateSelectorCard extends StatelessWidget {
  const HomeDateSelectorCard({
    super.key,
    required this.dateRange,
    required this.onTap,
    this.compact = false,
  });

  final DateTimeRange? dateRange;
  final VoidCallback onTap;
  final bool compact;

  String _formatLabel() {
    if (dateRange == null) return 'Select rental dates';
    final fmt = DateFormat('d MMM');
    return '${fmt.format(dateRange!.start)} – ${fmt.format(dateRange!.end)}';
  }

  @override
  Widget build(BuildContext context) {
    final hasDates = dateRange != null;
    return Semantics(
      button: true,
      label: hasDates ? 'Rental dates ${_formatLabel()}' : 'Select rental dates',
      child: Material(
        color: AppColors.surface,
        borderRadius: compact ? AppRadius.brPill : AppRadius.brLg,
        child: InkWell(
          borderRadius: compact ? AppRadius.brPill : AppRadius.brLg,
          onTap: onTap,
          child: Container(
            width: compact ? null : double.infinity,
            constraints: BoxConstraints(minHeight: compact ? 42 : 54),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 16,
              vertical: compact ? 8 : 14,
            ),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: compact ? AppRadius.brPill : AppRadius.brLg,
              boxShadow: AppShadows.cardSubtle,
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_month_outlined,
                  size: compact ? 18 : 21,
                  color: hasDates
                      ? AppColors.primaryBlue
                      : AppColors.textPrimary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _formatLabel(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(
                      color: hasDates
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ).copyWith(
                      fontSize: compact ? 12.5 : 14.5,
                      fontWeight: hasDates ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(width: 8),
                  Text(
                    hasDates ? 'Change' : 'Select',
                    style: AppTypography.cardTitle(color: AppColors.primaryBlue)
                        .copyWith(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Auto-advancing rounded banner carousel with next-slide peek & elongated blue pill dot.
class HomeBannerCarousel extends StatefulWidget {
  const HomeBannerCarousel({
    super.key,
    required this.slides,
    required this.autoAdvanceDuration,
    required this.onTapBanner,
    required this.onSlideChanged,
    required this.slideAccentAt,
  });

  final List<BannerItem> slides;
  final Duration autoAdvanceDuration;
  final ValueChanged<BannerItem> onTapBanner;
  final ValueChanged<int> onSlideChanged;
  final Color Function(int index, BannerItem slide) slideAccentAt;

  @override
  State<HomeBannerCarousel> createState() => _HomeBannerCarouselState();
}

class _HomeBannerCarouselState extends State<HomeBannerCarousel> {
  late final PageController _pageCtrl;
  Timer? _timer;
  int _activeIndex = 0;
  bool _userDragging = false;

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController(viewportFraction: 0.90);
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant HomeBannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoAdvanceDuration != widget.autoAdvanceDuration ||
        oldWidget.slides.length != widget.slides.length) {
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.slides.length <= 1) return;
    _timer = Timer.periodic(widget.autoAdvanceDuration, (_) {
      if (!mounted || _userDragging || !_pageCtrl.hasClients) return;
      final next = (_activeIndex + 1) % widget.slides.length;
      _pageCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final bannerH = (constraints.maxWidth * 0.56).clamp(198.0, 228.0);
            return SizedBox(
              height: bannerH,
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n is ScrollStartNotification && n.dragDetails != null) {
                    _userDragging = true;
                  } else if (n is ScrollEndNotification) {
                    _userDragging = false;
                  }
                  return false;
                },
                child: PageView.builder(
                  controller: _pageCtrl,
                  padEnds: false,
                  itemCount: widget.slides.length,
                  onPageChanged: (index) {
                    setState(() => _activeIndex = index);
                    widget.onSlideChanged(index);
                  },
                  itemBuilder: (context, index) {
                    final slide = widget.slides[index];
                    final accent = widget.slideAccentAt(index, slide);
                    return Padding(
                      padding: EdgeInsets.only(
                        left: index == 0 ? AppSpacing.screenH : 6,
                        right: index == widget.slides.length - 1
                            ? AppSpacing.screenH
                            : 6,
                      ),
                      child: _BannerSlideCard(
                        slide: slide,
                        accent: accent,
                        onTap: () => widget.onTapBanner(slide),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
        if (widget.slides.length > 1) ...[
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.slides.length, (i) {
              final active = i == _activeIndex;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 22 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active
                      ? AppColors.primaryBlue
                      : AppColors.borderSubtle,
                  borderRadius: AppRadius.brPill,
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

class _BannerSlideCard extends StatelessWidget {
  const _BannerSlideCard({
    required this.slide,
    required this.accent,
    required this.onTap,
  });

  final BannerItem slide;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final deeper = Color.lerp(accent, AppColors.promiseNavyEnd, 0.25) ?? accent;
    return Material(
      color: AppColors.transparent,
      borderRadius: AppRadius.brXl,
      child: InkWell(
        borderRadius: AppRadius.brXl,
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: AppRadius.brXl,
            boxShadow: AppShadows.banner,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [accent, deeper],
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (slide.imageUrl.trim().isNotEmpty)
                Positioned.fill(
                  child: HighQualityImage(
                    source: slide.imageUrl,
                    fit: BoxFit.cover,
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      deeper.withValues(alpha: 0.90),
                      accent.withValues(alpha: 0.65),
                      accent.withValues(alpha: 0.25),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        slide.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.headlineLarge(
                          color: AppColors.textOnDark,
                        ).copyWith(fontSize: 20, height: 1.15),
                      ),
                    ),
                    if (slide.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Flexible(
                        child: Text(
                          slide.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall(
                            color: AppColors.textOnDark.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: const BoxDecoration(
                        color: AppColors.promiseIconLime,
                        borderRadius: AppRadius.brPill,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              slide.ctaLabel ??
                                  (slide.pricePerDayLabel.isNotEmpty
                                      ? slide.pricePerDayLabel
                                      : 'Explore now'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption(
                                color: AppColors.promiseNavyEnd,
                              ).copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: AppColors.promiseNavyEnd,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Large 2x2 Category Bento card with bold title, 2-line subtitle, and bottom accent strip.
class HomeCategoryBentoCard extends StatelessWidget {
  const HomeCategoryBentoCard({
    super.key,
    required this.category,
    required this.onTap,
  });

  final CategoryItem category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = category.accentColor;
    return Material(
      color: AppColors.surface,
      borderRadius: AppRadius.brXl,
      child: InkWell(
        borderRadius: AppRadius.brXl,
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.brXl,
            boxShadow: AppShadows.cardSubtle,
            border: Border.all(color: AppColors.borderLight),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 28,
                child: ColoredBox(color: accent),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardTitle().copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      category.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption(
                        color: AppColors.textSecondary,
                      ).copyWith(fontSize: 11.5, height: 1.3),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Center(
                        child: SizedBox(
                          width: double.infinity,
                          child: category.imageAsset != null
                            ? ClipRRect(
                                borderRadius: AppRadius.brMd,
                                child: HighQualityImage(
                                  source: category.imageAsset!,
                                  fit: BoxFit.contain,
                                ),
                              )
                            : Container(
                                decoration: BoxDecoration(
                                  color: AppColors.tintForAccent(
                                    accent,
                                    strength: 0.16,
                                  ),
                                  borderRadius: AppRadius.brMd,
                                ),
                                child: Icon(
                                  category.icon,
                                  size: 40,
                                  color: accent,
                                ),
                              ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Top Categories" section: horizontal tile strip + smooth tinted gradient 3-column panel
/// showing sub-categories (or live products in that category) + solid accent "View All" card.
class HomeTopCategoriesPanel extends StatelessWidget {
  const HomeTopCategoriesPanel({
    super.key,
    required this.categories,
    required this.selectedCategoryId,
    required this.products,
    required this.onSelectCategory,
    required this.onViewAll,
    required this.onTapProduct,
    required this.onTapCategory,
  });

  final List<CategoryItem> categories;
  final String selectedCategoryId;
  final List<Product> products;
  final ValueChanged<CategoryItem> onSelectCategory;
  final VoidCallback onViewAll;
  final ValueChanged<Product> onTapProduct;
  final ValueChanged<CategoryItem> onTapCategory;

  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty) return const SizedBox.shrink();
    final activeCat = categories
            .where((c) => c.id == selectedCategoryId)
            .firstOrNull ??
        categories.first;
    final accent = activeCat.accentColor;
    final panelTint = AppColors.tintForAccent(accent, strength: 0.18);

    final matchingProducts = products
        .where(
          (p) =>
              p.categoryId.toLowerCase() == activeCat.id.toLowerCase() ||
              p.category.toLowerCase() == activeCat.name.toLowerCase(),
        )
        .take(5)
        .toList();

    final hasSubs = activeCat.subCategories.isNotEmpty;
    final gridCount = hasSubs
        ? activeCat.subCategories.take(5).length
        : matchingProducts.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: AppSpacing.screenPadding,
          child: SectionHeaderTwoTone(
            leadingText: 'Top',
            accentText: 'Categories',
            accentColor: accent,
            actionLabel: 'View All',
            onActionTap: onViewAll,
            fontSize: 21,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 124,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: AppSpacing.screenPadding,
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final cat = categories[index];
              final selected = cat.id == activeCat.id;
              return GestureDetector(
                onTap: () => onSelectCategory(cat),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 82,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.tintForAccent(
                            cat.accentColor,
                            strength: 0.16,
                          )
                        : AppColors.transparent,
                    borderRadius: AppRadius.brMd,
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: AppRadius.brMd,
                          border: Border.all(
                            color: selected
                                ? cat.accentColor
                                : AppColors.borderLight,
                            width: selected ? 2.2 : 1,
                          ),
                          boxShadow: AppShadows.cardSubtle,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: cat.imageAsset != null
                            ? HighQualityImage(
                                source: cat.imageAsset!,
                                fit: BoxFit.cover,
                              )
                            : Icon(
                                cat.icon,
                                size: 28,
                                color: selected
                                    ? cat.accentColor
                                    : AppColors.textSecondary,
                              ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        cat.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: AppTypography.caption(
                          color: selected
                              ? cat.accentColor
                              : AppColors.textInk,
                        ).copyWith(
                          fontSize: 10.5,
                          height: 1.15,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          width: double.infinity,
          margin: AppSpacing.screenPadding,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: AppRadius.brXl,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [panelTint, AppColors.pageBg],
            ),
          ),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: gridCount + 1,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.68,
            ),
            itemBuilder: (context, idx) {
              if (idx == gridCount) {
                return Material(
                  color: accent,
                  borderRadius: AppRadius.brLg,
                  child: InkWell(
                    borderRadius: AppRadius.brLg,
                    onTap: () => onTapCategory(activeCat),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'View All',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: AppTypography.cardTitle(
                              color: AppColors.surface,
                            ).copyWith(fontSize: 12),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            activeCat.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: AppTypography.caption(
                              color: AppColors.surface.withValues(alpha: 0.9),
                            ).copyWith(fontSize: 10),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: 30,
                            height: 30,
                            decoration: const BoxDecoration(
                              color: AppColors.surface,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.arrow_forward_rounded,
                              size: 18,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              if (hasSubs) {
                final sub = activeCat.subCategories[idx];
                return _SubCategoryMiniCard(
                  title: sub.name,
                  imageUrl: sub.imageUrl,
                  fallbackIcon: activeCat.icon,
                  accent: accent,
                  onTap: () => onTapCategory(activeCat),
                );
              }

              final product = matchingProducts[idx];
              return _SubCategoryMiniCard(
                title: product.shortName,
                imageUrl: product.imageAsset,
                fallbackIcon: activeCat.icon,
                accent: accent,
                onTap: () => onTapProduct(product),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SubCategoryMiniCard extends StatelessWidget {
  const _SubCategoryMiniCard({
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
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.brLg,
            boxShadow: AppShadows.cardSubtle,
          ),
          child: Column(
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.tintForAccent(accent, strength: 0.08),
                    borderRadius: AppRadius.brMd,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: (imageUrl != null && imageUrl!.trim().isNotEmpty)
                      ? HighQualityImage(
                          source: imageUrl!,
                          fit: BoxFit.contain,
                        )
                      : Icon(fallbackIcon, size: 28, color: accent),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTypography.caption(color: AppColors.textPrimary)
                    .copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal white Trending Item card: red heart, large image, "+ Add" pill overlay,
/// date-driven price (or "Select Dates to view price"), and product title.
class HomeTrendingItemCard extends StatelessWidget {
  const HomeTrendingItemCard({
    super.key,
    required this.product,
    required this.isWishlisted,
    required this.dateRange,
    required this.onTap,
    required this.onAddTap,
    required this.onToggleWishlist,
  });

  final Product product;
  final bool isWishlisted;
  final DateTimeRange? dateRange;
  final VoidCallback onTap;
  final VoidCallback onAddTap;
  final VoidCallback onToggleWishlist;

  @override
  Widget build(BuildContext context) {
    final days = dateRange == null
        ? 0
        : dateRange!.end.difference(dateRange!.start).inDays.clamp(1, 365);
    final breakdown = dateRange == null
        ? null
        : calculateOptimalRentalPricing(
            days: days,
            pricePerDay: product.dailyPrice,
            pricePerWeek: product.weeklyPrice,
            pricePerMonth: product.monthlyPrice,
          );
    final hasPrice = product.dailyPrice > 0;

    return SizedBox(
      width: 176,
      child: Material(
        color: AppColors.surface,
        borderRadius: AppRadius.brXl,
        child: InkWell(
          borderRadius: AppRadius.brXl,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.brXl,
              boxShadow: AppShadows.cardSubtle,
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Container(
                          decoration: const BoxDecoration(
                            color: AppColors.surfaceMuted,
                            borderRadius: AppRadius.brLg,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: HighQualityImage(
                            source: product.imageAsset,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      if (product.isAiGenerated)
                        const Positioned(
                          top: 6,
                          left: 6,
                          child: AiImageLabel(compact: true),
                        ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Semantics(
                          button: true,
                          label: isWishlisted
                              ? 'Remove from wishlist'
                              : 'Add to wishlist',
                          child: GestureDetector(
                            onTap: onToggleWishlist,
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: const BoxDecoration(
                                color: AppColors.surface,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isWishlisted
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 19,
                                color: isWishlisted
                                    ? AppColors.wishlistRed
                                    : AppColors.textInk,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: Material(
                          color: AppColors.surface,
                          borderRadius: AppRadius.brPill,
                          child: InkWell(
                            borderRadius: AppRadius.brPill,
                            onTap: onAddTap,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: AppRadius.brPill,
                                border: Border.all(
                                  color: AppColors.textPrimary,
                                  width: 1.1,
                                ),
                              ),
                              child: Text(
                                '+ Add',
                                style: AppTypography.caption(
                                  color: AppColors.textPrimary,
                                ).copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  dateRange == null
                      ? (hasPrice ? 'Starting rate' : 'Select Dates to view price')
                      : '$days ${days == 1 ? 'day' : 'days'} · ${breakdown!.selectedUnit.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption(
                    color: dateRange == null
                        ? AppColors.textMuted
                        : AppColors.walletBadgeAccent,
                  ).copyWith(fontSize: 10.5),
                ),
                const SizedBox(height: 2),
                Text(
                  dateRange == null
                      ? (hasPrice
                          ? formatStartingDailyRate(product.dailyPrice)
                          : '₹ ——')
                      : CurrencyFormatter.format(breakdown!.totalRent),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle(color: AppColors.textPrimary)
                      .copyWith(fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall(color: AppColors.textInk)
                      .copyWith(fontWeight: FontWeight.w600, height: 1.25),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Transparent prices / Zero Surprises" Rentiq policy carousel using clean icons (no copied artwork).
class HomeHighlightCarousel extends StatelessWidget {
  const HomeHighlightCarousel({
    super.key,
    this.policyCards = const [],
  });

  final List<Map<String, dynamic>> policyCards;

  static const _defaults = [
    (
      title: 'Low Security Deposit',
      desc:
          'Transparent refundable deposits returned quickly after item inspection.',
      svgAsset: AppAssets.policySafeSvg,
      accent: AppColors.primaryBlue,
    ),
    (
      title: 'Doorstep Delivery',
      desc:
          'Track your delivery and pickup live with flexible time slots.',
      svgAsset: AppAssets.policyParcelSvg,
      accent: AppColors.walletBadgeAccent,
    ),
    (
      title: 'Zero Hidden Charges',
      desc:
          'Every fee and discount is broken down clearly before you confirm.',
      svgAsset: AppAssets.policyMagnifierSvg,
      accent: AppColors.accentPurple,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final items = List.generate(_defaults.length, (idx) {
      final def = _defaults[idx];
      final override = idx < policyCards.length ? policyCards[idx] : null;
      return (
        title: (override?['title']?.toString().trim().isNotEmpty == true)
            ? override!['title'].toString().trim()
            : def.title,
        desc: (override?['description']?.toString().trim().isNotEmpty == true)
            ? override!['description'].toString().trim()
            : def.desc,
        imageUrl: override?['imageUrl']?.toString().trim() ?? '',
        svgAsset: def.svgAsset,
        accent: def.accent,
      );
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: AppSpacing.screenPadding,
          child: SectionHeaderTwoTone(
            leadingText: 'Transparent prices\nZero',
            accentText: 'Surprises',
            accentColor: AppColors.accentPurple,
            fontSize: 21,
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: const BoxDecoration(
                color: AppColors.accentPurpleTint,
                borderRadius: AppRadius.brPill,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 14,
                    color: AppColors.accentPurple,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Rentiq Policy',
                    style: AppTypography.caption(color: AppColors.accentPurple)
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 244,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: AppSpacing.screenPadding,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, idx) {
              final item = items[idx];
              return Container(
                width: 248,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadius.brXl,
                  boxShadow: AppShadows.cardSubtle,
                  border: Border.all(color: AppColors.borderLight),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.sectionTitle().copyWith(
                        fontSize: 16.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Text(
                        item.desc,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodySmall(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: SizedBox(
                        width: 74,
                        height: 74,
                        child: item.imageUrl.startsWith('http')
                            ? ClipRRect(
                                borderRadius: AppRadius.brLg,
                                child: HighQualityImage(
                                  source: item.imageUrl,
                                  width: 74,
                                  height: 74,
                                  fit: BoxFit.contain,
                                ),
                              )
                            : SvgPicture.asset(
                                item.svgAsset,
                                width: 74,
                                height: 74,
                                fit: BoxFit.contain,
                              ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// "Served more than N orders" centered heading + auto-advancing animated
/// reviews slider (~4s/slide, pauses on touch/drag, looping, dot indicators).
class HomeReviewsCarousel extends StatefulWidget {
  const HomeReviewsCarousel({
    super.key,
    required this.ordersLabel,
    required this.reviews,
  });

  final String ordersLabel;
  final List<Map<String, dynamic>> reviews;

  @override
  State<HomeReviewsCarousel> createState() => _HomeReviewsCarouselState();
}

class _HomeReviewsCarouselState extends State<HomeReviewsCarousel> {
  late final PageController _pageCtrl;
  Timer? _autoTimer;
  int _activeIndex = 0;
  bool _userDragging = false;

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController(viewportFraction: 0.84);
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant HomeReviewsCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reviews.length != widget.reviews.length) {
      if (_activeIndex >= widget.reviews.length) _activeIndex = 0;
      _startTimer();
    }
  }

  void _startTimer() {
    _autoTimer?.cancel();
    if (widget.reviews.length <= 1) return;
    _autoTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || _userDragging || !_pageCtrl.hasClients) return;
      final next = (_activeIndex + 1) % widget.reviews.length;
      _pageCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reviews = widget.reviews;
    if (reviews.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        Padding(
          padding: AppSpacing.screenPadding,
          child: Column(
            children: [
              Text(
                'Served more than',
                style: AppTypography.headlineMedium(
                  color: AppColors.textPrimary,
                ).copyWith(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              Text(
                widget.ordersLabel,
                style: AppTypography.headlineLarge(
                  color: AppColors.ordersAccentOrange,
                ).copyWith(fontSize: 24, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 186,
          child: Listener(
            onPointerDown: (_) => _userDragging = true,
            onPointerUp: (_) => _userDragging = false,
            onPointerCancel: (_) => _userDragging = false,
            child: PageView.builder(
              controller: _pageCtrl,
              itemCount: reviews.length,
              onPageChanged: (i) {
                if (mounted) setState(() => _activeIndex = i);
              },
              itemBuilder: (_, idx) {
                final r = reviews[idx];
                final rating = ((r['rating'] as num?)?.toDouble() ?? 5.0)
                    .round()
                    .clamp(1, 5);
                final comment = r['comment']?.toString() ?? '';
                final author = (r['reviewerName'] ?? r['userName'])?.toString() ??
                    'Rentiq User';
                final city = r['city']?.toString() ?? '';
                final cat =
                    (r['category'] ?? r['categoryName'])?.toString() ??
                        'Verified Rental';
                final meta = city.isNotEmpty ? '$city • $cat' : cat;
                final isGoogle =
                    (r['source']?.toString().toLowerCase() ?? '') == 'google';
                final isDemo = r['isDemo'] == true;

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppRadius.brXl,
                      boxShadow: AppShadows.cardSubtle,
                      border: Border.all(color: AppColors.borderLight),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (isGoogle)
                              SvgPicture.asset(
                                AppAssets.googleGSvg,
                                width: 18,
                                height: 18,
                              )
                            else
                              const Icon(
                                Icons.verified_rounded,
                                size: 18,
                                color: AppColors.primaryBlue,
                              ),
                            const SizedBox(width: 8),
                            ...List.generate(
                              5,
                              (s) => Icon(
                                s < rating
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                size: 17,
                                color: AppColors.ratingGold,
                              ),
                            ),
                            if (isDemo) ...[
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: const BoxDecoration(
                                  color: AppColors.surfaceMuted,
                                  borderRadius: AppRadius.brPill,
                                ),
                                child: Text(
                                  'Sample review',
                                  style: AppTypography.caption(
                                    color: AppColors.textMuted,
                                  ).copyWith(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: Text(
                            comment,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body(
                              color: AppColors.textPrimary,
                            ).copyWith(fontSize: 13, height: 1.38),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              AppTypography.cardTitle().copyWith(fontSize: 13),
                        ),
                        Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption(
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (reviews.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(reviews.length, (idx) {
              final active = idx == _activeIndex;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: active
                      ? AppColors.primaryBlue
                      : AppColors.borderSubtle,
                  borderRadius: AppRadius.brPill,
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

/// "Our Impact" white card fading softly downward with 3 Rentiq metric columns.
class HomeImpactCard extends StatelessWidget {
  const HomeImpactCard({super.key});

  @override
  Widget build(BuildContext context) {
    const metrics = [
      (
        value: 'Smart',
        caption: 'Pay Only For Days Used',
        icon: Icons.savings_outlined,
        color: AppColors.impactStatBlue,
      ),
      (
        value: 'Green',
        caption: 'Circular Sharing Model',
        icon: Icons.eco_outlined,
        color: AppColors.impactStatGreen,
      ),
      (
        value: 'Verified',
        caption: 'Trusted Community Gear',
        icon: Icons.inventory_2_outlined,
        color: AppColors.impactStatBlue,
      ),
    ];

    return Container(
      margin: AppSpacing.screenPadding,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: AppRadius.brXl,
        boxShadow: AppShadows.cardSubtle,
        border: Border.all(color: AppColors.borderLight),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.surface, AppColors.impactCardBottom],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: AppRadius.brSm,
                child: const HighQualityImage(
                  source: AppAssets.rentiqLogo,
                  width: 30,
                  height: 30,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Our Impact',
                      style: AppTypography.sectionTitle(
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    Text(
                      'Small choices, smarter ownership.',
                      style: AppTypography.caption(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: metrics.map((m) {
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.tintForAccent(
                            m.color,
                            strength: 0.14,
                          ),
                          borderRadius: AppRadius.brMd,
                        ),
                        child: Icon(m.icon, size: 24, color: m.color),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        m.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.cardTitle(color: m.color)
                            .copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        m.caption,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption(
                          color: AppColors.textSecondary,
                        ).copyWith(fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

/// "Rent with peace" dark navy gradient promise card with 3 rows and thin dividers.
class HomePromiseCard extends StatelessWidget {
  const HomePromiseCard({super.key});

  @override
  Widget build(BuildContext context) {
    const rows = [
      (
        icon: Icons.verified_outlined,
        title: 'Quality Checked Gear',
        body:
            'Every listed item goes through verification and quality checks before delivery.',
      ),
      (
        icon: Icons.local_offer_outlined,
        title: 'Transparent Daily Rates',
        body:
            'Clear daily, weekly, and monthly plans with deposits shown upfront.',
      ),
      (
        icon: Icons.support_agent_rounded,
        title: 'Prompt Help & Support',
        body:
            'Chat directly with providers or raise a support ticket anytime inside Rentiq.',
      ),
    ];

    return Container(
      margin: AppSpacing.screenPadding,
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        borderRadius: AppRadius.brXxl,
        boxShadow: AppShadows.banner,
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.promiseNavyStart, AppColors.promiseNavyEnd],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rent with peace',
                      style: AppTypography.headlineMedium(
                        color: AppColors.textOnDark,
                      ).copyWith(fontSize: 21, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Every order comes backed by three Rentiq promises.',
                      style: AppTypography.bodySmall(
                        color: AppColors.textMutedOnDark,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface.withValues(alpha: 0.12),
                  borderRadius: AppRadius.brPill,
                  border: Border.all(
                    color: AppColors.promiseIconLime.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.shield_rounded,
                      size: 14,
                      color: AppColors.promiseIconLime,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Rentiq Promise',
                      style: AppTypography.caption(
                        color: AppColors.textOnDark,
                      ).copyWith(fontWeight: FontWeight.w700, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                height: 24,
                color: AppColors.surface.withValues(alpha: 0.14),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: AppColors.promiseIconCircle,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    rows[i].icon,
                    size: 22,
                    color: AppColors.promiseIconLime,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rows[i].title,
                        style: AppTypography.cardTitle(
                          color: AppColors.textOnDark,
                        ).copyWith(fontSize: 15),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        rows[i].body,
                        style: AppTypography.bodySmall(
                          color: AppColors.textOnDarkMuted,
                        ).copyWith(height: 1.38),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
