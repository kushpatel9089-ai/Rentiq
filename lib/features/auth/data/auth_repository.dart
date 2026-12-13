import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/app_backend_config.dart';
import '../../../core/services/api_client.dart';
import '../../../core/services/fcm_service.dart';
import '../domain/auth_state.dart';

/// Repository interface for OTP, Google Sign-In, profile sync, and logout.
abstract class AuthRepository {
  Future<void> sendOtp({
    required String email,
    required UserRole role,
  });

  Future<AppUser> verifyOtp({
    required String email,
    required String otp,
    required UserRole role,
    PendingRegistrationData? registration,
  });

  Future<AppUser> signInWithGoogle(UserRole role);

  Future<AppUser?> fetchCurrentUserProfile({UserRole? preferredRole});

  Future<void> syncProfile({
    required String name,
    required String email,
    required String phone,
    String? avatarUrl,
  });

  Future<void> logout();
}

/// Live Firebase Auth + Render FastAPI implementation (OTP, Custom Token, Google Sign-In).
class FirebaseApiAuthRepository implements AuthRepository {
  FirebaseApiAuthRepository(this._apiClient, this._fcmService);

  final ApiClient _apiClient;
  final FcmService _fcmService;
  bool _googleInitialized = false;

  String _roleString(UserRole role) =>
      role == UserRole.provider ? 'provider' : 'user';

  @override
  Future<void> sendOtp({
    required String email,
    required UserRole role,
  }) async {
    try {
      await _apiClient.post(
        '/auth/send-otp',
        authenticated: false,
        body: {
          'email': email.trim(),
          'role': _roleString(role),
        },
      );
    } on ApiException catch (e) {
      throw AuthOtpException(e.message);
    } catch (e) {
      throw AuthOtpException(e.toString());
    }
  }

  @override
  Future<AppUser> verifyOtp({
    required String email,
    required String otp,
    required UserRole role,
    PendingRegistrationData? registration,
  }) async {
    if (Firebase.apps.isEmpty) {
      throw const AuthOtpException(
        'Firebase is not initialized yet. Add google-services.json / GoogleService-Info.plist and restart.',
      );
    }
    try {
      final resp = await _apiClient.post(
        '/auth/verify-otp',
        authenticated: false,
        body: {
          'email': email.trim(),
          'otp': otp.trim(),
          'role': _roleString(role),
          if (registration != null) 'registration': registration.toJson(),
        },
      );
      final customToken = resp['customToken']?.toString() ?? '';
      if (customToken.isEmpty) {
        throw const AuthOtpException('Server did not return a valid session token.');
      }

      await FirebaseAuth.instance.signInWithCustomToken(customToken);
      final fcmToken = await _fcmService.getCurrentTokenSafe();
      if (fcmToken != null) {
        await _apiClient.post(
          '/users/fcm-token',
          body: {'token': fcmToken, 'role': _roleString(role)},
        );
      }

      final userData =
          (resp['user'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
      final provData =
          (resp['provider'] as Map?)?.cast<String, dynamic>();
      return AppUser.fromMap(
        userData,
        fallbackUid: FirebaseAuth.instance.currentUser?.uid,
        fallbackRole: role,
        providerData: provData,
      );
    } on ApiException catch (e) {
      throw AuthOtpException(e.message);
    } on FirebaseAuthException catch (e) {
      throw AuthOtpException(e.message ?? 'Firebase authentication failed.');
    }
  }

  @override
  Future<AppUser> signInWithGoogle(UserRole role) async {
    if (Firebase.apps.isEmpty) {
      throw const AuthOtpException(
        'Firebase is not initialized yet. Configure Firebase for Android/iOS first.',
      );
    }
    try {
      if (kIsWeb) {
        await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
      } else {
        if (!_googleInitialized) {
          await GoogleSignIn.instance.initialize(
            serverClientId: AppBackendConfig.googleServerClientId.isEmpty
                ? null
                : AppBackendConfig.googleServerClientId,
          );
          _googleInitialized = true;
        }

        final googleAccount = await GoogleSignIn.instance.authenticate();
        final idToken = googleAccount.authentication.idToken;
        if (idToken == null || idToken.isEmpty) {
          throw const AuthOtpException(
            'Google Sign-In did not return an ID token.',
          );
        }

        final cred = GoogleAuthProvider.credential(idToken: idToken);
        await FirebaseAuth.instance.signInWithCredential(cred);
      }

      final fcmToken = await _fcmService.getCurrentTokenSafe();
      final resp = await _apiClient.post(
        '/auth/session',
        body: {
          'role': _roleString(role),
          'fcmToken': ?fcmToken,
        },
      );
      final userData =
          (resp['user'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
      final provData = (resp['provider'] as Map?)?.cast<String, dynamic>();
      return AppUser.fromMap(
        userData,
        fallbackUid: FirebaseAuth.instance.currentUser?.uid,
        fallbackRole: role,
        providerData: provData,
      );
    } on GoogleSignInException catch (e) {
      throw AuthOtpException(e.description ?? 'Google Sign-In was cancelled.');
    } on ApiException catch (e) {
      throw AuthOtpException(e.message);
    } on FirebaseAuthException catch (e) {
      throw AuthOtpException(e.message ?? 'Google authentication failed.');
    }
  }

  @override
  Future<AppUser?> fetchCurrentUserProfile({UserRole? preferredRole}) async {
    if (Firebase.apps.isEmpty) return null;
    final fbUser = FirebaseAuth.instance.currentUser;
    if (fbUser == null) return null;

    final db = FirebaseFirestore.instance;
    final userSnap = await db.collection('users').doc(fbUser.uid).get();
    final provSnap = await db.collection('providers').doc(fbUser.uid).get();
    final userData = userSnap.data() ?? <String, dynamic>{};
    if (userData.isEmpty) {
      return AppUser(
        id: fbUser.uid,
        name: fbUser.displayName ?? '',
        email: fbUser.email ?? '',
        phone: fbUser.phoneNumber ?? '',
        role: preferredRole ?? UserRole.user,
      );
    }
    return AppUser.fromMap(
      userData,
      fallbackUid: fbUser.uid,
      fallbackRole: preferredRole,
      providerData: provSnap.data(),
    );
  }

  @override
  Future<void> syncProfile({
    required String name,
    required String email,
    required String phone,
    String? avatarUrl,
  }) async {
    if (Firebase.apps.isEmpty) return;
    final fbUser = FirebaseAuth.instance.currentUser;
    if (fbUser == null) return;
    await FirebaseFirestore.instance.collection('users').doc(fbUser.uid).set(
      {
        'name': name,
        'email': email,
        'phone': phone,
        if (avatarUrl != null && avatarUrl.isNotEmpty) 'avatar': avatarUrl,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      },
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> logout() async {
    if (Firebase.apps.isEmpty) return;
    try {
      final token = await _fcmService.getCurrentTokenSafe();
      if (FirebaseAuth.instance.currentUser != null) {
        await _apiClient.post(
          '/auth/logout',
          body: {'fcmToken': ?token},
        );
      }
    } catch (_) {
      // Proceed with local sign-out even when offline.
    }
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await FirebaseAuth.instance.signOut();
  }
}
