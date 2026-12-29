import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/admin_strings.dart';
import '../../core/services/admin_api_client.dart';
import '../../core/services/admin_live_data.dart';
import '../../core/services/admin_security.dart';
import '../../core/theme/admin_theme.dart';
import '../../core/widgets/admin_widgets.dart';

class ApprovalsScreen extends ConsumerStatefulWidget {
  const ApprovalsScreen({super.key, this.initialTab});

  final String? initialTab;

  @override
  ConsumerState<ApprovalsScreen> createState() => _ApprovalsScreenState();
}

class _ApprovalsScreenState extends ConsumerState<ApprovalsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    final idx = switch (widget.initialTab) {
      'ids' => 1,
      'money' => 2,
      _ => 0,
    };
    _tabs = TabController(length: 3, vsync: this, initialIndex: idx);
    AdminSecurity.setScreenSecure(true);
  }

  @override
  void dispose() {
    AdminSecurity.setScreenSecure(false);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _revealIdPhoto(Map<String, dynamic> person) async {
    final name = (person['businessName'] ?? person['name'] ?? 'User').toString();
    final id = (person['id'] ?? '').toString();
    try {
      final api = ref.read(adminApiProvider);
      await api.send('POST', '/admin/sensitive-view', body: {
        'kind': 'id_photo',
        'subjectId': id,
        'subjectName': name,
      });
      final res = await api.get('/admin/kyc/$id/docs');
      final rawDocs = (res['docs'] ?? res['urls'] ?? const {}) as Map;
      final urls = rawDocs.values
          .whereType<String>()
          .where((u) => u.startsWith('http'))
          .toList();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('ID photo — $name'),
          content: SizedBox(
            width: 420,
            child: urls.isEmpty
                ? const Text('No ID photos uploaded yet.')
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: urls
                          .map((u) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.network(u, fit: BoxFit.contain),
                                ),
                              ))
                          .toList(),
                    ),
                  ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) showAdminSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings =
        ref.watch(adminStringsProvider).value ?? AdminStrings.empty();

    final productsAsync = ref.watch(liveProductsProvider);
    final usersAsync = ref.watch(liveUsersProvider);
    final providersAsync = ref.watch(liveProvidersProvider);
    final withdrawalsAsync = ref.watch(liveWithdrawalsProvider);

    final products = (productsAsync.value ?? const [])
        .where((p) => {'pending', 'pending_review'}
            .contains((p['status'] ?? '').toString().toLowerCase()))
        .toList();
    final ids = [
      ...(usersAsync.value ?? const [])
          .where((u) => (u['kycStatus'] ?? '').toString().toLowerCase() == 'pending')
          .map((u) => {...u, '_kind': 'renter'}),
      ...(providersAsync.value ?? const [])
          .where((p) => {'pending', 'kyc_pending'}
              .contains((p['kycStatus'] ?? '').toString().toLowerCase()))
          .map((p) => {...p, '_kind': 'provider'}),
    ];
    final money = (withdrawalsAsync.value ?? const [])
        .where((w) => {'pending', 'requested'}
            .contains((w['status'] ?? '').toString().toLowerCase()))
        .toList();

    final loading = productsAsync.isLoading &&
        usersAsync.isLoading &&
        withdrawalsAsync.isLoading;

    return Column(
      children: [
        Material(
          color: AdminColors.surface,
          child: TabBar(
            controller: _tabs,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
            tabs: [
              Tab(text: '${strings.t('approvals.tabProducts', 'Products')} (${products.length})'),
              Tab(text: '${strings.t('approvals.tabIds', 'ID checks')} (${ids.length})'),
              Tab(text: '${strings.t('approvals.tabMoney', 'Money')} (${money.length})'),
            ],
          ),
        ),
        Expanded(
          child: loading
              ? const RentiqAdminLoader(label: 'Loading live approvals...')
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _buildProducts(products, strings),
                    _buildIds(ids, strings),
                    _buildMoney(money, strings),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildProducts(List<Map<String, dynamic>> products, AdminStrings s) {
    if (products.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: AdminEmptyCard(
            message: s.t('approvals.emptyProducts', 'No products are waiting. You are all caught up.'),
          ),
        ),
      );
    }
    final api = ref.read(adminApiProvider);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: products.length,
      itemBuilder: (_, i) {
        final p = products[i];
        final name = (p['name'] ?? 'Product').toString();
        final id = (p['id'] ?? '').toString();
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  '${p['category'] ?? ''} • ${AdminStrings.formatRupees(p['dailyPrice'] as num? ?? p['pricePerDay'] as num?)}/day • By ${p['providerName'] ?? 'Provider'}',
                  style: const TextStyle(color: AdminColors.textSecondary),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        final ok = await AdminSecurity.confirmAction(
                          context,
                          title: 'Approve this product?',
                          message: 'Approve "$name"? The provider will be told and it will show in the app.',
                          confirmLabel: 'Approve product',
                        );
                        if (!ok.confirmed) return;
                        try {
                          // Real backend route is PATCH /admin/products/{id}/approve
                          await api.send('PATCH', '/admin/products/$id/approve', body: {});
                          if (mounted) showAdminSnack(context, '"$name" is now showing in the app.');
                        } catch (e) {
                          if (mounted) showAdminSnack(context, e.toString(), error: true);
                        }
                      },
                      child: Text(s.t('approvals.approveProduct', 'Approve product')),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: AdminColors.danger),
                      onPressed: () async {
                        final ok = await AdminSecurity.confirmAction(
                          context,
                          title: 'Reject this product?',
                          message: 'Write a short reason so the provider knows what to fix.',
                          confirmLabel: 'Reject product',
                          dangerous: true,
                          requireReason: true,
                        );
                        if (!ok.confirmed) return;
                        try {
                          await api.send('PATCH', '/products/$id', body: {
                            'status': 'rejected',
                            'rejectionReason': ok.reason,
                          });
                          if (mounted) showAdminSnack(context, 'Product rejected.');
                        } catch (e) {
                          if (mounted) showAdminSnack(context, e.toString(), error: true);
                        }
                      },
                      child: Text(s.t('approvals.rejectProduct', 'Reject product')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildIds(List<Map<String, dynamic>> ids, AdminStrings s) {
    if (ids.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: AdminEmptyCard(
            message: s.t('approvals.emptyIds', 'No ID checks are waiting. You are all caught up.'),
          ),
        ),
      );
    }
    final api = ref.read(adminApiProvider);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: ids.length,
      itemBuilder: (_, i) {
        final person = ids[i];
        final name = (person['businessName'] ?? person['name'] ?? person['email'] ?? 'Person').toString();
        final id = (person['id'] ?? '').toString();
        final isProv = person['_kind'] == 'provider';
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                    PlainStatusChip(rawStatus: isProv ? 'Provider' : 'Renter', strings: s),
                  ],
                ),
                const SizedBox(height: 4),
                Text('ID number: ${AdminStrings.maskNumber(person['aadhaarLast4']?.toString())}'),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _revealIdPhoto(person),
                  icon: const Icon(Icons.visibility_outlined),
                  label: Text(s.t('approvals.showIdPhoto', 'Show ID photo')),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        final ok = await AdminSecurity.confirmAction(
                          context,
                          title: 'Approve this ID check?',
                          message: 'Approve "$name"? This person will be marked verified.',
                          confirmLabel: 'Approve ID check',
                        );
                        if (!ok.confirmed) return;
                        try {
                          if (isProv) {
                            await api.send('POST', '/providers/$id/kyc-approve', body: {});
                          } else {
                            await api.send('PATCH', '/admin/kyc/$id', body: {'status': 'verified'});
                          }
                          if (mounted) showAdminSnack(context, '$name is now verified.');
                        } catch (e) {
                          if (mounted) showAdminSnack(context, e.toString(), error: true);
                        }
                      },
                      child: Text(s.t('approvals.approveId', 'Approve ID check')),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: AdminColors.danger),
                      onPressed: () async {
                        final ok = await AdminSecurity.confirmAction(
                          context,
                          title: 'Reject this ID check?',
                          message: 'Write a clear reason so they can upload again.',
                          confirmLabel: 'Reject ID check',
                          dangerous: true,
                          requireReason: true,
                        );
                        if (!ok.confirmed) return;
                        try {
                          if (isProv) {
                            await api.send('POST', '/providers/$id/kyc-reject', body: {'reason': ok.reason});
                          } else {
                            await api.send('PATCH', '/admin/kyc/$id', body: {'status': 'rejected', 'reason': ok.reason});
                          }
                          if (mounted) showAdminSnack(context, 'ID check rejected.');
                        } catch (e) {
                          if (mounted) showAdminSnack(context, e.toString(), error: true);
                        }
                      },
                      child: Text(s.t('approvals.rejectId', 'Reject ID check')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMoney(List<Map<String, dynamic>> money, AdminStrings s) {
    if (money.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: AdminEmptyCard(
            message: s.t('approvals.emptyMoney', 'No money requests are waiting. You are all caught up.'),
          ),
        ),
      );
    }
    final api = ref.read(adminApiProvider);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: money.length,
      itemBuilder: (_, i) {
        final w = money[i];
        final id = (w['id'] ?? '').toString();
        final amt = AdminStrings.formatRupees(w['amount'] as num?);
        final prov = (w['providerName'] ?? 'Provider').toString();
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$amt — $prov', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('Asked on ${AdminStrings.formatPlainDate(w['createdAt'])} • Bank ${AdminStrings.maskNumber(w['accountLast4']?.toString())}'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        final ok = await AdminSecurity.confirmAction(
                          context,
                          title: 'Approve this money request?',
                          message: 'Approve $amt for $prov? Make sure you checked the amount and bank details.',
                          confirmLabel: 'Approve money request',
                        );
                        if (!ok.confirmed) return;
                        try {
                          await api.send('PATCH', '/admin/withdrawals/$id', body: {'status': 'approved'});
                          if (mounted) showAdminSnack(context, 'Money request approved.');
                        } catch (e) {
                          if (mounted) showAdminSnack(context, e.toString(), error: true);
                        }
                      },
                      child: Text(s.t('approvals.approveMoney', 'Approve money request')),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: AdminColors.danger),
                      onPressed: () async {
                        final ok = await AdminSecurity.confirmAction(
                          context,
                          title: 'Reject this money request?',
                          message: 'The money will stay safely in the provider wallet.',
                          confirmLabel: 'Reject money request',
                          dangerous: true,
                          requireReason: true,
                        );
                        if (!ok.confirmed) return;
                        try {
                          await api.send('PATCH', '/admin/withdrawals/$id', body: {
                            'status': 'rejected',
                            'reason': ok.reason,
                          });
                          if (mounted) showAdminSnack(context, 'Money request rejected.');
                        } catch (e) {
                          if (mounted) showAdminSnack(context, e.toString(), error: true);
                        }
                      },
                      child: Text(s.t('approvals.rejectMoney', 'Reject money request')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
