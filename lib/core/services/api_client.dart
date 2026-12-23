import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../config/app_backend_config.dart';
import 'network_error.dart';

enum ApiErrorKind {
  noInternet,
  wakingTimeout,
  serverError,
  invalidOtp,
  rateLimited,
  authError,
  validationError,
  unknown,
}

class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.kind = ApiErrorKind.unknown,
    this.technicalDetails,
  });

  final String message;
  final int? statusCode;
  final ApiErrorKind kind;
  final String? technicalDetails;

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

/// Authenticated HTTP client for the Rentiq Render API with connectivity checks,
/// 60s cold-start timeout, exponential backoff retries, and structured error mapping.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    this.onWakeupChanged,
    this.onSessionInvalidated,
  }) : _client = httpClient ?? http.Client();

  final http.Client _client;
  final void Function(bool waking)? onWakeupChanged;
  void Function(String reason)? onSessionInvalidated;

  static const Set<String> _terminalAuthErrorCodes = {
    'user-disabled',
    'user-not-found',
    'user-token-expired',
    'invalid-user-token',
    'requires-recent-login',
  };

  /// Non-blocking launch ping to wake Render's free tier early.
  Future<void> warmUp() async {
    try {
      await checkHealth();
    } catch (_) {
      // Launch warmup is strictly best-effort and never blocks UI startup.
    }
  }

  /// Calls `/health` and returns status + payload for startup warmup or debug diagnostics.
  Future<Map<String, dynamic>> checkHealth() async {
    final uri = Uri.parse(AppBackendConfig.healthUrl);
    developer.log('GET $uri', name: 'rentiq.api');
    final resp =
        await _client.get(uri).timeout(AppBackendConfig.apiTimeout);
    developer.log(
      'GET $uri -> ${resp.statusCode} ${resp.body}',
      name: 'rentiq.api',
    );
    Map<String, dynamic> decoded = {};
    if (resp.body.isNotEmpty) {
      final raw = jsonDecode(resp.body);
      if (raw is Map<String, dynamic>) {
        decoded = raw;
      }
    }
    return {
      'statusCode': resp.statusCode,
      'url': uri.toString(),
      ...decoded,
    };
  }

  Future<bool> _hasNetworkConnectivity() async {
    try {
      final results = await Connectivity().checkConnectivity();
      if (results.isEmpty) return false;
      return results.any((r) => r != ConnectivityResult.none);
    } on MissingPluginException {
      // Headless unit/widget tests may not register connectivity plugin channels.
      return true;
    } catch (_) {
      return true;
    }
  }

  Future<Map<String, String>> _buildHeaders({bool authenticated = true}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (Firebase.apps.isNotEmpty) {
      if (authenticated) {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          try {
            final idToken = await user.getIdToken();
            if (idToken != null && idToken.isNotEmpty) {
              headers['Authorization'] = 'Bearer $idToken';
            }
          } on FirebaseAuthException catch (err) {
            developer.log(
              'ID token refresh error (${err.code}): ${err.message}',
              name: 'rentiq.api',
            );
            if (_terminalAuthErrorCodes.contains(err.code)) {
              const msg =
                  'Your session has expired or your account was disabled. Please sign in again.';
              onSessionInvalidated?.call(msg);
              throw ApiException(
                msg,
                statusCode: 401,
                kind: ApiErrorKind.authError,
                technicalDetails: err.code,
              );
            }
          }
        }
      }
      try {
        final appCheckToken = await FirebaseAppCheck.instance
            .getToken()
            .timeout(const Duration(seconds: 3));
        if (appCheckToken != null && appCheckToken.isNotEmpty) {
          headers['X-Firebase-AppCheck'] = appCheckToken;
        }
      } catch (_) {
        // App Check token may be unavailable or slow on some builds; never stall API calls.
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
    bool retry = true,
  }) =>
      _request(
        'POST',
        path,
        body: body,
        authenticated: authenticated,
        retry: retry,
      );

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
    bool retry = true,
  }) async {
    final online = await _hasNetworkConnectivity();
    if (!online) {
      developer.log(
        '$method $path aborted: device reports no network connectivity.',
        name: 'rentiq.api',
      );
      throw const ApiException(
        'No internet connection. Please connect to Wi-Fi or mobile data and retry.',
        kind: ApiErrorKind.noInternet,
      );
    }

    final uri = Uri.parse('${AppBackendConfig.apiBaseUrl}$path');
    final encodedBody = body == null ? null : jsonEncode(body);
    final maxAttempts = retry ? AppBackendConfig.coldStartBackoff.length + 1 : 1;

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        if (attempt > 0) {
          onWakeupChanged?.call(true);
        }
        developer.log(
          '$method $uri (attempt ${attempt + 1}/$maxAttempts)',
          name: 'rentiq.api',
        );
        final headers = await _buildHeaders(authenticated: authenticated);
        final req = http.Request(method, uri)..headers.addAll(headers);
        if (encodedBody != null) {
          req.body = encodedBody;
        }
        final streamed =
            await _client.send(req).timeout(AppBackendConfig.apiTimeout);
        final resp = await http.Response.fromStream(streamed);

        if (_shouldRetryGatewayStatus(resp) && attempt < maxAttempts - 1) {
          developer.log(
            '$method $uri gateway ${resp.statusCode}; retrying after backoff',
            name: 'rentiq.api',
          );
          onWakeupChanged?.call(true);
          await Future<void>.delayed(AppBackendConfig.coldStartBackoff[attempt]);
          continue;
        }

        onWakeupChanged?.call(false);
        return _parseResponse(path, resp);
      } on TimeoutException catch (err) {
        developer.log(
          '$method $uri timed out on attempt ${attempt + 1}: $err',
          name: 'rentiq.api',
        );
        if (attempt < maxAttempts - 1) {
          onWakeupChanged?.call(true);
          await Future<void>.delayed(AppBackendConfig.coldStartBackoff[attempt]);
          continue;
        }
        onWakeupChanged?.call(false);
        throw ApiException(
          'Waking up the server took too long. Please tap Retry in a few seconds.',
          kind: ApiErrorKind.wakingTimeout,
          technicalDetails: err.toString(),
        );
      } catch (err) {
        if (err is http.ClientException || isSocketNetworkError(err)) {
          developer.log(
            '$method $uri network exception on attempt ${attempt + 1}: $err',
            name: 'rentiq.api',
          );
          final stillOnline = await _hasNetworkConnectivity();
          if (!stillOnline) {
            onWakeupChanged?.call(false);
            throw ApiException(
              'No internet connection. Please check Wi-Fi or mobile data and retry.',
              kind: ApiErrorKind.noInternet,
              technicalDetails: err.toString(),
            );
          }
          if (attempt < maxAttempts - 1) {
            onWakeupChanged?.call(true);
            await Future<void>.delayed(
              AppBackendConfig.coldStartBackoff[attempt],
            );
            continue;
          }
          onWakeupChanged?.call(false);
          throw ApiException(
            'Could not connect to server (it may be waking up or blocked). Please tap Retry.',
            kind: ApiErrorKind.wakingTimeout,
            technicalDetails: err.toString(),
          );
        }
        onWakeupChanged?.call(false);
        rethrow;
      }
    }

    onWakeupChanged?.call(false);
    throw const ApiException(
      'Unable to reach server after multiple attempts. Please retry.',
      kind: ApiErrorKind.wakingTimeout,
    );
  }

  /// Retries 502/503/504 ONLY when it looks like a proxy cold start rather than
  /// an explicit FastAPI JSON application error (`detail` already returned).
  bool _shouldRetryGatewayStatus(http.Response resp) {
    if (resp.statusCode != 502 &&
        resp.statusCode != 503 &&
        resp.statusCode != 504) {
      return false;
    }
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        return false;
      }
    } catch (_) {
      // Non-JSON HTML/empty gateway response during Render boot -> retry!
    }
    return true;
  }

  Map<String, dynamic> _parseResponse(String path, http.Response resp) {
    Map<String, dynamic> decoded = {};
    if (resp.body.isNotEmpty) {
      try {
        final raw = jsonDecode(resp.body);
        if (raw is Map<String, dynamic>) {
          decoded = raw;
        }
      } catch (err) {
        developer.log(
          'Non-JSON response (${resp.statusCode}) from $path: ${resp.body}',
          name: 'rentiq.api',
        );
        if (resp.statusCode >= 500) {
          throw ApiException(
            'Server returned an unexpected error (${resp.statusCode}). Please retry shortly.',
            statusCode: resp.statusCode,
            kind: ApiErrorKind.serverError,
            technicalDetails: err.toString(),
          );
        }
      }
    }

    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return decoded;
    }

    final rawDetail = decoded['detail']?.toString() ??
        decoded['error']?.toString() ??
        decoded['message']?.toString() ??
        '';
    developer.log(
      'HTTP ${resp.statusCode} on $path: $rawDetail',
      name: 'rentiq.api',
    );

    if (resp.statusCode == 429) {
      throw ApiException(
        rawDetail.isNotEmpty
            ? rawDetail
            : 'Too many requests. Please wait a minute before trying again.',
        statusCode: resp.statusCode,
        kind: ApiErrorKind.rateLimited,
        technicalDetails: rawDetail,
      );
    }

    if (resp.statusCode == 400 &&
        (path.contains('verify-otp') ||
            rawDetail.toLowerCase().contains('otp'))) {
      throw ApiException(
        rawDetail.isNotEmpty
            ? rawDetail
            : 'Invalid or expired OTP code. Please check and try again.',
        statusCode: resp.statusCode,
        kind: ApiErrorKind.invalidOtp,
        technicalDetails: rawDetail,
      );
    }

    if (resp.statusCode == 401 || resp.statusCode == 403) {
      final lower = rawDetail.toLowerCase();
      final isSessionRevoked = resp.statusCode == 401 &&
          Firebase.apps.isNotEmpty &&
          FirebaseAuth.instance.currentUser != null &&
          (lower.contains('revoked') ||
              lower.contains('disabled') ||
              lower.contains('expired') ||
              lower.contains('invalid') ||
              lower.contains('not found'));
      if (isSessionRevoked) {
        onSessionInvalidated?.call(
          'Your session ended or account is unavailable. Please sign in again.',
        );
      }
      throw ApiException(
        rawDetail.isNotEmpty
            ? rawDetail
            : 'Authentication expired or unauthorized. Please sign in again.',
        statusCode: resp.statusCode,
        kind: ApiErrorKind.authError,
        technicalDetails: rawDetail,
      );
    }

    if (resp.statusCode >= 500) {
      final lower = rawDetail.toLowerCase();
      final isQuotaError =
          lower.contains('quota') || lower.contains('429');
      final isMailError = lower.contains('mail') ||
          lower.contains('otp email') ||
          lower.contains('smtp') ||
          lower.contains('resend') ||
          lower.contains('brevo');
      final friendly = isQuotaError
          ? 'Firestore daily free-tier quota exceeded (429). Showing saved data where available — please retry after reset (1:30 PM IST).'
          : isMailError
              ? 'OTP email service is temporarily unavailable on the server. Please try again shortly.'
              : 'Server error (${resp.statusCode}). Please try again shortly.';
      throw ApiException(
        friendly,
        statusCode: resp.statusCode,
        kind: isQuotaError ? ApiErrorKind.rateLimited : ApiErrorKind.serverError,
        technicalDetails: rawDetail,
      );
    }

    throw ApiException(
      rawDetail.isNotEmpty
          ? rawDetail
          : 'Request failed (${resp.statusCode}). Please check your details.',
      statusCode: resp.statusCode,
      kind: resp.statusCode >= 400 && resp.statusCode < 500
          ? ApiErrorKind.validationError
          : ApiErrorKind.unknown,
      technicalDetails: rawDetail,
    );
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    onWakeupChanged: (waking) =>
        ref.read(serverWakeupProvider.notifier).setWakingUp(waking),
  );
});
