import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/circle_icon_button.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/product_cards.dart';
import '../../../../core/widgets/segmented_pill_toggle.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../routes.dart';
import '../../domain/product.dart';
import '../providers/catalog_provider.dart';
import 'product_not_available_screen.dart';

/// Screen 08: Product Details matching `sheet_05_08_browse.jpg` Col 4.
/// Matches the exact above-the-fold layout while providing specifications,
/// security deposit, owner details, and reviews when scrolling.
class ProductDetailsScreen extends ConsumerStatefulWidget {
  const ProductDetailsScreen({
    super.key,
    required this.productId,
  });

  final String productId;

  @override
  ConsumerState<ProductDetailsScreen> createState() =>
      _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends ConsumerState<ProductDetailsScreen> {
  final PageController _galleryController = PageController();
  RentalPlanType _selectedPlan = RentalPlanType.days;
  int _galleryIndex = 0;
  bool _startingChat = false;

  @override
  void dispose() {
    _galleryController.dispose();
    super.dispose();
  }

  Future<void> _openChat(Product product) async {
    if (_startingChat || product.providerId.isEmpty) return;
    setState(() => _startingChat = true);
    try {
      final resp = await ref.read(apiClientProvider).post(
        '/chats/start',
        body: {
          'providerId': product.providerId,
          'productId': product.id,
          'productTitle': product.name,
        },
      );
      if (!mounted) return;
      final chatId = resp['id']?.toString() ?? '';
      if (chatId.isNotEmpty) {
        context.push('/chat/${Uri.encodeComponent(chatId)}');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _startingChat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final productAsync = ref.watch(productByIdProvider(widget.productId));
    final reviewsAsync = ref.watch(productReviewsProvider(widget.productId));
    final wishlist = ref.watch(wishlistProvider);

    return productAsync.when(
      data: (product) {
        if (product == null || !product.isLiveListing) {
          return ProductNotAvailableScreen(
            productId: widget.productId,
            categoryId: product?.categoryId,
            categoryName: product?.category,
            message: product == null
                ? 'This product no longer exists or may have been deleted.'
                : 'This listing is currently paused or unavailable for rent.',
          );
        }
        final gallery = (product.images.isNotEmpty
                ? product.images
                : (product.imageAsset.isNotEmpty
                    ? [product.imageAsset]
                    : <String>[]))
            .where((s) => s.trim().isNotEmpty)
            .toList();
        final liveReviews = reviewsAsync.value ?? product.reviews;
        final isWishlisted = wishlist.contains(product.id);
        final planIndex = _selectedPlan.index;
        final unitPrice = product.priceForPlan(_selectedPlan);
        final unitLabel = product.unitForPlan(_selectedPlan);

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
                      onBack: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(AppRoutes.home);
                        }
                      },
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleIconButton(
                            icon: isWishlisted
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            iconColor: isWishlisted
                                ? AppColors.wishlistRed
                                : AppColors.textPrimary,
                            onTap: () {
                              final added = ref
                                  .read(wishlistProvider.notifier)
                                  .toggle(product.id);
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      added
                                          ? 'Added to wishlist'
                                          : 'Removed from wishlist',
                                    ),
                                  ),
                                );
                            },
                          ),
                          const SizedBox(width: 8),
                          CircleIconButton(
                            icon: Icons.share_outlined,
                            onTap: () {
                              SharePlus.instance.share(
                                ShareParams(
                                  text:
                                      'Rent ${product.name} on Rentiq from ${CurrencyFormatter.format(product.dailyPrice)}/day!',
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          4,
                          AppSpacing.screenHorizontal,
                          16,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final galleryHeight =
                                    (constraints.maxWidth * 0.78)
                                        .clamp(220.0, 310.0);
                                final activeDot = gallery.isEmpty
                                    ? 0
                                    : _galleryIndex.clamp(
                                        0,
                                        gallery.length - 1,
                                      );

                                return ClipRRect(
                                  borderRadius: BorderRadius.circular(22),
                                  child: ColoredBox(
                                    color: AppColors.mintSoft,
                                    child: SizedBox(
                                      width: constraints.maxWidth,
                                      height: galleryHeight,
                                      child: gallery.isEmpty
                                          ? const Center(
                                              child: Icon(
                                                Icons.inventory_2_outlined,
                                                size: 56,
                                                color: AppColors.deepMint,
                                              ),
                                            )
                                          : Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                PageView.builder(
                                                  controller: _galleryController,
                                                  itemCount: gallery.length,
                                                  onPageChanged: (i) =>
                                                      setState(
                                                    () => _galleryIndex = i,
                                                  ),
                                                  itemBuilder: (_, idx) =>
                                                      HighQualityImage(
                                                    source: gallery[idx],
                                                    width: constraints.maxWidth,
                                                    height: galleryHeight,
                                                    fit: BoxFit.cover,
                                                    backgroundColor:
                                                        AppColors.mintSoft,
                                                    errorIconColor:
                                                        AppColors.deepMint,
                                                    fallbackIcon:
                                                        Icons.inventory_2_outlined,
                                                  ),
                                                ),
                                                if (product.isAiGenerated)
                                                  const Positioned(
                                                    top: 12,
                                                    left: 12,
                                                    child: AiImageLabel(),
                                                  ),
                                                if (gallery.length > 1)
                                                  Positioned(
                                                    left: 0,
                                                    right: 0,
                                                    bottom: 12,
                                                    child: Center(
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                          horizontal: 10,
                                                          vertical: 6,
                                                        ),
                                                        decoration: BoxDecoration(
                                                          color: AppColors
                                                              .primaryDark
                                                              .withValues(
                                                                alpha: 0.48,
                                                              ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                            AppSpacing.radiusPill,
                                                          ),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children:
                                                              List.generate(
                                                            gallery.length,
                                                            (i) {
                                                              final selected =
                                                                  i ==
                                                                      activeDot;
                                                              return GestureDetector(
                                                                onTap: () =>
                                                                    _galleryController
                                                                        .animateToPage(
                                                                  i,
                                                                  duration:
                                                                      const Duration(
                                                                    milliseconds:
                                                                        260,
                                                                  ),
                                                                  curve: Curves
                                                                      .easeOutCubic,
                                                                ),
                                                                behavior:
                                                                    HitTestBehavior
                                                                        .opaque,
                                                                child:
                                                                    AnimatedContainer(
                                                                  duration:
                                                                      const Duration(
                                                                    milliseconds:
                                                                        180,
                                                                  ),
                                                                  margin:
                                                                      const EdgeInsets.symmetric(
                                                                    horizontal:
                                                                        3,
                                                                  ),
                                                                  width: selected
                                                                      ? 14
                                                                      : 6,
                                                                  height: 6,
                                                                  decoration:
                                                                      BoxDecoration(
                                                                    color: selected
                                                                        ? AppColors
                                                                            .mintTint
                                                                        : AppColors
                                                                            .textOnDark
                                                                            .withValues(
                                                                              alpha: 0.55,
                                                                            ),
                                                                    borderRadius:
                                                                        BorderRadius.circular(
                                                                      3,
                                                                    ),
                                                                  ),
                                                                ),
                                                              );
                                                            },
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 18),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Text(
                                    product.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        AppTypography.headlineMedium().copyWith(
                                      fontSize: 22,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusBadge(
                                  label: product.inStock
                                      ? 'In Stock'
                                      : 'Unavailable',
                                  tone: product.inStock
                                      ? StatusBadgeTone.mint
                                      : StatusBadgeTone.neutral,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  size: 18,
                                  color: AppColors.starGold,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  product.rating.toStringAsFixed(1),
                                  style: AppTypography.cardTitle().copyWith(
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    '(${product.reviewCountLabel})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.bodySmall(
                                      color: AppColors.textSecondary,
                                    ).copyWith(fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            RichText(
                              text: TextSpan(
                                text: CurrencyFormatter.format(unitPrice),
                                style: AppTypography.priceHero().copyWith(
                                  fontSize: 28,
                                ),
                                children: [
                                  TextSpan(
                                    text: ' / $unitLabel',
                                    style: AppTypography.body(
                                      color: AppColors.textSecondary,
                                    ).copyWith(fontSize: 15),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            SegmentedPillToggle(
                              options: const ['Days', 'Week', 'Month'],
                              selectedIndex: planIndex,
                              trackColor: AppColors.surfaceTile,
                              height: 40,
                              onChanged: (idx) {
                                setState(() {
                                  _selectedPlan = RentalPlanType.values[idx];
                                });
                              },
                            ),
                            const SizedBox(height: 16),
                            Text(
                              product.description,
                              style: AppTypography.body(
                                color: AppColors.textSecondary,
                              ).copyWith(fontSize: 13.5, height: 1.45),
                            ),
                            const SizedBox(height: 36),
                            Text(
                              'Specifications',
                              style: AppTypography.sectionTitle(),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: AppRadius.brLg,
                                border: Border.all(color: AppColors.borderLight),
                                boxShadow: AppShadows.cardSubtle,
                              ),
                              child: Column(
                                children: product.specifications.entries
                                    .toList()
                                    .asMap()
                                    .entries
                                    .map((entry) {
                                  final isLast = entry.key ==
                                      product.specifications.length - 1;
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                    decoration: BoxDecoration(
                                      border: isLast
                                          ? null
                                          : const Border(
                                              bottom: BorderSide(
                                                color: AppColors.borderLight,
                                              ),
                                            ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            entry.value.key,
                                            style: AppTypography.bodySmall(
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Flexible(
                                          child: Text(
                                            entry.value.value,
                                            textAlign: TextAlign.end,
                                            style: AppTypography.cardTitle()
                                                .copyWith(fontSize: 13),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.lavenderPayable,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: const BoxDecoration(
                                      color: AppColors.surface,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.verified_user_outlined,
                                      size: 18,
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Refundable Security Deposit: ${CurrencyFormatter.format(product.securityDeposit)}',
                                          style: AppTypography.cardTitle()
                                              .copyWith(fontSize: 13),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Returned within 24–48 hours after item pickup.',
                                          style: AppTypography.bodySmall(
                                            color: AppColors.textSecondary,
                                          ).copyWith(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: AppRadius.brLg,
                                border: Border.all(color: AppColors.borderLight),
                                boxShadow: AppShadows.cardSubtle,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: const BoxDecoration(
                                      color: AppColors.mintSoft,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.storefront_outlined,
                                      size: 20,
                                      color: AppColors.deepMint,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          product.ownerName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.cardTitle(),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          product.ownerLocation,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.bodySmall(
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        const StatusBadge(
                                          label: 'Verified',
                                          showCheckIcon: true,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (product.providerId.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    CircleIconButton(
                                      icon: Icons.chat_bubble_outline_rounded,
                                      onTap: _startingChat
                                          ? () {}
                                          : () => _openChat(product),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (liveReviews.isNotEmpty) ...[
                              const SizedBox(height: 18),
                              Text(
                                'Recent Reviews',
                                style: AppTypography.sectionTitle(),
                              ),
                              const SizedBox(height: 10),
                              ...liveReviews.map(
                                (review) => Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: AppRadius.brMd,
                                    border: Border.all(color: AppColors.borderLight),
                                    boxShadow: AppShadows.cardSubtle,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              review.reviewerName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.cardTitle()
                                                  .copyWith(fontSize: 13),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            review.dateLabel,
                                            style: AppTypography.caption(),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        review.comment,
                                        style: AppTypography.bodySmall(),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenHorizontal,
                        8,
                        AppSpacing.screenHorizontal,
                        16,
                      ),
                      child: PrimaryPillButton(
                        label: 'Rent Now',
                        showTrailingArrow: true,
                        onPressed: () {
                          context.push(
                            '/rental-duration/${product.id}?plan=${_selectedPlan.name}',
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      loading: () => const Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(child: ListSkeletonView(itemCount: 3, itemHeight: 140)),
      ),
      error: (e, st) {
        if (e is FirebaseException &&
            (e.code == 'permission-denied' || e.code == 'not-found')) {
          return ProductNotAvailableScreen(
            productId: widget.productId,
            message:
                'This product no longer exists, is paused, or has been removed.',
          );
        }
        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: ErrorStateView(
              message: 'Unable to load product details.',
              onRetry: () =>
                  ref.invalidate(productByIdProvider(widget.productId)),
            ),
          ),
        );
      },
    );
  }
}
