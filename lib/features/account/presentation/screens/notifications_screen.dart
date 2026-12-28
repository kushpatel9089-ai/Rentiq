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
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/widgets/state_views.dart';
import '../providers/account_provider.dart';

/// Feature flag kept behind one constant + `app_config` override (default false).
const bool kDefaultNotificationNavigationEnabled = false;

/// Screen 14: User Notifications — strictly read-only cards when navigation flag is off,
/// automatically marked read on open, preserving mark all read, swipe dismiss & empty state.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _autoMarkedRead = false;

  @override
  Widget build(BuildContext context) {
    final notificationsAsync = ref.watch(notificationsProvider);
    final navEnabled = ref
            .watch(runtimeAppConfigProvider)
            .value
            ?.notificationNavigationEnabled ??
        kDefaultNotificationNavigationEnabled;

    final currentItems = notificationsAsync.value;
    if (!_autoMarkedRead &&
        currentItems != null &&
        currentItems.any((n) => !n.isRead)) {
      _autoMarkedRead = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(notificationsProvider.notifier).markAllRead();
        }
      });
    }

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
                              _buildDismissibleTile(context, ref, n, navEnabled),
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
                              _buildDismissibleTile(context, ref, n, navEnabled),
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
        currentIndex: 3,
        onTap: (index) => navigateCustomerTab(context, index),
      ),
    );
  }

  Widget _buildDismissibleTile(
    BuildContext context,
    WidgetRef ref,
    AppNotification n,
    bool navEnabled,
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
          onTap: navEnabled
              ? () {
                  ref.read(notificationsProvider.notifier).markRead(n.id);
                  if (n.targetRoute != null && n.targetRoute!.isNotEmpty) {
                    context.push(n.targetRoute!);
                  }
                }
              : null,
        ),
      ),
    );
  }
}
