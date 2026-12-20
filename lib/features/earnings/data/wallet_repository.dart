import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../core/services/api_client.dart';
import '../domain/withdrawal_models.dart';

abstract class WalletRepository {
  Stream<Map<String, dynamic>> watchWallet(String providerId);
  Stream<List<Map<String, dynamic>>> watchLedger(String providerId);
  Stream<List<WithdrawalRecord>> watchWithdrawals(String providerId);
  Future<WithdrawalRecord> requestWithdrawal({
    required int amount,
    required String destination,
    required PayoutDestinationKind kind,
  });
}

class FirestoreApiWalletRepository implements WalletRepository {
  FirestoreApiWalletRepository(this._apiClient, [FirebaseFirestore? firestore])
      : _firestore = firestore;

  final ApiClient _apiClient;
  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<Map<String, dynamic>> watchWallet(String providerId) {
    if (providerId.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(const {});
    }
    return _db
        .collection('wallets')
        .doc(providerId)
        .snapshots()
        .map((snap) => snap.data() ?? const <String, dynamic>{});
  }

  @override
  Stream<List<Map<String, dynamic>>> watchLedger(String providerId) {
    if (providerId.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    return _db
        .collection('wallets')
        .doc(providerId)
        .collection('ledger')
        .orderBy('createdAt', descending: true)
        .limit(40)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => <String, dynamic>{...d.data(), 'id': d.id})
              .toList(),
        );
  }

  @override
  Stream<List<WithdrawalRecord>> watchWithdrawals(String providerId) {
    if (providerId.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    return _db
        .collection('withdrawals')
        .where('providerId', isEqualTo: providerId)
        .orderBy('createdAt', descending: true)
        .limit(40)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => WithdrawalRecord.fromMap(d.data(), id: d.id))
              .toList(),
        );
  }

  @override
  Future<WithdrawalRecord> requestWithdrawal({
    required int amount,
    required String destination,
    required PayoutDestinationKind kind,
  }) async {
    final res = await _apiClient.post(
      '/withdrawals',
      retry: false, // Non-idempotent financial mutation; avoid duplicate withdrawals on timeout.
      body: {
        'amount': amount,
        'destinationKind': kind == PayoutDestinationKind.upi ? 'upi' : 'bank',
      },
    );
    return WithdrawalRecord.fromMap(res);
  }
}
