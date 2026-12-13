import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../domain/provider_notification.dart';

abstract class ProviderNotificationRepository {
  Stream<List<ProviderNotification>> watchNotifications(String providerId);
  Future<void> markRead(String notificationId);
  Future<void> markAllRead(String providerId);
  Future<void> dismiss(String notificationId);
}

class FirestoreProviderNotificationRepository
    implements ProviderNotificationRepository {
  FirestoreProviderNotificationRepository([FirebaseFirestore? firestore])
      : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<ProviderNotification>> watchNotifications(String providerId) {
    if (providerId.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    return _db
        .collection('notifications')
        .where('recipientUid', isEqualTo: providerId)
        .orderBy('createdAt', descending: true)
        .limit(40)
        .snapshots()
        .map(
          (snap) => snap.docs
              .where((d) => d.data()['dismissed'] != true)
              .map((d) => ProviderNotification.fromFirestore(d.id, d.data()))
              .toList(),
        );
  }

  @override
  Future<void> markRead(String notificationId) async {
    if (Firebase.apps.isEmpty || notificationId.isEmpty) return;
    await _db
        .collection('notifications')
        .doc(notificationId)
        .update({'read': true});
  }

  @override
  Future<void> markAllRead(String providerId) async {
    if (providerId.isEmpty || Firebase.apps.isEmpty) return;
    final snap = await _db
        .collection('notifications')
        .where('recipientUid', isEqualTo: providerId)
        .where('read', isEqualTo: false)
        .get();
    final batch = _db.batch();
    for (final doc in snap.docs) {
      batch.update(doc.reference, {'read': true});
    }
    await batch.commit();
  }

  @override
  Future<void> dismiss(String notificationId) async {
    if (Firebase.apps.isEmpty || notificationId.isEmpty) return;
    await _db
        .collection('notifications')
        .doc(notificationId)
        .update({'dismissed': true});
  }
}
