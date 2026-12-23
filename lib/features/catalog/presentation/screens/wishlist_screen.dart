import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_bottom_nav.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/product_cards.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../providers/catalog_provider.dart';

/// Screen 16: Wishlist matching `sheet_13_16_account.jpg` Col 4.
class WishlistScreen extends ConsumerWidget {
  const WishlistScreen({
    super.key,
    this.openedFromProfile = false,
  });

  final bool openedFromProfile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productsAsync = ref.watch(productsProvider);
    final wishlistIds = ref.watch(wishlistProvider);

    return RootTabPopScope(
      isRootTab: !openedFromProfile,
      child: Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: productsAsync.when(
              data: (products) {
                final savedProducts = [
                  for (final id in wishlistIds)
                    ...products.where((p) => p.id == id),
                ];

                return Column(
                  children: [
                    AppHeaderBar(
                      title: 'Wishlist',
                      onBack: () {
                        if (openedFromProfile) {
                          popOrGo(context, AppRoutes.profile);
                        } else {
                          navigateCustomerTab(context, 0);
                        }
                      },
                      trailing: Text(
                        '${savedProducts.length} Items',
                        style: AppTypography.bodySmall(
                          color: AppColors.textSecondary,
                        ).copyWith(fontSize: 12.5),
                      ),
                    ),
                    Expanded(
                      child: savedProducts.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const HighQualityImage(
                                    source: AppAssets.rentiqLogo,
                                    height: 54,
                                    fit: BoxFit.contain,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Your wishlist is empty',
                                    style: AppTypography.body(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : GridView.builder(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.screenHorizontal,
                                4,
                                AppSpacing.screenHorizontal,
                                16,
                              ),
                              itemCount: savedProducts.length,
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 14,
                                childAspectRatio: 0.62,
                              ),
                              itemBuilder: (context, index) {
                                final product = savedProducts[index];
                                final heartAccent = index.isEven
                                    ? AppColors.tealAccent
                                    : AppColors.lavenderAccentStroke;
                                return ProductGridCard(
                                  product: product,
                                  isWishlisted: true,
                                  showRentNowButton: true,
                                  heartAccentBorderColor: heartAccent,
                                  onTap: () =>
                                      context.push('/product/${product.id}'),
                                  onRentNow: () => context
                                      .push('/rental-duration/${product.id}'),
                                  onToggleWishlist: () => ref
                                      .read(wishlistProvider.notifier)
                                      .toggle(product.id),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
              loading: () => const ListSkeletonView(itemCount: 4),
              error: (e, st) {
                debugPrint('WishlistScreen products error: $e');
                return ErrorStateView(
                  message: 'Unable to load wishlist right now.',
                  onRetry: () => ref.invalidate(productsProvider),
                );
              },
            ),
          ),
        ),
      ),
      bottomNavigationBar: openedFromProfile
          ? null
          : AppBottomNav(
              currentIndex: 2,
              onTap: (index) => navigateCustomerTab(context, index),
            ),
      ),
    );
  }
}
