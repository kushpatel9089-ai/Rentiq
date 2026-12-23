import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../core/services/api_client.dart';
import '../../../core/services/firestore_quota_guard.dart';
import '../../../core/services/storage_service.dart';
import '../domain/account_models.dart';

abstract class AccountRepository {
  Stream<List<AppNotification>> watchNotifications(String uid);
  Future<void> markNotificationRead(String notifId);
  Future<void> markAllNotificationsRead(String uid);
  Future<void> dismissNotification(String notifId);
  Stream<List<FaqItem>> watchFaqs();
  Stream<List<SavedPaymentMethod>> watchPaymentMethods(String uid);
  Future<void> savePaymentMethod(String uid, SavedPaymentMethod method);
  Future<void> deletePaymentMethod(String uid, String methodId);
  Future<void> setPrimaryPaymentMethod(String uid, String methodId);
  Future<void> saveNotificationPreferences(String uid, NotificationPreferences prefs);
  Future<void> submitKyc({
    required String uid,
    required String last4Digits,
    required Uint8List frontBytes,
    required Uint8List selfieBytes,
  });
  Future<void> submitSupportTicket({
    required String subject,
    required String message,
    String? bookingId,
  });
}

class FirestoreApiAccountRepository implements AccountRepository {
  FirestoreApiAccountRepository(this._apiClient, [FirebaseFirestore? firestore])
      : _firestore = firestore;

  final ApiClient _apiClient;
  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<AppNotification>> watchNotifications(String uid) {
    if (uid.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    return _db
        .collection('notifications')
        .where('recipientUid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(40)
        .snapshots()
        .map((snap) => snap.docs
            .where((d) => d.data()['dismissed'] != true)
            .map((d) => AppNotification.fromFirestore(d.id, d.data()))
            .toList());
  }

  @override
  Future<void> markNotificationRead(String notifId) async {
    if (Firebase.apps.isEmpty) return;
    await _db
        .collection('notifications')
        .doc(notifId)
        .update({'read': true});
  }

  @override
  Future<void> markAllNotificationsRead(String uid) async {
    if (uid.isEmpty || Firebase.apps.isEmpty) return;
    final snap = await _db
        .collection('notifications')
        .where('recipientUid', isEqualTo: uid)
        .where('read', isEqualTo: false)
        .limit(500)
        .get();
    final docs = snap.docs;
    for (var i = 0; i < docs.length; i += 450) {
      final batch = _db.batch();
      final end = (i + 450 < docs.length) ? i + 450 : docs.length;
      for (var j = i; j < end; j++) {
        batch.update(docs[j].reference, {'read': true});
      }
      await batch.commit();
    }
  }

  @override
  Future<void> dismissNotification(String notifId) async {
    if (Firebase.apps.isEmpty) return;
    await _db
        .collection('notifications')
        .doc(notifId)
        .update({'dismissed': true});
  }

  @override
  Stream<List<FaqItem>> watchFaqs() {
    if (Firebase.apps.isEmpty) return Stream.value(const []);
    return Stream.fromFuture(
      FirestoreQuotaGuard.getCollectionCached<FaqItem>(
        cacheKey: 'faqs_active',
        ttl: FirestoreCacheTtl.faqs,
        query: _db.collection('faqs').limit(100),
        mapSnapshot: (snap) {
          final list = snap.docs
              .where((d) => d.data()['active'] != false)
              .map((d) => FaqItem.fromFirestore(d.id, d.data()))
              .where((f) => f.question.isNotEmpty)
              .toList();
          list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
          return list;
        },
      ),
    );
  }

  @override
  Stream<List<SavedPaymentMethod>> watchPaymentMethods(String uid) {
    if (uid.isEmpty || Firebase.apps.isEmpty) return Stream.value(const []);
    return _db
        .collection('users')
        .doc(uid)
        .collection('payment_methods')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => SavedPaymentMethod.fromMap(d.id, d.data()))
            .toList());
  }

  @override
  Future<void> savePaymentMethod(String uid, SavedPaymentMethod method) async {
    final col = _db.collection('users').doc(uid).collection('payment_methods');
    final batch = _db.batch();
    if (method.isPrimary) {
      final all = await col.where('isPrimary', isEqualTo: true).get();
      for (final d in all.docs) {
        batch.update(d.reference, {'isPrimary': false});
      }
    }
    final ref = method.id.isEmpty ? col.doc() : col.doc(method.id);
    batch.set(ref, {
      ...method.toMap(),
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    });
    await batch.commit();
  }

  @override
  Future<void> deletePaymentMethod(String uid, String methodId) async {
    await _db
        .collection('users')
        .doc(uid)
        .collection('payment_methods')
        .doc(methodId)
        .delete();
  }

  @override
  Future<void> setPrimaryPaymentMethod(String uid, String methodId) async {
    final col = _db.collection('users').doc(uid).collection('payment_methods');
    final all = await col.get();
    final batch = _db.batch();
    for (final d in all.docs) {
      batch.update(d.reference, {'isPrimary': d.id == methodId});
    }
    await batch.commit();
  }

  @override
  Future<void> saveNotificationPreferences(
    String uid,
    NotificationPreferences prefs,
  ) async {
    if (uid.isEmpty || Firebase.apps.isEmpty) return;
    await _db.collection('users').doc(uid).set(
      {'notificationPrefs': prefs.toMap()},
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> submitKyc({
    required String uid,
    required String last4Digits,
    required Uint8List frontBytes,
    required Uint8List selfieBytes,
  }) async {
    // Upload documents under private Storage path `kyc/{uid}/...`
    final frontPath = await StorageService.uploadPrivateKycDoc(
      uid: uid,
      kind: 'aadhaar_front',
      bytes: frontBytes,
    );
    final selfiePath = await StorageService.uploadPrivateKycDoc(
      uid: uid,
      kind: 'selfie',
      bytes: selfieBytes,
    );

    // Send ONLY last 4 digits + Storage paths to backend API (never full Aadhaar).
    await _apiClient.post(
      '/kyc/submit',
      body: {
        'aadhaarLast4': last4Digits,
        'frontStoragePath': frontPath,
        'selfieStoragePath': selfiePath,
      },
    );
  }

  @override
  Future<void> submitSupportTicket({
    required String subject,
    required String message,
    String? bookingId,
  }) async {
    await _apiClient.post(
      '/support-tickets',
      body: {
        'subject': subject,
        'message': message,
        if (bookingId != null && bookingId.isNotEmpty) 'bookingId': bookingId,
      },
    );
  }
}
