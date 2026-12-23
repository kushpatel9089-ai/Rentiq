import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import '../config/app_backend_config.dart';
import 'api_client.dart';

/// Handles Firebase Cloud Messaging permissions, token sync, and tap routing.
class FcmService {
  FcmService(this._apiClient);

  final ApiClient _apiClient;
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<RemoteMessage>? _openedSub;
  bool _started = false;
  String _activeRole = 'user';
  void Function(String route)? _onNavigateRoute;

  Future<String?> getCurrentTokenSafe() async {
    if (Firebase.apps.isEmpty) return null;
    if (kIsWeb && AppBackendConfig.webVapidKey.isEmpty) return null;
    try {
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken(
        vapidKey: kIsWeb && AppBackendConfig.webVapidKey.isNotEmpty
            ? AppBackendConfig.webVapidKey
            : null,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> initializeForUser({
    required String role,
    required void Function(String route) onNavigateRoute,
  }) async {
    if (Firebase.apps.isEmpty) return;
    final messaging = FirebaseMessaging.instance;
    try {
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (kIsWeb && AppBackendConfig.webVapidKey.isEmpty) {
        return;
      }
      // ignore: deprecated_member_use
      final token = await messaging.getToken(
        vapidKey: kIsWeb && AppBackendConfig.webVapidKey.isNotEmpty
            ? AppBackendConfig.webVapidKey
            : null,
      );
      _activeRole = role;
      _onNavigateRoute = onNavigateRoute;
      if (token != null && token.isNotEmpty) {
        await _uploadToken(token, _activeRole);
      }

      if (!_started) {
        _started = true;
        // ignore: deprecated_member_use
        _tokenSub = messaging.onTokenRefresh.listen((newToken) {
          unawaited(_uploadToken(newToken, _activeRole));
        });
        _openedSub = FirebaseMessaging.onMessageOpenedApp.listen((msg) {
          final route = msg.data['route']?.toString();
          if (route != null && route.isNotEmpty && route.startsWith('/')) {
            _onNavigateRoute?.call(route);
          }
        });
        final initial = await messaging.getInitialMessage();
        final initRoute = initial?.data['route']?.toString();
        if (initRoute != null &&
            initRoute.isNotEmpty &&
            initRoute.startsWith('/')) {
          _onNavigateRoute?.call(initRoute);
        }
      }
    } catch (err) {
      debugPrint('FCM setup skipped: $err');
    }
  }

  Future<void> _uploadToken(String token, String role) async {
    if (Firebase.apps.isEmpty || FirebaseAuth.instance.currentUser == null) {
      return;
    }
    try {
      await _apiClient.post(
        '/users/fcm-token',
        body: {'token': token, 'role': role},
      );
    } catch (_) {
      // Non-fatal if token sync waits for connectivity.
    }
  }

  Future<void> deleteLocalTokenSafe() async {
    if (Firebase.apps.isEmpty || kIsWeb) return;
    try {
      await FirebaseMessaging.instance
          .unregister()
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  void dispose() {
    unawaited(_tokenSub?.cancel());
    unawaited(_openedSub?.cancel());
  }
}
