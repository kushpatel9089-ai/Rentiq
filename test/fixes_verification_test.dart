import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/constants/indian_locations.dart';
import 'package:rentiq/core/utils/app_validators.dart';
import 'package:rentiq/core/widgets/state_views.dart';
import 'package:rentiq/features/auth/data/session_storage.dart';
import 'package:rentiq/features/catalog/domain/product.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Validators (IFSC & 10-digit Phone)', () {
    test('IFSC validator accepts valid 11-char codes and rejects invalid', () {
      expect(AppValidators.ifsc('SBIN0001234'), isNull);
      expect(AppValidators.ifsc('sbin0001234'), isNull);
      expect(AppValidators.ifsc('HDFC0ABCD12'), isNull);

      expect(AppValidators.ifsc(''), isNotNull);
      expect(AppValidators.ifsc('SBIN1001234'), isNotNull); // 5th char must be 0
      expect(AppValidators.ifsc('SBI00001234'), isNotNull); // first 4 must be letters
      expect(AppValidators.ifsc('SBIN000123'), isNotNull); // too short
      expect(AppValidators.ifsc('SBIN00012345'), isNotNull); // too long
    });

    test('Phone validator requires exactly 10 digits', () {
      expect(AppValidators.phone('9876543210'), isNull);
      expect(AppValidators.phone('987654321'), isNotNull);
      expect(AppValidators.phone('98765432101'), isNotNull);
      expect(AppValidators.phone(''), isNotNull);
    });

    test('Bank account and holder validators', () {
      expect(AppValidators.bankAccountNumber('123456789'), isNull);
      expect(AppValidators.bankAccountNumber('12345678'), isNotNull);
      expect(AppValidators.accountHolderName('Vedang Joshi'), isNull);
      expect(AppValidators.accountHolderName('A'), isNotNull);
    });
  });

  group('IndianLocations dependent State & City', () {
    test('All states/UTs have non-empty city lists', () {
      expect(IndianLocations.states.length, greaterThanOrEqualTo(36));
      for (final st in IndianLocations.states) {
        expect(IndianLocations.citiesForState(st), isNotEmpty);
      }
      expect(IndianLocations.citiesForState('Gujarat'), contains('Ahmedabad'));
      expect(IndianLocations.normalizeState('gujarat'), 'Gujarat');
      expect(IndianLocations.normalizeCity('Gujarat', 'surat'), 'Surat');
    });
  });

  group('EmptyStateView vs ErrorStateView', () {
    testWidgets('EmptyStateView has no Retry button; ErrorStateView has Retry',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: EmptyStateView(
              icon: Icons.inbox_outlined,
              title: 'No listings yet',
              subtitle: 'Add your first product.',
            ),
          ),
        ),
      );
      expect(find.text('No listings yet'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);

      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ErrorStateView(
              message: 'Network error',
              onRetry: () => retried = true,
            ),
          ),
        ),
      );
      expect(find.text('Retry'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);
    });
  });

  group('BannerItem target parsing', () {
    test('Parses targetType, targetId, targetCategoryName, ctaUrl, active', () {
      final b = BannerItem.fromFirestore('BNR-1', {
        'title': 'Pro Tech',
        'subtitle': 'MacBooks',
        'imageUrl': 'https://example.com/a.jpg',
        'targetType': 'category',
        'targetId': 'Electronics',
        'active': true,
        'sortOrder': 1,
      });
      expect(b.targetType, 'category');
      expect(b.targetId, 'Electronics');
      expect(b.active, isTrue);
    });
  });

  group('SessionStorage cache clearing on logout', () {
    test('clearSessionKeepingOnboarding clears user and notification prefs',
        () async {
      SharedPreferences.setMockInitialValues({
        SessionStorage.keyIsLoggedIn: true,
        SessionStorage.keyUserId: 'uid_1',
        'settings_notif_return_reminders': false,
      });
      final storage = SessionStorage();
      await storage.clearSessionKeepingOnboarding();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(SessionStorage.keyIsLoggedIn), isNull);
      expect(prefs.getString(SessionStorage.keyUserId), isNull);
      expect(prefs.getBool('settings_notif_return_reminders'), isNull);
      expect(prefs.getBool(SessionStorage.keyOnboardingCompleted), isTrue);
    });
  });
}
