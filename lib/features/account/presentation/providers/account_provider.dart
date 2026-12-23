import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/services/api_client.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/account_repository.dart';
import '../../domain/account_models.dart';

final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return FirestoreApiAccountRepository(ref.read(apiClientProvider));
});

final notificationsStreamProvider = StreamProvider<List<AppNotification>>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  return ref.read(accountRepositoryProvider).watchNotifications(uid);
});

class NotificationsNotifier extends AsyncNotifier<List<AppNotification>> {
  @override
  FutureOr<List<AppNotification>> build() {
    return ref.watch(notificationsStreamProvider.future);
  }

  Future<void> markRead(String id) async {
    final current = state.value;
    if (current != null) {
      state = AsyncData([
        for (final n in current)
          if (n.id == id) n.copyWith(isRead: true) else n,
      ]);
    }
    await ref.read(accountRepositoryProvider).markNotificationRead(id);
  }

  Future<void> markAllRead() async {
    final current = state.value;
    if (current != null) {
      state = AsyncData([
        for (final n in current) n.copyWith(isRead: true),
      ]);
    }
    final uid = ref.read(authProvider).currentUser.id;
    await ref.read(accountRepositoryProvider).markAllNotificationsRead(uid);
  }

  Future<void> dismiss(String id) async {
    final current = state.value;
    if (current != null) {
      state = AsyncData([
        for (final n in current)
          if (n.id != id) n,
      ]);
    }
    await ref.read(accountRepositoryProvider).dismissNotification(id);
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, List<AppNotification>>(
  NotificationsNotifier.new,
);

final faqsProvider = StreamProvider<List<FaqItem>>((ref) {
  return ref.read(accountRepositoryProvider).watchFaqs();
});

/// Lightweight support ticket model loaded live from `support_tickets`.
class SupportTicketItem {
  const SupportTicketItem({
    required this.id,
    required this.subject,
    required this.message,
    required this.status,
    required this.createdAt,
    this.bookingId = '',
    this.adminReply = '',
  });

  final String id;
  final String subject;
  final String message;
  final String status;
  final DateTime createdAt;
  final String bookingId;
  final String adminReply;

  bool get isActive {
    final s = status.toLowerCase();
    return s == 'open' || s == 'in_progress' || s == 'pending';
  }

  String get statusLabel => switch (status.toLowerCase()) {
        'in_progress' => 'In Progress',
        'resolved' => 'Resolved',
        'closed' => 'Closed',
        _ => 'Open',
      };

  factory SupportTicketItem.fromFirestore(String id, Map<String, dynamic> map) {
    return SupportTicketItem(
      id: id,
      subject: map['subject']?.toString() ?? 'Support Ticket',
      message: map['message']?.toString() ?? '',
      status: map['status']?.toString() ?? 'open',
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      bookingId: map['bookingId']?.toString() ?? '',
      adminReply: map['adminReply']?.toString() ?? '',
    );
  }
}

/// Streams all support tickets belonging to the logged-in user (newest first).
final supportTicketsProvider = StreamProvider<List<SupportTicketItem>>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  if (uid.isEmpty || Firebase.apps.isEmpty) {
    return Stream.value(const []);
  }
  return FirebaseFirestore.instance
      .collection('support_tickets')
      .where('userId', isEqualTo: uid)
      .snapshots()
      .map((snap) {
    final list = snap.docs
        .map((d) => SupportTicketItem.fromFirestore(d.id, d.data()))
        .toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  });
});

class PaymentMethodsNotifier extends Notifier<List<SavedPaymentMethod>> {
  StreamSubscription<List<SavedPaymentMethod>>? _sub;

  @override
  List<SavedPaymentMethod> build() {
    final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
    unawaited(_sub?.cancel());
    if (uid.isNotEmpty) {
      _sub = ref
          .read(accountRepositoryProvider)
          .watchPaymentMethods(uid)
          .listen((items) {
        state = items;
      });
    }
    ref.onDispose(() {
      unawaited(_sub?.cancel());
    });
    return const [];
  }

  Future<void> setPrimary(String id) async {
    final uid = ref.read(authProvider).currentUser.id;
    if (uid.isEmpty) return;
    await ref
        .read(accountRepositoryProvider)
        .setPrimaryPaymentMethod(uid, id);
  }

  Future<void> addMethod(SavedPaymentMethod method) async {
    final uid = ref.read(authProvider).currentUser.id;
    if (uid.isEmpty) return;
    await ref.read(accountRepositoryProvider).savePaymentMethod(uid, method);
  }

  Future<void> removeMethod(String id) async {
    final uid = ref.read(authProvider).currentUser.id;
    if (uid.isEmpty) return;
    await ref.read(accountRepositoryProvider).deletePaymentMethod(uid, id);
  }
}

final paymentMethodsProvider =
    NotifierProvider<PaymentMethodsNotifier, List<SavedPaymentMethod>>(
  PaymentMethodsNotifier.new,
);

/// Single shared listener for `users/{uid}` reused by both NotificationPreferences
/// and KycNotifier so the client never opens duplicate Firestore listeners on the same doc.
final userDocStreamProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  if (uid.isEmpty || Firebase.apps.isEmpty) {
    return Stream.value(null);
  }
  return FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((snap) => snap.data());
});

class NotificationPreferencesNotifier extends Notifier<NotificationPreferences> {
  static const String _kReturnKey = 'settings_notif_return_reminders';
  static const String _kDeliveryKey = 'settings_notif_delivery_updates';
  static const String _kPromoKey = 'settings_notif_promotional_alerts';

  String _boundUid = '';

  String _scopedKey(String base, String uid) =>
      uid.isEmpty ? base : '${base}_$uid';

  @override
  NotificationPreferences build() {
    final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
    _boundUid = uid;
    unawaited(loadLocalCache(uid));
    if (uid.isEmpty) {
      return const NotificationPreferences();
    }
    ref.listen<AsyncValue<Map<String, dynamic>?>>(userDocStreamProvider,
        (_, next) {
      final prefsMap =
          (next.value?['notificationPrefs'] as Map?)?.cast<String, dynamic>();
      if (prefsMap != null) {
        final parsed = NotificationPreferences.fromMap(prefsMap);
        state = parsed;
        unawaited(_persistLocal(uid, parsed));
      }
    });
    final initialMap =
        (ref.read(userDocStreamProvider).value?['notificationPrefs'] as Map?)
            ?.cast<String, dynamic>();
    if (initialMap != null) {
      return NotificationPreferences.fromMap(initialMap);
    }
    return const NotificationPreferences();
  }

  Future<void> loadLocalCache([String? explicitUid]) async {
    final uid = explicitUid ?? _boundUid;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (explicitUid == null && _boundUid != uid) return;
      state = NotificationPreferences(
        returnReminders:
            prefs.getBool(_scopedKey(_kReturnKey, uid)) ?? state.returnReminders,
        deliveryUpdates:
            prefs.getBool(_scopedKey(_kDeliveryKey, uid)) ?? state.deliveryUpdates,
        promotionalAlerts:
            prefs.getBool(_scopedKey(_kPromoKey, uid)) ?? state.promotionalAlerts,
      );
    } catch (_) {}
  }

  Future<void> _persistLocal(String uid, NotificationPreferences next) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_scopedKey(_kReturnKey, uid), next.returnReminders);
      await prefs.setBool(_scopedKey(_kDeliveryKey, uid), next.deliveryUpdates);
      await prefs.setBool(_scopedKey(_kPromoKey, uid), next.promotionalAlerts);
    } catch (_) {}
  }

  Future<void> _save(NotificationPreferences next) async {
    state = next;
    final uid = ref.read(authProvider).currentUser.id;
    await _persistLocal(uid, next);
    await ref
        .read(accountRepositoryProvider)
        .saveNotificationPreferences(uid, next);
  }

  Future<void> toggleReturnReminders(bool v) =>
      _save(state.copyWith(returnReminders: v));

  Future<void> toggleDeliveryUpdates(bool v) =>
      _save(state.copyWith(deliveryUpdates: v));

  Future<void> togglePromotionalAlerts(bool v) =>
      _save(state.copyWith(promotionalAlerts: v));
}

final notificationPreferencesProvider = NotifierProvider<
    NotificationPreferencesNotifier, NotificationPreferences>(
  NotificationPreferencesNotifier.new,
);

class KycNotifier extends Notifier<KycState> {
  @override
  KycState build() {
    final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
    if (uid.isEmpty) {
      return const KycState();
    }
    ref.listen<AsyncValue<Map<String, dynamic>?>>(userDocStreamProvider,
        (_, next) {
      final data = next.value;
      if (data == null) return;
      state = state.copyWith(
        aadhaarLast4: data['aadhaarLast4']?.toString() ?? '',
        status: KycState.parseStatus(data['kycStatus']?.toString()),
        rejectionReason: data['kycRejectedReason']?.toString() ?? '',
      );
    });
    final initial = ref.read(userDocStreamProvider).value;
    if (initial != null) {
      return KycState(
        aadhaarLast4: initial['aadhaarLast4']?.toString() ?? '',
        status: KycState.parseStatus(initial['kycStatus']?.toString()),
        rejectionReason: initial['kycRejectedReason']?.toString() ?? '',
      );
    }
    return const KycState();
  }

  void setAadhaarLast4Preview(String digits) {
    final clean = digits.replaceAll(RegExp(r'\D'), '');
    if (clean.length >= 4) {
      state = state.copyWith(
        aadhaarLast4: clean.substring(clean.length - 4),
      );
    } else {
      state = state.copyWith(aadhaarLast4: '');
    }
  }

  void setAadhaarFront(Uint8List bytes) {
    state = state.copyWith(aadhaarFrontBytes: bytes);
  }

  void setSelfie(Uint8List bytes) {
    state = state.copyWith(selfieBytes: bytes);
  }

  void clearAadhaarFront() {
    state = state.copyWith(clearAadhaarFront: true);
  }

  void clearSelfie() {
    state = state.copyWith(clearSelfie: true);
  }

  Future<void> submitKyc({required String rawAadhaarDigits}) async {
    final digits = rawAadhaarDigits.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 12) {
      throw ArgumentError('Please enter a valid 12-digit Aadhaar number.');
    }
    final front = state.aadhaarFrontBytes;
    final selfie = state.selfieBytes;
    if (front == null || selfie == null) {
      throw ArgumentError('Both Aadhaar front and selfie photos are required.');
    }

    final last4 = digits.substring(8);
    final uid = ref.read(authProvider).currentUser.id;
    state = state.copyWith(
      aadhaarLast4: last4,
      isSubmitting: true,
    );
    try {
      await ref.read(accountRepositoryProvider).submitKyc(
            uid: uid,
            last4Digits: last4,
            frontBytes: front,
            selfieBytes: selfie,
          );
      state = state.copyWith(
        status: KycVerificationStatus.pending,
        isSubmitting: false,
      );
    } finally {
      if (state.isSubmitting) {
        state = state.copyWith(isSubmitting: false);
      }
    }
  }
}

final kycProvider = NotifierProvider<KycNotifier, KycState>(
  KycNotifier.new,
);
