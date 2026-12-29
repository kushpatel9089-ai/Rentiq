import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/admin_strings.dart';
import '../../core/services/admin_api_client.dart';
import '../../core/services/admin_security.dart';
import '../../core/widgets/admin_widgets.dart';

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];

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
      final res = await ref.read(adminApiProvider).get('/products?limit=200');
      if (!mounted) return;
      setState(() {
        _items = ((res['items'] as List?) ?? const [])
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

  Future<void> _toggleStatus(Map<String, dynamic> p) async {
    final id = (p['id'] ?? '').toString();
    final isLive = (p['status'] ?? '').toString().toLowerCase() == 'live';
    final next = isLive ? 'paused' : 'live';
    final ok = await AdminSecurity.confirmAction(
      context,
      title: isLive ? 'Hide this product?' : 'Show this product?',
      message: isLive
          ? 'Hide "${p['name']}" from renters until you turn it back on?'
          : 'Show "${p['name']}" in the app again?',
      confirmLabel: isLive ? 'Hide from app' : 'Show in app',
    );
    if (!ok.confirmed) return;
    try {
      await ref.read(adminApiProvider).send('PATCH', '/products/$id', body: {'status': next});
      if (mounted) showAdminSnack(context, isLive ? 'Product hidden from app.' : 'Product is now showing in the app.');
      _load();
    } catch (e) {
      if (mounted) showAdminSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings =
        ref.watch(adminStringsProvider).value ?? AdminStrings.empty();
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = _items.where((p) {
      if (q.isEmpty) return true;
      return '${p['name'] ?? ''} ${p['category'] ?? ''} ${p['providerName'] ?? ''}'
          .toLowerCase()
          .contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Search products by name or provider',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const RentiqAdminLoader(label: 'Loading products...')
              : _error != null
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: AdminErrorCard(message: _error!, onRetry: _load),
                    )
                  : filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: AdminEmptyCard(
                              message: strings.t('products.empty', 'No products found here.'),
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: filtered.length,
                            itemBuilder: (_, i) {
                              final p = filtered[i];
                              final isLive = (p['status'] ?? '').toString().toLowerCase() == 'live';
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.all(14),
                                  title: Text(
                                    (p['name'] ?? 'Product').toString(),
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                  ),
                                  subtitle: Text(
                                    '${AdminStrings.formatRupees(p['dailyPrice'] as num? ?? p['pricePerDay'] as num?)}/day • ${p['category'] ?? ''} • By ${p['providerName'] ?? 'Provider'}',
                                  ),
                                  trailing: Wrap(
                                    spacing: 8,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      PlainStatusChip(
                                        rawStatus: (p['status'] ?? 'paused').toString(),
                                        strings: strings,
                                      ),
                                      OutlinedButton(
                                        onPressed: () => _toggleStatus(p),
                                        child: Text(isLive ? 'Hide' : 'Show'),
                                      ),
                                    ],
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
