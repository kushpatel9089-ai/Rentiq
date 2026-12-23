import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/services/firestore_quota_guard.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_product_thumb.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../providers/profile_provider.dart';

class _ProviderReviewItem {
  const _ProviderReviewItem({
    required this.renterName,
    required this.renterAvatar,
    required this.productTitle,
    required this.rating,
    required this.comment,
    required this.dateLabel,
  });

  final String renterName;
  final String renterAvatar;
  final String productTitle;
  final double rating;
  final String comment;
  final String dateLabel;

  factory _ProviderReviewItem.fromMap(Map<String, dynamic> map) {
    final created = DateTime.tryParse(map['createdAt']?.toString() ?? '');
    return _ProviderReviewItem(
      renterName: map['reviewerName']?.toString() ?? 'Verified Renter',
      renterAvatar: map['reviewerAvatar']?.toString() ?? '',
      productTitle: map['productTitle']?.toString() ?? '',
      rating: (map['rating'] as num?)?.toDouble() ?? 5.0,
      comment: map['comment']?.toString() ?? '',
      dateLabel: _formatReviewDate(created),
    );
  }
}

String _formatReviewDate(DateTime? dt) {
  if (dt == null) return 'Recent';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final local = dt.toLocal();
  return '${local.day.toString().padLeft(2, '0')} ${months[local.month - 1]} ${local.year}';
}

final _providerReviewsStream =
    StreamProvider<List<_ProviderReviewItem>>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  if (uid.isEmpty || Firebase.apps.isEmpty) {
    return Stream.value(const []);
  }
  return Stream.fromFuture(
    FirestoreQuotaGuard.getCollectionCached<_ProviderReviewItem>(
      cacheKey: 'reviews_provider_$uid',
      ttl: const Duration(minutes: 10),
      query: FirebaseFirestore.instance
          .collection('reviews')
          .where('providerId', isEqualTo: uid)
          .where('status', isEqualTo: 'published')
          .orderBy('createdAt', descending: true)
          .limit(40),
      mapSnapshot: (snap) => snap.docs
          .map((d) => _ProviderReviewItem.fromMap(d.data()))
          .toList(),
    ),
  );
});

/// Dedicated Provider Reviews screen backed by Firestore `reviews`.
class ProviderReviewsScreen extends ConsumerWidget {
  const ProviderReviewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final reviewsAsync = ref.watch(_providerReviewsStream);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Renter Reviews',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go('/provider-profile'),
            ),
            Expanded(
              child: reviewsAsync.when(
                loading: () => const ListSkeletonView(
                  itemCount: 4,
                  itemHeight: 110,
                ),
                error: (err, _) {
                  debugPrint('ProviderReviewsScreen error: $err');
                  return ErrorStateView(
                    message: 'Unable to load renter reviews.',
                    onRetry: () => ref.invalidate(_providerReviewsStream),
                  );
                },
                data: (reviews) => ListView(
                  padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 20),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.mintSoft,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusLg),
                      ),
                      child: Row(
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    reviews.isEmpty
                                        ? '—'
                                        : profile.rating.toStringAsFixed(1),
                                    style: AppTextStyles.heroAmount.copyWith(
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 26,
                                    color: AppColors.ratingGold,
                                  ),
                                ],
                              ),
                              Text(
                                'Overall Provider Rating (${reviews.length} reviews)',
                                style: AppTextStyles.subtitle.copyWith(
                                  color: AppColors.mintDeep,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (reviews.isEmpty)
                      const EmptyStateView(
                        icon: Icons.star_outline_rounded,
                        title: 'No reviews yet',
                        subtitle:
                            'Verified renter ratings will appear here after completed rentals.',
                      )
                    else
                      for (final r in reviews) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusLg),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  ProviderAvatar(
                                    assetPath: r.renterAvatar,
                                    size: 36,
                                    nameFallback: r.renterName,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r.renterName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyles.cardTitle,
                                        ),
                                        Text(
                                          r.productTitle,
                                          style: AppTextStyles.caption,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.star_rounded,
                                        size: 16,
                                        color: AppColors.ratingGold,
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        r.rating.toStringAsFixed(1),
                                        style: AppTextStyles.cardTitle,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(r.comment, style: AppTextStyles.bodyRegular),
                              const SizedBox(height: 4),
                              Text(r.dateLabel, style: AppTextStyles.caption),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
