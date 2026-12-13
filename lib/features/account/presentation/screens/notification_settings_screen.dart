import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/provider_switch.dart';
import '../../../../routes.dart';
import '../providers/account_provider.dart';

/// Shared Notification Settings screen synced with Riverpod preferences.
class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationPreferencesProvider);
    final notifier = ref.read(notificationPreferencesProvider.notifier);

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
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.profile);
                    }
                  },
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
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          children: [
                            _SettingToggleRow(
                              title: 'Return & Pickup Reminders',
                              subtitle:
                                  'Alerts 24 hours before rental return slots.',
                              value: prefs.returnReminders,
                              onChanged: notifier.toggleReturnReminders,
                            ),
                            const Divider(height: 1, color: AppColors.border),
                            _SettingToggleRow(
                              title: 'Order & Delivery Updates',
                              subtitle:
                                  'Live dispatch, QC, and partner arrival alerts.',
                              value: prefs.deliveryUpdates,
                              onChanged: notifier.toggleDeliveryUpdates,
                            ),
                            const Divider(height: 1, color: AppColors.border),
                            _SettingToggleRow(
                              title: 'Flash Sales & Top Deals',
                              subtitle:
                                  'Price-drop alerts on wishlisted items.',
                              value: prefs.promotionalAlerts,
                              onChanged: notifier.togglePromotionalAlerts,
                            ),
                            const Divider(height: 1, color: AppColors.border),
                            _SettingToggleRow(
                              title: 'SMS Status Alerts',
                              subtitle:
                                  'Critical booking OTPs and deposit release SMS.',
                              value: prefs.smsUpdates,
                              onChanged: notifier.toggleSmsUpdates,
                            ),
                          ],
                        ),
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

class _SettingToggleRow extends StatelessWidget {
  const _SettingToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.cardTitle()),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: AppTypography.bodySmall(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ProviderSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}
