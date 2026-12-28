import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'runtime_config_provider.dart';

/// Lightweight global mirror read by non-widget handlers (such as FCM taps).
abstract final class MaintenanceStateHolder {
  static bool isActive = false;
}

enum MaintenanceCheckResult {
  maintenanceOn,
  maintenanceOff,
  offline,
}

class MaintenanceState {
  const MaintenanceState({
    this.enabled = false,
    this.message = kDefaultMaintenanceMessage,
    this.isChecking = false,
    this.offlineError = false,
    this.feedbackMessage,
  });

  final bool enabled;
  final String message;
  final bool isChecking;
  final bool offlineError;
  final String? feedbackMessage;

  MaintenanceState copyWith({
    bool? enabled,
    String? message,
    bool? isChecking,
    bool? offlineError,
    String? feedbackMessage,
    bool clearFeedback = false,
  }) {
    return MaintenanceState(
      enabled: enabled ?? this.enabled,
      message: message ?? this.message,
      isChecking: isChecking ?? this.isChecking,
      offlineError: offlineError ?? this.offlineError,
      feedbackMessage:
          clearFeedback ? null : (feedbackMessage ?? this.feedbackMessage),
    );
  }
}

/// Real-time listener on `app_config/public` (1 read on start, 0 while idle on Spark Free Plan).
/// Never enables Maintenance Mode when the device is offline or status cannot be fetched.
class MaintenanceNotifier extends Notifier<MaintenanceState> {
  MaintenanceNotifier({this.attachFirebase = true});

  final bool attachFirebase;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;

  @override
  MaintenanceState build() {
    MaintenanceStateHolder.isActive = false;
    ref.onDispose(() {
      unawaited(_sub?.cancel());
      _sub = null;
      MaintenanceStateHolder.isActive = false;
    });
    if (attachFirebase) {
      _subscribe();
    }
    return const MaintenanceState();
  }

  void _setEnabled(bool enabled, String message, {bool offline = false}) {
    final cleanedMsg =
        message.trim().isNotEmpty ? message.trim() : kDefaultMaintenanceMessage;
    MaintenanceStateHolder.isActive = enabled;
    state = state.copyWith(
      enabled: enabled,
      message: cleanedMsg,
      isChecking: false,
      offlineError: offline,
      clearFeedback: !enabled,
    );
  }

  void _subscribe() {
    if (Firebase.apps.isEmpty) return;
    final docRef =
        FirebaseFirestore.instance.collection('app_config').doc('public');

    _sub = docRef.snapshots(includeMetadataChanges: false).listen(
      (snap) {
        if (!ref.mounted) return;
        if (!snap.exists || snap.data() == null) {
          if (!snap.metadata.isFromCache) {
            _setEnabled(false, kDefaultMaintenanceMessage, offline: false);
          }
          return;
        }
        final data = snap.data()!;
        final flag = data['emergencyMaintenance'] as bool? ?? false;
        final msg =
            data['maintenanceMessage']?.toString() ?? kDefaultMaintenanceMessage;

        // Avoid flipping ON from a stale local cache snapshot while offline.
        if (snap.metadata.isFromCache && !state.enabled && flag) {
          return;
        }
        _setEnabled(flag, msg, offline: false);
      },
      onError: (Object err) {
        debugPrint('MaintenanceNotifier listener error: $err');
        // Never switch to Maintenance page when status cannot be fetched.
        if (ref.mounted) {
          state = state.copyWith(
            isChecking: false,
            offlineError: true,
          );
        }
      },
    );
  }

  /// Explicitly checks server status on splash startup, app resume, and Retry tap.
  Future<MaintenanceCheckResult> refreshFromServer({
    bool fromRetryButton = false,
  }) async {
    if (!attachFirebase || Firebase.apps.isEmpty) {
      return state.enabled
          ? MaintenanceCheckResult.maintenanceOn
          : MaintenanceCheckResult.maintenanceOff;
    }

    if (ref.mounted) {
      state = state.copyWith(
        isChecking: true,
        clearFeedback: fromRetryButton,
      );
    }

    try {
      final docRef =
          FirebaseFirestore.instance.collection('app_config').doc('public');
      final snap = await docRef
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 6));

      final data = snap.data() ?? const <String, dynamic>{};
      final flag = data['emergencyMaintenance'] as bool? ?? false;
      final msg =
          data['maintenanceMessage']?.toString() ?? kDefaultMaintenanceMessage;

      if (!ref.mounted) {
        return flag
            ? MaintenanceCheckResult.maintenanceOn
            : MaintenanceCheckResult.maintenanceOff;
      }

      _setEnabled(flag, msg, offline: false);
      if (fromRetryButton && flag) {
        state = state.copyWith(
          feedbackMessage:
              'Still under maintenance. Please try again in a few minutes.',
        );
      }
      return flag
          ? MaintenanceCheckResult.maintenanceOn
          : MaintenanceCheckResult.maintenanceOff;
    } catch (err) {
      debugPrint('MaintenanceNotifier server check failed: $err');
      if (ref.mounted) {
        state = state.copyWith(
          isChecking: false,
          offlineError: true,
          feedbackMessage: fromRetryButton
              ? 'No internet connection. Please check your connection and try again.'
              : null,
        );
      }
      return MaintenanceCheckResult.offline;
    }
  }

  @visibleForTesting
  void applyForTest({
    required bool enabled,
    String? message,
    bool offlineError = false,
    String? feedbackMessage,
  }) {
    MaintenanceStateHolder.isActive = enabled;
    state = MaintenanceState(
      enabled: enabled,
      message: (message != null && message.trim().isNotEmpty)
          ? message.trim()
          : kDefaultMaintenanceMessage,
      offlineError: offlineError,
      feedbackMessage: feedbackMessage,
    );
  }
}

final maintenanceProvider =
    NotifierProvider<MaintenanceNotifier, MaintenanceState>(
  MaintenanceNotifier.new,
);
