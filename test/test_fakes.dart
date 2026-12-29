import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:rentiq/core/constants/app_assets.dart';
import 'package:rentiq/features/account/data/account_repository.dart';
import 'package:rentiq/features/account/domain/account_models.dart';
import 'package:rentiq/features/account/presentation/providers/account_provider.dart';
import 'package:rentiq/features/auth/data/auth_repository.dart';
import 'package:rentiq/features/auth/domain/auth_state.dart';
import 'package:rentiq/features/auth/presentation/providers/auth_provider.dart';
import 'package:rentiq/features/booking/data/booking_repository.dart';
import 'package:rentiq/features/booking/data/payment_repository.dart';
import 'package:rentiq/features/booking/domain/booking.dart';
import 'package:rentiq/features/booking/presentation/providers/booking_provider.dart';
import 'package:rentiq/features/catalog/data/catalog_repository.dart';
import 'package:rentiq/features/catalog/data/category_repository.dart';
import 'package:rentiq/features/catalog/domain/category.dart';
import 'package:rentiq/features/catalog/domain/product.dart';
import 'package:rentiq/features/catalog/presentation/providers/catalog_provider.dart';
import 'package:rentiq/features/chat/data/chat_repository.dart';
import 'package:rentiq/features/chat/domain/chat_models.dart';
import 'package:rentiq/features/chat/presentation/providers/chat_provider.dart';
import 'package:rentiq/features/earnings/data/wallet_repository.dart';
import 'package:rentiq/features/earnings/domain/withdrawal_models.dart';
import 'package:rentiq/features/earnings/providers/earnings_provider.dart';
import 'package:rentiq/features/listings/data/listings_repository.dart';
import 'package:rentiq/features/listings/models/provider_listing.dart';
import 'package:rentiq/features/listings/providers/listings_provider.dart';
import 'package:rentiq/features/notifications/data/provider_notification_repository.dart';
import 'package:rentiq/features/notifications/domain/provider_notification.dart';
import 'package:rentiq/features/notifications/providers/provider_notifications_provider.dart';

/// Test-only fake AuthRepository simulating Render OTP & Google Sign-In.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.onGoogleSignIn});

  final Future<AppUser> Function(UserRole role)? onGoogleSignIn;
  String lastIssuedOtp = '12345';
  String? lastEmail;
  bool shouldRejectOtp = false;
  int googleSignInCallCount = 0;
  final List<Object> linkedCredentials = [];

  @override
  Future<void> sendOtp({required String email, required UserRole role}) async {
    lastEmail = email.trim().toLowerCase();
  }

  @override
  Future<AppUser> verifyOtp({
    required String email,
    required String otp,
    required UserRole role,
    PendingRegistrationData? registration,
  }) async {
    if (shouldRejectOtp || otp.trim() != lastIssuedOtp) {
      throw const AuthOtpException(
        'Incorrect OTP code. Please check your email and try again.',
      );
    }
    return AppUser(
      id: role == UserRole.provider ? 'prv_test_1' : 'usr_test_1',
      name: registration?.fullName ??
          (role == UserRole.provider ? 'Apex Rental Studio' : 'Test Renter'),
      email: email.trim().toLowerCase(),
      phone: registration?.phone ?? '+91 98765 43210',
      role: role,
      verified: true,
      kycStatus: 'verified',
      companyName: registration?.companyName ?? 'Apex Rental Studio',
      rentalCategory: registration?.rentalCategory ?? 'Electronics',
      gstin: registration?.gstin,
    );
  }

  @override
  Future<AppUser> signInWithGoogle(UserRole role) async {
    googleSignInCallCount++;
    if (onGoogleSignIn != null) {
      return onGoogleSignIn!(role);
    }
    return AppUser(
      id: role == UserRole.provider ? 'prv_google_1' : 'usr_google_1',
      name: role == UserRole.provider ? 'Google Provider' : 'Google Renter',
      email: 'google@rentiq.in',
      phone: '',
      role: role,
      verified: true,
      companyName: role == UserRole.provider ? 'Google Rentals' : null,
    );
  }

  @override
  Future<AppUser?> consumeWebRedirectSignIn({
    UserRole fallbackRole = UserRole.user,
  }) async =>
      null;

  @override
  Future<void> linkPendingCredential(Object credential) async {
    linkedCredentials.add(credential);
  }

  @override
  Future<AppUser?> fetchCurrentUserProfile({UserRole? preferredRole}) async =>
      null;

  @override
  Future<void> syncProfile({
    required String name,
    required String email,
    required String phone,
    String? avatarUrl,
  }) async {}

  @override
  Future<void> syncLastActiveRole(UserRole role) async {}

  @override
  Future<void> logout() async {}
}

class FakeCategoryRepository implements CategoryRepository {
  FakeCategoryRepository({this.empty = false});
  final bool empty;

  static final List<CategoryItem> sampleCategories = [
    CategoryItem.fromFirestore(
      'cat_electronics',
      const {'name': 'Electronics', 'iconKey': 'electronics', 'sortOrder': 1},
      index: 0,
    ),
    CategoryItem.fromFirestore(
      'cat_cameras',
      const {'name': 'Cameras', 'iconKey': 'cameras', 'sortOrder': 2},
      index: 1,
    ),
    CategoryItem.fromFirestore(
      'cat_gaming',
      const {'name': 'Gaming', 'iconKey': 'gaming', 'sortOrder': 3},
      index: 2,
    ),
  ];

  @override
  Future<List<CategoryItem>> getCategories({bool forceRefresh = false}) async =>
      empty ? const [] : sampleCategories;

  @override
  Stream<List<CategoryItem>> watchCategories() =>
      Stream.value(empty ? const [] : sampleCategories);
}

class FakeCatalogRepository implements CatalogRepository {
  FakeCatalogRepository({this.empty = false});
  final bool empty;

  static List<Product> buildSampleProducts() {
    final today = DateTime.now();
    final blockedDay = today.add(const Duration(days: 8));
    final blockedIso =
        '${blockedDay.year.toString().padLeft(4, '0')}-${blockedDay.month.toString().padLeft(2, '0')}-${blockedDay.day.toString().padLeft(2, '0')}';

    return [
      Product(
        id: 'prod_macbook',
        name: 'MacBook Pro M3',
        shortName: 'MacBook Pro M3',
        category: 'Electronics',
        tags: const ['Popular', 'Verified'],
        imageAsset: AppAssets.prodMacbook,
        images: const [AppAssets.prodMacbook],
        dailyPrice: 499,
        weeklyPrice: 2990,
        monthlyPrice: 10990,
        securityDeposit: 5000,
        rating: 4.9,
        reviewCountLabel: '128 reviews',
        inStock: true,
        description: 'Apple M3 Pro laptop with MagSafe charger.',
        specifications: const {'RAM': '18GB', 'Storage': '512GB'},
        ownerName: 'Apex Studio',
        ownerLocation: 'Ahmedabad',
        providerId: 'prv_test_1',
        bookedDates: {blockedIso},
        bookingCount: 24,
        originalDailyPrice: 649,
        saleBadgeLabel: '23% OFF',
        isFlashSale: true,
        isTopValueDeal: true,
        valueBadgeLabel: 'BEST VALUE',
        reviews: const [],
      ),
      const Product(
        id: 'prod_sony',
        name: 'Sony A7 IV Kit',
        shortName: 'Sony A7 IV',
        category: 'Cameras',
        tags: ['Featured'],
        imageAsset: AppAssets.prodSonyA7iv,
        images: [AppAssets.prodSonyA7iv],
        dailyPrice: 799,
        weeklyPrice: 4890,
        monthlyPrice: 17500,
        securityDeposit: 8000,
        rating: 4.8,
        reviewCountLabel: '94 reviews',
        inStock: true,
        description: '33MP Full-frame camera with 28-70mm lens.',
        specifications: {'Sensor': '33MP'},
        ownerName: 'Apex Studio',
        ownerLocation: 'Ahmedabad',
        providerId: 'prv_test_1',
        bookingCount: 18,
        isFlashSale: true,
        isTopValueDeal: true,
        reviews: [],
      ),
    ];
  }

  @override
  Stream<List<CategoryItem>> watchCategories() =>
      FakeCategoryRepository(empty: empty).watchCategories();

  @override
  Stream<List<BannerItem>> watchBanners() => Stream.value(
        empty
            ? const []
            : [
                const BannerItem(
                  id: 'b1',
                  title: 'Rent Pro Laptops From ₹499/day',
                  subtitle: 'Zero wait & escrow deposit',
                  pricePerDayLabel: 'From ₹499/day',
                  imageUrl: AppAssets.prodMacbook,
                  productId: 'prod_macbook',
                  categoryId: 'Electronics',
                ),
                const BannerItem(
                  id: 'b2',
                  title: 'Sony Mirrorless Kits',
                  subtitle: 'Creator ready packages',
                  pricePerDayLabel: 'From ₹799/day',
                  imageUrl: AppAssets.prodSonyA7iv,
                  productId: 'prod_sony',
                  categoryId: 'Cameras',
                ),
              ],
      );

  @override
  Stream<List<SaleCampaign>> watchActiveSales() => Stream.value(
        empty
            ? const []
            : [
                SaleCampaign(
                  id: 'sale_1',
                  title: 'Lowest Prices Sale',
                  type: 'flash_sale',
                  productIds: const ['prod_macbook', 'prod_sony'],
                  discountPercent: 23,
                  badgeLabel: '23% OFF',
                  endsAt: DateTime.now().add(const Duration(hours: 6)),
                ),
              ],
      );

  @override
  Stream<List<Product>> watchProducts({int limit = 30}) =>
      Stream.value(empty ? const [] : buildSampleProducts());

  @override
  Stream<Product?> watchProductById(String id) => Stream.value(
        empty
            ? null
            : buildSampleProducts().where((p) => p.id == id).firstOrNull,
      );

  @override
  Stream<List<ProductReview>> watchProductReviews(String productId) =>
      Stream.value(const []);

  @override
  Future<PaginatedProductsResult> fetchProductsPage({
    int limit = 16,
    DocumentSnapshot<Map<String, dynamic>>? startAfterDoc,
    String? searchQuery,
    String? categoryName,
    bool sortByPriceAsc = false,
  }) async {
    final items = empty ? const <Product>[] : buildSampleProducts();
    return PaginatedProductsResult(
      items: items,
      lastDocument: null,
      hasMore: false,
    );
  }
}

class FakeBookingRepository implements BookingRepository {
  FakeBookingRepository({this.empty = false, this.throwOnSave});
  final bool empty;
  Object? throwOnSave;
  final _addrCtrl = StreamController<List<DeliveryAddress>>.broadcast();
  int _nextId = 2;
  DeliveryAddress? lastBookedAddress;

  late final List<DeliveryAddress> _addresses = empty
      ? []
      : [
          const DeliveryAddress(
            id: 'addr_1',
            name: 'Test Renter',
            phone: '9876543210',
            houseFlat: '402 Skyline',
            street: '100ft Road',
            area: 'Satellite',
            city: 'Ahmedabad',
            stateName: 'Gujarat',
            pincode: '380015',
            isDefault: true,
          ),
        ];

  void _emitAddresses() {
    if (!_addrCtrl.isClosed) {
      _addrCtrl.add(List.unmodifiable(_addresses));
    }
  }

  @override
  Stream<List<RentalBooking>> watchUserBookings(String uid) {
    if (empty) return Stream.value(const []);
    final prod = FakeCatalogRepository.buildSampleProducts().first;
    return Stream.value([
      RentalBooking(
        id: 'RLX-8492',
        orderCode: '#RLX-8492',
        providerId: 'prv_test_1',
        invoiceId: 'RLX-8492',
        product: prod,
        planType: RentalPlanType.days,
        durationUnits: 3,
        quantity: 1,
        startDate: DateTime(2026, 12, 12),
        endDate: DateTime(2026, 12, 14),
        subtotal: 1497,
        securityDeposit: 5000,
        totalPaid: 6497,
        status: BookingStatus.returned,
        address: _addresses.first,
        paymentMethod: PaymentMethodType.upi,
        deliveryPartnerName: 'Assigned Partner',
        deliveryPartnerRating: 4.9,
        trackingSteps: const [
          TrackingStep(
            title: 'Order Confirmed',
            timeLabel: '10:00 AM',
            isCompleted: true,
            isCurrent: false,
          ),
        ],
      ),
    ]);
  }

  @override
  Stream<List<DeliveryAddress>> watchSavedAddresses(String uid) async* {
    yield List.unmodifiable(_addresses);
    yield* _addrCtrl.stream;
  }

  @override
  Future<DeliveryAddress> saveAddress(
    String uid,
    DeliveryAddress address,
  ) async {
    if (throwOnSave != null) {
      throw throwOnSave!;
    }
    final assignedId =
        address.id.trim().isEmpty ? 'addr_${_nextId++}' : address.id.trim();
    final isFirst = _addresses.isEmpty;
    final effective = address.copyWith(
      id: assignedId,
      isDefault: isFirst ? true : address.isDefault,
    );
    if (effective.isDefault) {
      for (var i = 0; i < _addresses.length; i++) {
        _addresses[i] = _addresses[i].copyWith(isDefault: false);
      }
    }
    final existingIdx = _addresses.indexWhere((a) => a.id == effective.id);
    if (existingIdx >= 0) {
      _addresses[existingIdx] = effective;
    } else {
      _addresses.add(effective);
    }
    _emitAddresses();
    return effective;
  }

  @override
  Future<void> deleteAddress(String uid, String addressId) async {
    if (throwOnSave != null) {
      throw throwOnSave!;
    }
    _addresses.removeWhere((a) => a.id == addressId);
    if (_addresses.isNotEmpty && !_addresses.any((a) => a.isDefault)) {
      _addresses[0] = _addresses[0].copyWith(isDefault: true);
    }
    _emitAddresses();
  }

  @override
  Future<void> setDefaultAddress(String uid, String addressId) async {
    if (throwOnSave != null) {
      throw throwOnSave!;
    }
    for (var i = 0; i < _addresses.length; i++) {
      _addresses[i] = _addresses[i].copyWith(
        isDefault: _addresses[i].id == addressId,
      );
    }
    _emitAddresses();
  }

  @override
  Future<RentalBooking> createBooking({
    required String productId,
    required RentalPlanType planType,
    required DateTime startDate,
    required DateTime endDate,
    required int quantity,
    required DeliveryAddress address,
    required PaymentMethodType paymentMethod,
    String? promoCode,
  }) async {
    lastBookedAddress = address;
    final prod = FakeCatalogRepository.buildSampleProducts().first;
    final days = endDate.difference(startDate).inDays.clamp(1, 365);
    return RentalBooking(
      id: 'RLX-8499',
      orderCode: '#RLX-8499',
      providerId: 'prv_test_1',
      invoiceId: 'RLX-8499',
      product: prod,
      planType: planType,
      durationUnits: days,
      quantity: quantity,
      startDate: startDate,
      endDate: endDate,
      subtotal: prod.dailyPrice * days * quantity,
      securityDeposit: prod.securityDeposit * quantity,
      totalPaid: (prod.dailyPrice * days + prod.securityDeposit) * quantity,
      status: BookingStatus.confirmed,
      address: address,
      paymentMethod: paymentMethod,
      deliveryPartnerName: 'Assigned Partner',
      deliveryPartnerRating: 4.9,
      trackingSteps: const [
        TrackingStep(
          title: 'Order Confirmed',
          timeLabel: 'Just now',
          isCompleted: true,
          isCurrent: true,
        ),
      ],
    );
  }

  @override
  Future<void> cancelBooking(String bookingId, {String? reason}) async {}

  @override
  Future<void> submitReview({
    required String bookingId,
    required double rating,
    required List<String> tags,
    required String comment,
    List<String> photoUrls = const [],
  }) async {}

  @override
  Future<RentalInvoice> fetchInvoice(String bookingId) async {
    return RentalInvoice(
      invoiceNumber: 'INV-2026-0001',
      bookingId: bookingId,
      orderCode: '#$bookingId',
      issuedAt: DateTime(2026, 12, 15),
      renterName: 'Test Renter',
      renterAddress: _addresses.first.addressLine,
      providerName: 'Apex Studio',
      providerGstin: '24AAACA1234A1Z5',
      productTitle: 'MacBook Pro M3',
      periodLabel: '12 Dec 2026 – 14 Dec 2026 (3 Days)',
      baseRent: 1497,
      gstRate: 18,
      gstAmount: 269,
      discountAmount: 0,
      rentalSubtotal: 1766,
      securityDeposit: 5000,
      totalPaid: 6766,
      paymentMethod: 'upi',
      paymentStatus: 'paid',
    );
  }
}

class FakePaymentRepository implements PaymentRepository {
  @override
  Future<PaymentOrderResult> createOrder({required String bookingId}) async =>
      PaymentOrderResult(
        orderId: 'order_test_1',
        amountPaise: 649700,
        currency: 'INR',
        keyId: 'rzp_test_key',
        bookingId: bookingId,
      );

  @override
  Future<void> verifyPayment({
    required String bookingId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {}
}

class FakeAccountRepository implements AccountRepository {
  FakeAccountRepository({this.empty = false});
  final bool empty;

  @override
  Stream<List<AppNotification>> watchNotifications(String uid) => Stream.value(
        empty
            ? const []
            : const [
                AppNotification(
                  id: 'n1',
                  title: 'Booking Confirmed',
                  subtitle: 'Your MacBook Pro M3 rental is confirmed.',
                  timeLabel: '2m ago',
                  isToday: true,
                  category: NotificationCategory.booking,
                  isRead: false,
                  targetRoute: '/bookings',
                ),
              ],
      );

  @override
  Future<void> markNotificationRead(String notifId) async {}

  @override
  Future<void> markAllNotificationsRead(String uid) async {}

  @override
  Future<void> dismissNotification(String notifId) async {}

  @override
  Stream<List<FaqItem>> watchFaqs() => Stream.value(
        empty
            ? const []
            : const [
                FaqItem(
                  id: 'faq1',
                  question: 'How does the security deposit work?',
                  answer: 'Deposits are refunded within 24-48h of return.',
                  sortOrder: 1,
                ),
              ],
      );

  @override
  Stream<List<SavedPaymentMethod>> watchPaymentMethods(String uid) =>
      Stream.value(const []);

  @override
  Future<void> savePaymentMethod(String uid, SavedPaymentMethod method) async {}

  @override
  Future<void> deletePaymentMethod(String uid, String methodId) async {}

  @override
  Future<void> setPrimaryPaymentMethod(String uid, String methodId) async {}

  @override
  Future<void> saveNotificationPreferences(
    String uid,
    NotificationPreferences prefs,
  ) async {}

  @override
  Future<void> submitKyc({
    required String uid,
    required String last4Digits,
    required Uint8List frontBytes,
    required Uint8List selfieBytes,
  }) async {}

  @override
  Future<void> submitSupportTicket({
    required String subject,
    required String message,
    String? bookingId,
  }) async {}
}

class FakeChatRepository implements ChatRepository {
  FakeChatRepository({this.empty = false});
  final bool empty;
  final List<SupportChatMessage> _msgs = [];
  final _msgCtrl = StreamController<List<SupportChatMessage>>.broadcast();

  @override
  Stream<List<SupportConversation>> watchConversations(String currentUid) =>
      Stream.value(
        empty
            ? const []
            : [
                SupportConversation(
                  id: 'chat_1',
                  participants: [currentUid, 'prv_test_1'],
                  userId: currentUid,
                  userName: 'Test Renter',
                  userAvatar: '',
                  providerId: 'prv_test_1',
                  providerName: 'Apex Studio',
                  providerAvatar: '',
                  productId: 'prod_macbook',
                  productTitle: 'MacBook Pro M3',
                  bookingId: '',
                  lastMessage: 'MagSafe charger is included.',
                  lastTimeLabel: '2m',
                  unreadCount: 1,
                ),
              ],
      );

  @override
  Stream<SupportConversation?> watchConversationById(
    String conversationId, {
    required String currentUid,
  }) =>
      watchConversations(currentUid).map(
        (list) => list.where((c) => c.id == conversationId).firstOrNull,
      );

  @override
  Stream<List<SupportChatMessage>> watchMessages(
    String conversationId, {
    required String currentUid,
  }) async* {
    yield List.unmodifiable(_msgs);
    yield* _msgCtrl.stream;
  }

  @override
  Future<String> startOrGetChat({
    required String providerId,
    String? productId,
    String? bookingId,
    String? productTitle,
  }) async =>
      'chat_1';

  @override
  Future<void> sendMessage({
    required String conversationId,
    required String currentUid,
    required List<String> participants,
    required String text,
  }) async {
    _msgs.add(
      SupportChatMessage(
        id: 'm_${_msgs.length + 1}',
        conversationId: conversationId,
        senderUid: currentUid,
        text: text,
        timestampLabel: 'Just now',
        isSentByUser: true,
      ),
    );
    _msgCtrl.add(List.unmodifiable(_msgs));
  }

  @override
  Future<void> markConversationRead({
    required String conversationId,
    required String currentUid,
  }) async {}

  @override
  Future<void> reportChat({
    required String conversationId,
    required String reason,
  }) async {}
}

class FakeListingsRepository implements ListingsRepository {
  FakeListingsRepository({this.empty = false}) {
    _items = empty
        ? []
        : [
            const ProviderListing(
              id: 'prod_macbook',
              title: 'MacBook Pro M3',
              category: 'Electronics',
              dailyRate: 499,
              depositAmount: 5000,
              status: ListingStatus.available,
              isEnabled: true,
              instantBooking: true,
              description: 'Sample MacBook listing',
              imageAsset: AppAssets.prodMacbook,
              secondaryAsset: '',
              rentalCount: 12,
            ),
          ];
  }

  final bool empty;
  late final List<ProviderListing> _items;
  final _ctrl = StreamController<List<ProviderListing>>.broadcast();

  @override
  Stream<List<ProviderListing>> watchProviderListings(String providerId) async* {
    yield List.unmodifiable(_items);
    yield* _ctrl.stream;
  }

  @override
  Future<ProviderListing> createListing({
    required String providerId,
    required String title,
    required String categoryId,
    required String categoryName,
    String? customCategory,
    required int dailyRate,
    required int depositAmount,
    required String description,
    required bool instantBooking,
    required List<Uint8List> photoBytesList,
    void Function(double progress)? onUploadProgress,
  }) async {
    onUploadProgress?.call(0.5);
    final created = ProviderListing(
      id: 'prod_new_${_items.length + 1}',
      title: title,
      category: categoryName,
      dailyRate: dailyRate,
      depositAmount: depositAmount,
      status: ListingStatus.pendingReview,
      isEnabled: false,
      instantBooking: instantBooking,
      description: description,
      imageAsset: AppAssets.prodMacbook,
      secondaryAsset: '',
      rentalCount: 0,
      approvalStatus: 'pending_review',
      photoBytesList: photoBytesList,
    );
    _items.insert(0, created);
    _ctrl.add(List.unmodifiable(_items));
    onUploadProgress?.call(1.0);
    return created;
  }

  @override
  Future<void> setListingAvailable(String listingId, bool available) async {}

  @override
  Future<void> updateBlockedDates(
    String listingId,
    List<String> blockedDates,
  ) async {}

  @override
  Future<void> updateListingPhotos({
    required String listingId,
    required List<String> keptUrls,
    required List<String> removedUrls,
  }) async {}
}

class FakeWalletRepository implements WalletRepository {
  FakeWalletRepository({this.empty = false}) {
    _available = empty ? 0 : 48250;
  }

  final bool empty;
  late int _available;
  final List<WithdrawalRecord> _withdrawals = [];
  final _walletCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final _wdCtrl = StreamController<List<WithdrawalRecord>>.broadcast();

  Map<String, dynamic> _snapshot() => empty
      ? const {}
      : {
          'totalEarned': 124500,
          'availableBalance': _available,
          'thisMonthEarnings': 32400,
          'pendingBalance': 12500,
          'autoPayoutDate': '15 Dec',
        };

  @override
  Stream<Map<String, dynamic>> watchWallet(String providerId) async* {
    yield _snapshot();
    yield* _walletCtrl.stream;
  }

  @override
  Stream<List<Map<String, dynamic>>> watchLedger(String providerId) =>
      Stream.value(const []);

  @override
  Stream<List<WithdrawalRecord>> watchWithdrawals(String providerId) async* {
    yield List.unmodifiable(_withdrawals);
    yield* _wdCtrl.stream;
  }

  @override
  Future<WithdrawalRecord> requestWithdrawal({
    required int amount,
    required String destination,
    required PayoutDestinationKind kind,
  }) async {
    _available = (_available - amount).clamp(0, 1 << 30);
    final rec = WithdrawalRecord(
      id: 'wd_${_withdrawals.length + 1}',
      transactionId: 'WDL-2026-100${_withdrawals.length + 1}',
      amount: amount,
      destination: destination,
      dateLabel: 'Today',
      status: WithdrawalStatus.pending,
      estimatedArrival: '2–4 hours via IMPS',
    );
    _withdrawals.insert(0, rec);
    _walletCtrl.add(_snapshot());
    _wdCtrl.add(List.unmodifiable(_withdrawals));
    return rec;
  }
}

class FakeProviderNotificationRepository
    implements ProviderNotificationRepository {
  FakeProviderNotificationRepository({this.empty = false});
  final bool empty;

  @override
  Stream<List<ProviderNotification>> watchNotifications(String providerId) =>
      Stream.value(const []);

  @override
  Future<void> markRead(String notificationId) async {}

  @override
  Future<void> markAllRead(String providerId) async {}

  @override
  Future<void> dismiss(String notificationId) async {}
}

class _FakeSavedCityNotifier extends HasSavedCityNotifier {
  @override
  bool build() => true;
}

List<Override> buildTestOverrides({
  FakeAuthRepository? authRepo,
  FakeBookingRepository? bookingRepo,
  bool emptyDatabase = false,
}) {
  return [
    hasSavedCityProvider.overrideWith(_FakeSavedCityNotifier.new),
    authRepositoryProvider.overrideWithValue(authRepo ?? FakeAuthRepository()),
    categoryRepositoryProvider.overrideWithValue(
      FakeCategoryRepository(empty: emptyDatabase),
    ),
    catalogRepositoryProvider.overrideWithValue(
      FakeCatalogRepository(empty: emptyDatabase),
    ),
    bookingRepositoryProvider.overrideWithValue(
      bookingRepo ?? FakeBookingRepository(empty: emptyDatabase),
    ),
    paymentRepositoryProvider.overrideWithValue(FakePaymentRepository()),
    accountRepositoryProvider.overrideWithValue(
      FakeAccountRepository(empty: emptyDatabase),
    ),
    chatRepositoryProvider.overrideWithValue(
      FakeChatRepository(empty: emptyDatabase),
    ),
    listingsRepositoryProvider.overrideWithValue(
      FakeListingsRepository(empty: emptyDatabase),
    ),
    walletRepositoryProvider.overrideWithValue(
      FakeWalletRepository(empty: emptyDatabase),
    ),
    providerNotificationRepositoryProvider.overrideWithValue(
      FakeProviderNotificationRepository(empty: emptyDatabase),
    ),
    topReviewsProvider.overrideWith((_) => Stream.value(const [])),
  ];
}
