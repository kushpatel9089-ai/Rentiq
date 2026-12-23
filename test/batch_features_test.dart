import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentiq/core/utils/date_input_formatter.dart';
import 'package:rentiq/core/utils/payment_status.dart';
import 'package:rentiq/core/utils/rental_pricing.dart';
import 'package:rentiq/features/booking/domain/booking.dart';
import 'package:rentiq/features/catalog/domain/product.dart';

void main() {
  group('Rental duration-to-unit & optimal pricing', () {
    test('maps duration days to Day / Week / Month units automatically', () {
      expect(autoPricingUnitForDays(1), PricingUnit.day);
      expect(autoPricingUnitForDays(3), PricingUnit.day);
      expect(autoPricingUnitForDays(6), PricingUnit.day);
      expect(autoPricingUnitForDays(7), PricingUnit.week);
      expect(autoPricingUnitForDays(10), PricingUnit.week);
      expect(autoPricingUnitForDays(29), PricingUnit.week);
      expect(autoPricingUnitForDays(30), PricingUnit.month);
      expect(autoPricingUnitForDays(35), PricingUnit.month);
    });

    test('computes cheapest valid combination across month/week/day tiers', () {
      // daily=100, weekly=500, monthly=1800
      final d3 = calculateOptimalRentalPricing(
        days: 3,
        pricePerDay: 100,
        pricePerWeek: 500,
        pricePerMonth: 1800,
      );
      expect(d3.selectedUnit, PricingUnit.day);
      expect(d3.totalRent, 300);

      // 6 days -> cheaper to round up to 1 week (500 < 600)
      final d6 = calculateOptimalRentalPricing(
        days: 6,
        pricePerDay: 100,
        pricePerWeek: 500,
        pricePerMonth: 1800,
      );
      expect(d6.totalRent, 500);
      expect(d6.roundedUpToFullTier, isTrue);

      // 10 days -> 1 week (500) + 3 days (300) = 800
      final d10 = calculateOptimalRentalPricing(
        days: 10,
        pricePerDay: 100,
        pricePerWeek: 500,
        pricePerMonth: 1800,
      );
      expect(d10.selectedUnit, PricingUnit.week);
      expect(d10.totalRent, 800);
      expect(d10.weeksCount, 1);
      expect(d10.daysCount, 3);

      // 35 days -> 1 month (1800) + 5 days (500) = 2300
      final d35 = calculateOptimalRentalPricing(
        days: 35,
        pricePerDay: 100,
        pricePerWeek: 500,
        pricePerMonth: 1800,
      );
      expect(d35.selectedUnit, PricingUnit.month);
      expect(d35.totalRent, 2300);
      expect(d35.monthsCount, 1);
      expect(d35.daysCount, 5);

      // 40 days -> 1 month (1800) + 1 week (500) + 3 days (300) = 2600
      final d40 = calculateOptimalRentalPricing(
        days: 40,
        pricePerDay: 100,
        pricePerWeek: 500,
        pricePerMonth: 1800,
      );
      expect(d40.totalRent, 2600);
      expect(d40.monthsCount, 1);
      expect(d40.weeksCount, 1);
      expect(d40.daysCount, 3);
    });
  });

  group('Smart date parser & formatter', () {
    test('parses required examples accurately', () {
      final p1 = parseSmartDate('2152027');
      expect(p1.isValid, isTrue);
      expect(p1.formatted, '21/5/2027');
      expect(p1.date, DateTime(2027, 5, 21));

      // Ambiguous: 11/2 vs 1/12 -> prefers 2-digit day (11/2/2027)
      final p2 = parseSmartDate('1122027');
      expect(p2.isValid, isTrue);
      expect(p2.formatted, '11/2/2027');

      // Invalid calendar date (Feb 30)
      final p3 = parseSmartDate('3022027');
      expect(p3.isValid, isFalse);

      // Valid leap day (2028)
      final p4 = parseSmartDate('2922028');
      expect(p4.isValid, isTrue);
      expect(p4.formatted, '29/2/2028');

      // Invalid leap day (2027)
      final p5 = parseSmartDate('2922027');
      expect(p5.isValid, isFalse);
    });

    test('formatter formats typed digits into d/M/yyyy', () {
      const formatter = SmartDateInputFormatter();
      final res = formatter.formatEditUpdate(
        const TextEditingValue(text: ''),
        const TextEditingValue(
          text: '2152027',
          selection: TextSelection.collapsed(offset: 7),
        ),
      );
      expect(res.text, '21/5/2027');
    });
  });

  group('Payment status mapping', () {
    test('maps explicit and legacy statuses accurately', () {
      expect(
        resolvePaymentStatus(rawPaymentStatus: 'paid'),
        AppPaymentStatus.paid,
      );
      expect(
        resolvePaymentStatus(rawPaymentStatus: 'captured'),
        AppPaymentStatus.paid,
      );
      expect(
        resolvePaymentStatus(rawPaymentStatus: 'failed'),
        AppPaymentStatus.failed,
      );
      expect(
        resolvePaymentStatus(rawPaymentStatus: 'refunded'),
        AppPaymentStatus.refunded,
      );
      expect(
        resolvePaymentStatus(
          rawPaymentStatus: 'pending',
          rawPaymentMethod: 'cod',
          rawBookingStatus: 'confirmed',
        ),
        AppPaymentStatus.cod,
      );
      // Legacy confirmed order without paymentStatus still resolves to Paid
      expect(
        resolvePaymentStatus(
          rawPaymentStatus: 'pending',
          rawBookingStatus: 'confirmed',
          paymentId: 'pay_12345',
        ),
        AppPaymentStatus.paid,
      );
      expect(
        resolvePaymentStatus(
          rawPaymentStatus: 'pending',
          rawBookingStatus: 'requested',
        ),
        AppPaymentStatus.pending,
      );
    });
  });

  group('Legacy booking ₹0 fallback', () {
    test('computes fallback subtotal and total when stored values are 0', () {
      final booking = RentalBooking.fromMap('ORD-1', {
        'productId': 'prod-1',
        'productTitle': 'Sony A7 IV',
        'pricePerDay': 1000,
        'days': 3,
        'quantity': 1,
        'subtotal': 0,
        'totalAmount': 0,
        'escrowAmount': 2000,
        'startDateIso': '2026-12-01',
        'endDateIso': '2026-12-04',
        'stage': 'confirmed',
      });
      expect(booking.subtotal, 3000);
      expect(booking.securityDeposit, 2000);
      expect(booking.totalPaid, 5000);
    });

    test('derives real unit rate for My Rentals when booking doc lacks pricePerDay',
        () {
      final dailyBooking = RentalBooking.fromMap('ORD-2', {
        'productId': 'prod-2',
        'productTitle': 'MacBook Pro M3',
        'planType': 'days',
        'durationUnits': 3,
        'days': 3,
        'quantity': 1,
        'subtotal': 4500,
        'escrowAmount': 5000,
        'totalAmount': 9500,
        'startDateIso': '2026-12-01',
        'endDateIso': '2026-12-04',
        'stage': 'confirmed',
      });
      expect(dailyBooking.product.priceForPlan(RentalPlanType.days), 1500);

      final weeklyBooking = RentalBooking.fromMap('ORD-3', {
        'productId': 'prod-3',
        'productTitle': 'PS5 Console',
        'planType': 'week',
        'durationUnits': 2,
        'days': 14,
        'quantity': 1,
        'subtotal': 6000,
        'escrowAmount': 3000,
        'totalAmount': 9000,
        'startDateIso': '2026-12-01',
        'endDateIso': '2026-12-15',
        'stage': 'confirmed',
      });
      expect(weeklyBooking.product.priceForPlan(RentalPlanType.week), 3000);
    });
  });
}
