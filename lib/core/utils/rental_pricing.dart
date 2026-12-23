import 'dart:math' as math;

import 'package:intl/intl.dart';

/// Shared pricing unit matching backend `planType` values (`days`, `week`, `month`).
enum PricingUnit {
  day('days', 'Day'),
  week('week', 'Week'),
  month('month', 'Month');

  const PricingUnit(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

/// Breakdown returned by [calculateOptimalRentalPricing].
class RentalPriceBreakdown {
  const RentalPriceBreakdown({
    required this.days,
    required this.selectedUnit,
    required this.monthsCount,
    required this.weeksCount,
    required this.daysCount,
    required this.effectiveUnitTotal,
    required this.totalRent,
    required this.dailyEquivalent,
    required this.roundedUpToFullTier,
  });

  final int days;
  final PricingUnit selectedUnit;
  final int monthsCount;
  final int weeksCount;
  final int daysCount;
  final int effectiveUnitTotal;
  final int totalRent;
  final int dailyEquivalent;
  final bool roundedUpToFullTier;

  /// Human-readable description like `"1 month + 1 week + 3 days"`.
  String get summaryLabel {
    final parts = <String>[];
    if (monthsCount > 0) {
      parts.add('$monthsCount ${monthsCount == 1 ? 'month' : 'months'}');
    }
    if (weeksCount > 0) {
      parts.add('$weeksCount ${weeksCount == 1 ? 'week' : 'weeks'}');
    }
    if (daysCount > 0) {
      parts.add('$daysCount ${daysCount == 1 ? 'day' : 'days'}');
    }
    if (parts.isEmpty) return '$days ${days == 1 ? 'day' : 'days'}';
    return parts.join(' + ');
  }
}

final NumberFormat _inrFormatter = NumberFormat('#,##,##0', 'en_IN');

/// Formats an integer rupee amount with Indian digit grouping (e.g. `₹1,23,456`).
String formatInr(num amount) => '₹${_inrFormatter.format(amount.round())}';

/// Formats a product's starting daily rate (`From ₹500/day`).
String formatStartingDailyRate(num pricePerDay) {
  final rounded = pricePerDay.round();
  if (rounded <= 0) return 'Price on request';
  return 'From ${formatInr(rounded)}/day';
}

/// Maps rental duration in days to the automatic pricing unit:
/// - `1..6` days  -> [PricingUnit.day]
/// - `7..29` days -> [PricingUnit.week]
/// - `30+` days   -> [PricingUnit.month]
PricingUnit autoPricingUnitForDays(int days) {
  if (days >= 30) return PricingUnit.month;
  if (days >= 7) return PricingUnit.week;
  return PricingUnit.day;
}

/// Computes the cheapest valid combination of month (30d), week (7d), and day (1d)
/// rates that covers at least [days] days.
///
/// Mirrors `backend/app/services/pricing_service.py::calculate_optimal_rent`
/// identically so client and server totals always agree.
RentalPriceBreakdown calculateOptimalRentalPricing({
  required int days,
  required int pricePerDay,
  int? pricePerWeek,
  int? pricePerMonth,
  int quantity = 1,
}) {
  final safeDays = math.max(1, days);
  final safeQty = math.max(1, quantity);
  final daily = math.max(0, pricePerDay);
  final weekly =
      (pricePerWeek != null && pricePerWeek > 0) ? pricePerWeek : daily * 6;
  final monthly =
      (pricePerMonth != null && pricePerMonth > 0) ? pricePerMonth : daily * 22;

  final unit = autoPricingUnitForDays(safeDays);

  if (daily == 0 && weekly == 0 && monthly == 0) {
    return RentalPriceBreakdown(
      days: safeDays,
      selectedUnit: unit,
      monthsCount: 0,
      weeksCount: 0,
      daysCount: safeDays,
      effectiveUnitTotal: 0,
      totalRent: 0,
      dailyEquivalent: 0,
      roundedUpToFullTier: false,
    );
  }

  // Exact DP over [0 .. safeDays + 30] to find minimum cost covering >= safeDays.
  // Because week/month bundles can cover extra days for less than daily pricing
  // (e.g. 6 days priced at 1 week, or 25 days priced at 1 month), we search up to
  // safeDays + 30 and pick the minimum cost among all covered totals >= safeDays.
  final horizon = safeDays + 30;
  final dp = List<int>.filled(horizon + 1, 1 << 60);
  final prev = List<int>.filled(horizon + 1, -1);
  final stepKind = List<int>.filled(horizon + 1, -1); // 1=day, 7=week, 30=month
  dp[0] = 0;

  for (var d = 1; d <= horizon; d++) {
    if (daily > 0 && dp[d - 1] + daily < dp[d]) {
      dp[d] = dp[d - 1] + daily;
      prev[d] = d - 1;
      stepKind[d] = 1;
    }
    if (weekly > 0 && d >= 7 && dp[d - 7] + weekly < dp[d]) {
      dp[d] = dp[d - 7] + weekly;
      prev[d] = d - 7;
      stepKind[d] = 7;
    }
    if (monthly > 0 && d >= 30 && dp[d - 30] + monthly < dp[d]) {
      dp[d] = dp[d - 30] + monthly;
      prev[d] = d - 30;
      stepKind[d] = 30;
    }
  }

  var bestCoveredDays = safeDays;
  var bestCost = dp[safeDays];
  for (var d = safeDays + 1; d <= horizon; d++) {
    if (dp[d] < bestCost) {
      bestCost = dp[d];
      bestCoveredDays = d;
    }
  }

  var months = 0;
  var weeks = 0;
  var remDays = 0;
  var cursor = bestCoveredDays;
  while (cursor > 0 && prev[cursor] >= 0) {
    switch (stepKind[cursor]) {
      case 30:
        months++;
      case 7:
        weeks++;
      default:
        remDays++;
    }
    cursor = prev[cursor];
  }

  final totalRent = bestCost * safeQty;
  final dailyEquivalent = (bestCost / safeDays).round();

  return RentalPriceBreakdown(
    days: safeDays,
    selectedUnit: unit,
    monthsCount: months,
    weeksCount: weeks,
    daysCount: remDays,
    effectiveUnitTotal: bestCost,
    totalRent: totalRent,
    dailyEquivalent: dailyEquivalent,
    roundedUpToFullTier: bestCoveredDays > safeDays,
  );
}
