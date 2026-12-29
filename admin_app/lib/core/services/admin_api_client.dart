import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../firebase_options.dart';

class FriendlyAdminException implements Exception {
  const FriendlyAdminException(this.message, {this.isAuthError = false});

  final String message;
  final bool isAuthError;

  @override
  String toString() => message;
}

class AdminApiClient {
  AdminApiClient({
    String? baseUrl,
    http.Client? client,
  })  : baseUrl = (baseUrl ?? AdminFirebaseOptions.apiBaseUrl)
            .replaceAll(RegExp(r'/+$'), ''),
        _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  Future<Map<String, String>> _headers() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const FriendlyAdminException(
        'Please sign in with an admin account first.',
        isAuthError: true,
      );
    }
    final token = await user.getIdToken();
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
  }

  Map<String, dynamic> _decode(http.Response res) {
    if (res.statusCode == 401) {
      throw const FriendlyAdminException(
        'You were signed out to keep your account safe. Please sign in again.',
        isAuthError: true,
      );
    }
    if (res.statusCode == 403) {
      throw const FriendlyAdminException(
        'This account is not allowed to do that.',
        isAuthError: true,
      );
    }
    if (res.statusCode >= 500) {
      throw const FriendlyAdminException(
        'Something went wrong on our side. Please wait a moment and try again.',
      );
    }
    if (res.statusCode >= 400) {
      try {
        final body = jsonDecode(res.body);
        if (body is Map && body['detail'] is String) {
          final detail = (body['detail'] as String).trim();
          if (detail.isNotEmpty && detail.length < 180) {
            throw FriendlyAdminException(detail);
          }
        }
      } catch (e) {
        if (e is FriendlyAdminException) rethrow;
      }
      if (res.statusCode == 404) {
        throw const FriendlyAdminException(
          'This item or screen is still updating. Please try again in a moment.',
        );
      }
      throw const FriendlyAdminException(
        'We couldn\'t complete that action. Check the details and try again.',
      );
    }
    if (res.body.trim().isEmpty) return const {};
    final decoded = jsonDecode(res.body);
    return decoded is Map<String, dynamic> ? decoded : {'items': decoded};
  }

  Future<Map<String, dynamic>> get(String path) async {
    try {
      final res = await _client
          .get(Uri.parse('$baseUrl$path'), headers: await _headers())
          .timeout(const Duration(seconds: 25));
      return _decode(res);
    } on FriendlyAdminException {
      rethrow;
    } on TimeoutException {
      throw const FriendlyAdminException(
        'This is taking longer than usual. Check your internet and try again.',
      );
    } catch (_) {
      throw const FriendlyAdminException(
        'We couldn\'t load this right now. Check your internet and try again.',
      );
    }
  }

  Future<Map<String, dynamic>> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl$path');
      final headers = await _headers();
      final encoded = body == null ? null : jsonEncode(body);
      late http.Response res;
      switch (method.toUpperCase()) {
        case 'POST':
          res = await _client
              .post(uri, headers: headers, body: encoded)
              .timeout(const Duration(seconds: 25));
        case 'PATCH':
          res = await _client
              .patch(uri, headers: headers, body: encoded)
              .timeout(const Duration(seconds: 25));
        case 'PUT':
          res = await _client
              .put(uri, headers: headers, body: encoded)
              .timeout(const Duration(seconds: 25));
        case 'DELETE':
          res = await _client
              .delete(uri, headers: headers)
              .timeout(const Duration(seconds: 25));
        default:
          throw const FriendlyAdminException('Action not supported.');
      }
      return _decode(res);
    } on FriendlyAdminException {
      rethrow;
    } on TimeoutException {
      throw const FriendlyAdminException(
        'Saving took too long. Check your internet and try again.',
      );
    } catch (_) {
      throw const FriendlyAdminException(
        'We couldn\'t save your changes. Check your internet and try again.',
      );
    }
  }

  Future<String> uploadImage({
    required String folder,
    required Uint8List bytes,
    required String filename,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const FriendlyAdminException('Please sign in first.');
    }
    final token = await user.getIdToken();
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/storage/upload?folder=$folder'),
    );
    req.headers['Authorization'] = 'Bearer $token';
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final streamed = await req.send().timeout(const Duration(seconds: 30));
    final res = await http.Response.fromStream(streamed);
    final data = _decode(res);
    return (data['url'] ?? '').toString();
  }
}

final adminApiProvider = Provider<AdminApiClient>((ref) => AdminApiClient());
