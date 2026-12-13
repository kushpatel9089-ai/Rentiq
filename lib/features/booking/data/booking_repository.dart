import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../core/services/api_client.dart';
import '../../catalog/domain/product.dart';
import '../domain/booking.dart';

abstract class BookingRepository {
  Stream<List<RentalBooking>> watchUserBookings(String uid);
  Stream<List<DeliveryAddress>> watchSavedAddresses(String uid);
  Future<DeliveryAddress> saveAddress(String uid, DeliveryAddress address);
  Future<void> deleteAddress(String uid, String addressId);
  Future<void> setDefaultAddress(String uid, String addressId);
  Future<RentalBooking> createBooking({
    required String productId,
    required RentalPlanType planType,
    required DateTime startDate,
    required DateTime endDate,
    required int quantity,
    required DeliveryAddress address,
    required PaymentMethodType paymentMethod,
    String? promoCode,
  });
  Future<void> cancelBooking(String bookingId, {String? reason});
  Future<void> submitReview({
    required String bookingId,
    required double rating,
    required List<String> tags,
    required String comment,
    List<String> photoUrls,
  });
  Future<RentalInvoice> fetchInvoice(String bookingId);
}

class FirestoreApiBookingRepository implements BookingRepository {
  FirestoreApiBookingRepository(this._apiClient, [FirebaseFirestore? firestore])
      : _firestore = firestore;

  final ApiClient _apiClient;
  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  static String _toIsoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Stream<List<RentalBooking>> watchUserBookings(String uid) {
    if (uid.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    return _db
        .collection('bookings')
        .where('userId', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(40)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => RentalBooking.fromMap(d.id, d.data()))
            .toList());
  }

  @override
  Stream<List<DeliveryAddress>> watchSavedAddresses(String uid) {
    if (uid.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    return _db
        .collection('users')
        .doc(uid)
        .collection('addresses')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => DeliveryAddress.fromMap(d.id, d.data()))
            .toList());
  }

  @override
  Future<DeliveryAddress> saveAddress(
    String uid,
    DeliveryAddress address,
  ) async {
    final col = _db.collection('users').doc(uid).collection('addresses');
    final now = DateTime.now().toUtc().toIso8601String();
    final batch = _db.batch();

    if (address.isDefault) {
      final existing = await col.where('isDefault', isEqualTo: true).get();
      for (final doc in existing.docs) {
        if (doc.id != address.id) {
          batch.update(doc.reference, {'isDefault': false, 'updatedAt': now});
        }
      }
    }

    final ref = address.id.isEmpty ? col.doc() : col.doc(address.id);
    final payload = {
      ...address.toMap(),
      'updatedAt': now,
      if (address.id.isEmpty) 'createdAt': now,
    };
    batch.set(ref, payload, SetOptions(merge: true));
    await batch.commit();
    return address.copyWith(id: ref.id);
  }

  @override
  Future<void> deleteAddress(String uid, String addressId) async {
    final col = _db.collection('users').doc(uid).collection('addresses');
    await col.doc(addressId).delete();
    final remaining = await col.limit(5).get();
    if (remaining.docs.isNotEmpty &&
        !remaining.docs.any((d) => d.data()['isDefault'] == true)) {
      await remaining.docs.first.reference.update({'isDefault': true});
    }
  }

  @override
  Future<void> setDefaultAddress(String uid, String addressId) async {
    final col = _db.collection('users').doc(uid).collection('addresses');
    final all = await col.get();
    final batch = _db.batch();
    for (final doc in all.docs) {
      batch.update(doc.reference, {'isDefault': doc.id == addressId});
    }
    await batch.commit();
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
    final resp = await _apiClient.post(
      '/bookings',
      body: {
        'productId': productId,
        'planType': planType.name,
        'startDate': _toIsoDate(startDate),
        'endDate': _toIsoDate(endDate),
        'quantity': quantity,
        'paymentMethod': paymentMethod.name,
        'addressSnapshot': address.toMap(),
        if (promoCode != null && promoCode.isNotEmpty) 'promoCode': promoCode,
      },
    );
    return RentalBooking.fromMap(resp['id']?.toString() ?? '', resp);
  }

  @override
  Future<void> cancelBooking(String bookingId, {String? reason}) async {
    await _apiClient.patch(
      '/bookings/${Uri.encodeComponent(bookingId)}/status',
      body: {
        'action': 'cancel',
        'reason': ?reason,
      },
    );
  }

  @override
  Future<void> submitReview({
    required String bookingId,
    required double rating,
    required List<String> tags,
    required String comment,
    List<String> photoUrls = const [],
  }) async {
    await _apiClient.post(
      '/reviews',
      body: {
        'bookingId': bookingId,
        'rating': rating,
        'tags': tags,
        'comment': comment,
        'photoUrls': photoUrls,
      },
    );
  }

  @override
  Future<RentalInvoice> fetchInvoice(String bookingId) async {
    final resp =
        await _apiClient.get('/invoices/${Uri.encodeComponent(bookingId)}');
    return RentalInvoice.fromMap(resp);
  }
}
