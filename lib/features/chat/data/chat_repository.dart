import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../core/services/api_client.dart';
import '../domain/chat_models.dart';

/// Swappable Chat repository interface powered by Firestore streams & Render moderation endpoints.
abstract class ChatRepository {
  Stream<List<SupportConversation>> watchConversations(String currentUid);
  Stream<SupportConversation?> watchConversationById(
    String conversationId, {
    required String currentUid,
  });
  Stream<List<SupportChatMessage>> watchMessages(
    String conversationId, {
    required String currentUid,
  });
  Future<String> startOrGetChat({
    required String providerId,
    String? productId,
    String? bookingId,
    String? productTitle,
  });
  Future<void> sendMessage({
    required String conversationId,
    required String currentUid,
    required List<String> participants,
    required String text,
  });
  Future<void> markConversationRead({
    required String conversationId,
    required String currentUid,
  });
  Future<void> reportChat({
    required String conversationId,
    required String reason,
  });
}

class FirestoreApiChatRepository implements ChatRepository {
  FirestoreApiChatRepository(this._apiClient, [FirebaseFirestore? firestore])
      : _firestore = firestore;

  final ApiClient _apiClient;
  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<SupportConversation>> watchConversations(String currentUid) {
    if (currentUid.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    return _db
        .collection('chats')
        .where('participants', arrayContains: currentUid)
        .orderBy('lastMessageAt', descending: true)
        .limit(50)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(
                (doc) => SupportConversation.fromFirestore(
                  doc.id,
                  doc.data(),
                  currentUid: currentUid,
                ),
              )
              .toList(),
        );
  }

  @override
  Stream<SupportConversation?> watchConversationById(
    String conversationId, {
    required String currentUid,
  }) {
    if (conversationId.isEmpty || currentUid.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(null);
    }
    return _db
        .collection('chats')
        .doc(conversationId)
        .snapshots()
        .map((doc) {
      final data = doc.data();
      if (!doc.exists || data == null) return null;
      return SupportConversation.fromFirestore(
        doc.id,
        data,
        currentUid: currentUid,
      );
    });
  }

  @override
  Stream<List<SupportChatMessage>> watchMessages(
    String conversationId, {
    required String currentUid,
  }) {
    if (conversationId.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    return _db
        .collection('chats')
        .doc(conversationId)
        .collection('messages')
        .orderBy('createdAt', descending: false)
        .limit(100)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(
                (doc) => SupportChatMessage.fromFirestore(
                  doc.id,
                  conversationId,
                  doc.data(),
                  currentUid: currentUid,
                ),
              )
              .toList(),
        );
  }

  @override
  Future<String> startOrGetChat({
    required String providerId,
    String? productId,
    String? bookingId,
    String? productTitle,
  }) async {
    final res = await _apiClient.post(
      '/chats/start',
      body: {
        'providerId': providerId,
        if (productId != null && productId.isNotEmpty) 'productId': productId,
        if (bookingId != null && bookingId.isNotEmpty) 'bookingId': bookingId,
        if (productTitle != null && productTitle.isNotEmpty)
          'productTitle': productTitle,
      },
    );
    return res['id']?.toString() ?? '';
  }

  @override
  Future<void> sendMessage({
    required String conversationId,
    required String currentUid,
    required List<String> participants,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty ||
        conversationId.isEmpty ||
        currentUid.isEmpty ||
        Firebase.apps.isEmpty) {
      return;
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final chatRef = _db.collection('chats').doc(conversationId);
    final msgRef = chatRef.collection('messages').doc();

    final unreadUpdate = <String, dynamic>{
      'unreadCounts.$currentUid': 0,
    };
    for (final p in participants) {
      if (p.isNotEmpty && p != currentUid) {
        unreadUpdate['unreadCounts.$p'] = FieldValue.increment(1);
      }
    }

    final batch = _db.batch();
    batch.set(msgRef, {
      'senderUid': currentUid,
      'text': trimmed,
      'createdAt': nowIso,
      'deliveredTo': [currentUid],
      'readBy': [currentUid],
    });
    batch.update(chatRef, {
      'lastMessage': trimmed,
      'lastMessageAt': nowIso,
      'lastSenderUid': currentUid,
      ...unreadUpdate,
    });
    await batch.commit();
  }

  @override
  Future<void> markConversationRead({
    required String conversationId,
    required String currentUid,
  }) async {
    if (conversationId.isEmpty ||
        currentUid.isEmpty ||
        Firebase.apps.isEmpty) {
      return;
    }
    final chatRef = _db.collection('chats').doc(conversationId);
    try {
      await chatRef.update({'unreadCounts.$currentUid': 0});
      final latest = await chatRef
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(20)
          .get();
      final batch = _db.batch();
      var hasUpdates = false;
      for (final doc in latest.docs) {
        final data = doc.data();
        final sender = data['senderUid']?.toString() ?? '';
        final readBy = (data['readBy'] as List?)?.cast<dynamic>() ?? const [];
        if (sender != currentUid && !readBy.contains(currentUid)) {
          batch.update(doc.reference, {
            'readBy': FieldValue.arrayUnion([currentUid]),
            'deliveredTo': FieldValue.arrayUnion([currentUid]),
          });
          hasUpdates = true;
        }
      }
      if (hasUpdates) {
        await batch.commit();
      }
    } catch (_) {
      // Ignore transient offline errors while marking read.
    }
  }

  @override
  Future<void> reportChat({
    required String conversationId,
    required String reason,
  }) async {
    await _apiClient.post(
      '/chats/$conversationId/report',
      body: {'reason': reason.trim()},
    );
  }
}
