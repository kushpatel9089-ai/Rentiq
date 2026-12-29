import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Recursively converts Firestore `Timestamp` and nested values into clean
/// UI-safe Dart types (`String` ISO dates, Maps, Lists) so every screen renders
/// live database values identically whether written as Timestamp or ISO string.
dynamic _normalizeValue(dynamic value) {
  if (value is Timestamp) return value.toDate().toUtc().toIso8601String();
  if (value is Map) {
    return value.map((k, v) => MapEntry(k.toString(), _normalizeValue(v)));
  }
  if (value is List) return value.map(_normalizeValue).toList();
  return value;
}

Map<String, dynamic> _docToMap(String id, Map<String, dynamic> raw) {
  final normalized = <String, dynamic>{};
  raw.forEach((k, v) => normalized[k] = _normalizeValue(v));
  normalized['id'] = id;
  return normalized;
}

int _compareNewestFirst(Map<String, dynamic> a, Map<String, dynamic> b) {
  String ts(Map<String, dynamic> m) =>
      (m['createdAt'] ?? m['bookedAt'] ?? m['updatedAt'] ?? m['at'] ?? '')
          .toString();
  return ts(b).compareTo(ts(a));
}

Stream<List<Map<String, dynamic>>> _streamCollection(
  String collection, {
  int limit = 200,
}) {
  if (Firebase.apps.isEmpty) {
    return Stream.value(const <Map<String, dynamic>>[]);
  }
  return FirebaseFirestore.instance
      .collection(collection)
      .limit(limit)
      .snapshots()
      .map((snap) {
        final rows = snap.docs.map((d) => _docToMap(d.id, d.data())).toList();
        rows.sort(_compareNewestFirst);
        return rows;
      });
}

Stream<Map<String, dynamic>> _streamDoc(String collection, String docId) {
  if (Firebase.apps.isEmpty) {
    return Stream.value(const <String, dynamic>{});
  }
  return FirebaseFirestore.instance
      .collection(collection)
      .doc(docId)
      .snapshots()
      .map((snap) {
        final data = snap.data();
        if (data == null) return const <String, dynamic>{};
        return _docToMap(snap.id, data);
      });
}

/// Real-time live streams across every Rentiq Admin screen.
/// All reads stay admin-gated by `firestore.rules` (`allow read: if isAdmin()`).
/// All writes/approvals still execute strictly on the Render API.
final liveBookingsProvider =
    StreamProvider<List<Map<String, dynamic>>>((_) => _streamCollection('bookings'));

final liveProductsProvider =
    StreamProvider<List<Map<String, dynamic>>>((_) => _streamCollection('products'));

final liveUsersProvider =
    StreamProvider<List<Map<String, dynamic>>>((_) => _streamCollection('users'));

final liveProvidersProvider =
    StreamProvider<List<Map<String, dynamic>>>((_) => _streamCollection('providers'));

final liveWithdrawalsProvider =
    StreamProvider<List<Map<String, dynamic>>>((_) => _streamCollection('withdrawals'));

final liveSupportTicketsProvider =
    StreamProvider<List<Map<String, dynamic>>>((_) => _streamCollection('support_tickets'));

final liveBannersProvider =
    StreamProvider<List<Map<String, dynamic>>>((_) => _streamCollection('banners', limit: 50));

final liveCategoriesProvider =
    StreamProvider<List<Map<String, dynamic>>>((_) => _streamCollection('categories', limit: 100));

final liveActivityLogsProvider =
    StreamProvider<List<Map<String, dynamic>>>((_) => _streamCollection('audit_logs', limit: 150));

final liveImpactDocProvider =
    StreamProvider<Map<String, dynamic>>((_) => _streamDoc('app_config', 'impact'));

final livePublicConfigDocProvider =
    StreamProvider<Map<String, dynamic>>((_) => _streamDoc('app_config', 'public'));

final liveSettingsGlobalDocProvider =
    StreamProvider<Map<String, dynamic>>((_) => _streamDoc('settings', 'global'));
