import 'package:flutter_test/flutter_test.dart';
import 'package:rentiq/core/utils/ist_time.dart';
import 'package:rentiq/core/utils/rental_pricing.dart';

void main() {
  test('toIst shifts UTC instants by +05:30 accurately', () {
    final utc = DateTime.utc(2026, 12, 31, 20, 15);
    final ist = toIst(utc);
    expect(ist.year, 2027);
    expect(ist.month, 1);
    expect(ist.day, 1);
    expect(ist.hour, 1);
    expect(ist.minute, 45);
    expect(parseIst('2026-12-31T20:15:00Z')?.day, 1);
    expect(parseIst(''), isNull);
  });

  test('calculateOptimalRentalPricing does not return 0 when only weekly/monthly set', () {
    final weeklyOnly = calculateOptimalRentalPricing(
      days: 3,
      pricePerDay: 0,
      pricePerWeek: 1200,
      pricePerMonth: 0,
    );
    expect(weeklyOnly.totalRent, 1200);

    final monthlyOnly = calculateOptimalRentalPricing(
      days: 10,
      pricePerDay: 0,
      pricePerWeek: 0,
      pricePerMonth: 4500,
    );
    expect(monthlyOnly.totalRent, 4500);
  });
}
