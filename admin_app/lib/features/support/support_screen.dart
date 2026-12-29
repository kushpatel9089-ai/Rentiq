import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/admin_strings.dart';
import '../../core/services/admin_api_client.dart';
import '../../core/services/admin_live_data.dart';
import '../../core/services/admin_security.dart';
import '../../core/widgets/admin_widgets.dart';

class SupportScreen extends ConsumerWidget {
  const SupportScreen({super.key});

  Future<void> _replyTicket(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> tk,
  ) async {
    final id = (tk['id'] ?? '').toString();
    final subject = (tk['subject'] ?? 'Help request').toString();
    final res = await AdminSecurity.confirmAction(
      context,
      title: 'Reply to "$subject"',
      message: (tk['message'] ?? '').toString(),
      confirmLabel: 'Send reply & solve',
      requireReason: true,
      reasonHint: 'Write your helpful answer...',
    );
    if (!res.confirmed) return;
    try {
      await ref.read(adminApiProvider).send(
        'PATCH',
        '/admin/support-tickets/$id',
        body: {'status': 'resolved', 'adminNote': res.reason},
      );
      if (context.mounted) showAdminSnack(context, 'Reply sent and marked as solved.');
    } catch (e) {
      if (context.mounted) showAdminSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings =
        ref.watch(adminStringsProvider).value ?? AdminStrings.empty();
    final ticketsAsync = ref.watch(liveSupportTicketsProvider);

    return ticketsAsync.when(
      loading: () => const RentiqAdminLoader(label: 'Loading live help requests...'),
      error: (_, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: AdminErrorCard(
          message: 'We couldn\'t load help requests right now. Check your internet and try again.',
          onRetry: () => ref.invalidate(liveSupportTicketsProvider),
        ),
      ),
      data: (tickets) {
        if (tickets.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: AdminEmptyCard(
                message: strings.t(
                  'support.emptyRequests',
                  'No help requests are open. You are all caught up.',
                ),
              ),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: tickets.length,
          itemBuilder: (_, i) {
            final tk = tickets[i];
            final st = (tk['status'] ?? 'open').toString();
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            (tk['subject'] ?? 'Help request').toString(),
                            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                        PlainStatusChip(rawStatus: st, strings: strings),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text((tk['message'] ?? '').toString()),
                    const SizedBox(height: 6),
                    Text(
                      'From ${tk['userName'] ?? 'User'} • ${AdminStrings.formatPlainDate(tk['createdAt'])}',
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: () => _replyTicket(context, ref, tk),
                      child: Text(strings.t('support.sendReply', 'Send reply')),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
