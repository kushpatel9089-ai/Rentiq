import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'core/services/app_update_service.dart';
import 'core/services/maintenance_provider.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_text_styles.dart';
import 'core/theme/app_theme.dart';
import 'features/account/presentation/providers/account_provider.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/booking/presentation/providers/booking_provider.dart';
import 'features/catalog/presentation/providers/catalog_provider.dart';
import 'features/chat/presentation/providers/chat_provider.dart';
import 'features/earnings/providers/earnings_provider.dart';
import 'features/listings/providers/listings_provider.dart';
import 'features/maintenance/presentation/screens/maintenance_screen.dart';
import 'features/messages/providers/messages_provider.dart';
import 'features/notifications/providers/provider_notifications_provider.dart';
import 'features/orders/providers/orders_provider.dart';
import 'features/profile/providers/profile_provider.dart';
import 'routes/app_router.dart';

/// Root widget for the Rentiq Flutter app with Firestore-driven update prompt,
/// offline status indicator, and session-end notifications.
class RentiqProviderApp extends ConsumerStatefulWidget {
  const RentiqProviderApp({super.key});

  @override
  ConsumerState<RentiqProviderApp> createState() => _RentiqProviderAppState();
}

class _RentiqProviderAppState extends ConsumerState<RentiqProviderApp>
    with WidgetsBindingObserver {
  String _promptedVersion = '';

  static void _invalidateAllUserProviders(void Function(dynamic) inv) {
    inv(listingsProvider);
    inv(ordersProvider);
    inv(earningsProvider);
    inv(profileProvider);
    inv(chatConversationsProvider);
    inv(chatMessagesProvider);
    inv(messagesProvider);
    inv(notificationsProvider);
    inv(notificationsStreamProvider);
    inv(providerNotificationsProvider);
    inv(bookingsProvider);
    inv(bookingsStreamProvider);
    inv(bookingDraftProvider);
    inv(addressesProvider);
    inv(wishlistProvider);
    inv(kycProvider);
    inv(paymentMethodsProvider);
    inv(notificationPreferencesProvider);
    inv(searchFilterProvider);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AuthNotifier.onInvalidateUserScopedProviders = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(maintenanceProvider.notifier).refreshFromServer());
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final maintenance = ref.watch(maintenanceProvider);

    ref.listen<String>(
      authProvider.select((s) => s.currentUser.id),
      (prev, next) {
        if (prev != null && prev != next) {
          Future.microtask(() {
            if (mounted) {
              _invalidateAllUserProviders((p) => ref.invalidate(p));
            }
          });
        }
      },
    );

    ref.listen<String?>(
      authProvider.select((s) => s.sessionEndedMessage),
      (_, nextMsg) {
        if (nextMsg == null || nextMsg.isEmpty) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final navCtx = appRouter.routerDelegate.navigatorKey.currentContext;
          if (navCtx != null && navCtx.mounted) {
            ScaffoldMessenger.of(navCtx)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(nextMsg)));
          }
          ref.read(authProvider.notifier).clearSessionEndedMessage();
        });
      },
    );

    ref.listen<AppUpdateInfo>(appUpdateInfoProvider, (_, info) {
      if (kIsWeb) return;
      if (!info.hasUpdate || info.latestVersion == _promptedVersion) return;

      _promptedVersion = info.latestVersion;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final dismissed = await getDismissedUpdateVersion();
        if (dismissed == AppUpdateInfo.normalizeTag(info.latestVersion)) {
          return;
        }
        if (isAnyAppUpdateDialogOpen) return;
        final navCtx = appRouter.routerDelegate.navigatorKey.currentContext;
        if (navCtx == null || !navCtx.mounted) return;
        await showAppUpdateDialog(navCtx, info: info);
      });
    });

    return MaterialApp.router(
      title: 'Rentiq',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: appRouter,
      builder: (context, child) {
        if (maintenance.enabled) {
          return MaintenanceScreen(
            state: maintenance,
            onRetry: () {
              unawaited(
                ref
                    .read(maintenanceProvider.notifier)
                    .refreshFromServer(fromRetryButton: true),
              );
            },
          );
        }
        final content = child ?? const SizedBox.shrink();
        final showOffline =
            (auth.isAuthenticated && auth.isOffline) || maintenance.offlineError;
        if (!showOffline) {
          return content;
        }
        return Column(
          children: [
            Material(
              color: AppColors.primaryDark,
              child: SafeArea(
                bottom: false,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.cloud_off_rounded,
                        size: 14,
                        color: AppColors.tealAccent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          auth.isOffline
                              ? 'Offline mode — showing cached data'
                              : 'No internet connection — unable to reach server',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.textOnDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(child: content),
          ],
        );
      },
    );
  }
}
