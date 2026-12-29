import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/admin_strings.dart';
import '../../core/services/admin_api_client.dart';
import '../../core/utils/csv_export.dart';
import '../../core/widgets/admin_widgets.dart';

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  String _filter = 'all';
  List<Map<String, dynamic>> _orders = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(adminApiProvider).get('/bookings?limit=200');
      if (!mounted) return;
      setState(() {
        _orders = ((res['items'] as List?) ?? const [])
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

  List<Map<String, dynamic>> get _filtered {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _orders.where((o) {
      final st = (o['status'] ?? '').toString().toLowerCase();
      if (_filter == 'active' &&
          {'completed', 'returned', 'cancelled', 'rejected'}.contains(st)) {
        return false;
      }
      if (_filter == 'completed' && st != 'completed' && st != 'returned') {
        return false;
      }
      if (_filter == 'cancelled' && st != 'cancelled') return false;
      if (q.isEmpty) return true;
      final hay = [
        o['orderCode'],
        o['productName'],
        o['userName'],
        o['providerName'],
        o['city'],
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  Future<void> _downloadCsv() async {
    try {
      await exportCsvFile(
        filename: 'rentiq_orders.csv',
        headers: const ['Order', 'Product', 'Renter', 'Provider', 'Total (INR)', 'Status', 'Created'],
        rows: _filtered
            .map((o) => [
                  (o['orderCode'] ?? o['id'] ?? '').toString(),
                  (o['productName'] ?? '').toString(),
                  (o['userName'] ?? '').toString(),
                  (o['providerName'] ?? '').toString(),
                  (o['totalAmount'] ?? 0).toString(),
                  (o['status'] ?? '').toString(),
                  AdminStrings.formatPlainDate(o['createdAt']),
                ])
            .toList(),
      );
      if (mounted) showAdminSnack(context, 'Orders list ready.');
    } catch (_) {
      if (mounted) showAdminSnack(context, 'We couldn\'t download the list right now.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings =
        ref.watch(adminStringsProvider).value ?? AdminStrings.empty();
    final rows = _filtered;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: strings.t('searchPlaceholder', 'Search by name or order'),
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                ),
              ),
              ChoiceChip(
                label: const Text('All'),
                selected: _filter == 'all',
                onSelected: (_) => setState(() => _filter = 'all'),
              ),
              ChoiceChip(
                label: const Text('Active'),
                selected: _filter == 'active',
                onSelected: (_) => setState(() => _filter = 'active'),
              ),
              ChoiceChip(
                label: const Text('Completed'),
                selected: _filter == 'completed',
                onSelected: (_) => setState(() => _filter = 'completed'),
              ),
              ChoiceChip(
                label: const Text('Cancelled'),
                selected: _filter == 'cancelled',
                onSelected: (_) => setState(() => _filter = 'cancelled'),
              ),
              OutlinedButton.icon(
                onPressed: rows.isEmpty ? null : _downloadCsv,
                icon: const Icon(Icons.download_rounded),
                label: Text(strings.t('downloadList', 'Download list')),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const RentiqAdminLoader(label: 'Loading orders...')
              : _error != null
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: AdminErrorCard(message: _error!, onRetry: _load),
                    )
                  : rows.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: AdminEmptyCard(
                              message: strings.t('orders.empty', 'No orders match this filter right now.'),
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: rows.length,
                            itemBuilder: (_, i) {
                              final o = rows[i];
                              final title = (o['productName'] ?? 'Rental item').toString();
                              final code = (o['orderCode'] ?? '#RQ').toString();
                              final lateFee = (o['lateFee'] as num?) ?? 0;
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.all(14),
                                  title: Text(
                                    '$title • $code',
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '${o['userName'] ?? 'Renter'} → ${o['providerName'] ?? 'Provider'}\n'
                                      'Total: ${AdminStrings.formatRupees(o['totalAmount'] as num?)}'
                                      '${lateFee > 0 ? ' • Late fee: ${AdminStrings.formatRupees(lateFee)}' : ''}'
                                      ' • ${AdminStrings.formatPlainDate(o['createdAt'])}',
                                    ),
                                  ),
                                  trailing: PlainStatusChip(
                                    rawStatus: (o['status'] ?? 'pending').toString(),
                                    strings: strings,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}
