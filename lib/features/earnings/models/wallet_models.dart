/// Visual icon categories for wallet transaction rows (Screen 09).
enum WalletTransactionKind { laptop, camera, bankWithdrawal }

/// Single payout or earning transaction model.
class WalletTransaction {
  const WalletTransaction({
    required this.id,
    required this.title,
    required this.dateLabel,
    required this.amount,
    required this.kind,
  });

  final String id;
  final String title;
  final String dateLabel;
  final int amount;
  final WalletTransactionKind kind;
}

/// Single vertical bar datum on Analytics & Insights chart (Screen 10).
class RevenueBarPoint {
  const RevenueBarPoint({
    required this.label,
    required this.normalizedHeight,
    required this.isHighlighted,
  });

  final String label;
  final double normalizedHeight;
  final bool isHighlighted;
}

/// Revenue series per segmented timeframe (`Week | Month | Year`).
class AnalyticsTimeframeData {
  const AnalyticsTimeframeData({
    required this.heading,
    required this.amount,
    required this.deltaBadge,
    required this.bars,
  });

  final String heading;
  final int amount;
  final String deltaBadge;
  final List<RevenueBarPoint> bars;
}
