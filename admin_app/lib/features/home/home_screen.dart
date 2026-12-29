import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/admin_strings.dart';
import '../../core/services/admin_api_client.dart';
import '../../core/theme/admin_theme.dart';
import '../../core/widgets/admin_widgets.dart';

class HomeSummaryData {
  const HomeSummaryData({
    required this.productsWaiting,
    required this.idChecksWaiting,
    required this.moneyWaiting,
    required this.openTickets,
    required this.returnsDueToday,
    required this.goingOutToday,
    required this.ordersToday,
    required this.moneyToday,
    required this.newPeopleToday,
    required this.activeRentals,
    required this.last7DayCounts,
    required this.recentActivity,
  });

  final int productsWaiting;
  final int idChecksWaiting;
  final int moneyWaiting;
  final int openTickets;
  final int returnsDueToday;
  final int goingOutToday;
  final int ordersToday;
  final num moneyToday;
  final int newPeopleToday;
  final int activeRentals;
  final List<int> last7DayCounts;
  final List<Map<String, dynamic>> recentActivity;
}

bool _isToday(dynamic raw) {
  if (raw == null) return false;
  final dt = DateTime.tryParse(raw.toString())?.toLocal();
  if (dt == null) return false;
  final now = DateTime.now();
  return dt.year == now.year && dt.month == now.month && dt.day == now.day;
}

final homeSummaryProvider = FutureProvider<HomeSummaryData>((ref) async {
  final api = ref.read(adminApiProvider);
  final results = await Future.wait([
    api.get('/products?limit=200').catchError((_) => <String, dynamic>{'items': []}),
    api.get('/users?limit=200').catchError((_) => <String, dynamic>{'items': []}),
    api.get('/providers?limit=200').catchError((_) => <String, dynamic>{'items': []}),
    api.get('/admin/withdrawals?status=pending').catchError((_) => <String, dynamic>{'items': []}),
    api.get('/admin/support-tickets').catchError((_) => <String, dynamic>{'items': []}),
    api.get('/bookings?limit=200').catchError((_) => <String, dynamic>{'items': []}),
    api.get('/admin/activity-history?limit=4').catchError((_) => <String, dynamic>{'items': []}),
  ]);

  List<Map<String, dynamic>> listOf(Map<String, dynamic> m) =>
      ((m['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();

  final products = listOf(results[0]);
  final users = listOf(results[1]);
  final providers = listOf(results[2]);
  final withdrawals = listOf(results[3]);
  final tickets = listOf(results[4]);
  final orders = listOf(results[5]);
  final activity = listOf(results[6]);

  final prodWaiting = products
      .where((p) => {'pending', 'pending_review'}
          .contains((p['status'] ?? '').toString().toLowerCase()))
      .length;
  final userIds = users
      .where((u) => (u['kycStatus'] ?? '').toString().toLowerCase() == 'pending')
      .length;
  final provIds = providers
      .where((p) => {'pending', 'kyc_pending'}
          .contains((p['kycStatus'] ?? '').toString().toLowerCase()))
      .length;
  final moneyWaiting = withdrawals
      .where((w) => {'pending', 'requested'}
          .contains((w['status'] ?? '').toString().toLowerCase()))
      .length;
  final openTickets = tickets
      .where((t) => {'open', 'in_progress', 'investigating'}
          .contains((t['status'] ?? '').toString().toLowerCase()))
      .length;
  final returnsDue = orders
      .where((o) =>
          _isToday(o['endDate'] ?? o['returnDate']) &&
          !{'completed', 'returned', 'cancelled'}
              .contains((o['status'] ?? '').toString().toLowerCase()))
      .length;
  final goingOut = orders
      .where((o) =>
          _isToday(o['startDate'] ?? o['deliveryDate']) &&
          (o['status'] ?? '').toString().toLowerCase() != 'cancelled')
      .length;

  final todayOrders =
      orders.where((o) => _isToday(o['createdAt'] ?? o['bookedAt'])).toList();
  final moneyToday = todayOrders.fold<num>(
    0,
    (sum, o) => sum + ((o['totalAmount'] as num?) ?? 0),
  );
  final activeRentals = orders
      .where((o) => !{'completed', 'returned', 'cancelled', 'rejected'}
          .contains((o['status'] ?? '').toString().toLowerCase()))
      .length;
  final newPeople = users.where((u) => _isToday(u['createdAt'])).length;

  final now = DateTime.now();
  final counts = List<int>.filled(7, 0);
  for (final o in orders) {
    final dt = DateTime.tryParse((o['createdAt'] ?? o['bookedAt'] ?? '').toString())?.toLocal();
    if (dt == null) continue;
    final diff = DateTime(now.year, now.month, now.day)
        .difference(DateTime(dt.year, dt.month, dt.day))
        .inDays;
    if (diff >= 0 && diff < 7) {
      counts[6 - diff] += 1;
    }
  }

  return HomeSummaryData(
    productsWaiting: prodWaiting,
    idChecksWaiting: userIds + provIds,
    moneyWaiting: moneyWaiting,
    openTickets: openTickets,
    returnsDueToday: returnsDue,
    goingOutToday: goingOut,
    ordersToday: todayOrders.length,
    moneyToday: moneyToday,
    newPeopleToday: newPeople,
    activeRentals: activeRentals,
    last7DayCounts: counts,
    recentActivity: activity,
  );
});

class AdminHomeScreen extends ConsumerWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings =
        ref.watch(adminStringsProvider).value ?? AdminStrings.empty();
    final summaryAsync = ref.watch(homeSummaryProvider);

    return summaryAsync.when(
      loading: () => RentiqAdminLoader(
        label: strings.t('loadingText', 'Loading, please wait...'),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: AdminErrorCard(
          message: e.toString(),
          onRetry: () => ref.invalidate(homeSummaryProvider),
        ),
      ),
      data: (data) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(homeSummaryProvider),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              strings.t('home.attentionTitle', 'Needs your attention'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, c) {
                final cols = c.maxWidth >= 900 ? 3 : (c.maxWidth >= 560 ? 2 : 1);
                final cards = [
                  _AttentionTile(
                    count: data.productsWaiting,
                    label: strings.t('home.productsWaiting', 'Products waiting for approval'),
                    btnLabel: strings.t('home.reviewBtn', 'Review'),
                    onTap: () => context.go('/approvals?tab=products'),
                  ),
                  _AttentionTile(
                    count: data.idChecksWaiting,
                    label: strings.t('home.idChecksWaiting', 'ID checks waiting'),
                    btnLabel: strings.t('home.checkBtn', 'Check'),
                    onTap: () => context.go('/approvals?tab=ids'),
                  ),
                  _AttentionTile(
                    count: data.moneyWaiting,
                    label: strings.t('home.moneyWaiting', 'Money requests waiting'),
                    btnLabel: strings.t('home.viewBtn', 'View'),
                    onTap: () => context.go('/approvals?tab=money'),
                  ),
                  _AttentionTile(
                    count: data.openTickets,
                    label: strings.t('home.openTickets', 'Open help requests'),
                    btnLabel: strings.t('home.replyBtn', 'Reply'),
                    onTap: () => context.go('/support'),
                  ),
                  _AttentionTile(
                    count: data.returnsDueToday,
                    label: strings.t('home.returnsDue', 'Returns due today'),
                    btnLabel: strings.t('home.trackBtn', 'Track'),
                    onTap: () => context.go('/orders'),
                  ),
                  _AttentionTile(
                    count: data.goingOutToday,
                    label: strings.t('home.ordersGoingOut', 'Orders going out today'),
                    btnLabel: strings.t('home.seeOrdersBtn', 'See orders'),
                    onTap: () => context.go('/orders'),
                  ),
                ];
                return GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: cols,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: cols == 1 ? 2.55 : 1.75,
                  children: cards,
                );
              },
            ),
            const SizedBox(height: 22),
            Text(
              strings.t('home.todayTitle', 'Today at a glance'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, c) {
                final cols = c.maxWidth >= 900 ? 6 : (c.maxWidth >= 560 ? 3 : 2);
                final metrics = [
                  (strings.t('home.ordersToday', 'Orders today'), '${data.ordersToday}'),
                  (strings.t('home.moneyToday', 'Money received today'), AdminStrings.formatRupees(data.moneyToday)),
                  (strings.t('home.deliveriesToday', 'Deliveries today'), '${data.goingOutToday}'),
                  (strings.t('home.returnsToday', 'Returns due today'), '${data.returnsDueToday}'),
                  (strings.t('home.newPeople', 'New people'), '${data.newPeopleToday}'),
                  (strings.t('home.activeRentals', 'Active rentals'), '${data.activeRentals}'),
                ];
                return GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: cols,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.55,
                  children: metrics
                      .map(
                        (m) => Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  m.$1,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AdminColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    m.$2,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: AdminColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
            const SizedBox(height: 22),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.t('home.trendTitle', 'Orders in the last 7 days'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    _SimpleSevenDayBars(counts: data.last7DayCounts),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            strings.t('home.recentActivityTitle', 'Recent activity'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.go('/activity'),
                          child: Text(strings.t('home.seeAllActivity', 'See full history')),
                        ),
                      ],
                    ),
                    if (data.recentActivity.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          strings.t('home.noActivity', 'No actions recorded yet.'),
                          style: const TextStyle(color: AdminColors.textMuted),
                        ),
                      )
                    else
                      ...data.recentActivity.map(
                        (a) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            (a['message'] ?? '').toString(),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            AdminStrings.formatPlainDate(a['createdAt']),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttentionTile extends StatelessWidget {
  const _AttentionTile({
    required this.count,
    required this.label,
    required this.btnLabel,
    required this.onTap,
  });

  final int count;
  final String label;
  final String btnLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = count > 0;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: active ? AdminColors.primary : AdminColors.borderLight,
          width: active ? 1.8 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$count',
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: AdminColors.textPrimary,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AdminColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            active
                ? ElevatedButton(onPressed: onTap, child: Text(btnLabel))
                : OutlinedButton(onPressed: onTap, child: Text(btnLabel)),
          ],
        ),
      ),
    );
  }
}

class _SimpleSevenDayBars extends StatelessWidget {
  const _SimpleSevenDayBars({required this.counts});

  final List<int> counts;

  @override
  Widget build(BuildContext context) {
    final maxVal = counts.fold<int>(1, (a, b) => b > a ? b : a);
    final now = DateTime.now();
    return SizedBox(
      height: 140,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(7, (i) {
          final v = counts[i];
          final frac = (v / maxVal).clamp(0.06, 1.0);
          final d = DateTime(now.year, now.month, now.day - (6 - i));
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('$v', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Flexible(
                    child: FractionallySizedBox(
                      heightFactor: frac,
                      child: Container(
                        width: 26,
                        decoration: BoxDecoration(
                          color: v > 0 ? AdminColors.primary : AdminColors.border,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${d.day}',
                    style: const TextStyle(fontSize: 12, color: AdminColors.textMuted),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}
