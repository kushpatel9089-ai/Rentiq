import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/admin_theme.dart';
import '../auth/admin_auth_provider.dart';

/// Mobile "More" menu exposing the remaining job-based admin sections cleanly.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = [
      (Icons.inventory_2_rounded, 'Products', 'View, hide, or check product prices', '/products'),
      (Icons.people_rounded, 'People', 'Renters and providers', '/people'),
      (Icons.chat_bubble_rounded, 'Support', 'Help requests and order problems', '/support'),
      (Icons.view_quilt_rounded, 'Content', 'Banners, categories, impact & messages', '/content'),
      (Icons.history_rounded, 'Activity history', 'See who did what and when', '/activity'),
      (Icons.settings_rounded, 'Settings', 'App updates, fees & pause switch', '/settings'),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ...entries.map(
          (e) => Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: Icon(e.$1, color: AdminColors.primary),
              title: Text(e.$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              subtitle: Text(e.$3),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.go(e.$4),
            ),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: AdminColors.danger),
          onPressed: () => ref.read(adminAuthProvider.notifier).signOut(),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Sign out'),
        ),
      ],
    );
  }
}
