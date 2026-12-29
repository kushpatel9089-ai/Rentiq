import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/admin_strings.dart';
import '../../core/services/admin_api_client.dart';
import '../../core/services/admin_live_data.dart';
import '../../core/services/admin_security.dart';
import '../../core/theme/admin_theme.dart';
import '../../core/widgets/admin_widgets.dart';

class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key});

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings =
        ref.watch(adminStringsProvider).value ?? AdminStrings.empty();
    final usersAsync = ref.watch(liveUsersProvider);
    final providersAsync = ref.watch(liveProvidersProvider);
    final renters = usersAsync.value ?? const [];
    final providers = providersAsync.value ?? const [];
    final loading = usersAsync.isLoading && providersAsync.isLoading;

    return Column(
      children: [
        Material(
          color: AdminColors.surface,
          child: TabBar(
            controller: _tabs,
            tabs: [
              Tab(text: '${strings.t('people.tabRenters', 'Renters')} (${renters.length})'),
              Tab(text: '${strings.t('people.tabProviders', 'Providers')} (${providers.length})'),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Search by name, phone, or email',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: loading
              ? const RentiqAdminLoader(label: 'Loading live people...')
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _buildList(renters, isProvider: false, strings: strings),
                    _buildList(providers, isProvider: true, strings: strings),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildList(
    List<Map<String, dynamic>> raw, {
    required bool isProvider,
    required AdminStrings strings,
  }) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final list = raw.where((p) {
      if (q.isEmpty) return true;
      return '${p['name'] ?? ''} ${p['businessName'] ?? ''} ${p['email'] ?? ''} ${p['phone'] ?? ''}'
          .toLowerCase()
          .contains(q);
    }).toList();
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: AdminEmptyCard(
            message: isProvider
                ? strings.t('people.emptyProviders', 'No providers match your search.')
                : strings.t('people.emptyRenters', 'No renters match your search.'),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      itemBuilder: (_, i) {
        final p = list[i];
        final id = (p['id'] ?? '').toString();
        final name = (p['businessName'] ?? p['name'] ?? p['email'] ?? 'Person').toString();
        final blocked = {'suspended', 'banned'}
            .contains((p['status'] ?? '').toString().toLowerCase());
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            contentPadding: const EdgeInsets.all(14),
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            subtitle: Text('${p['email'] ?? ''}${p['phone'] != null ? ' • ${p['phone']}' : ''}'),
            trailing: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PlainStatusChip(
                  rawStatus: blocked ? 'blocked' : (p['kycStatus'] ?? 'active').toString(),
                  strings: strings,
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: blocked ? AdminColors.success : AdminColors.danger,
                  ),
                  onPressed: () async {
                    final ok = await AdminSecurity.confirmAction(
                      context,
                      title: blocked ? 'Unblock $name?' : 'Block $name?',
                      message: blocked
                          ? 'Allow "$name" to use Rentiq again?'
                          : 'Block "$name" from opening Rentiq until you unblock them?',
                      confirmLabel: blocked ? 'Unblock account' : 'Block account',
                      dangerous: !blocked,
                      requireReason: !blocked,
                    );
                    if (!ok.confirmed) return;
                    try {
                      final path = isProvider
                          ? '/providers/$id/${blocked ? 'unsuspend' : 'suspend'}'
                          : '/users/$id/${blocked ? 'unsuspend' : 'suspend'}';
                      await ref.read(adminApiProvider).send('POST', path, body: {
                        if (ok.reason.isNotEmpty) 'reason': ok.reason,
                      });
                      if (mounted) {
                        showAdminSnack(
                          context,
                          blocked ? 'Account unblocked.' : 'Account blocked.',
                        );
                      }
                    } catch (e) {
                      if (mounted) showAdminSnack(context, e.toString(), error: true);
                    }
                  },
                  child: Text(blocked ? 'Unblock' : 'Block'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
