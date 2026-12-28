import 'package:flutter_test/flutter_test.dart';
import 'package:rentiq/core/constants/indian_locations.dart';
import 'package:rentiq/core/utils/app_validators.dart';
import 'package:rentiq/features/catalog/domain/product.dart';
import 'package:rentiq/features/listings/models/provider_listing.dart';
import 'package:rentiq/features/profile/models/provider_profile.dart';

void main() {
  group('AppValidators.phone / phone10', () {
    test('accepts exactly 10 digits', () {
      expect(AppValidators.phone('9876543210'), isNull);
      expect(AppValidators.phone10('9876543210'), isNull);
    });

    test('rejects fewer or more than 10 digits', () {
      expect(AppValidators.phone(''), isNotNull);
      expect(AppValidators.phone('987654321'), isNotNull);
      expect(AppValidators.phone('98765432101'), isNotNull);
      expect(AppValidators.phone('+919876543210'), isNotNull);
      expect(AppValidators.phone10('98765abcde'), isNotNull);
    });

    test('normalizePhone10 strips Indian prefixes for controller init', () {
      expect(AppValidators.normalizePhone10('+91 98765-43210'), '9876543210');
      expect(AppValidators.normalizePhone10('919876543210'), '9876543210');
      expect(AppValidators.normalizePhone10('09876543210'), '9876543210');
      expect(AppValidators.normalizePhone10('9876543210'), '9876543210');
    });
  });

  group('AppValidators.price6', () {
    test('accepts numeric values up to 6 digits within bounds', () {
      expect(AppValidators.price6('1', min: 1), isNull);
      expect(AppValidators.price6('999999', min: 1), isNull);
      expect(AppValidators.price6('0', min: 0), isNull);
    });

    test('rejects 7 digits, non-numeric, and out-of-range values', () {
      expect(AppValidators.price6(''), isNotNull);
      expect(AppValidators.price6('0', min: 1), isNotNull);
      expect(AppValidators.price6('1000000', min: 0), isNotNull);
      expect(AppValidators.price6('12a3', min: 0), isNotNull);
      expect(AppValidators.price6('12 34', min: 0), isNotNull);
    });
  });

  group('AppValidators.ifsc', () {
    test('accepts valid 11-char RBI IFSC codes regardless of case/trim', () {
      expect(AppValidators.ifsc('HDFC0001234'), isNull);
      expect(AppValidators.ifsc(' sbin0000123 '), isNull);
      expect(AppValidators.ifsc('ICIC0A1B2C3'), isNull);
    });

    test('rejects invalid IFSC codes including letter O in 5th position', () {
      expect(AppValidators.ifsc(''), isNotNull);
      expect(AppValidators.ifsc('HDFCO01234'), isNotNull);
      expect(AppValidators.ifsc('HDFCO001234'), isNotNull);
      expect(AppValidators.ifsc('HDFC000123'), isNotNull);
      expect(AppValidators.ifsc('HDFC00012345'), isNotNull);
      expect(AppValidators.ifsc('12340001234'), isNotNull);
    });
  });

  group('AppValidators.rentalDateRange', () {
    test('requires end date strictly after start date (min 1 day)', () {
      final start = DateTime(2026, 5, 10, 14, 0);
      expect(
        AppValidators.rentalDateRange(start, DateTime(2026, 5, 10, 23, 59)),
        isNotNull,
      );
      expect(
        AppValidators.rentalDateRange(start, DateTime(2026, 5, 9)),
        isNotNull,
      );
      expect(
        AppValidators.rentalDateRange(start, DateTime(2026, 5, 11, 0, 1)),
        isNull,
      );
    });
  });

  group('IndianLocations', () {
    test('contains all 28 states and 8 UTs with non-empty city lists', () {
      expect(IndianLocations.states.length, 36);
      for (final state in IndianLocations.states) {
        expect(
          IndianLocations.citiesForState(state),
          isNotEmpty,
          reason: '$state should have at least one city',
        );
      }
      expect(IndianLocations.normalizeState('gujarat'), 'Gujarat');
      expect(IndianLocations.normalizeCity('Gujarat', 'ahmedabad'), 'Ahmedabad');
    });
  });

  group('QA Round 3 unique model fixes', () {
    test('BannerItem parses targetCategoryName and normalizes blanks', () {
      final b = BannerItem.fromFirestore('b1', {
        'title': 'Cameras',
        'productId': '  ',
        'categoryId': '',
        'targetCategoryName': 'DSLR Cameras',
      });
      expect(b.productId, isNull);
      expect(b.categoryId, isNull);
      expect(b.targetCategoryName, 'DSLR Cameras');
    });

    test('ProviderListing maps taken_down to rejected', () {
      final l = ProviderListing.fromFirestore('p1', {
        'title': 'Lens',
        'status': 'taken_down',
        'available': true,
      });
      expect(l.status, ListingStatus.rejected);
    });

    test('ProviderProfile defaults rating to 0.0 when missing', () {
      final p = ProviderProfile.fromMap('prv_1', {'businessName': 'Test'});
      expect(p.rating, 0.0);
      expect(p.reviewCount, 0);
    });
  });
}
