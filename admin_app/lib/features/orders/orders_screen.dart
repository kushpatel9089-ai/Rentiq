import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/admin_strings.dart';
import '../../core/services/admin_live_data.dart';
import '../../core/utils/csv_export.dart';
import '../../core/widgets/admin_widgets.dart';

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  final _searchCtrl = TextEditingController();
  String _filter = 'all';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _productTitle(Map<String, dynamic> o) {
    final snap = o['productSnapshot'];
    return (o['productName'] ??
            o['productTitle'] ??
            (snap is Map ? (snap['name'] ?? snap['title']) : null) ??
            'Rental item')
        .toString();
  }

  String _renterName(Map<String, dynamic> o) {
    final snap = o['renterSnapshot'];
    return (o['userName'] ??
            o['renterName'] ??
            (snap is Map ? snap['name'] : null) ??
            'Renter')
        .toString();
  }

  String _providerName(Map<String, dynamic> o) {
    final snap = o['providerSnapshot'];
    return (o['providerName'] ??
            (snap is Map ? (snap['businessName'] ?? snap['name']) : null) ??
            'Provider')
        .toString();
  }

  num _totalAmount(Map<String, dynamic> o) =>
      (o['totalAmount'] as num?) ?? (o['total'] as num?) ?? 0;

  List<Map<String, dynamic>> _applyFilters(List<Map<String, dynamic>> all) {
    final q = _searchCtrl.text.trim().toLowerCase();
    return all.where((o) {
      final st = (o['status'] ?? o['bookingStatus'] ?? '').toString().toLowerCase();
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
        o['id'],
        _productTitle(o),
        _renterName(o),
        _providerName(o),
        o['city'],
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  Future<void> _downloadCsv(List<Map<String, dynamic>> rows) async {
    try {
      await exportCsvFile(
        filename: 'rentiq_orders.csv',
        headers: const ['Order', 'Product', 'Renter', 'Provider', 'Total (INR)', 'Status', 'Created'],
        rows: rows
            .map((o) => [
                  (o['orderCode'] ?? o['id'] ?? '').toString(),
                  _productTitle(o),
                  _renterName(o),
                  _providerName(o),
                  _totalAmount(o).toString(),
                  (o['status'] ?? '').toString(),
                  AdminStrings.formatPlainDate(o['createdAt'] ?? o['bookedAt']),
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
    final ordersAsync = ref.watch(liveBookingsProvider);

    return ordersAsync.when(
      loading: () => const RentiqAdminLoader(label: 'Loading live orders...'),
      error: (_, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: AdminErrorCard(
          message: 'We couldn\'t load live orders right now. Check your internet and try again.',
          onRetry: () => ref.invalidate(liveBookingsProvider),
        ),
      ),
      data: (all) {
        final rows = _applyFilters(all);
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
                    onPressed: rows.isEmpty ? null : () => _downloadCsv(rows),
                    icon: const Icon(Icons.download_rounded),
                    label: Text(strings.t('downloadList', 'Download list')),
                  ),
                ],
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: AdminEmptyCard(
                          message: strings.t('orders.empty', 'No orders match this filter right now.'),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: rows.length,
                      itemBuilder: (_, i) {
                        final o = rows[i];
                        final title = _productTitle(o);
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
                                '${_renterName(o)} → ${_providerName(o)}\n'
                                'Total: ${AdminStrings.formatRupees(_totalAmount(o))}'
                                '${lateFee > 0 ? ' • Late fee: ${AdminStrings.formatRupees(lateFee)}' : ''}'
                                ' • ${AdminStrings.formatPlainDate(o['createdAt'] ?? o['bookedAt'])}',
                              ),
                            ),
                            trailing: PlainStatusChip(
                              rawStatus: (o['status'] ?? o['bookingStatus'] ?? 'pending').toString(),
                              strings: strings,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
