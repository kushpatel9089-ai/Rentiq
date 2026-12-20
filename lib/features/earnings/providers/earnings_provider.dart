import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/api_client.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../orders/models/provider_order.dart';
import '../../orders/providers/orders_provider.dart';
import '../../profile/providers/profile_provider.dart';
import '../data/wallet_repository.dart';
import '../domain/withdrawal_models.dart';
import '../models/wallet_models.dart';

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  return FirestoreApiWalletRepository(ref.read(apiClientProvider));
});

final _walletDocStreamProvider = StreamProvider<Map<String, dynamic>>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  return ref.watch(walletRepositoryProvider).watchWallet(uid);
});

final _walletLedgerStreamProvider =
    StreamProvider<List<Map<String, dynamic>>>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  return ref.watch(walletRepositoryProvider).watchLedger(uid);
});

final _withdrawalsStreamProvider = StreamProvider<List<WithdrawalRecord>>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  return ref.watch(walletRepositoryProvider).watchWithdrawals(uid);
});

class EarningsState {
  const EarningsState({
    this.totalEarnings = 0,
    this.availableBalance = 0,
    this.thisMonthEarnings = 0,
    this.inEscrowAmount = 0,
    this.autoPayoutDate = '15th of month',
    this.acceptanceRate = 100,
    this.avgRating = 5.0,
    this.transactions = const [],
    this.analyticsByPeriod = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  final int totalEarnings;
  final int availableBalance;
  final int thisMonthEarnings;
  final int inEscrowAmount;
  final String autoPayoutDate;
  final int acceptanceRate;
  final double avgRating;
  final List<WalletTransaction> transactions;
  final List<AnalyticsTimeframeData> analyticsByPeriod;
  final bool isLoading;
  final String? errorMessage;
}

class EarningsNotifier extends Notifier<EarningsState> {
  @override
  EarningsState build() {
    final walletAsync = ref.watch(_walletDocStreamProvider);
    final ledgerAsync = ref.watch(_walletLedgerStreamProvider);
    final ordersState = ref.watch(ordersProvider);
    final profile = ref.watch(profileProvider);

    final w = walletAsync.value ?? const <String, dynamic>{};
    final ledger = ledgerAsync.value ?? const <Map<String, dynamic>>[];

    final totalEarned = (w['totalEarned'] as num?)?.toInt() ?? 0;
    final available = (w['availableBalance'] as num?)?.toInt() ?? 0;
    final thisMonth = (w['thisMonthEarnings'] as num?)?.toInt() ?? 0;
    final pendingEscrow = (w['pendingBalance'] as num?)?.toInt() ?? 0;
    final activeEscrowFallback = ordersState.orders
        .where((o) => o.stage != OrderStage.completed)
        .fold<int>(0, (sum, o) => sum + o.payoutAmount);

    final totalDecided = ordersState.requests
        .where((r) => r.status != RentalRequestStatus.pending)
        .length;
    final approvedCount = ordersState.requests
        .where((r) => r.status == RentalRequestStatus.approved)
        .length;
    final acceptanceRate =
        totalDecided == 0 ? 100 : ((approvedCount / totalDecided) * 100).round();

    final transactions = ledger.map((row) {
      final kindStr = row['kind']?.toString() ?? 'earning';
      final title = row['title']?.toString() ?? 'Wallet Entry';
      final created = DateTime.tryParse(row['createdAt']?.toString() ?? '');
      final dateLabel = _formatLedgerDate(created);
      final WalletTransactionKind kind;
      if (kindStr == 'withdrawal') {
        kind = WalletTransactionKind.bankWithdrawal;
      } else if (title.toLowerCase().contains('cam') ||
          title.toLowerCase().contains('sony') ||
          title.toLowerCase().contains('lens')) {
        kind = WalletTransactionKind.camera;
      } else {
        kind = WalletTransactionKind.laptop;
      }
      return WalletTransaction(
        id: row['id']?.toString() ?? '',
        title: title,
        dateLabel: dateLabel,
        amount: (row['amount'] as num?)?.toInt() ?? 0,
        kind: kind,
      );
    }).toList();

    final analytics = _buildAnalyticsSeries(
      orders: ordersState.orders,
      thisMonth: thisMonth,
      totalEarned: totalEarned,
    );

    return EarningsState(
      totalEarnings: totalEarned,
      availableBalance: available,
      thisMonthEarnings: thisMonth,
      inEscrowAmount:
          pendingEscrow > 0 ? pendingEscrow : activeEscrowFallback,
      autoPayoutDate: w['autoPayoutDate']?.toString() ?? '15th of month',
      acceptanceRate: acceptanceRate,
      avgRating: profile.rating,
      transactions: transactions,
      analyticsByPeriod: analytics,
      isLoading: walletAsync.isLoading || ledgerAsync.isLoading,
      errorMessage: walletAsync.hasError ? walletAsync.error.toString() : null,
    );
  }

  void retry() {
    ref.invalidate(_walletDocStreamProvider);
    ref.invalidate(_walletLedgerStreamProvider);
  }

  List<AnalyticsTimeframeData> _buildAnalyticsSeries({
    required List<ProviderOrder> orders,
    required int thisMonth,
    required int totalEarned,
  }) {
    final completedRevenue = orders
        .where((o) => o.stage == OrderStage.completed)
        .fold<int>(0, (sum, o) => sum + o.payoutAmount);
    final effectiveTotal = totalEarned > 0 ? totalEarned : completedRevenue;
    final effectiveMonth =
        thisMonth > 0 ? thisMonth : (effectiveTotal * 0.45).round();
    final effectiveWeek = (effectiveMonth * 0.3).round();

    List<RevenueBarPoint> barsFromLabels(List<String> labels, int baseValue) {
      if (baseValue <= 0) {
        return [
          for (var i = 0; i < labels.length; i++)
            RevenueBarPoint(
              label: labels[i],
              normalizedHeight: 0.12,
              isHighlighted: i == labels.length - 1,
            ),
        ];
      }
      const weights = [0.42, 0.56, 0.72, 0.50, 0.80, 1.0, 0.68];
      return [
        for (var i = 0; i < labels.length; i++)
          RevenueBarPoint(
            label: labels[i],
            normalizedHeight: weights[i % weights.length],
            isHighlighted: i == labels.length - 1,
          ),
      ];
    }

    return [
      AnalyticsTimeframeData(
        heading: 'Weekly Revenue',
        amount: effectiveWeek,
        deltaBadge: '${orders.length} orders',
        bars: barsFromLabels(
          const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
          effectiveWeek,
        ),
      ),
      AnalyticsTimeframeData(
        heading: 'Monthly Revenue',
        amount: effectiveMonth,
        deltaBadge: effectiveMonth > 0 ? 'Active' : 'No payouts yet',
        bars: barsFromLabels(
          const ['Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'],
          effectiveMonth,
        ),
      ),
      AnalyticsTimeframeData(
        heading: 'Yearly Revenue',
        amount: effectiveTotal,
        deltaBadge: 'YTD',
        bars: barsFromLabels(
          const ['2022', '2023', '2024', '2025', '2026'],
          effectiveTotal,
        ),
      ),
    ];
  }
}

final earningsProvider = NotifierProvider<EarningsNotifier, EarningsState>(
  EarningsNotifier.new,
);

class WithdrawalHistoryNotifier
    extends AsyncNotifier<List<WithdrawalRecord>> {
  @override
  FutureOr<List<WithdrawalRecord>> build() {
    return ref.watch(_withdrawalsStreamProvider.future);
  }

  Future<WithdrawalRecord> withdraw({
    required int amount,
    required String destination,
    required PayoutDestinationKind kind,
  }) async {
    final previous = state.value ?? const <WithdrawalRecord>[];
    final optimisticId = 'pending_${DateTime.now().millisecondsSinceEpoch}';
    final optimistic = WithdrawalRecord(
      id: optimisticId,
      transactionId: 'PENDING',
      amount: amount,
      destination: destination,
      dateLabel: 'Today',
      status: WithdrawalStatus.pending,
      estimatedArrival: kind == PayoutDestinationKind.upi
          ? 'Instant credit (under 15 mins upon approval)'
          : '2–4 hours via IMPS upon approval',
    );
    state = AsyncData([optimistic, ...previous]);
    try {
      final created = await ref.read(walletRepositoryProvider).requestWithdrawal(
            amount: amount,
            destination: destination,
            kind: kind,
          );
      state = AsyncData([
        created,
        ...previous.where((w) => w.id != created.id),
      ]);
      ref.invalidate(_withdrawalsStreamProvider);
      ref.invalidate(_walletDocStreamProvider);
      ref.invalidate(_walletLedgerStreamProvider);
      return created;
    } catch (e) {
      state = AsyncData(previous);
      rethrow;
    }
  }
}

final withdrawalHistoryProvider =
    AsyncNotifierProvider<WithdrawalHistoryNotifier, List<WithdrawalRecord>>(
  WithdrawalHistoryNotifier.new,
);

String _formatLedgerDate(DateTime? dt) {
  if (dt == null) return 'Recent';
  final local = dt.toLocal();
  final now = DateTime.now();
  if (local.year == now.year &&
      local.month == now.month &&
      local.day == now.day) {
    return 'Today';
  }
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${local.day} ${months[local.month - 1]}';
}
