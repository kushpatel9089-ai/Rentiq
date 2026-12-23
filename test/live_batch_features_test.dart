import 'package:flutter_test/flutter_test.dart';
import 'package:rentiq/core/utils/rental_pricing.dart';
import 'package:rentiq/features/booking/domain/booking.dart';
import 'package:rentiq/features/catalog/domain/product.dart';
import 'package:rentiq/features/profile/models/provider_profile.dart';

void main() {
  group('Banner target resolver (Section 1)', () {
    test('resolves valid product target', () {
      const banner = BannerItem(
        id: 'b1',
        title: 'MacBook Deal',
        subtitle: '',
        pricePerDayLabel: '',
        imageUrl: '',
        targetType: 'product',
        targetId: 'macbook-pro-m3',
        active: true,
      );
      final target = banner.resolveNavigationTarget();
      expect(target.type, BannerNavType.product);
      expect(target.value, 'macbook-pro-m3');
    });

    test('returns none when product id is null or empty', () {
      const banner = BannerItem(
        id: 'b2',
        title: 'Broken Banner',
        subtitle: '',
        pricePerDayLabel: '',
        imageUrl: '',
        targetType: 'product',
        targetId: null,
        productId: null,
        active: true,
      );
      expect(banner.resolveNavigationTarget().type, BannerNavType.none);
    });

    test('returns none when banner is inactive even with productId', () {
      const banner = BannerItem(
        id: 'b3',
        title: 'Old Banner',
        subtitle: '',
        pricePerDayLabel: '',
        imageUrl: '',
        targetType: 'product',
        productId: 'deleted-item',
        active: false,
      );
      expect(banner.resolveNavigationTarget().type, BannerNavType.none);
    });
  });

  group('Date-unit conversion & extension/shortening (Section 12)', () {
    test('maps 6, 7, 8, 13, 29, 30, 31 days to expected pricing units', () {
      expect(autoPricingUnitForDays(6), PricingUnit.day);
      expect(autoPricingUnitForDays(7), PricingUnit.week);
      expect(autoPricingUnitForDays(8), PricingUnit.week);
      expect(autoPricingUnitForDays(13), PricingUnit.week);
      expect(autoPricingUnitForDays(29), PricingUnit.week);
      expect(autoPricingUnitForDays(30), PricingUnit.month);
      expect(autoPricingUnitForDays(31), PricingUnit.month);
    });

    test('recomputes dynamically when extending and shortening range', () {
      final d7 = calculateOptimalRentalPricing(
        days: 7,
        pricePerDay: 500,
        pricePerWeek: 3000,
        pricePerMonth: 10000,
      );
      final d10 = calculateOptimalRentalPricing(
        days: 10,
        pricePerDay: 500,
        pricePerWeek: 3000,
        pricePerMonth: 10000,
      );
      final d35 = calculateOptimalRentalPricing(
        days: 35,
        pricePerDay: 500,
        pricePerWeek: 3000,
        pricePerMonth: 10000,
      );
      final d5 = calculateOptimalRentalPricing(
        days: 5,
        pricePerDay: 500,
        pricePerWeek: 3000,
        pricePerMonth: 10000,
      );

      expect(d7.selectedUnit, PricingUnit.week);
      expect(d10.selectedUnit, PricingUnit.week);
      expect(d10.weeksCount, 1);
      expect(d10.daysCount, 3);
      expect(d10.summaryLabel, '1 week + 3 days');
      expect(d35.selectedUnit, PricingUnit.month);
      expect(d35.monthsCount, 1);
      expect(d5.selectedUnit, PricingUnit.day);
    });
  });

  group('Booking cancellation rule (Section 14)', () {
    RentalBooking makeBooking(BookingStatus status) {
      return RentalBooking(
        id: 'RLX-1',
        product: const Product(
          id: 'p1',
          name: 'Camera',
          shortName: 'Camera',
          category: 'Cameras',
          description: '',
          dailyPrice: 500,
          weeklyPrice: 3000,
          monthlyPrice: 10000,
          securityDeposit: 2000,
          rating: 4.8,
          reviewCountLabel: '1 review',
          inStock: true,
          imageAsset: '',
          images: [],
          ownerName: 'Provider',
          ownerLocation: 'Surat',
          specifications: {},
          tags: [],
          reviews: [],
        ),
        planType: RentalPlanType.days,
        durationUnits: 2,
        quantity: 1,
        startDate: DateTime(2027, 1, 10),
        endDate: DateTime(2027, 1, 12),
        subtotal: 1000,
        securityDeposit: 2000,
        totalPaid: 3000,
        status: status,
        address: const DeliveryAddress.empty(),
        paymentMethod: PaymentMethodType.upi,
        deliveryPartnerName: 'Partner',
        deliveryPartnerRating: 4.9,
        trackingSteps: const [],
      );
    }

    test('allows cancel through outForDelivery and blocks after delivery', () {
      expect(makeBooking(BookingStatus.requested).canCancel, isTrue);
      expect(makeBooking(BookingStatus.confirmed).canCancel, isTrue);
      expect(makeBooking(BookingStatus.qualityChecked).canCancel, isTrue);
      expect(makeBooking(BookingStatus.outForDelivery).canCancel, isTrue);
      expect(makeBooking(BookingStatus.delivered).canCancel, isFalse);
      expect(makeBooking(BookingStatus.returned).canCancel, isFalse);
      expect(makeBooking(BookingStatus.cancelled).canCancel, isFalse);
    });
  });

  group('Provider bank account masking (Section 15)', () {
    test('masks full account numbers and last-4 suffixes safely', () {
      expect(ProviderProfile.maskAccountNumber('123456789012'), 'XXXXXXXX9012');
      expect(ProviderProfile.maskAccountNumber('9012'), 'XXXXXX9012');
      expect(ProviderProfile.maskAccountNumber(''), '');
    });

    test('fromMap prefers server accountNumberMasked and detects linked state', () {
      final profile = ProviderProfile.fromMap('prv_1', {
        'businessName': 'Lens Hub',
        'ownerName': 'Aarav',
        'bankAccount': {
          'bankName': 'HDFC Bank',
          'holderName': 'Aarav Patel',
          'accountLast4': '4321',
          'accountNumberMasked': 'XXXXXXXX4321',
          'ifscCode': 'HDFC0001234',
        },
      });
      expect(profile.hasBankAccount, isTrue);
      expect(profile.accountNumberMasked, 'XXXXXXXX4321');
      expect(profile.bankSummary, 'HDFC Bank • XXXXXXXX4321');
    });
  });
}
