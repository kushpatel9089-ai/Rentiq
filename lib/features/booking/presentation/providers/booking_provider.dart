import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/api_client.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../catalog/domain/product.dart';
import '../../data/booking_repository.dart';
import '../../data/payment_repository.dart';
import '../../domain/booking.dart';

final bookingRepositoryProvider = Provider<BookingRepository>((ref) {
  return FirestoreApiBookingRepository(ref.read(apiClientProvider));
});

final paymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  return RazorpayPaymentRepository(ref.read(apiClientProvider));
});

/// Shared reactive address list backed by `users/{uid}/addresses` in Firestore.
class AddressesNotifier extends Notifier<List<DeliveryAddress>> {
  StreamSubscription<List<DeliveryAddress>>? _sub;

  @override
  List<DeliveryAddress> build() {
    final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
    unawaited(_sub?.cancel());
    if (uid.isNotEmpty) {
      _sub = ref
          .read(bookingRepositoryProvider)
          .watchSavedAddresses(uid)
          .listen((list) {
        state = list;
      });
    }
    ref.onDispose(() {
      unawaited(_sub?.cancel());
    });
    return const [];
  }

  DeliveryAddress? get defaultAddress =>
      state.where((a) => a.isDefault).firstOrNull ?? state.firstOrNull;

  Future<void> addAddress(DeliveryAddress address) async {
    final uid = ref.read(authProvider).currentUser.id;
    if (uid.isEmpty) {
      state = [...state, address];
      return;
    }
    await ref.read(bookingRepositoryProvider).saveAddress(uid, address);
  }

  Future<void> updateAddress(DeliveryAddress updated) async {
    final uid = ref.read(authProvider).currentUser.id;
    if (uid.isEmpty) return;
    await ref.read(bookingRepositoryProvider).saveAddress(uid, updated);
  }

  Future<void> deleteAddress(String id) async {
    final uid = ref.read(authProvider).currentUser.id;
    if (uid.isEmpty) return;
    await ref.read(bookingRepositoryProvider).deleteAddress(uid, id);
  }

  Future<void> setDefault(String id) async {
    final uid = ref.read(authProvider).currentUser.id;
    if (uid.isEmpty) return;
    await ref.read(bookingRepositoryProvider).setDefaultAddress(uid, id);
  }
}

final addressesProvider =
    NotifierProvider<AddressesNotifier, List<DeliveryAddress>>(
  AddressesNotifier.new,
);

class BookingDraft {
  const BookingDraft({
    this.product,
    this.planType = RentalPlanType.days,
    this.startDate,
    this.endDate,
    this.quantity = 1,
    this.address = const DeliveryAddress.empty(),
    this.paymentMethod = PaymentMethodType.upi,
    this.upiId = '',
  });

  final Product? product;
  final RentalPlanType planType;
  final DateTime? startDate;
  final DateTime? endDate;
  final int quantity;
  final DeliveryAddress address;
  final PaymentMethodType paymentMethod;
  final String upiId;

  bool get hasDates =>
      startDate != null && endDate != null && totalDays >= 1;

  DateTime? get effectiveEndDate => endDate;

  int get totalDays {
    if (startDate == null || endDate == null) return 0;
    final start = DateTime(startDate!.year, startDate!.month, startDate!.day);
    final end = DateTime(endDate!.year, endDate!.month, endDate!.day);
    final diff = end.difference(start).inDays;
    return diff >= 1 ? diff : 0;
  }

  String get durationLabel {
    if (!hasDates) return 'Select dates (min 1 day)';
    final count = totalDays;
    return '$count ${count == 1 ? 'Day' : 'Days'}';
  }

  int get subtotal {
    final p = product;
    if (p == null || !hasDates) return 0;
    final base = switch (planType) {
      RentalPlanType.days => p.dailyPrice * totalDays,
      RentalPlanType.week =>
        p.weeklyPrice * (totalDays / 7).ceil().clamp(1, 52),
      RentalPlanType.month =>
        p.monthlyPrice * (totalDays / 30).ceil().clamp(1, 12),
    };
    return base * quantity;
  }

  int get securityDeposit =>
      (product == null || !hasDates) ? 0 : product!.securityDeposit * quantity;

  int get totalPayable => subtotal + securityDeposit;

  BookingDraft copyWith({
    Product? product,
    RentalPlanType? planType,
    DateTime? startDate,
    DateTime? endDate,
    bool clearStartDate = false,
    bool clearEndDate = false,
    int? quantity,
    DeliveryAddress? address,
    PaymentMethodType? paymentMethod,
    String? upiId,
  }) {
    return BookingDraft(
      product: product ?? this.product,
      planType: planType ?? this.planType,
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      quantity: quantity ?? this.quantity,
      address: address ?? this.address,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      upiId: upiId ?? this.upiId,
    );
  }
}

class BookingDraftNotifier extends Notifier<BookingDraft> {
  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime get todayDate => _dayOnly(DateTime.now());

  /// Checks real Firestore `bookedDates` and `blockedDates` for the active product.
  bool isDateUnavailable(DateTime day) {
    final p = state.product;
    if (p == null) return false;
    return p.isDateUnavailable(_dayOnly(day));
  }

  bool isPastDate(DateTime day) => _dayOnly(day).isBefore(todayDate);

  bool rangeHasUnavailableDates(DateTime start, DateTime end) {
    var cursor = _dayOnly(start);
    final last = _dayOnly(end);
    if (!last.isAfter(cursor)) {
      return isPastDate(cursor) || isDateUnavailable(cursor);
    }
    while (cursor.isBefore(last)) {
      if (isPastDate(cursor) || isDateUnavailable(cursor)) {
        return true;
      }
      cursor = cursor.add(const Duration(days: 1));
    }
    return false;
  }

  @override
  BookingDraft build() {
    final defaultAddr = ref.read(addressesProvider.notifier).defaultAddress ??
        const DeliveryAddress.empty();
    final start = todayDate.add(const Duration(days: 1));
    return BookingDraft(
      startDate: start,
      endDate: start.add(const Duration(days: 3)),
      address: defaultAddr,
    );
  }

  void initForProduct(Product product, {RentalPlanType? plan}) {
    final effectivePlan = plan ?? RentalPlanType.days;
    final spanDays = switch (effectivePlan) {
      RentalPlanType.days => 3,
      RentalPlanType.week => 7,
      RentalPlanType.month => 30,
    };

    var start = todayDate.add(const Duration(days: 1));
    for (var i = 0; i < 60; i++) {
      final candidateStart = start.add(Duration(days: i));
      final candidateEnd = candidateStart.add(Duration(days: spanDays));
      var ok = true;
      var cursor = candidateStart;
      while (!cursor.isAfter(candidateEnd)) {
        if (product.isDateUnavailable(cursor)) {
          ok = false;
          break;
        }
        cursor = cursor.add(const Duration(days: 1));
      }
      if (ok) {
        start = candidateStart;
        break;
      }
    }

    final defaultAddr = ref.read(addressesProvider.notifier).defaultAddress ??
        state.address;
    state = state.copyWith(
      product: product,
      planType: effectivePlan,
      startDate: start,
      endDate: start.add(Duration(days: spanDays)),
      quantity: 1,
      address: defaultAddr,
    );
  }

  String? setPlan(RentalPlanType plan) {
    final start = state.startDate ?? todayDate.add(const Duration(days: 1));
    final span = switch (plan) {
      RentalPlanType.days => 3,
      RentalPlanType.week => 7,
      RentalPlanType.month => 30,
    };
    final end = start.add(Duration(days: span));
    if (rangeHasUnavailableDates(start, end)) {
      state = state.copyWith(
        planType: plan,
        startDate: start,
        clearEndDate: true,
      );
      return 'Selected plan span includes unavailable dates. Please choose another date.';
    }
    state = state.copyWith(planType: plan, startDate: start, endDate: end);
    return null;
  }

  void clearDates() {
    state = state.copyWith(clearStartDate: true, clearEndDate: true);
  }

  void clearEndDate() {
    state = state.copyWith(clearEndDate: true);
  }

  String? selectDate(
    DateTime tapped, {
    bool editingStart = false,
  }) {
    final d = _dayOnly(tapped);
    if (isPastDate(d)) {
      return 'Past dates cannot be selected.';
    }
    if (isDateUnavailable(d)) {
      return 'Selected date is unavailable.';
    }

    if (state.planType != RentalPlanType.days) {
      if (state.startDate != null && _sameDay(d, state.startDate!)) {
        state = state.copyWith(clearStartDate: true, clearEndDate: true);
        return null;
      }
      final span = state.planType == RentalPlanType.week ? 7 : 30;
      final candidateEnd = d.add(Duration(days: span));
      if (rangeHasUnavailableDates(d, candidateEnd)) {
        return 'Selected plan span includes unavailable dates.';
      }
      state = state.copyWith(startDate: d, endDate: candidateEnd);
      return null;
    }

    final currentStart = state.startDate;
    final currentEnd = state.endDate;

    // Explicitly moving/re-picking Start Date: auto-adjust End Date if Start moves >= End.
    if (editingStart || currentStart == null) {
      if (currentStart != null && _sameDay(d, currentStart)) {
        state = state.copyWith(clearStartDate: true, clearEndDate: true);
        return null;
      }
      if (currentEnd != null) {
        final adjustedEnd = !currentEnd.isAfter(d)
            ? d.add(const Duration(days: 1))
            : currentEnd;
        if (!rangeHasUnavailableDates(d, adjustedEnd)) {
          state = state.copyWith(startDate: d, endDate: adjustedEnd);
          return null;
        }
      }
      state = state.copyWith(startDate: d, clearEndDate: true);
      return null;
    }

    // Picking End Date when Start Date is chosen and End Date is unset.
    if (currentEnd == null) {
      if (d.isBefore(currentStart)) {
        return 'End date cannot be before start date.';
      }
      if (_sameDay(d, currentStart)) {
        return 'Minimum rental is 1 day. End date must be at least 1 day after start date.';
      }
      if (rangeHasUnavailableDates(currentStart, d)) {
        return 'Selected range includes unavailable dates.';
      }
      state = state.copyWith(startDate: currentStart, endDate: d);
      return null;
    }

    // Both Start and End are already set: toggle endpoints or adjust range cleanly.
    if (_sameDay(d, currentEnd)) {
      state = state.copyWith(startDate: currentStart, clearEndDate: true);
      return null;
    }
    if (_sameDay(d, currentStart)) {
      state = state.copyWith(clearStartDate: true, clearEndDate: true);
      return null;
    }
    if (d.isBefore(currentStart)) {
      if (rangeHasUnavailableDates(d, currentEnd)) {
        state = state.copyWith(startDate: d, clearEndDate: true);
        return null;
      }
      state = state.copyWith(startDate: d, endDate: currentEnd);
      return null;
    }
    // Selecting a date strictly after Start adjusts End Date directly.
    if (rangeHasUnavailableDates(currentStart, d)) {
      return 'Selected range includes unavailable dates.';
    }
    state = state.copyWith(startDate: currentStart, endDate: d);
    return null;
  }

  String? setTypedDates({
    required DateTime start,
    DateTime? end,
    bool autoAdjustEndOnStartMove = false,
  }) {
    final normStart = _dayOnly(start);
    DateTime? normEnd = end == null ? null : _dayOnly(end);

    if (isPastDate(normStart)) {
      return 'Start date cannot be in the past.';
    }
    if (normEnd == null) {
      if (autoAdjustEndOnStartMove) {
        final adjustedEnd = normStart.add(const Duration(days: 1));
        if (rangeHasUnavailableDates(normStart, adjustedEnd)) {
          state = state.copyWith(startDate: normStart, clearEndDate: true);
          return 'Minimum 1-day end date after start is unavailable. Pick another end date.';
        }
        state = state.copyWith(startDate: normStart, endDate: adjustedEnd);
        return null;
      }
      state = state.copyWith(startDate: normStart, clearEndDate: true);
      return 'Minimum rental is 1 day. Please select an end date.';
    }
    if (autoAdjustEndOnStartMove && !normEnd.isAfter(normStart)) {
      normEnd = normStart.add(const Duration(days: 1));
    } else {
      if (normEnd.isBefore(normStart)) {
        return 'End date cannot be before start date.';
      }
      if (!normEnd.isAfter(normStart)) {
        return 'Minimum rental is 1 day. End date must be at least 1 day after start date.';
      }
    }
    if (rangeHasUnavailableDates(normStart, normEnd)) {
      return 'Date range contains unavailable or booked dates.';
    }
    state = state.copyWith(
      startDate: normStart,
      endDate: normEnd,
    );
    return null;
  }

  void incrementQty() {
    if (state.quantity < 10) {
      state = state.copyWith(quantity: state.quantity + 1);
    }
  }

  void incrementQuantity() => incrementQty();

  void decrementQty() {
    if (state.quantity > 1) {
      state = state.copyWith(quantity: state.quantity - 1);
    }
  }

  void decrementQuantity() => decrementQty();

  void setAddress(DeliveryAddress address) {
    state = state.copyWith(address: address);
  }

  void setPaymentMethod(PaymentMethodType method) {
    state = state.copyWith(paymentMethod: method);
  }

  void setUpiId(String upiId) {
    state = state.copyWith(upiId: upiId);
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

final bookingDraftProvider =
    NotifierProvider<BookingDraftNotifier, BookingDraft>(
  BookingDraftNotifier.new,
);

/// Realtime user bookings stream + server API checkout/review mutations.
final bookingsStreamProvider = StreamProvider<List<RentalBooking>>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  return ref.read(bookingRepositoryProvider).watchUserBookings(uid);
});

class BookingsNotifier extends AsyncNotifier<List<RentalBooking>> {
  @override
  FutureOr<List<RentalBooking>> build() {
    return ref.watch(bookingsStreamProvider.future);
  }

  Future<RentalBooking> completeCheckout(BookingDraft draft) async {
    final product = draft.product;
    if (product == null) {
      throw StateError('No product selected for checkout.');
    }
    final start = draft.startDate;
    final end = draft.endDate;
    if (start == null || end == null || draft.totalDays < 1) {
      throw StateError(
        'Minimum rental is 1 day. Please select valid start and end dates.',
      );
    }

    final created = await ref.read(bookingRepositoryProvider).createBooking(
          productId: product.id,
          planType: draft.planType,
          startDate: start,
          endDate: end,
          quantity: draft.quantity,
          address: draft.address,
          paymentMethod: draft.paymentMethod,
        );
    final current = state.value ?? [];
    state = AsyncData([
      created,
      ...current.where((b) => b.id != created.id),
    ]);
    return created;
  }

  Future<void> submitReview({
    required String bookingId,
    required double rating,
    required List<String> tags,
    required String comment,
    List<String> photoUrls = const [],
  }) async {
    await ref.read(bookingRepositoryProvider).submitReview(
          bookingId: bookingId,
          rating: rating,
          tags: tags,
          comment: comment,
          photoUrls: photoUrls,
        );
    markReviewed(bookingId);
  }

  void markReviewed(String bookingId) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData([
      for (final b in current)
        if (b.id == bookingId) b.copyWith(hasReviewed: true) else b,
    ]);
  }
}

final bookingsProvider =
    AsyncNotifierProvider<BookingsNotifier, List<RentalBooking>>(
  BookingsNotifier.new,
);

final bookingInvoiceProvider =
    FutureProvider.family<RentalInvoice, String>((ref, bookingId) {
  return ref.read(bookingRepositoryProvider).fetchInvoice(bookingId);
});
