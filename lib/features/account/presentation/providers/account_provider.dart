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

class NotificationPreferencesNotifier extends Notifier<NotificationPreferences> {
  static const String _kReturnKey = 'settings_notif_return_reminders';
  static const String _kDeliveryKey = 'settings_notif_delivery_updates';
  static const String _kPromoKey = 'settings_notif_promotional_alerts';
  static const String _kSmsKey = 'settings_notif_sms_updates';

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;

  @override
  NotificationPreferences build() {
    final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
    unawaited(_sub?.cancel());
    unawaited(loadLocalCache());
    if (uid.isNotEmpty && Firebase.apps.isNotEmpty) {
      _sub = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .snapshots()
          .listen((snap) {
        final prefsMap =
            (snap.data()?['notificationPrefs'] as Map?)?.cast<String, dynamic>();
        if (prefsMap != null) {
          final parsed = NotificationPreferences.fromMap(prefsMap);
          state = parsed;
          unawaited(_persistLocal(parsed));
        }
      });
    }
    ref.onDispose(() {
      unawaited(_sub?.cancel());
    });
    return const NotificationPreferences();
  }

  Future<void> loadLocalCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = NotificationPreferences(
        returnReminders: prefs.getBool(_kReturnKey) ?? state.returnReminders,
        deliveryUpdates: prefs.getBool(_kDeliveryKey) ?? state.deliveryUpdates,
        promotionalAlerts:
            prefs.getBool(_kPromoKey) ?? state.promotionalAlerts,
        smsUpdates: prefs.getBool(_kSmsKey) ?? state.smsUpdates,
      );
    } catch (_) {}
  }

  Future<void> _persistLocal(NotificationPreferences next) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kReturnKey, next.returnReminders);
      await prefs.setBool(_kDeliveryKey, next.deliveryUpdates);
      await prefs.setBool(_kPromoKey, next.promotionalAlerts);
      await prefs.setBool(_kSmsKey, next.smsUpdates);
    } catch (_) {}
  }

  Future<void> _save(NotificationPreferences next) async {
    state = next;
    await _persistLocal(next);
    final uid = ref.read(authProvider).currentUser.id;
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

  Future<void> toggleSmsUpdates(bool v) =>
      _save(state.copyWith(smsUpdates: v));
}

final notificationPreferencesProvider = NotifierProvider<
    NotificationPreferencesNotifier, NotificationPreferences>(
  NotificationPreferencesNotifier.new,
);

/// Persisted UI language preference stored locally in SharedPreferences and Firestore.
class AppLanguageNotifier extends Notifier<AppLanguageOption> {
  static const String _kLanguageKey = 'settings_preferred_language';
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;

  @override
  AppLanguageOption build() {
    final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
    unawaited(_sub?.cancel());
    unawaited(loadLocalCache());
    if (uid.isNotEmpty && Firebase.apps.isNotEmpty) {
      _sub = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .snapshots()
          .listen((snap) {
        final raw = snap.data()?['preferredLanguage']?.toString();
        if (raw != null && raw.trim().isNotEmpty) {
          final parsed = AppLanguageOption.fromName(raw);
          state = parsed;
          unawaited(_persistLocal(parsed));
        }
      });
    }
    ref.onDispose(() {
      unawaited(_sub?.cancel());
    });
    return AppLanguageOption.english;
  }

  Future<void> loadLocalCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_kLanguageKey);
      if (saved != null && saved.isNotEmpty) {
        state = AppLanguageOption.fromName(saved);
      }
    } catch (_) {}
  }

  Future<void> _persistLocal(AppLanguageOption lang) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLanguageKey, lang.label);
    } catch (_) {}
  }

  Future<void> setLanguage(AppLanguageOption lang) async {
    state = lang;
    await _persistLocal(lang);
    final uid = ref.read(authProvider).currentUser.id;
    await ref
        .read(accountRepositoryProvider)
        .saveLanguagePreference(uid, lang.label);
  }
}

final appLanguageProvider =
    NotifierProvider<AppLanguageNotifier, AppLanguageOption>(
  AppLanguageNotifier.new,
);

class KycNotifier extends Notifier<KycState> {
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;

  @override
  KycState build() {
    final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
    unawaited(_sub?.cancel());
    if (uid.isNotEmpty && Firebase.apps.isNotEmpty) {
      _sub = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .snapshots()
          .listen((snap) {
        final data = snap.data();
        if (data == null) return;
        state = state.copyWith(
          aadhaarLast4: data['aadhaarLast4']?.toString() ?? '',
          status: KycState.parseStatus(data['kycStatus']?.toString()),
          rejectionReason: data['kycRejectedReason']?.toString() ?? '',
        );
      });
    }
    ref.onDispose(() {
      unawaited(_sub?.cancel());
    });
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
