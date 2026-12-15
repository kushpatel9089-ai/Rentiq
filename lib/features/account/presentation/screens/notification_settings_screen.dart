import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/settings_tiles.dart';
import '../../../../routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/account_provider.dart';

/// Shared Notification Settings screen synced with Riverpod + SharedPreferences.
class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationPreferencesProvider);
    final notifier = ref.read(notificationPreferencesProvider.notifier);
    final role = ref.watch(authProvider.select((s) => s.currentUser.role));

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
                  title: 'Notification Settings',
                  onBack: () => popOrGoRoleProfile(context, role),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      12,
                      AppSpacing.screenHorizontal,
                      20,
                    ),
                    children: [
                      SettingsSectionCard(
                        children: [
                          SettingsSwitchTile(
                            title: 'Return & Pickup Reminders',
                            subtitle:
                                'Alerts 24 hours before rental return slots.',
                            value: prefs.returnReminders,
                            onChanged: notifier.toggleReturnReminders,
                          ),
                          SettingsSwitchTile(
                            title: 'Order & Delivery Updates',
                            subtitle:
                                'Live dispatch, QC, and partner arrival alerts.',
                            value: prefs.deliveryUpdates,
                            onChanged: notifier.toggleDeliveryUpdates,
                          ),
                          SettingsSwitchTile(
                            title: 'Flash Sales & Top Deals',
                            subtitle:
                                'Price-drop alerts on wishlisted items.',
                            value: prefs.promotionalAlerts,
                            onChanged: notifier.togglePromotionalAlerts,
                          ),
                          SettingsSwitchTile(
                            title: 'SMS Status Alerts',
                            subtitle:
                                'Critical booking OTPs and deposit release SMS.',
                            value: prefs.smsUpdates,
                            onChanged: notifier.toggleSmsUpdates,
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
    );
  }
}
