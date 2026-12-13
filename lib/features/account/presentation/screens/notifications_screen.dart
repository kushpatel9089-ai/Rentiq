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
import '../../../../core/widgets/notification_tile.dart';
import '../../../../routes.dart';
import '../../domain/account_models.dart';
import '../../../../core/widgets/state_views.dart';
import '../providers/account_provider.dart';

/// Screen 14: User Notifications with unread dot, mark all read, swipe dismiss & empty state.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsAsync = ref.watch(notificationsProvider);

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
                  title: 'Notifications',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.home);
                    }
                  },
                  trailing: TextButton(
                    onPressed: () => ref
                        .read(notificationsProvider.notifier)
                        .markAllRead(),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(48, 40),
                    ),
                    child: Text(
                      'Mark all read',
                      style: AppTypography.caption(
                        color: AppColors.textSecondary,
                      ).copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: notificationsAsync.when(
                    data: (items) {
                      if (items.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 68,
                                  height: 68,
                                  padding: const EdgeInsets.all(12),
                                  decoration: const BoxDecoration(
                                    color: AppColors.surfaceSubtle,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: const HighQualityImage(
                                    source: AppAssets.rentiqLogo,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'No notifications right now',
                                  style: AppTypography.sectionTitle(),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Updates about your rentals, deliveries, and offers will appear here.',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodySmall(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      final today = items.where((n) => n.isToday).toList();
                      final earlier = items.where((n) => !n.isToday).toList();

                      return ListView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          6,
                          AppSpacing.screenHorizontal,
                          16,
                        ),
                        children: [
                          if (today.isNotEmpty) ...[
                            Text(
                              'Today',
                              style: AppTypography.sectionTitle().copyWith(
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            for (final n in today)
                              _buildDismissibleTile(context, ref, n),
                            const SizedBox(height: 10),
                          ],
                          if (earlier.isNotEmpty) ...[
                            Text(
                              'Earlier',
                              style: AppTypography.sectionTitle().copyWith(
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            for (final n in earlier)
                              _buildDismissibleTile(context, ref, n),
                          ],
                        ],
                      );
                    },
                    loading: () => const ListSkeletonView(
                      itemCount: 4,
                      itemHeight: 84,
                    ),
                    error: (e, st) => ErrorStateView(
                      message: 'Unable to load notifications',
                      onRetry: () => ref.invalidate(notificationsStreamProvider),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: AppBottomNav(
        currentIndex: 1,
        onTap: (index) {
          switch (index) {
            case 0:
              context.go(AppRoutes.home);
            case 1:
              context.go(AppRoutes.bookings);
            case 2:
              context.go(AppRoutes.wishlist);
            case 3:
              context.go(AppRoutes.profile);
          }
        },
      ),
    );
  }

  Widget _buildDismissibleTile(
    BuildContext context,
    WidgetRef ref,
    AppNotification n,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Dismissible(
        key: ValueKey(n.id),
        direction: DismissDirection.endToStart,
        background: Container(
          decoration: BoxDecoration(
            color: AppColors.dangerSoft,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          ),
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 18),
          child: const Icon(
            Icons.delete_outline_rounded,
            color: AppColors.danger,
          ),
        ),
        onDismissed: (_) =>
            ref.read(notificationsProvider.notifier).dismiss(n.id),
        child: NotificationTile(
          notification: n,
          onTap: () {
            ref.read(notificationsProvider.notifier).markRead(n.id);
            if (n.targetRoute != null && n.targetRoute!.isNotEmpty) {
              context.push(n.targetRoute!);
            }
          },
        ),
      ),
    );
  }
}
