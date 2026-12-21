import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/utils/app_validators.dart';
import 'package:rentiq/core/widgets/state_views.dart';
import 'package:rentiq/features/auth/data/auth_repository.dart';
import 'package:rentiq/features/auth/data/session_storage.dart';
import 'package:rentiq/features/auth/presentation/providers/auth_provider.dart';
import 'package:rentiq/features/catalog/domain/product.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<void> logout() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Validators: IFSC & 10-digit Phone', () {
    test('IFSC accepts valid 11-char codes and rejects invalid ones', () {
      expect(AppValidators.ifsc('SBIN0001234'), isNull);
      expect(AppValidators.ifsc('  sbin0001234 '), isNull);
      expect(AppValidators.ifsc('HDFC0ABCD12'), isNull);

      expect(AppValidators.ifsc(''), isNotNull);
      expect(AppValidators.ifsc('SBIN1001234'), isNotNull); // 5th char != 0
      expect(AppValidators.ifsc('SBIN000123'), isNotNull); // 10 chars
      expect(AppValidators.ifsc('SB1N0001234'), isNotNull); // digit in first 4
    });

    test('phone10 requires exactly 10 digits', () {
      expect(AppValidators.phone10('9876543210'), isNull);
      expect(AppValidators.phone10('987654321'), isNotNull); // 9 digits
      expect(AppValidators.phone10('98765432101'), isNotNull); // 11 digits
      expect(AppValidators.phone10(''), isNotNull);
    });

    test('email requires at least 2 letters after the last dot', () {
      expect(AppValidators.email('a@b.in'), isNull);
      expect(AppValidators.email('user.name+1@sub.domain.com'), isNull);
      expect(AppValidators.email('a@b.c'), isNotNull);
      expect(AppValidators.email('a@b.12'), isNotNull);
      expect(AppValidators.email('invalid'), isNotNull);
      expect(AppValidators.email(''), isNotNull);
    });
  });

  group('Empty vs Error State Views', () {
    testWidgets('EmptyStateView shows no Retry button; ErrorStateView shows Retry',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: EmptyStateView(
              icon: Icons.inbox_outlined,
              title: 'No listings yet',
              subtitle: 'Add a product to get started.',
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

  group('Carousel Navigation Resolution', () {
    test('Resolves product, category, sale, external, and safe none targets', () {
      final prodBanner = BannerItem.fromFirestore('b1', {
        'title': 'MacBook',
        'targetType': 'product',
        'targetId': 'PRD-1',
        'active': true,
      });
      expect(prodBanner.resolveNavigationTarget().type, BannerNavType.product);
      expect(prodBanner.resolveNavigationTarget().value, 'PRD-1');

      final catBanner = BannerItem.fromFirestore('b2', {
        'title': 'Cameras',
        'targetType': 'category',
        'targetCategoryName': 'Cameras',
        'active': true,
      });
      expect(catBanner.resolveNavigationTarget().type, BannerNavType.category);
      expect(catBanner.resolveNavigationTarget().value, 'Cameras');

      final saleBanner = BannerItem.fromFirestore('b3', {
        'title': 'Weekend Sale',
        'targetType': 'sale',
        'targetId': 'SALE-1',
        'active': true,
      });
      expect(saleBanner.resolveNavigationTarget().type, BannerNavType.sale);

      final extBanner = BannerItem.fromFirestore('b4', {
        'title': 'Blog',
        'targetType': 'external',
        'targetUrl': 'https://rentiq.example.com/offer',
        'active': true,
      });
      expect(extBanner.resolveNavigationTarget().type, BannerNavType.external);

      final inactiveBanner = BannerItem.fromFirestore('b5', {
        'title': 'Inactive',
        'targetType': 'product',
        'targetId': 'PRD-1',
        'active': false,
      });
      expect(inactiveBanner.resolveNavigationTarget().type, BannerNavType.none);

      final emptyBanner = BannerItem.fromFirestore('b6', {
        'title': 'Missing Target',
        'active': true,
      });
      expect(emptyBanner.resolveNavigationTarget().type, BannerNavType.none);
    });
  });

  group('Cache Clearing on Logout', () {
    test('logout clears session storage and invokes provider invalidation',
        () async {
      SharedPreferences.setMockInitialValues({
        SessionStorage.keyIsLoggedIn: true,
        SessionStorage.keyAuthToken: 'tok_user_a',
        SessionStorage.keyUserId: 'user_a',
        SessionStorage.keyUserRole: 'provider',
        'settings_notif_return_reminders': false,
      });

      var invalidated = false;
      AuthNotifier.onInvalidateUserScopedProviders = (_) {
        invalidated = true;
      };
      addTearDown(() {
        AuthNotifier.onInvalidateUserScopedProviders = null;
      });

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        ],
      );
      addTearDown(container.dispose);

      // Initialize notifier
      container.read(authProvider);
      await container.read(authProvider.notifier).logout();

      final auth = container.read(authProvider);
      expect(auth.isAuthenticated, isFalse);
      expect(auth.currentUser.id, isEmpty);
      expect(invalidated, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SessionStorage.keyUserId), isNull);
      expect(prefs.getString(SessionStorage.keyAuthToken), isNull);
      expect(prefs.getBool('settings_notif_return_reminders'), isNull);
    });
  });
}
