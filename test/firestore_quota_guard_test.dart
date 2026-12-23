import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentiq/core/services/firestore_quota_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FirestoreQuotaGuard.resetForTesting();
  });

  test('isQuotaError detects FirebaseException resource-exhausted and 429 text', () {
    expect(
      FirestoreQuotaGuard.isQuotaError(
        FirebaseException(plugin: 'cloud_firestore', code: 'resource-exhausted'),
      ),
      isTrue,
    );
    expect(
      FirestoreQuotaGuard.isQuotaError(
        Exception('Firestore daily free-tier quota exceeded (429)'),
      ),
      isTrue,
    );
    expect(
      FirestoreQuotaGuard.isQuotaError(const FirestoreQuotaException()),
      isTrue,
    );
    expect(
      FirestoreQuotaGuard.isQuotaError(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      ),
      isFalse,
    );
  });

  test('circuit breaker backs off exponentially and resets on success', () {
    expect(FirestoreQuotaGuard.isQuotaBlocked, isFalse);
    FirestoreQuotaGuard.recordQuotaError();
    expect(FirestoreQuotaGuard.isQuotaBlocked, isTrue);
    final firstWait = FirestoreQuotaGuard.retryAfterSeconds;
    expect(firstWait, greaterThan(100));
    expect(firstWait, lessThanOrEqualTo(120));

    FirestoreQuotaGuard.recordQuotaError();
    final secondWait = FirestoreQuotaGuard.retryAfterSeconds;
    expect(secondWait, greaterThan(firstWait));
    expect(secondWait, lessThanOrEqualTo(300));

    FirestoreQuotaGuard.recordSuccess();
    expect(FirestoreQuotaGuard.isQuotaBlocked, isFalse);
    expect(FirestoreQuotaGuard.retryAfterSeconds, 0);
  });

  test('invalidatePrefix removes matching keys without touching unrelated entries', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('rentiq_fs_ts_products_150', DateTime.now().millisecondsSinceEpoch);
    await prefs.setInt('rentiq_fs_ts_reviews_provider_u1', DateTime.now().millisecondsSinceEpoch);

    await FirestoreQuotaGuard.invalidatePrefix('reviews_provider_');
    expect(prefs.getInt('rentiq_fs_ts_reviews_provider_u1'), isNull);
    expect(prefs.getInt('rentiq_fs_ts_products_150'), isNotNull);
  });
}
