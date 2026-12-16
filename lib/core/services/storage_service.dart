import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:ui' as ui;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../config/app_backend_config.dart';
import 'api_client.dart';
import 'network_error.dart';

/// Uploads compressed images through the Render API -> Cloudinary Free Tier
/// so Firebase stays 100% on the card-free Spark Plan.
abstract final class StorageService {
  static Future<String> uploadAvatar({
    required String uid,
    required Uint8List bytes,
  }) async {
    final res = await _uploadBytes(
      folder: 'avatars/$uid',
      filename: 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
      bytes: bytes,
      maxWidth: 640,
    );
    return res['url']?.toString() ?? '';
  }

  /// Uploads private KYC documents under `kyc/{uid}/...` via Cloudinary
  /// `authenticated` delivery and returns the private path for signed admin viewing.
  static Future<String> uploadPrivateKycDoc({
    required String uid,
    required String kind,
    required Uint8List bytes,
  }) async {
    final res = await _uploadBytes(
      folder: 'kyc/$uid',
      filename: '${kind}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      bytes: bytes,
      maxWidth: 1280,
    );
    return res['path']?.toString() ?? '';
  }

  static Future<String> uploadProductPhoto({
    required String providerId,
    required Uint8List bytes,
    int index = 0,
    void Function(double progress)? onProgress,
  }) async {
    final res = await _uploadBytes(
      folder: 'products/$providerId',
      filename: 'prod_${DateTime.now().millisecondsSinceEpoch}_$index.jpg',
      bytes: bytes,
      maxWidth: 1280,
      onProgress: onProgress,
    );
    return res['url']?.toString() ?? '';
  }

  static Future<String> uploadReturnPhoto({
    required String bookingId,
    required Uint8List bytes,
    int index = 0,
  }) async {
    final res = await _uploadBytes(
      folder: 'returns/$bookingId',
      filename: 'return_${DateTime.now().millisecondsSinceEpoch}_$index.jpg',
      bytes: bytes,
      maxWidth: 1080,
    );
    return res['url']?.toString() ?? '';
  }

  static Future<void> deleteByUrl(String url) async {
    if (Firebase.apps.isEmpty || !url.startsWith('http')) return;
    try {
      final headers = await _authHeaders(includeJsonContentType: true);
      final uri = Uri.parse('${AppBackendConfig.apiBaseUrl}/storage/delete');
      await http
          .post(uri, headers: headers, body: jsonEncode({'url': url}))
          .timeout(AppBackendConfig.apiTimeout);
    } catch (_) {
      // Ignore missing or already-deleted remote assets cleanly.
    }
  }

  static Future<Map<String, dynamic>> _uploadBytes({
    required String folder,
    required String filename,
    required Uint8List bytes,
    int maxWidth = 1280,
    void Function(double progress)? onProgress,
  }) async {
    if (Firebase.apps.isEmpty) {
      throw StateError('Firebase is not initialized yet.');
    }

    onProgress?.call(0.1);
    final resized = await _downscaleIfLarge(bytes, maxWidth: maxWidth);
    onProgress?.call(0.35);

    final uri = Uri.parse(
      '${AppBackendConfig.apiBaseUrl}/storage/upload?folder=${Uri.encodeQueryComponent(folder)}',
    );
    final maxAttempts = AppBackendConfig.coldStartBackoff.length + 1;
    final client = http.Client();

    try {
      try {
        final conn = await Connectivity().checkConnectivity();
        if (conn.isNotEmpty &&
            conn.every((r) => r == ConnectivityResult.none)) {
          throw const ApiException(
            'No internet connection. Please connect to Wi-Fi or mobile data and retry.',
            kind: ApiErrorKind.noInternet,
          );
        }
      } on MissingPluginException {
        // Ignore in headless tests without connectivity plugin channel.
      }

      for (var attempt = 0; attempt < maxAttempts; attempt++) {
        try {
          final headers = await _authHeaders(includeJsonContentType: false);
          final request = http.MultipartRequest('POST', uri)
            ..headers.addAll(headers)
            ..files.add(
              http.MultipartFile.fromBytes(
                'file',
                resized,
                filename: filename,
              ),
            );
          onProgress?.call(0.65);
          final streamed =
              await client.send(request).timeout(AppBackendConfig.apiTimeout);
          final resp = await http.Response.fromStream(streamed);

          Map<String, dynamic> decoded = {};
          if (resp.body.isNotEmpty) {
            try {
              final raw = jsonDecode(resp.body);
              if (raw is Map<String, dynamic>) {
                decoded = raw;
              }
            } catch (_) {}
          }

          if ((resp.statusCode == 502 ||
                  resp.statusCode == 503 ||
                  resp.statusCode == 504) &&
              decoded['detail'] == null &&
              attempt < maxAttempts - 1) {
            await Future<void>.delayed(
              AppBackendConfig.coldStartBackoff[attempt],
            );
            continue;
          }

          if (resp.statusCode >= 200 && resp.statusCode < 300) {
            onProgress?.call(1.0);
            return decoded;
          }
          final msg = decoded['detail']?.toString() ??
              decoded['error']?.toString() ??
              'Image upload failed (${resp.statusCode})';
          throw ApiException(msg, statusCode: resp.statusCode);
        } on TimeoutException catch (err) {
          developer.log('Upload timeout: $err', name: 'rentiq.storage');
          if (attempt < maxAttempts - 1) {
            await Future<void>.delayed(
              AppBackendConfig.coldStartBackoff[attempt],
            );
            continue;
          }
          throw const ApiException(
            'Upload timed out while server was waking up. Please retry.',
            kind: ApiErrorKind.wakingTimeout,
          );
        } catch (err) {
          if (err is http.ClientException || isSocketNetworkError(err)) {
            developer.log('Upload network error: $err', name: 'rentiq.storage');
            if (attempt < maxAttempts - 1) {
              await Future<void>.delayed(
                AppBackendConfig.coldStartBackoff[attempt],
              );
              continue;
            }
            throw const ApiException(
              'Unable to upload image while contacting server. Please retry.',
              kind: ApiErrorKind.wakingTimeout,
            );
          }
          rethrow;
        }
      }
      throw const ApiException('Image upload failed after retries.');
    } finally {
      client.close();
    }
  }

  static Future<Map<String, String>> _authHeaders({
    required bool includeJsonContentType,
  }) async {
    final headers = <String, String>{'Accept': 'application/json'};
    if (includeJsonContentType) {
      headers['Content-Type'] = 'application/json';
    }
    if (Firebase.apps.isNotEmpty) {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final idToken = await user.getIdToken();
        if (idToken != null && idToken.isNotEmpty) {
          headers['Authorization'] = 'Bearer $idToken';
        }
      }
      try {
        final appCheckToken = await FirebaseAppCheck.instance.getToken();
        if (appCheckToken != null && appCheckToken.isNotEmpty) {
          headers['X-Firebase-AppCheck'] = appCheckToken;
        }
      } catch (_) {}
    }
    return headers;
  }

  static Future<Uint8List> _downscaleIfLarge(
    Uint8List input, {
    required int maxWidth,
  }) async {
    try {
      final codec = await ui.instantiateImageCodec(
        input,
        targetWidth: maxWidth,
      );
      final frame = await codec.getNextFrame();
      final byteData =
          await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      if (byteData != null && byteData.lengthInBytes < input.lengthInBytes) {
        return byteData.buffer.asUint8List();
      }
    } catch (err) {
      debugPrint('Image downscale skipped: $err');
    }
    return input;
  }
}
