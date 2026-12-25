import 'dart:async';

import 'package:material_ui/material_ui.dart';
import '../../features/catalog/domain/category.dart';
import '../../features/catalog/domain/product.dart';
import '../constants/app_constants.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_typography.dart';
import '../utils/currency_formatter.dart';
import 'high_quality_image.dart';

/// Subtle overlay pill displayed on AI-generated catalog photos so users know
/// the picture is illustrative. Uses `IgnorePointer` so taps pass through.
class AiImageLabel extends StatelessWidget {
  const AiImageLabel({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8,
          vertical: compact ? 2 : 3,
        ),
        decoration: BoxDecoration(
          color: AppColors.textPrimary.withValues(alpha: 0.68),
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        ),
        child: Text(
          compact ? 'Illustrative' : 'Illustrative image',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.caption(color: AppColors.textOnDark).copyWith(
            fontSize: compact ? 9 : 10.5,
            fontWeight: FontWeight.w500,
            height: 1.15,
          ),
        ),
      ),
    );
  }
}

/// Horizontal category tile used on Screen 05 (Home) with larger artwork & selected state.
class HomeCategoryTile extends StatelessWidget {
  const HomeCategoryTile({
    super.key,
    required this.category,
    required this.onTap,
    this.isSelected = false,
    this.width = 76,
  });

  final CategoryItem category;
  final VoidCallback onTap;
  final bool isSelected;
  final double width;

  @override
  Widget build(BuildContext context) {
    final hasImage =
        !category.isMoreTile &&
        category.imageAsset != null &&
        category.imageAsset!.trim().isNotEmpty;
    final bgColor = hasImage
        ? AppColors.surface
        : (isSelected ? AppColors.primaryDark : AppColors.surface);
    final fgColor = isSelected ? AppColors.textOnDark : AppColors.primaryDark;
    const double tileHeight = 66;
    const double outerRadius = 18;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: width,
              height: tileHeight,
              padding: hasImage ? EdgeInsets.zero : const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(outerRadius),
                border: Border.all(
                  color: isSelected
                      ? AppColors.accentPurple
                      : AppColors.policyCardBorder,
                  width: isSelected ? 2.8 : 1.4,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.center,
              child: category.isMoreTile
                  ? _FourCirclesIcon(
                      size: 28,
                      primaryColor: fgColor,
                    )
                  : (hasImage
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(outerRadius - 2),
                          child: SizedBox(
                            width: width,
                            height: tileHeight,
                            child: HighQualityImage(
                              source: category.imageAsset!,
                              width: width,
                              height: tileHeight,
                              fit: BoxFit.contain,
                              backgroundColor: AppColors.surface,
                              fallbackIcon: category.icon,
                              errorIconColor: AppColors.primaryDark,
                            ),
                          ),
                        )
                      : Icon(
                          category.icon,
                          size: 28,
                          color: fgColor,
                        )),
            ),
            const SizedBox(height: 6),
            Text(
              category.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTypography.caption(
                color: isSelected
                    ? AppColors.primaryDark
                    : AppColors.textPrimary,
              ).copyWith(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Live countdown timer pill used on "Lowest Prices: Only Live in Sale" section & cards.
class SaleCountdownChip extends StatefulWidget {
  const SaleCountdownChip({
    super.key,
    this.initialDuration = AppConstants.saleCountdownDuration,
    this.endsAt,
    this.compact = false,
  });

  final Duration initialDuration;
  final DateTime? endsAt;
  final bool compact;

  @override
  State<SaleCountdownChip> createState() => _SaleCountdownChipState();
}

class _SaleCountdownChipState extends State<SaleCountdownChip> {
  late Duration _remaining;
  Timer? _timer;

  Duration _computeInitial() {
    if (widget.endsAt != null) {
      final diff = widget.endsAt!.difference(DateTime.now());
      return diff.isNegative ? Duration.zero : diff;
    }
    return widget.initialDuration;
  }

  @override
  void initState() {
    super.initState();
    _remaining = _computeInitial();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (widget.endsAt != null) {
          final diff = widget.endsAt!.difference(DateTime.now());
          _remaining = diff.isNegative ? Duration.zero : diff;
        } else if (_remaining.inSeconds <= 1) {
          _remaining = widget.initialDuration;
        } else {
          _remaining -= const Duration(seconds: 1);
        }
      });
    });
  }

  @override
  void didUpdateWidget(covariant SaleCountdownChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.endsAt != widget.endsAt) {
      _remaining = _computeInitial();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatRemaining(Duration d) {
    final hours = d.inHours.toString().padLeft(2, '0');
    final mins = (d.inMinutes % 60).toString().padLeft(2, '0');
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? 8 : 10,
        vertical: widget.compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.timer_outlined,
            size: widget.compact ? 12 : 13,
            color: AppColors.danger,
          ),
          const SizedBox(width: 4),
          Text(
            _formatRemaining(_remaining),
            maxLines: 1,
            style: AppTypography.caption(color: AppColors.danger).copyWith(
              fontSize: widget.compact ? 10.5 : 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Large 2-column transparent category card on CategoriesScreen.
class CategoryGridCard extends StatelessWidget {
  const CategoryGridCard({
    super.key,
    required this.category,
    required this.onTap,
  });

  final CategoryItem category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.policyCardBorder, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Column(
            children: [
              Expanded(
                child: category.imageAsset != null &&
                        category.imageAsset!.trim().isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: ColoredBox(
                          color: AppColors.surface,
                          child: AspectRatio(
                            aspectRatio: 1.25,
                            child: SizedBox.expand(
                              child: HighQualityImage(
                                source: category.imageAsset!,
                                fit: BoxFit.contain,
                                backgroundColor: AppColors.surface,
                                fallbackIcon: category.icon,
                                errorIconColor: AppColors.primaryDark,
                              ),
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: Icon(
                          category.icon,
                          size: 48,
                          color: AppColors.primaryDark,
                        ),
                      ),
              ),
              const SizedBox(height: 6),
              Text(
                category.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.cardTitle().copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal card used in HomeScreen -> Popular Rentals.
class PopularRentalCard extends StatelessWidget {
  const PopularRentalCard({
    super.key,
    required this.product,
    required this.onTap,
    this.isWishlisted = false,
    this.onToggleWishlist,
  });

  final Product product;
  final VoidCallback onTap;
  final bool isWishlisted;
  final VoidCallback? onToggleWishlist;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 224,
      child: Container(
        decoration: const BoxDecoration(
          borderRadius: AppRadius.brLg,
          boxShadow: AppShadows.cardSubtle,
        ),
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.brLg,
            side: const BorderSide(color: AppColors.policyCardBorder, width: 1.4),
          ),
          clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: ColoredBox(
                    color: AppColors.surface,
                    child: SizedBox(
                      width: 80,
                      height: 80,
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: HighQualityImage(
                          source: product.imageAsset,
                          width: 80,
                          height: 80,
                          fit: BoxFit.contain,
                          backgroundColor: AppColors.surface,
                          fallbackIcon: Icons.inventory_2_outlined,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              product.shortName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.cardTitle()
                                  .copyWith(fontSize: 13.5),
                            ),
                          ),
                      if (onToggleWishlist != null)
                        Semantics(
                          button: true,
                          label: isWishlisted
                              ? 'Remove from wishlist'
                              : 'Add to wishlist',
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: GestureDetector(
                              onTap: onToggleWishlist,
                              behavior: HitTestBehavior.opaque,
                              child: Center(
                                child: Icon(
                                  isWishlisted
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  size: 18,
                                  color: isWishlisted
                                      ? AppColors.wishlistRed
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      RichText(
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          text: CurrencyFormatter.format(product.dailyPrice),
                          style: AppTypography.cardTitle().copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                          children: [
                            TextSpan(
                              text: '/day',
                              style: AppTypography.caption(
                                color: AppColors.textSecondary,
                              ).copyWith(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 14,
                            color: AppColors.starGold,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            product.rating.toStringAsFixed(1),
                            style: AppTypography.caption(
                              color: AppColors.textSecondary,
                            ).copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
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
}

/// Deal card for "Lowest Prices: Only Live in Sale" and "Top Value Deals".
class DealProductCard extends StatelessWidget {
  const DealProductCard({
    super.key,
    required this.product,
    required this.isWishlisted,
    required this.onTap,
    required this.onToggleWishlist,
    this.isSaleMode = true,
    this.width = 176,
  });

  final Product product;
  final bool isWishlisted;
  final VoidCallback onTap;
  final VoidCallback onToggleWishlist;
  final bool isSaleMode;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final badgeText = isSaleMode
        ? (product.saleBadgeLabel ?? 'SALE')
        : (product.valueBadgeLabel ?? 'BEST VALUE');
    final badgeBg = isSaleMode ? AppColors.dangerSoft : AppColors.mintSoft;
    final badgeFg = isSaleMode ? AppColors.danger : AppColors.deepMint;

    final card = Container(
      decoration: const BoxDecoration(
        borderRadius: AppRadius.brLg,
        boxShadow: AppShadows.cardSubtle,
      ),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.brLg,
          side: const BorderSide(color: AppColors.policyCardBorder, width: 1.4),
        ),
        clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: ColoredBox(
                    color: AppColors.surface,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        HighQualityImage(
                          source: product.imageAsset,
                          width: double.infinity,
                          height: double.infinity,
                          fit: BoxFit.contain,
                          backgroundColor: AppColors.surface,
                          fallbackIcon: Icons.inventory_2_outlined,
                        ),
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusPill,
                              ),
                            ),
                            child: Text(
                              badgeText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption(color: badgeFg)
                                  .copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: _CardHeartButton(
                            isWishlisted: isWishlisted,
                            onTap: onToggleWishlist,
                          ),
                        ),
                        if (product.isAiGenerated)
                          const Positioned(
                            bottom: 6,
                            left: 6,
                            child: AiImageLabel(compact: true),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                product.shortName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.cardTitle().copyWith(fontSize: 13),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: RichText(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        text: CurrencyFormatter.format(product.dailyPrice),
                        style: AppTypography.cardTitle().copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                        children: [
                          TextSpan(
                            text: '/day',
                            style: AppTypography.caption(
                              color: AppColors.textSecondary,
                            ).copyWith(fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (isSaleMode && product.originalDailyPrice != null) ...[
                    const SizedBox(width: 4),
                    Text(
                      CurrencyFormatter.format(product.originalDailyPrice!),
                      style: AppTypography.caption(
                        color: AppColors.textMuted,
                      ).copyWith(
                        fontSize: 11,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                  ] else ...[
                    const Icon(
                      Icons.star_rounded,
                      size: 13,
                      color: AppColors.starGold,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      product.rating.toStringAsFixed(1),
                      style: AppTypography.caption(
                        color: AppColors.textSecondary,
                      ).copyWith(fontSize: 11),
                    ),
                  ],
                ],
              ),
              if (isSaleMode) ...[
                const SizedBox(height: 5),
                const SaleCountdownChip(compact: true),
              ],
            ],
          ),
        ),
      ),
      ),
    );

    if (width != null) {
      return SizedBox(width: width, child: card);
    }
    return card;
  }
}

/// 2-column product card shared between Screen 07 (Search & Filter) and Screen 16 (Wishlist).
class ProductGridCard extends StatelessWidget {
  const ProductGridCard({
    super.key,
    required this.product,
    required this.isWishlisted,
    required this.onTap,
    required this.onToggleWishlist,
    this.showRentNowButton = false,
    this.onRentNow,
    this.heartAccentBorderColor,
  });

  final Product product;
  final bool isWishlisted;
  final VoidCallback onTap;
  final VoidCallback onToggleWishlist;
  final bool showRentNowButton;
  final VoidCallback? onRentNow;
  final Color? heartAccentBorderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        borderRadius: AppRadius.brLg,
        boxShadow: AppShadows.cardSubtle,
      ),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.brLg,
          side: const BorderSide(color: AppColors.policyCardBorder, width: 1.4),
        ),
        clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: ColoredBox(
                    color: AppColors.surface,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        HighQualityImage(
                          source: product.imageAsset,
                          width: double.infinity,
                          height: double.infinity,
                          fit: BoxFit.contain,
                          backgroundColor: AppColors.surface,
                          fallbackIcon: Icons.inventory_2_outlined,
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: _CardHeartButton(
                            isWishlisted: isWishlisted,
                            onTap: onToggleWishlist,
                            borderColor: heartAccentBorderColor,
                          ),
                        ),
                        if (product.isAiGenerated)
                          const Positioned(
                            bottom: 6,
                            left: 6,
                            child: AiImageLabel(compact: true),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                showRentNowButton ? product.name : product.shortName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.cardTitle().copyWith(fontSize: 13),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Expanded(
                    child: RichText(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        text: CurrencyFormatter.format(product.dailyPrice),
                        style: AppTypography.cardTitle().copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                        children: [
                          TextSpan(
                            text: '/day',
                            style: AppTypography.caption(
                              color: AppColors.textSecondary,
                            ).copyWith(fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.star_rounded,
                    size: 14,
                    color: AppColors.starGold,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    product.rating.toStringAsFixed(1),
                    style: AppTypography.caption(
                      color: AppColors.textSecondary,
                    ).copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              if (showRentNowButton) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 34,
                  child: Material(
                    color: AppColors.primaryDark,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                    child: InkWell(
                      onTap: onRentNow ?? onTap,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusPill),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                'Rent Now',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.caption(
                                  color: AppColors.textOnDark,
                                ).copyWith(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              size: 13,
                              color: AppColors.textOnDark,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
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

class _FourCirclesIcon extends StatelessWidget {
  const _FourCirclesIcon({
    required this.size,
    required this.primaryColor,
  });

  final double size;
  final Color primaryColor;

  @override
  Widget build(BuildContext context) {
    final dotSize = size * 0.42;
    final gap = size * 0.14;
    return SizedBox(
      width: size,
      height: size,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _ring(dotSize, primaryColor),
              SizedBox(width: gap),
              _ring(dotSize, AppColors.lavenderAccentStroke),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _ring(dotSize, primaryColor),
              SizedBox(width: gap),
              _ring(dotSize, primaryColor),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ring(double d, Color strokeColor) {
    return Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: strokeColor, width: 1.7),
      ),
    );
  }
}

/// Top-right wishlist heart button with >=40x40 isolated hit target and circular badge.
class _CardHeartButton extends StatelessWidget {
  const _CardHeartButton({
    required this.isWishlisted,
    required this.onTap,
    this.borderColor,
  });

  final bool isWishlisted;
  final VoidCallback onTap;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: isWishlisted ? 'Remove from wishlist' : 'Add to wishlist',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: AppColors.surface.withValues(alpha: 0.96),
                shape: BoxShape.circle,
                border: Border.all(
                  color: borderColor ?? AppColors.borderLight,
                  width: 1.2,
                ),
                boxShadow: AppShadows.cardSubtle,
              ),
              alignment: Alignment.center,
              child: Icon(
                isWishlisted
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                size: 16,
                color:
                    isWishlisted ? AppColors.wishlistRed : AppColors.primaryDark,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
