import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../routes.dart';
import '../providers/catalog_provider.dart';

/// Friendly fallback screen shown when a product link (carousel banner, wishlist,
/// order, or deep link) points to a missing, deleted, inactive, or paused product.
class ProductNotAvailableScreen extends ConsumerWidget {
  const ProductNotAvailableScreen({
    super.key,
    this.productId,
    this.categoryId,
    this.categoryName,
    this.message,
  });

  final String? productId;
  final String? categoryId;
  final String? categoryName;
  final String? message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolvedMessage = (message != null && message!.trim().isNotEmpty)
        ? message!.trim()
        : 'This item is currently unavailable, paused, or has been removed by its provider.';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => popOrGo(context, AppRoutes.home),
        ),
        title: Text(
          'Item Unavailable',
          style: AppTypography.appBarTitle(),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenHorizontal,
              vertical: 32,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.borderLight),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: const BoxDecoration(
                        color: AppColors.accentOrangeTint,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.inventory_2_outlined,
                        size: 40,
                        color: AppColors.accentOrange,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Product Not Available',
                      textAlign: TextAlign.center,
                      style: AppTypography.headlineMedium(),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      resolvedMessage,
                      textAlign: TextAlign.center,
                      style: AppTypography.body(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: AppColors.textOnDark,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.explore_outlined, size: 20),
                        label: Text(
                          categoryName != null && categoryName!.trim().isNotEmpty
                              ? 'Browse similar in $categoryName'
                              : 'Browse similar products',
                          style: AppTypography.button(),
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: () {
                          final notifier =
                              ref.read(searchFilterProvider.notifier);
                          if (categoryId != null &&
                              categoryId!.trim().isNotEmpty) {
                            notifier.applyCategoryRoute(
                              categoryName?.trim().isNotEmpty == true
                                  ? categoryName!.trim()
                                  : categoryId!.trim(),
                            );
                          }
                          context.go(AppRoutes.search);
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textPrimary,
                          side: const BorderSide(color: AppColors.borderSubtle),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        icon: const Icon(Icons.home_outlined, size: 20),
                        label: Text(
                          'Back to Home',
                          style: AppTypography.button(
                            color: AppColors.textPrimary,
                          ),
                        ),
                        onPressed: () => context.go(AppRoutes.home),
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
