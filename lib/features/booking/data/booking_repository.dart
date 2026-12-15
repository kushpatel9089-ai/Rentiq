import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';

import '../../../core/services/api_client.dart';
import '../../catalog/domain/product.dart';
import '../domain/booking.dart';

/// User-facing exception thrown when saving, updating, or deleting an address fails.
class AddressOperationException implements Exception {
  const AddressOperationException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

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

  Future<void> _ensureWritePreconditions(String uid) async {
    if (uid.trim().isEmpty) {
      throw const AddressOperationException(
        'Please sign in again to manage delivery addresses.',
        code: 'unauthenticated',
      );
    }
    try {
      final results = await Connectivity()
          .checkConnectivity()
          .timeout(const Duration(seconds: 2));
      if (results.isEmpty || results.every((r) => r == ConnectivityResult.none)) {
        throw const AddressOperationException(
          'No internet connection. Please check your network and try again.',
          code: 'unavailable',
        );
      }
    } on MissingPluginException {
      // Ignore in widget/unit test environments without platform channels.
    } on TimeoutException {
      // Proceed and let Firestore surface real network errors if unreachable.
    }
  }

  AddressOperationException _mapFirestoreError(
    Object error,
    String fallbackMessage,
  ) {
    if (error is AddressOperationException) return error;
    if (error is TimeoutException) {
      return const AddressOperationException(
        'Request timed out. Please check your internet connection and try again.',
        code: 'deadline-exceeded',
      );
    }
    if (error is FirebaseException) {
      switch (error.code) {
        case 'permission-denied':
          return const AddressOperationException(
            'Permission denied while saving address. Please sign out and sign in again.',
            code: 'permission-denied',
          );
        case 'unauthenticated':
          return const AddressOperationException(
            'Your session has expired. Please sign in again.',
            code: 'unauthenticated',
          );
        case 'unavailable':
        case 'network-request-failed':
        case 'deadline-exceeded':
          return const AddressOperationException(
            'No internet connection or server unreachable. Please try again.',
            code: 'unavailable',
          );
      }
      final msg = error.message?.trim();
      if (msg != null && msg.isNotEmpty) {
        return AddressOperationException(msg, code: error.code);
      }
    }
    return AddressOperationException(fallbackMessage);
  }

  @override
  Stream<List<DeliveryAddress>> watchSavedAddresses(String uid) {
    if (uid.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    // Listen to the whole subcollection without `.orderBy('createdAt')` so any
    // legacy address documents missing `createdAt` are still returned, then sort in Dart.
    return _db
        .collection('users')
        .doc(uid)
        .collection('addresses')
        .snapshots()
        .map((snap) {
      final docs = [...snap.docs];
      docs.sort((a, b) {
        final aTs = a.data()['createdAt']?.toString() ?? '';
        final bTs = b.data()['createdAt']?.toString() ?? '';
        return aTs.compareTo(bTs);
      });
      return docs.map((d) => DeliveryAddress.fromMap(d.id, d.data())).toList();
    });
  }

  @override
  Future<DeliveryAddress> saveAddress(
    String uid,
    DeliveryAddress address,
  ) async {
    await _ensureWritePreconditions(uid);
    try {
      final col = _db.collection('users').doc(uid).collection('addresses');
      final now = DateTime.now().toUtc().toIso8601String();
      final existingSnap =
          await col.get().timeout(const Duration(seconds: 15));

      final trimmedId = address.id.trim();
      final ref = trimmedId.isEmpty ? col.doc() : col.doc(trimmedId);
      QueryDocumentSnapshot<Map<String, dynamic>>? matchedExisting;
      for (final d in existingSnap.docs) {
        if (d.id == ref.id) {
          matchedExisting = d;
          break;
        }
      }

      // Auto-select as default when saving the user's very first address.
      final effectiveDefault =
          existingSnap.docs.isEmpty ? true : address.isDefault;
      final savedAddress = address.copyWith(
        id: ref.id,
        isDefault: effectiveDefault,
      );

      final batch = _db.batch();
      if (effectiveDefault) {
        for (final doc in existingSnap.docs) {
          if (doc.id != ref.id && doc.data()['isDefault'] == true) {
            batch.update(
              doc.reference,
              {'isDefault': false, 'updatedAt': now},
            );
          }
        }
      }

      final existingCreatedAt = matchedExisting?.data()['createdAt']?.toString();
      final payload = <String, dynamic>{
        'id': ref.id,
        ...savedAddress.toMap(),
        'updatedAt': now,
        'createdAt': (existingCreatedAt != null && existingCreatedAt.isNotEmpty)
            ? existingCreatedAt
            : now,
      };
      batch.set(ref, payload, SetOptions(merge: true));
      await batch.commit().timeout(const Duration(seconds: 15));
      return savedAddress;
    } catch (e) {
      throw _mapFirestoreError(
        e,
        'Could not save delivery address. Please try again.',
      );
    }
  }

  @override
  Future<void> deleteAddress(String uid, String addressId) async {
    await _ensureWritePreconditions(uid);
    try {
      final col = _db.collection('users').doc(uid).collection('addresses');
      await col.doc(addressId).delete().timeout(const Duration(seconds: 15));
      final remaining = await col.limit(5).get().timeout(
            const Duration(seconds: 15),
          );
      if (remaining.docs.isNotEmpty &&
          !remaining.docs.any((d) => d.data()['isDefault'] == true)) {
        await remaining.docs.first.reference.update({
          'isDefault': true,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        }).timeout(const Duration(seconds: 15));
      }
    } catch (e) {
      throw _mapFirestoreError(
        e,
        'Could not delete delivery address. Please try again.',
      );
    }
  }

  @override
  Future<void> setDefaultAddress(String uid, String addressId) async {
    await _ensureWritePreconditions(uid);
    try {
      final col = _db.collection('users').doc(uid).collection('addresses');
      final all = await col.get().timeout(const Duration(seconds: 15));
      final now = DateTime.now().toUtc().toIso8601String();
      final batch = _db.batch();
      for (final doc in all.docs) {
        final shouldBeDefault = doc.id == addressId;
        if (doc.data()['isDefault'] != shouldBeDefault) {
          batch.update(doc.reference, {
            'isDefault': shouldBeDefault,
            'updatedAt': now,
          });
        }
      }
      await batch.commit().timeout(const Duration(seconds: 15));
    } catch (e) {
      throw _mapFirestoreError(
        e,
        'Could not update default address. Please try again.',
      );
    }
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
