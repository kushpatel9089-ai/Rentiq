import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../models/provider_order.dart';

final _providerBookingsStreamProvider =
    StreamProvider<List<Map<String, dynamic>>>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  if (uid.isEmpty || Firebase.apps.isEmpty) {
    return Stream.value(const []);
  }
  return FirebaseFirestore.instance
      .collection('bookings')
      .where('providerId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => <String, dynamic>{...d.data(), 'id': d.id})
          .toList());
});

class OrdersState {
  const OrdersState({
    this.requests = const [],
    this.orders = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  final List<RentalRequestItem> requests;
  final List<ProviderOrder> orders;
  final bool isLoading;
  final String? errorMessage;

  int get pendingRequestCount =>
      requests.where((r) => r.status == RentalRequestStatus.pending).length;

  int get activeOrderCount => orders
      .where((o) =>
          o.stage == OrderStage.readyForHandover || o.stage == OrderStage.inUse)
      .length;

  OrdersState copyWith({
    List<RentalRequestItem>? requests,
    List<ProviderOrder>? orders,
    bool? isLoading,
    String? errorMessage,
  }) {
    return OrdersState(
      requests: requests ?? this.requests,
      orders: orders ?? this.orders,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

class OrdersNotifier extends Notifier<OrdersState> {
  String _boundUid = '';
  final Map<String, List<bool>> _localChecklistOverrides = {};

  @override
  OrdersState build() {
    final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
    if (uid != _boundUid) {
      _boundUid = uid;
      _localChecklistOverrides.clear();
    }
    final asyncBookings = ref.watch(_providerBookingsStreamProvider);
    return asyncBookings.when(
      loading: () => const OrdersState(isLoading: true),
      error: (err, _) => OrdersState(errorMessage: err.toString()),
      data: (docs) {
        final requests = <RentalRequestItem>[];
        final orders = <ProviderOrder>[];
        for (final doc in docs) {
          final id = doc['id']?.toString() ?? '';
          final stage = doc['stage']?.toString() ?? 'requested';
          requests.add(RentalRequestItem.fromBookingMap(id, doc));
          if (stage != 'requested' && stage != 'cancelled') {
            var order = ProviderOrder.fromBookingMap(id, doc);
            final override = _localChecklistOverrides[id];
            if (override != null &&
                override.length == order.checklistChecked.length) {
              order = order.copyWith(checklistChecked: override);
            }
            orders.add(order);
          }
        }
        return OrdersState(requests: requests, orders: orders);
      },
    );
  }

  Future<void> updateRequestStatus(
    String id,
    RentalRequestStatus nextStatus,
  ) async {
    final action = switch (nextStatus) {
      RentalRequestStatus.approved => 'confirm',
      RentalRequestStatus.declined => 'decline',
      RentalRequestStatus.pending => 'confirm',
    };
    await ref.read(apiClientProvider).patch(
          '/bookings/$id/status',
          body: {'action': action},
        );
  }

  void toggleChecklist(String orderId, int index) {
    final nextOrders = [
      for (final o in state.orders)
        if (o.id == orderId)
          () {
            final updatedChecks = [
              for (var i = 0; i < o.checklistChecked.length; i++)
                i == index ? !o.checklistChecked[i] : o.checklistChecked[i],
            ];
            _localChecklistOverrides[orderId] = updatedChecks;
            return o.copyWith(checklistChecked: updatedChecks);
          }()
        else
          o,
    ];
    state = state.copyWith(orders: nextOrders);
  }

  Future<void> confirmHandover(String orderId, String otp) async {
    await ref.read(apiClientProvider).patch(
          '/bookings/$orderId/status',
          body: {'action': 'handover_verify', 'otp': otp.trim()},
        );
  }

  Future<void> completeInspection({
    required String orderId,
    required InspectionCondition condition,
    required bool refundFull,
    required int damageFee,
    List<List<int>> photoBytesList = const [],
    List<String> existingPhotoUrls = const [],
  }) async {
    final condStr = switch (condition) {
      InspectionCondition.minorWear => 'minorWear',
      InspectionCondition.damaged => 'damaged',
      InspectionCondition.good => 'good',
    };
    final urls = <String>[...existingPhotoUrls];
    for (var i = 0; i < photoBytesList.length; i++) {
      final raw = photoBytesList[i];
      if (raw.isEmpty) continue;
      final url = await StorageService.uploadReturnPhoto(
        bookingId: orderId,
        bytes: raw is Uint8List ? raw : Uint8List.fromList(raw),
        index: i,
      );
      urls.add(url);
    }

    await ref.read(apiClientProvider).patch(
          '/bookings/$orderId/status',
          body: {
            'action': 'complete_return',
            'returnCondition': condStr,
            'returnPhotos': urls,
            'damageDeduction': refundFull ? 0 : damageFee,
          },
        );
  }

  void retry() {
    ref.invalidate(_providerBookingsStreamProvider);
  }
}

final ordersProvider = NotifierProvider<OrdersNotifier, OrdersState>(
  OrdersNotifier.new,
);
