
import 'dart:async';
import 'dart:convert';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../config/app_backend_config.dart';
import 'network_error.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ServerWakeupNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setWakingUp(bool waking) {
    state = waking;
  }
}

/// Exposes whether an API call is currently retrying through a Render cold start.
final serverWakeupProvider = NotifierProvider<ServerWakeupNotifier, bool>(
  ServerWakeupNotifier.new,
);

/// Authenticated HTTP client for the Rentiq Render API with cold-start retries & Firebase ID token injection.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    this.onWakeupChanged,
  }) : _client = httpClient ?? http.Client();

  final http.Client _client;
  final void Function(bool waking)? onWakeupChanged;

  Future<Map<String, String>> _buildHeaders({bool authenticated = true}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (Firebase.apps.isNotEmpty) {
      if (authenticated) {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          final idToken = await user.getIdToken();
          if (idToken != null && idToken.isNotEmpty) {
            headers['Authorization'] = 'Bearer $idToken';
          }
        }
      }
      try {
        final appCheckToken = await FirebaseAppCheck.instance.getToken();
        if (appCheckToken != null && appCheckToken.isNotEmpty) {
          headers['X-Firebase-AppCheck'] = appCheckToken;
        }
      } catch (_) {
        // App Check token may be unavailable on emulators/dev builds before native keys are registered.
      }
    }
    return headers;
  }

  Future<Map<String, dynamic>> get(
    String path, {
    bool authenticated = true,
  }) =>
      _request('GET', path, authenticated: authenticated);

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    bool authenticated = true,
  }) =>
      _request('POST', path, body: body, authenticated: authenticated);

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
    bool authenticated = true,
  }) =>
      _request('PATCH', path, body: body, authenticated: authenticated);

  Future<Map<String, dynamic>> delete(
    String path, {
    bool authenticated = true,
  }) =>
      _request('DELETE', path, authenticated: authenticated);

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    required bool authenticated,
  }) async {
    final uri = Uri.parse('${AppBackendConfig.apiBaseUrl}$path');
    final encodedBody = body == null ? null : jsonEncode(body);
    final maxAttempts = AppBackendConfig.coldStartBackoff.length + 1;

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        if (attempt > 0) {
          onWakeupChanged?.call(true);
        }
        final headers = await _buildHeaders(authenticated: authenticated);
        final req = http.Request(method, uri)..headers.addAll(headers);
        if (encodedBody != null) {
          req.body = encodedBody;
        }
        final streamed =
            await _client.send(req).timeout(AppBackendConfig.apiTimeout);
        final resp = await http.Response.fromStream(streamed);

        if (_isTransientGatewayStatus(resp.statusCode) &&
            attempt < maxAttempts - 1) {
          await Future<void>.delayed(AppBackendConfig.coldStartBackoff[attempt]);
          continue;
        }

        onWakeupChanged?.call(false);
        return _parseResponse(resp);
      } on TimeoutException {
        if (attempt < maxAttempts - 1) {
          await Future<void>.delayed(AppBackendConfig.coldStartBackoff[attempt]);
          continue;
        }
        onWakeupChanged?.call(false);
        throw const ApiException(
          'Server took too long to wake up. Please try again in a moment.',
        );
      } catch (err) {
        if (err is http.ClientException || isSocketNetworkError(err)) {
          if (attempt < maxAttempts - 1) {
            await Future<void>.delayed(AppBackendConfig.coldStartBackoff[attempt]);
            continue;
          }
          onWakeupChanged?.call(false);
          throw const ApiException(
            'Unable to reach server. Check your internet connection and retry.',
          );
        }
        onWakeupChanged?.call(false);
        rethrow;
      }
    }

    onWakeupChanged?.call(false);
    throw const ApiException('Request failed after retries.');
  }

  bool _isTransientGatewayStatus(int code) =>
      code == 502 || code == 503 || code == 504;

  Map<String, dynamic> _parseResponse(http.Response resp) {
    Map<String, dynamic> decoded = {};
    if (resp.body.isNotEmpty) {
      final raw = jsonDecode(resp.body);
      if (raw is Map<String, dynamic>) {
        decoded = raw;
      }
    }
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return decoded;
    }
    final msg = decoded['detail']?.toString() ??
        decoded['error']?.toString() ??
        decoded['message']?.toString() ??
        'Request failed (${resp.statusCode})';
    throw ApiException(msg, statusCode: resp.statusCode);
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    onWakeupChanged: (waking) =>
        ref.read(serverWakeupProvider.notifier).setWakingUp(waking),
  );
});
