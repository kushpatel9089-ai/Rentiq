import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/admin_strings.dart';
import '../../core/services/admin_api_client.dart';
import '../../core/services/admin_security.dart';
import '../../core/widgets/admin_widgets.dart';

class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _tickets = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(adminApiProvider).get('/admin/support-tickets');
      if (!mounted) return;
      setState(() {
        _tickets = ((res['items'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _replyTicket(Map<String, dynamic> tk) async {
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
      if (mounted) showAdminSnack(context, 'Reply sent and marked as solved.');
      _load();
    } catch (e) {
      if (mounted) showAdminSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings =
        ref.watch(adminStringsProvider).value ?? AdminStrings.empty();
    if (_loading) return const RentiqAdminLoader(label: 'Loading help requests...');
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: AdminErrorCard(message: _error!, onRetry: _load),
      );
    }
    if (_tickets.isEmpty) {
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
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _tickets.length,
        itemBuilder: (_, i) {
          final tk = _tickets[i];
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
                    onPressed: () => _replyTicket(tk),
                    child: Text(strings.t('support.sendReply', 'Send reply')),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
