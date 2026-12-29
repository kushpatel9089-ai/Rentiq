import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/admin_strings.dart';
import '../../core/services/admin_live_data.dart';
import '../../core/widgets/admin_widgets.dart';

class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings =
        ref.watch(adminStringsProvider).value ?? AdminStrings.empty();
    final logsAsync = ref.watch(liveActivityLogsProvider);

    return logsAsync.when(
      loading: () => const RentiqAdminLoader(label: 'Loading live activity...'),
      error: (_, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: AdminErrorCard(
          message: 'We couldn\'t load activity history right now. Check your internet and try again.',
          onRetry: () => ref.invalidate(liveActivityLogsProvider),
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: AdminEmptyCard(
                message: strings.t('activity.empty', 'No activity has been recorded yet.'),
              ),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          itemBuilder: (_, i) {
            final a = items[i];
            final formatted = AdminStrings.formatPlainDate(a['createdAt'] ?? a['at']);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  (a['message'] ?? a['action'] ?? 'Updated an item').toString(),
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(formatted == '—' ? (a['ago'] ?? '').toString() : formatted),
              ),
            );
          },
        );
      },
    );
  }
}
