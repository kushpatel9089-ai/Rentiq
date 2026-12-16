import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../data/provider_notification_repository.dart';
import '../domain/provider_notification.dart';

final providerNotificationRepositoryProvider =
    Provider<ProviderNotificationRepository>((ref) {
  return FirestoreProviderNotificationRepository();
});

final _providerNotificationsStream =
    StreamProvider<List<ProviderNotification>>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  return ref
      .watch(providerNotificationRepositoryProvider)
      .watchNotifications(uid);
});

class ProviderNotificationsNotifier
    extends AsyncNotifier<List<ProviderNotification>> {
  @override
  FutureOr<List<ProviderNotification>> build() {
    return ref.watch(_providerNotificationsStream.future);
  }

  Future<void> markRead(String id) async {
    final current = state.value;
    if (current != null) {
      state = AsyncData([
        for (final n in current)
          if (n.id == id) n.copyWith(isRead: true) else n,
      ]);
    }
    await ref.read(providerNotificationRepositoryProvider).markRead(id);
  }

  Future<void> markAllRead() async {
    final current = state.value;
    if (current != null) {
      state = AsyncData([
        for (final n in current) n.copyWith(isRead: true),
      ]);
    }
    final uid = ref.read(authProvider).currentUser.id;
    await ref.read(providerNotificationRepositoryProvider).markAllRead(uid);
  }

  Future<void> dismiss(String id) async {
    final current = state.value;
    if (current != null) {
      state = AsyncData([
        for (final n in current)
          if (n.id != id) n,
      ]);
    }
    await ref.read(providerNotificationRepositoryProvider).dismiss(id);
  }
}

final providerNotificationsProvider = AsyncNotifierProvider<
    ProviderNotificationsNotifier, List<ProviderNotification>>(
  ProviderNotificationsNotifier.new,
);
