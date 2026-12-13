import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/product_cards.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../providers/catalog_provider.dart';

enum DealsSectionType { flashSale, topValue }

/// Full list screen opened by "View all" from Home's Sale or Top Value Deals.
class DealsListScreen extends ConsumerWidget {
  const DealsListScreen({
    super.key,
    required this.type,
  });

  final DealsSectionType type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSale = type == DealsSectionType.flashSale;
    final productsAsync = ref.watch(productsProvider);
    final salesAsync = ref.watch(activeSalesProvider);
    final runtimeConfig =
        ref.watch(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
    final activeFlashEndsAt = salesAsync.value
        ?.where((s) => s.type == 'flash_sale')
        .firstOrNull
        ?.endsAt;
    final items = isSale
        ? ref.watch(saleProductsProvider)
        : ref.watch(topValueDealsProvider);
    final wishlist = ref.watch(wishlistProvider);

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
                  title: isSale
                      ? 'Lowest Prices: Live Sale'
                      : 'Top Value Deals',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.home);
                    }
                  },
                  trailing: isSale
                      ? SaleCountdownChip(
                          endsAt: activeFlashEndsAt,
                          initialDuration: runtimeConfig.saleCountdownDuration,
                        )
                      : null,
                ),
                Expanded(
                  child: productsAsync.when(
                    data: (_) => items.isEmpty
                        ? const EmptyStateView(
                            icon: Icons.local_offer_outlined,
                            title: 'No deals right now',
                            subtitle: 'Check back soon for new live offers.',
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.screenHorizontal,
                              6,
                              AppSpacing.screenHorizontal,
                              18,
                            ),
                            itemCount: items.length,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: 0.72,
                            ),
                            itemBuilder: (context, index) {
                              final product = items[index];
                              return DealProductCard(
                                product: product,
                                isSaleMode: isSale,
                                width: null,
                                isWishlisted: wishlist.contains(product.id),
                                onTap: () =>
                                    context.push('/product/${product.id}'),
                                onToggleWishlist: () => ref
                                    .read(wishlistProvider.notifier)
                                    .toggle(product.id),
                              );
                            },
                          ),
                    loading: () => const ListSkeletonView(itemCount: 4),
                    error: (e, _) => ErrorStateView(
                      message: e.toString(),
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
