import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rentiq/core/config/app_backend_config.dart';
import 'package:rentiq/core/services/api_client.dart';
import 'package:rentiq/core/services/runtime_config_provider.dart';
import 'package:rentiq/features/account/domain/account_models.dart';
import 'package:rentiq/features/account/presentation/providers/account_provider.dart';
import 'package:rentiq/features/auth/domain/auth_state.dart';
import 'package:rentiq/features/booking/domain/booking.dart';
import 'package:rentiq/features/booking/presentation/providers/booking_provider.dart';
import 'package:rentiq/features/catalog/domain/category.dart';
import 'package:rentiq/features/catalog/domain/product.dart';
import 'package:rentiq/features/chat/domain/chat_models.dart';
import 'package:rentiq/features/earnings/domain/withdrawal_models.dart';
import 'package:rentiq/features/listings/models/provider_listing.dart';
import 'package:rentiq/features/profile/models/provider_profile.dart';

import 'test_fakes.dart';

void main() {
  test('Model serialization parses Firestore documents safely across all domains', () {
    final cat = CategoryItem.fromFirestore('cat_1', {
      'name': 'Cameras',
      'imageUrl': 'https://example.com/cam.jpg',
      'sortOrder': 2,
    });
    expect(cat.id, 'cat_1');
    expect(cat.name, 'Cameras');
    expect(cat.imageAsset, 'https://example.com/cam.jpg');

    final prod = Product.fromFirestore('p_1', {
      'title': 'Sony A7 IV',
      'categoryName': 'Cameras',
      'pricePerDay': 799,
      'depositAmount': 8000,
      'bookedDates': ['2026-12-20'],
      'blockedDates': ['2026-12-25'],
      'images': ['https://example.com/a7.jpg'],
    });
    expect(prod.dailyPrice, 799);
    expect(prod.isDateUnavailable(DateTime(2026, 12, 20)), isTrue);
    expect(prod.isDateUnavailable(DateTime(2026, 12, 25)), isTrue);
    expect(prod.isDateUnavailable(DateTime(2026, 12, 21)), isFalse);

    final booking = RentalBooking.fromMap('RLX-1001', {
      'orderCode': '#RLX-1001',
      'productId': 'p_1',
      'productTitle': 'Sony A7 IV',
      'startDateIso': '2026-12-12',
      'endDateIso': '2026-12-14',
      'days': 3,
      'subtotal': 2397,
      'escrowAmount': 8000,
      'totalAmount': 10397,
      'stage': 'confirmed',
    });
    expect(booking.id, 'RLX-1001');
    expect(booking.status, BookingStatus.confirmed);
    expect(booking.totalPaid, 10397);

    final inv = RentalInvoice.fromMap({
      'invoiceNumber': 'INV-2026-0042',
      'bookingId': 'RLX-1001',
      'orderCode': '#RLX-1001',
      'productTitle': 'Sony A7 IV',
      'totalPaid': 10397,
      'renterSnapshot': {'name': 'Aarav', 'address': 'Ahmedabad'},
      'providerSnapshot': {'businessName': 'LensHub', 'gstin': '24ABCDE1234F1Z5'},
    });
    expect(inv.invoiceNumber, 'INV-2026-0042');
    expect(inv.providerName, 'LensHub');

    final user = AppUser.fromMap({
      'id': 'u1',
      'name': 'Kush',
      'email': 'kush@rentiq.in',
      'role': 'provider',
      'kycStatus': 'verified',
    });
    expect(user.role, UserRole.provider);
    expect(user.verified, isTrue);

    final notif = AppNotification.fromFirestore('n1', {
      'title': 'Booking Confirmed',
      'body': 'Ready for pickup',
      'category': 'booking',
      'read': false,
    });
    expect(notif.subtitle, 'Ready for pickup');
    expect(notif.isRead, isFalse);

    final chat = SupportConversation.fromFirestore(
      'c1',
      {
        'userId': 'u1',
        'userName': 'Renter',
        'providerId': 'p1',
        'providerName': 'Studio',
        'unreadCounts': {'u1': 2, 'p1': 0},
      },
      currentUid: 'u1',
    );
    expect(chat.unreadCount, 2);
    expect(chat.displayNameFor('u1'), 'Studio');
    expect(chat.displayNameFor('p1'), 'Renter');

    final wd = WithdrawalRecord.fromMap({
      'id': 'w1',
      'transactionId': 'WDL-2026-1001',
      'amount': 2500,
      'destination': 'HDFC ••4821',
      'status': 'completed',
    });
    expect(wd.status, WithdrawalStatus.completed);

    final listing = ProviderListing.fromFirestore('lst_1', {
      'title': 'PS5',
      'status': 'pending_review',
      'available': false,
      'pricePerDay': 499,
    });
    expect(listing.status, ListingStatus.pendingReview);
  });

  test('BookingDraft calculates daily, weekly, monthly pricing cleanly (min 1 day)', () {
    final prod = FakeCatalogRepository.buildSampleProducts().first;
    final daily = BookingDraft(
      product: prod,
      planType: RentalPlanType.days,
      startDate: DateTime(2026, 3, 28),
      endDate: DateTime(2026, 3, 31),
      quantity: 2,
    );
    expect(daily.totalDays, 3);
    expect(daily.subtotal, 2994);
    expect(daily.securityDeposit, 10000);
    expect(daily.totalPayable, 12994);

    final oneDay = BookingDraft(
      product: prod,
      planType: RentalPlanType.days,
      startDate: DateTime(2026, 3, 28),
      endDate: DateTime(2026, 3, 29),
      quantity: 1,
    );
    expect(oneDay.hasDates, isTrue);
    expect(oneDay.totalDays, 1);
    expect(oneDay.subtotal, 499);

    final sameDay = BookingDraft(
      product: prod,
      planType: RentalPlanType.days,
      startDate: DateTime(2026, 3, 28),
      endDate: DateTime(2026, 3, 28),
      quantity: 1,
    );
    expect(sameDay.hasDates, isFalse);
    expect(sameDay.totalDays, 0);

    final weekly = daily.copyWith(
      planType: RentalPlanType.week,
      startDate: DateTime(2026, 4, 1),
      endDate: DateTime(2026, 4, 11),
      quantity: 1,
    );
    expect(weekly.totalDays, 10);
    // Optimal pricing: 1 week (2990) + 3 days (3 * 499 = 1497) = 4487
    expect(weekly.subtotal, 4487);

    final monthly = daily.copyWith(
      planType: RentalPlanType.month,
      startDate: DateTime(2026, 5, 1),
      endDate: DateTime(2026, 5, 31),
      quantity: 1,
    );
    expect(monthly.totalDays, 30);
    expect(monthly.subtotal, 10990);
  });

  test('Availability & min 1-day rental rules enforce end >= start + 1 and auto-adjust', () {
    final container = ProviderContainer(
      overrides: buildTestOverrides(),
    );
    addTearDown(container.dispose);

    final prod = FakeCatalogRepository.buildSampleProducts().first;
    final notifier = container.read(bookingDraftProvider.notifier);
    notifier.initForProduct(prod);

    final today = notifier.todayDate;
    final d4 = today.add(const Duration(days: 4));
    final d5 = today.add(const Duration(days: 5));
    final d6 = today.add(const Duration(days: 6));
    final d7 = today.add(const Duration(days: 7));
    final booked = today.add(const Duration(days: 8));
    final pastBooked = today.add(const Duration(days: 9));

    notifier.clearDates();
    expect(notifier.selectDate(d5), isNull);
    expect(container.read(bookingDraftProvider).hasDates, isFalse);
    expect(container.read(bookingDraftProvider).totalDays, 0);
    expect(
      notifier.selectDate(d5),
      contains('at least 1 day after start date'),
    );
    expect(
      notifier.selectDate(d4),
      'End date cannot be before start date.',
    );
    expect(notifier.selectDate(d6), isNull);
    expect(container.read(bookingDraftProvider).totalDays, 1);
    expect(notifier.selectDate(d7), isNull);
    expect(container.read(bookingDraftProvider).totalDays, 2);

    // Moving start later auto-adjusts end to start + 1 day (occupies d7, returns on d8)
    expect(
      notifier.setTypedDates(
        start: d7,
        end: d6,
        autoAdjustEndOnStartMove: true,
      ),
      isNull,
    );
    expect(container.read(bookingDraftProvider).startDate, d7);
    expect(container.read(bookingDraftProvider).endDate, booked);

    expect(notifier.selectDate(booked), 'Selected date is unavailable.');
    expect(
      notifier.setTypedDates(start: d7, end: d5),
      'End date cannot be before start date.',
    );
    expect(
      notifier.setTypedDates(start: d5, end: d5),
      contains('at least 1 day after start date'),
    );
    expect(
      notifier.setTypedDates(start: d5, end: pastBooked),
      contains('unavailable'),
    );
  });

  test('Withdrawal validation rejects zero, below-min, and over-balance amounts', () {
    expect(validateWithdrawalAmount('', 48250), isNotNull);
    expect(validateWithdrawalAmount('0', 48250), isNotNull);
    expect(validateWithdrawalAmount('400', 48250), contains('Minimum'));
    expect(
      validateWithdrawalAmount('900', 48250, minAmount: 1000),
      contains('Minimum'),
    );
    expect(validateWithdrawalAmount('50000', 48250), contains('exceed'));
    expect(validateWithdrawalAmount('500', 48250), isNull);
  });

  test('KycNotifier stores only last 4 digits of Aadhaar never full 12 digits', () {
    final container = ProviderContainer(
      overrides: buildTestOverrides(),
    );
    addTearDown(container.dispose);

    container.read(kycProvider.notifier).setAadhaarLast4Preview('123456789012');
    final kyc = container.read(kycProvider);
    expect(kyc.aadhaarLast4, '9012');
    expect(kyc.maskedAadhaar, 'XXXX XXXX 9012');
  });

  test('ApiClient classifies OTP, rate-limit, and server mail errors cleanly without catch-all retries', () async {
    expect(AppBackendConfig.apiBaseUrl, endsWith('/api/v1'));
    expect(AppBackendConfig.healthUrl, endsWith('/health'));
    expect(AppBackendConfig.apiTimeout, const Duration(seconds: 60));

    var mailerAttempts = 0;
    final mailerClient = ApiClient(
      httpClient: MockClient((_) async {
        mailerAttempts++;
        return http.Response(
          jsonEncode({'detail': 'No mail provider configured on server'}),
          502,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await expectLater(
      () => mailerClient.post('/auth/send-otp', authenticated: false),
      throwsA(
        isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.serverError),
      ),
    );
    expect(mailerAttempts, 1);

    final otpClient = ApiClient(
      httpClient: MockClient((_) async {
        return http.Response(
          jsonEncode({'detail': 'Invalid OTP code. Please try again.'}),
          400,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await expectLater(
      () => otpClient.post('/auth/verify-otp', authenticated: false),
      throwsA(
        isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.invalidOtp),
      ),
    );

    final rateClient = ApiClient(
      httpClient: MockClient((_) async {
        return http.Response(
          jsonEncode({'detail': 'Please wait before requesting another OTP.'}),
          429,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await expectLater(
      () => rateClient.post('/auth/send-otp', authenticated: false),
      throwsA(
        isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.rateLimited),
      ),
    );

    expect(RuntimeAppConfig.isVersionNewer('1.0.1', '1.0.0'), isTrue);
    expect(RuntimeAppConfig.isVersionNewer('1.0.0', '1.0.0'), isFalse);
    expect(RuntimeAppConfig.isVersionNewer('1.0.0', '1.0.2'), isFalse);
    final cfg = RuntimeAppConfig.fromMap({
      'latest_version': '1.1.0',
      'apk_url': 'https://rentiq-download-8220f.web.app',
    });
    expect(cfg.latestVersion, '1.1.0');
    expect(cfg.apkUrl, 'https://rentiq-download-8220f.web.app');
  });

  test('Google Auth role/status decision rules and profile parsing handle all cases', () {
    expect(AppBackendConfig.effectiveGoogleServerClientId, isNotEmpty);

    // 1. Brand-new user & provider documents are permitted
    expect(
      evaluateAccountAccessDecision(
        userDoc: null,
        providerDoc: null,
        selectedRole: UserRole.user,
      ),
      isNull,
    );
    expect(
      evaluateAccountAccessDecision(
        userDoc: {'role': 'provider', 'status': 'active'},
        providerDoc: {'status': 'active', 'kycStatus': 'not_uploaded'},
        selectedRole: UserRole.provider,
      ),
      isNull,
    );

    // 2. Role mismatch prevents mixing User and Provider accounts
    expect(
      evaluateAccountAccessDecision(
        userDoc: {'role': 'provider', 'status': 'active'},
        providerDoc: null,
        selectedRole: UserRole.user,
      ),
      'This account is registered as a Provider. Select Provider to continue.',
    );
    expect(
      evaluateAccountAccessDecision(
        userDoc: {'role': 'user', 'status': 'active'},
        providerDoc: null,
        selectedRole: UserRole.provider,
      ),
      'This account is registered as a User. Select User to continue.',
    );

    // 3. Suspended & banned accounts return explicit reason messages
    expect(
      evaluateAccountAccessDecision(
        userDoc: {
          'role': 'user',
          'status': 'suspended',
          'suspendedReason': 'Overdue rental return',
        },
        providerDoc: null,
        selectedRole: UserRole.user,
      ),
      'Your account is suspended: Overdue rental return',
    );
    expect(
      evaluateAccountAccessDecision(
        userDoc: {'role': 'provider', 'status': 'active'},
        providerDoc: {'status': 'banned'},
        selectedRole: UserRole.provider,
      ),
      'Your account has been banned. Please contact support.',
    );

    // 4. Google User photoUrl fallback & Provider onboarding check
    final googleUser = AppUser.fromMap({
      'uid': 'ggl_u1',
      'name': 'Riya Patel',
      'email': 'riya@gmail.com',
      'role': 'user',
      'photoUrl': 'https://lh3.googleusercontent.com/avatar.jpg',
    });
    expect(googleUser.id, 'ggl_u1');
    expect(googleUser.avatarPath, 'https://lh3.googleusercontent.com/avatar.jpg');
    expect(googleUser.needsProfileSetup, isFalse);

    final newGoogleProvider = AppUser.fromMap(
      {
        'uid': 'ggl_p1',
        'name': 'Riya Studio',
        'email': 'studio@gmail.com',
        'role': 'provider',
        'kycStatus': 'not_uploaded',
      },
      providerData: {'businessName': '', 'kycStatus': 'not_uploaded'},
    );
    expect(newGoogleProvider.needsProfileSetup, isTrue);

    final provProfile = ProviderProfile.fromMap('ggl_p1', {
      'ownerName': 'Riya Studio',
      'kycStatus': 'not_uploaded',
    });
    expect(provProfile.kycBadge, 'KYC Not Uploaded');
  });
}
