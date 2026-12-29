import 'dart:async';

import 'package:flutter/scheduler.dart';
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
import '../../../../core/widgets/product_image.dart';
import '../../../../core/widgets/section_header_two_tone.dart';
import '../../domain/category.dart';
import '../../domain/product.dart';
import 'location_picker_sheet.dart';

/// Opens Rentiq's full-height themed Location Picker with live GPS detection,
/// Popular cities landmark grid, and searchable All cities list.
Future<String?> showCityPickerSheet(
  BuildContext context, {
  required String currentCity,
  List<String>? allowedCities,
}) {
  return showRentiqLocationPicker(
    context,
    currentCity: currentCity,
    allowedCities: allowedCities,
  );
}

/// White pill-shaped location selector (`pin + city + dropdown arrow`).
/// Supports smooth interpolation via [collapseT] (`0.0` expanded → `1.0` compact)
/// and shows the full city name unless genuinely out of horizontal space.
class HomeLocationPill extends StatelessWidget {
  const HomeLocationPill({
    super.key,
    required this.city,
    required this.onTap,
    this.compact = false,
    this.collapseT,
  });

  final String city;
  final VoidCallback onTap;
  final bool compact;
  final double? collapseT;

  @override
  Widget build(BuildContext context) {
    final t = (collapseT ?? (compact ? 1.0 : 0.0)).clamp(0.0, 1.0);
    final minH = 44.0 - (6.0 * t);
    final padH = 14.0 - (3.0 * t);
    final padV = 10.0 - (3.0 * t);
    final fontSize = 14.0 - (1.0 * t);
    final iconSize = 18.0 - (1.5 * t);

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
            constraints: BoxConstraints(minHeight: minH),
            padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.brPill,
              boxShadow: AppShadows.cardSubtle,
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: iconSize,
                  color: AppColors.textPrimary,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    city,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cardTitle().copyWith(
                      fontSize: fontSize,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: iconSize,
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

/// Auto-advancing full-width banner carousel with equal left/right margins
/// (no adjacent-slide peek) & elongated royal-blue active pill dot.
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
    _pageCtrl = PageController(viewportFraction: 1.0);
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
        duration: const Duration(milliseconds: 250),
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
            final cardWidth = (constraints.maxWidth - (AppSpacing.screenH * 2))
                .clamp(220.0, 900.0);
            // Match exact 16:9 banner aspect ratio (1600x900) so nothing is cropped
            // on small phones, large phones, or tablets.
            final bannerH = (cardWidth * 9 / 16).clamp(160.0, 340.0);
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
                  itemCount: widget.slides.length,
                  onPageChanged: (index) {
                    setState(() => _activeIndex = index);
                    widget.onSlideChanged(index);
                  },
                  itemBuilder: (context, index) {
                    final slide = widget.slides[index];
                    final accent = widget.slideAccentAt(index, slide);
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.screenH,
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
                width: active ? 24 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active
                      ? AppColors.bannerActiveDotBlue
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
                    fit: slide.hideTextOverlay ? BoxFit.contain : BoxFit.cover,
                    backgroundColor: deeper,
                  ),
                ),
              if (!slide.hideTextOverlay) ...[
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
            border: Border.all(
              color: AppColors.policyCardBorder,
              width: 1.5,
            ),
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
                                  color: AppColors.surface,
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

/// "Top Categories" section: horizontal tile strip with auto-cycling selection
/// (measured transition: 350 ms easeOutCubic, default interval: 3 s), smooth
/// chip-row centering, pause on touch/scroll/tap with 5 s inactivity resume,
/// off-screen & app-background pausing, reduce-motion support, and staggered
/// fade/slide sub-category panel cross-fade.
class HomeTopCategoriesPanel extends StatefulWidget {
  const HomeTopCategoriesPanel({
    super.key,
    required this.categories,
    required this.selectedCategoryId,
    required this.products,
    required this.onSelectCategory,
    required this.onViewAll,
    required this.onTapProduct,
    required this.onTapCategory,
    this.autoPlay = true,
    this.autoPlayInterval = const Duration(seconds: 3),
    this.resumeDelay = const Duration(seconds: 5),
    this.parentScrollController,
  });

  final List<CategoryItem> categories;
  final String selectedCategoryId;
  final List<Product> products;
  final ValueChanged<CategoryItem> onSelectCategory;
  final VoidCallback onViewAll;
  final ValueChanged<Product> onTapProduct;
  final ValueChanged<CategoryItem> onTapCategory;
  final bool autoPlay;
  final Duration autoPlayInterval;
  final Duration resumeDelay;
  final ScrollController? parentScrollController;

  @override
  State<HomeTopCategoriesPanel> createState() => _HomeTopCategoriesPanelState();
}

class _HomeTopCategoriesPanelState extends State<HomeTopCategoriesPanel>
    with WidgetsBindingObserver {
  final ScrollController _chipScrollCtrl = ScrollController();
  final GlobalKey _sectionKey = GlobalKey();
  Timer? _autoTimer;
  Timer? _resumeTimer;
  bool _userPaused = false;
  bool _appResumed = true;
  bool _isVisibleOnScreen = true;

  static const double _chipWidth = 88.0;
  static const double _chipGap = 8.0;
  static const Duration _transitionDuration = Duration(milliseconds: 350);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.parentScrollController?.addListener(_checkVisibility);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _checkVisibility();
      _restartAutoTimer();
    });
  }

  @override
  void didUpdateWidget(covariant HomeTopCategoriesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.parentScrollController != widget.parentScrollController) {
      oldWidget.parentScrollController?.removeListener(_checkVisibility);
      widget.parentScrollController?.addListener(_checkVisibility);
    }
    if (oldWidget.selectedCategoryId != widget.selectedCategoryId) {
      _scrollSelectedChipIntoView();
    }
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.autoPlayInterval != widget.autoPlayInterval ||
        oldWidget.categories.length != widget.categories.length) {
      _restartAutoTimer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextResumed = state == AppLifecycleState.resumed;
    if (nextResumed != _appResumed) {
      _appResumed = nextResumed;
      if (_appResumed) {
        _restartAutoTimer();
      } else {
        _autoTimer?.cancel();
      }
    }
  }

  bool get _reduceMotion =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  bool get _canAutoPlay =>
      mounted &&
      widget.autoPlay &&
      widget.categories.length > 1 &&
      !_userPaused &&
      _appResumed &&
      _isVisibleOnScreen &&
      !_reduceMotion;

  void _checkVisibility() {
    if (!mounted) return;
    final ctx = _sectionKey.currentContext;
    if (ctx == null) return;
    final ro = ctx.findRenderObject();
    if (ro is! RenderBox || !ro.hasSize || !ro.attached) return;
    final pos = ro.localToGlobal(Offset.zero);
    final viewportH = MediaQuery.maybeOf(context)?.size.height ?? 800.0;
    final visible = pos.dy < viewportH && (pos.dy + ro.size.height) > 0;
    if (visible != _isVisibleOnScreen) {
      _isVisibleOnScreen = visible;
      if (visible) {
        _restartAutoTimer();
      } else {
        _autoTimer?.cancel();
      }
    }
  }

  void _restartAutoTimer() {
    _autoTimer?.cancel();
    if (!_canAutoPlay) return;
    _autoTimer = Timer.periodic(widget.autoPlayInterval, (_) {
      if (!_canAutoPlay) {
        _autoTimer?.cancel();
        return;
      }
      _checkVisibility();
      if (!_isVisibleOnScreen) return;
      final cats = widget.categories;
      final idx = cats.indexWhere((c) => c.id == widget.selectedCategoryId);
      final nextIdx = ((idx < 0 ? 0 : idx) + 1) % cats.length;
      widget.onSelectCategory(cats[nextIdx]);
    });
  }

  void _pauseForInteraction() {
    _userPaused = true;
    _autoTimer?.cancel();
    _resumeTimer?.cancel();
    _resumeTimer = Timer(widget.resumeDelay, () {
      if (!mounted) return;
      _userPaused = false;
      _restartAutoTimer();
    });
  }

  void _scrollSelectedChipIntoView() {
    if (!_chipScrollCtrl.hasClients || widget.categories.isEmpty) return;
    final idx = widget.categories
        .indexWhere((c) => c.id == widget.selectedCategoryId);
    if (idx < 0) return;
    final viewportW = _chipScrollCtrl.position.viewportDimension;
    final itemExtent = _chipWidth + _chipGap;
    final target = (AppSpacing.screenH +
            idx * itemExtent +
            _chipWidth / 2 -
            viewportW / 2)
        .clamp(0.0, _chipScrollCtrl.position.maxScrollExtent);
    if (_reduceMotion) {
      _chipScrollCtrl.jumpTo(target);
    } else {
      _chipScrollCtrl.animateTo(
        target,
        duration: _transitionDuration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.parentScrollController?.removeListener(_checkVisibility);
    _autoTimer?.cancel();
    _resumeTimer?.cancel();
    _chipScrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.categories;
    if (categories.isEmpty) return const SizedBox.shrink();
    final activeCat = categories
            .where((c) => c.id == widget.selectedCategoryId)
            .firstOrNull ??
        categories.first;
    final accent = activeCat.accentColor;
    final isPinkRef = (accent.toARGB32() == AppColors.accentPink.toARGB32() ||
        accent.toARGB32() == AppColors.accentPinkActive.toARGB32());
    final tabColumnTint = isPinkRef
        ? AppColors.catTabColumnPink
        : AppColors.tintForAccent(accent, strength: 0.16);
    final panelTopTint = isPinkRef
        ? AppColors.catPanelTopPink
        : AppColors.tintForAccent(accent, strength: 0.16);
    final panelBotTint = isPinkRef
        ? AppColors.catPanelBotPink
        : AppColors.tintForAccent(accent, strength: 0.30);
    final selectedBorderColor = isPinkRef
        ? AppColors.catSelectedBorderPink
        : accent;
    final selectedLabelColor = isPinkRef
        ? AppColors.catSelectedLabelPink
        : (Color.lerp(accent, const Color(0xFF000000), 0.44) ?? accent);
    final viewAllFill = isPinkRef ? AppColors.catViewAllPink : accent;

    final matchingProducts = widget.products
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
      key: _sectionKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: AppSpacing.screenPadding,
          child: SectionHeaderTwoTone(
            leadingText: 'Top',
            accentText: 'Categories',
            accentColor: accent,
            actionLabel: 'View All',
            onActionTap: widget.onViewAll,
            fontSize: 21,
          ),
        ),
        const SizedBox(height: 12),
        RepaintBoundary(
          child: SizedBox(
            height: 122,
            child: Listener(
              onPointerDown: (_) => _pauseForInteraction(),
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n is ScrollStartNotification && n.dragDetails != null) {
                    _pauseForInteraction();
                  }
                  return false;
                },
                child: ListView.separated(
                  controller: _chipScrollCtrl,
                  scrollDirection: Axis.horizontal,
                  padding: AppSpacing.screenPadding,
                  itemCount: categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: _chipGap),
                  itemBuilder: (context, index) {
                    final cat = categories[index];
                    final selected = cat.id == activeCat.id;
                    return GestureDetector(
                      key: ValueKey('cat_chip_${cat.id}'),
                      onTap: () {
                        _pauseForInteraction();
                        widget.onSelectCategory(cat);
                      },
                      child: SizedBox(
                        width: _chipWidth,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            // Concave bottom-corner skirts curving seamlessly into panel below
                            if (selected) ...[
                              Positioned(
                                left: -14,
                                bottom: 0,
                                width: 14,
                                height: 14,
                                child: CustomPaint(
                                  painter: _ConcaveTabFilletPainter(
                                    color: tabColumnTint,
                                    isLeft: true,
                                  ),
                                ),
                              ),
                              Positioned(
                                right: -14,
                                bottom: 0,
                                width: 14,
                                height: 14,
                                child: CustomPaint(
                                  painter: _ConcaveTabFilletPainter(
                                    color: tabColumnTint,
                                    isLeft: false,
                                  ),
                                ),
                              ),
                            ],
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOutCubic,
                              width: _chipWidth,
                              padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                              decoration: BoxDecoration(
                                color: selected
                                    ? tabColumnTint
                                    : AppColors.transparent,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(22),
                                ),
                              ),
                              child: Column(
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 260),
                                    curve: Curves.easeOutCubic,
                                    width: 62,
                                    height: 62,
                                    decoration: BoxDecoration(
                                      color: AppColors.surface,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: selected
                                            ? selectedBorderColor
                                            : AppColors.policyCardBorder,
                                        width: selected ? 3.0 : 1.4,
                                      ),
                                      boxShadow: AppShadows.cardSubtle,
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: cat.imageAsset != null
                                        ? HighQualityImage(
                                            source: cat.imageAsset!,
                                            fit: BoxFit.contain,
                                            backgroundColor: AppColors.surface,
                                          )
                                        : Icon(
                                            cat.icon,
                                            size: 28,
                                            color: selected
                                                ? selectedBorderColor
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
                                          ? selectedLabelColor
                                          : AppColors.textInk,
                                    ).copyWith(
                                      fontSize: 10.5,
                                      height: 1.15,
                                      fontWeight: selected
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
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
          ),
        ),
        // Zero vertical gap so selected tab column merges directly into the panel
        RepaintBoundary(
          child: AnimatedContainer(
            duration: _transitionDuration,
            curve: Curves.easeOutCubic,
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: AppRadius.brXl,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [panelTopTint, panelBotTint],
              ),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: GridView.builder(
                key: ValueKey('cat_grid_${activeCat.id}'),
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
                  Widget card;
                  if (idx == gridCount) {
                    card = AnimatedContainer(
                      duration: _transitionDuration,
                      curve: Curves.easeOutCubic,
                      decoration: BoxDecoration(
                        color: viewAllFill,
                        borderRadius: AppRadius.brLg,
                      ),
                      child: Material(
                        color: AppColors.transparent,
                        borderRadius: AppRadius.brLg,
                        child: InkWell(
                          borderRadius: AppRadius.brLg,
                          onTap: () => widget.onTapCategory(activeCat),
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
                                    color: AppColors.surface
                                        .withValues(alpha: 0.9),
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
                                    color: viewAllFill,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  } else if (hasSubs) {
                    final sub = activeCat.subCategories[idx];
                    card = _SubCategoryMiniCard(
                      title: sub.name,
                      imageUrl: sub.imageUrl,
                      fallbackIcon: activeCat.icon,
                      accent: accent,
                      onTap: () => widget.onTapCategory(activeCat),
                    );
                  } else {
                    final product = matchingProducts[idx];
                    card = _SubCategoryMiniCard(
                      title: product.shortName,
                      imageUrl: product.imageAsset,
                      fallbackIcon: activeCat.icon,
                      accent: accent,
                      onTap: () => widget.onTapProduct(product),
                    );
                  }

                  if (_reduceMotion) return card;
                  return TweenAnimationBuilder<double>(
                    key: ValueKey('cat_tile_${activeCat.id}_$idx'),
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: Duration(milliseconds: 240 + (idx * 35)),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, child) => Opacity(
                      opacity: v,
                      child: Transform.translate(
                        offset: Offset(0, (1.0 - v) * 8.0),
                        child: child,
                      ),
                    ),
                    child: card,
                  );
                },
              ),
            ),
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
            border: Border.all(
              color: AppColors.policyCardBorder,
              width: 1.2,
            ),
            boxShadow: AppShadows.cardSubtle,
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
              border: Border.all(
                color: AppColors.policyCardBorder,
                width: 1.5,
              ),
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
                            color: AppColors.surface,
                            borderRadius: AppRadius.brLg,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: HighQualityImage(
                            source: product.imageAsset,
                            fit: BoxFit.contain,
                            backgroundColor: AppColors.surface,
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

/// "Transparent prices / Zero Surprises" Rentiq policy carousel.
/// Paged snap with peek, 28px white card, thin lavender border, soft diagonal glow,
/// bottom-cropped original illustration, and NO watermark word.
class HomeHighlightCarousel extends StatefulWidget {
  const HomeHighlightCarousel({
    super.key,
    this.policyCards = const [],
  });

  final List<Map<String, dynamic>> policyCards;

  @override
  State<HomeHighlightCarousel> createState() => _HomeHighlightCarouselState();
}

class _HomeHighlightCarouselState extends State<HomeHighlightCarousel> {
  late final PageController _pageCtrl;

  static const _defaults = [
    (
      title: 'Low Security Deposit',
      desc:
          'Transparent refundable deposits returned quickly after item inspection.',
      pngAsset: AppAssets.policySafe3d,
    ),
    (
      title: 'Doorstep Delivery',
      desc:
          'Track your delivery and pickup live with flexible time slots.',
      pngAsset: AppAssets.policyParcel3d,
    ),
    (
      title: 'Zero Hidden Charges',
      desc:
          'Every fee and discount is broken down clearly before you confirm.',
      pngAsset: AppAssets.policyMagnifier3d,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController(viewportFraction: 0.78);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = List.generate(_defaults.length, (idx) {
      final def = _defaults[idx];
      final override =
          idx < widget.policyCards.length ? widget.policyCards[idx] : null;
      return (
        title: (override?['title']?.toString().trim().isNotEmpty == true)
            ? override!['title'].toString().trim()
            : def.title,
        desc: (override?['description']?.toString().trim().isNotEmpty == true)
            ? override!['description'].toString().trim()
            : def.desc,
        imageUrl: override?['imageUrl']?.toString().trim() ?? '',
        pngAsset: def.pngAsset,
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
        const SizedBox(height: 14),
        SizedBox(
          height: 332,
          child: PageView.builder(
            controller: _pageCtrl,
            padEnds: false,
            itemCount: items.length,
            itemBuilder: (_, idx) {
              final item = items[idx];
              return Padding(
                padding: EdgeInsets.only(
                  left: idx == 0 ? AppSpacing.screenH : 7,
                  right: idx == items.length - 1 ? AppSpacing.screenH : 7,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: AppColors.policyCardBorder,
                      width: 1.4,
                    ),
                    boxShadow: AppShadows.cardSubtle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.policyCardTopLeft,
                        AppColors.policyCardMidRight,
                        AppColors.policyCardBotRight,
                      ],
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      // Text header pinned top matching reference portrait rhythm
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.headlineMedium(
                                color: AppColors.policyTitleNavy,
                              ).copyWith(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item.desc,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.body(
                                color: AppColors.policySubtitleGrey,
                              ).copyWith(fontSize: 13.5, height: 1.4),
                            ),
                          ],
                        ),
                      ),
                      // Large glossy 3D illustration anchored bottom-center & cropped subtly
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: -10,
                        height: 205,
                        child: item.imageUrl.startsWith('http')
                            ? HighQualityImage(
                                source: item.imageUrl,
                                fit: BoxFit.contain,
                              )
                            : Image.asset(
                                item.pngAsset,
                                fit: BoxFit.contain,
                                alignment: Alignment.bottomCenter,
                                filterQuality: FilterQuality.high,
                              ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// "Served more than N orders" centered heading + continuous linear marquee
/// matching reference video D (`0.132 viewport widths/sec`, `Curves.linear`,
/// pauses smoothly on touch/drag, resumes on release).
class HomeReviewsCarousel extends StatefulWidget {
  const HomeReviewsCarousel({
    super.key,
    required this.ordersLabel,
    required this.reviews,
  });

  final String ordersLabel;
  final List<Map<String, dynamic>> reviews;

  /// Measured speed from video D (`50.7 px/s` on `384 px` viewport).
  static const double viewportWidthsPerSecond = 0.132;

  @override
  State<HomeReviewsCarousel> createState() => _HomeReviewsCarouselState();
}

class _HomeReviewsCarouselState extends State<HomeReviewsCarousel>
    with SingleTickerProviderStateMixin {
  late final ScrollController _scrollCtrl;
  Ticker? _ticker;
  Duration _lastElapsed = Duration.zero;
  bool _userTouching = false;
  double _lastViewportWidth = 384.0;

  @override
  void initState() {
    super.initState();
    _scrollCtrl = ScrollController();
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _lastElapsed).inMicroseconds / 1000000.0;
    _lastElapsed = elapsed;
    if (!mounted ||
        _userTouching ||
        widget.reviews.length <= 1 ||
        !_scrollCtrl.hasClients ||
        dt <= 0 ||
        dt > 0.1) {
      return;
    }
    final maxScroll = _scrollCtrl.position.maxScrollExtent;
    if (maxScroll <= 0) return;

    final speedPxPerSec =
        _lastViewportWidth * HomeReviewsCarousel.viewportWidthsPerSecond;
    final next = _scrollCtrl.offset + speedPxPerSec * dt;
    final half = maxScroll / 2.0;
    if (half > 0 && next >= half) {
      _scrollCtrl.jumpTo(next - half);
    } else if (next >= maxScroll) {
      _scrollCtrl.jumpTo(0);
    } else {
      _scrollCtrl.jumpTo(next);
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  static String _initialsOf(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'RU';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final reviews = widget.reviews;
    if (reviews.isEmpty) return const SizedBox.shrink();

    // Duplicate once so linear marquee loops seamlessly when scrollable.
    final loopItems = reviews.length > 1 ? [...reviews, ...reviews] : reviews;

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
        LayoutBuilder(
          builder: (context, constraints) {
            _lastViewportWidth =
                constraints.maxWidth > 0 ? constraints.maxWidth : 384.0;
            final cardWidth = (_lastViewportWidth * 0.80).clamp(250.0, 340.0);

            return SizedBox(
              height: 196,
              child: Listener(
                onPointerDown: (_) => _userTouching = true,
                onPointerUp: (_) => _userTouching = false,
                onPointerCancel: (_) => _userTouching = false,
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n is ScrollStartNotification && n.dragDetails != null) {
                      _userTouching = true;
                    } else if (n is ScrollEndNotification) {
                      _userTouching = false;
                    }
                    return false;
                  },
                  child: ListView.separated(
                    controller: _scrollCtrl,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: AppSpacing.screenPadding,
                    itemCount: loopItems.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, idx) {
                      final r = loopItems[idx];
                      final rating = ((r['rating'] as num?)?.toDouble() ?? 5.0)
                          .round()
                          .clamp(1, 5);
                      final comment = r['comment']?.toString() ?? '';
                      final author =
                          (r['reviewerName'] ?? r['userName'])?.toString() ??
                              'Rentiq User';
                      final city = r['city']?.toString() ?? '';
                      final cat =
                          (r['category'] ?? r['categoryName'])?.toString() ??
                              'Verified Rental';
                      final meta = city.isNotEmpty ? '$city • $cat' : cat;
                      final isGoogle =
                          (r['source']?.toString().toLowerCase() ?? '') ==
                              'google';
                      final isDemo = r['isDemo'] == true;

                      return Container(
                        width: cardWidth,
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
                                SizedBox(width: isDemo ? 6 : 8),
                                ...List.generate(
                                  5,
                                  (s) => Icon(
                                    s < rating
                                        ? Icons.star_rounded
                                        : Icons.star_outline_rounded,
                                    size: isDemo ? 15 : 17,
                                    color: AppColors.ratingGold,
                                  ),
                                ),
                                if (isDemo) ...[
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: Container(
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
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.caption(
                                            color: AppColors.textMuted,
                                          ).copyWith(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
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
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: const BoxDecoration(
                                    color: AppColors.lavenderCircle,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    _initialsOf(author),
                                    style: AppTypography.caption(
                                      color: AppColors.primaryBlue,
                                    ).copyWith(fontWeight: FontWeight.w800),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        author,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.cardTitle()
                                            .copyWith(fontSize: 13),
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
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// "Our Impact" lavender-blue gradient card driven strictly by real database metrics.
/// Styled after the reference card with Rentiq logo, lime underline accent, 2-line
/// tagline, and original glossy 3D Rentiq illustrations. Hides itself cleanly
/// (`SizedBox.shrink()`) when no real impact values exist in `app_config`.
class HomeImpactCard extends StatelessWidget {
  const HomeImpactCard({
    super.key,
    this.metrics = const [],
  });

  final List<Map<String, dynamic>> metrics;

  /// Honest, non-numeric default pillars displayed when `app_config/public.impactMetrics`
  /// has not been populated with live platform statistics yet.
  static const List<Map<String, dynamic>> defaultPillars = [
    {
      'value': 'Smart',
      'unit': 'Reuse',
      'caption': 'Share gear instead\nof buying new',
    },
    {
      'value': 'Big',
      'unit': 'Savings',
      'caption': 'Pay only for the\ndays you need',
    },
    {
      'value': 'Eco',
      'unit': 'Impact',
      'caption': 'Less waste via\ncircular renting',
    },
  ];

  static const _fallback3dAssets = [
    AppAssets.impactItemsShared3d,
    AppAssets.impactMoneySaved3d,
    AppAssets.impactCo2Saved3d,
  ];

  static String _fallbackForItem(Map<String, dynamic> item, int idx) {
    final key = (item['key']?.toString() ?? '').toLowerCase();
    if (key.contains('money') || key.contains('saving')) {
      return AppAssets.impactMoneySaved3d;
    }
    if (key.contains('co2') || key.contains('eco')) {
      return AppAssets.impactCo2Saved3d;
    }
    if (key.contains('item') || key.contains('shared')) {
      return AppAssets.impactItemsShared3d;
    }
    return _fallback3dAssets[idx % _fallback3dAssets.length];
  }

  @override
  Widget build(BuildContext context) {
    final validItems = metrics
        .where((m) {
          final hasValue = (m['value']?.toString().trim() ?? '').isNotEmpty;
          final enabled = m.containsKey('enabled') ? m['enabled'] == true : true;
          return hasValue && enabled;
        })
        .take(3)
        .toList();
    if (validItems.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: AppSpacing.screenPadding,
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.brXxl,
        boxShadow: AppShadows.cardSubtle,
        border: Border.all(color: AppColors.policyCardBorder, width: 1.4),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.surface,
            AppColors.impactBgTop,
            AppColors.impactBgMid,
            AppColors.impactBgBottom,
          ],
          stops: [0.0, 0.24, 0.65, 1.0],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final leftBrand = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: Image.asset(
                          AppAssets.rentiqLogo,
                          width: 18,
                          height: 18,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'Rentiq',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.cardTitle(
                            color: AppColors.impactStatBlue,
                          ).copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Our Impact',
                      maxLines: 1,
                      style: AppTypography.headlineLarge(
                        color: AppColors.impactStatBlue,
                      ).copyWith(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                        height: 1.05,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  const SizedBox(
                    width: 110,
                    height: 6,
                    child: CustomPaint(
                      painter: _ImpactLimeUnderlinePainter(),
                    ),
                  ),
                ],
              );

              final rightTagline = RichText(
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                text: TextSpan(
                  style: AppTypography.caption(
                    color: AppColors.textPrimary,
                  ).copyWith(
                    fontSize: 11.5,
                    height: 1.32,
                    fontWeight: FontWeight.w700,
                  ),
                  children: const [
                    TextSpan(text: 'Small actions, big changes.\n'),
                    TextSpan(
                      text: 'Together',
                      style: TextStyle(
                        color: AppColors.impactStatGreen,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    TextSpan(text: ', we create a better tomorrow.'),
                  ],
                ),
              );

              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              if (constraints.maxWidth < 290 || textScale > 1.2) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    leftBrand,
                    const SizedBox(height: 8),
                    rightTagline,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(flex: 5, child: leftBrand),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 6,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: rightTagline,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(validItems.length, (idx) {
              final m = validItems[idx];
              final number = m['value']?.toString().trim() ?? '';
              final unit = m['unit']?.toString().trim() ?? '';
              final caption = m['caption']?.toString().trim() ?? '';
              final imageUrl = m['imageUrl']?.toString().trim() ?? '';
              final localAsset = _fallbackForItem(m, idx);

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 82,
                        height: 76,
                        child: imageUrl.startsWith('http')
                            ? ProductImage(
                                source: imageUrl,
                                fit: BoxFit.contain,
                                backgroundColor: AppColors.transparent,
                                fallbackAsset: localAsset,
                              )
                            : Image.asset(
                                localAsset,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.high,
                              ),
                      ),
                      const SizedBox(height: 10),
                      RichText(
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: number,
                              style: AppTypography.headlineMedium(
                                color: AppColors.impactStatBlue,
                              ).copyWith(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.3,
                              ),
                            ),
                            if (unit.isNotEmpty)
                              TextSpan(
                                text: ' $unit',
                                style: AppTypography.headlineMedium(
                                  color: AppColors.impactStatGreen,
                                ).copyWith(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.2,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        caption,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption(
                          color: AppColors.impactCaption,
                        ).copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _ConcaveTabFilletPainter extends CustomPainter {
  const _ConcaveTabFilletPainter({
    required this.color,
    required this.isLeft,
  });

  final Color color;
  final bool isLeft;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path();
    if (isLeft) {
      path.moveTo(w, 0);
      path.lineTo(w, h);
      path.lineTo(0, h);
      path.quadraticBezierTo(w, h, w, 0);
    } else {
      path.moveTo(0, 0);
      path.lineTo(0, h);
      path.lineTo(w, h);
      path.quadraticBezierTo(0, h, 0, 0);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ConcaveTabFilletPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isLeft != isLeft;
}

class _ImpactLimeUnderlinePainter extends CustomPainter {
  const _ImpactLimeUnderlinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.impactStatGreen
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.6;
    final path = Path()
      ..moveTo(2, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.48,
        size.height * 0.08,
        size.width - 2,
        size.height * 0.56,
      );
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
