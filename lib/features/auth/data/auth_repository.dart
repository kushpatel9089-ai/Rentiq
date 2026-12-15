import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/app_backend_config.dart';
import '../../../core/services/api_client.dart';
import '../../../core/services/fcm_service.dart';
import '../domain/auth_state.dart';

/// Thrown when Firebase Auth reports a revoked, disabled, or deleted session.
class AuthSessionInvalidException implements Exception {
  const AuthSessionInvalidException(this.message);

  final String message;
}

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

  Future<void> syncLastActiveRole(UserRole role) async {}

  bool hasPasswordProvider() => false;

  Future<void> changePassword({
    String? currentPassword,
    required String newPassword,
  }) async {}

  Future<void> deleteAccount({
    String? currentPassword,
    String? otpCode,
  }) async {}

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
      developer.log(
        'sendOtp ApiException (${e.kind}): ${e.technicalDetails ?? e.message}',
        name: 'rentiq.auth',
      );
      throw AuthOtpException(e.message);
    } catch (e, st) {
      developer.log('sendOtp unexpected failure: $e', name: 'rentiq.auth', stackTrace: st);
      throw const AuthOtpException(
        'Unable to send OTP right now. Please try again.',
      );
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
      try {
        final fcmToken = await _fcmService.getCurrentTokenSafe();
        if (fcmToken != null && fcmToken.isNotEmpty) {
          await _apiClient
              .post(
                '/users/fcm-token',
                body: {'token': fcmToken, 'role': _roleString(role)},
              )
              .timeout(const Duration(seconds: 4));
        }
      } catch (_) {
        // Non-fatal: FCM token sync will retry on next launch.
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
      developer.log(
        'verifyOtp ApiException (${e.kind}): ${e.technicalDetails ?? e.message}',
        name: 'rentiq.auth',
      );
      throw AuthOtpException(e.message);
    } on FirebaseAuthException catch (e) {
      developer.log('verifyOtp FirebaseAuthException: ${e.code} ${e.message}', name: 'rentiq.auth');
      throw AuthOtpException(e.message ?? 'Firebase authentication failed.');
    } catch (e, st) {
      developer.log('verifyOtp unexpected failure: $e', name: 'rentiq.auth', stackTrace: st);
      throw const AuthOtpException('Could not verify OTP right now. Please try again.');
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
      developer.log(
        'GoogleSignInException: ${e.code} ${e.description}',
        name: 'rentiq.auth',
      );
      if (e.code.name.toLowerCase().contains('cancel')) {
        throw const AuthOtpException('Google Sign-In was cancelled.');
      }
      throw const AuthOtpException(
        'Google Sign-In could not complete. Please verify network access and try again.',
      );
    } on ApiException catch (e) {
      developer.log(
        'Google Sign-In session ApiException (${e.kind}): ${e.technicalDetails ?? e.message}',
        name: 'rentiq.auth',
      );
      throw AuthOtpException(e.message);
    } on FirebaseAuthException catch (e) {
      developer.log('Google FirebaseAuthException: ${e.code} ${e.message}', name: 'rentiq.auth');
      throw AuthOtpException(e.message ?? 'Google authentication failed.');
    } catch (e, st) {
      developer.log('Google Sign-In unexpected error: $e', name: 'rentiq.auth', stackTrace: st);
      throw const AuthOtpException(
        'Google Sign-In failed. Ensure network access and Firebase SHA keys are active.',
      );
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
        hasRole: preferredRole != null || provSnap.exists,
        hasProviderProfile: provSnap.exists,
        companyName: provSnap.data()?['businessName']?.toString(),
        rentalCategory: provSnap.data()?['category']?.toString(),
        gstin: provSnap.data()?['gstin']?.toString(),
        avatarPath: fbUser.photoURL,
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
  Future<void> syncLastActiveRole(UserRole role) async {
    if (Firebase.apps.isEmpty) return;
    final fbUser = FirebaseAuth.instance.currentUser;
    if (fbUser == null) return;
    final roleStr = _roleString(role);
    try {
      await FirebaseFirestore.instance.collection('users').doc(fbUser.uid).set(
        {
          'lastActiveRole': roleStr,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        },
        SetOptions(merge: true),
      );
    } catch (_) {
      // Offline switches stay cached locally and sync later.
    }
  }

  @override
  bool hasPasswordProvider() {
    if (Firebase.apps.isEmpty) return false;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    return user.providerData.any(
      (info) => info.providerId == EmailAuthProvider.PROVIDER_ID,
    );
  }

  @override
  Future<void> changePassword({
    String? currentPassword,
    required String newPassword,
  }) async {
    if (Firebase.apps.isEmpty) {
      throw const AuthOtpException('Firebase is not initialized yet.');
    }
    final fbUser = FirebaseAuth.instance.currentUser;
    final email = fbUser?.email ?? '';
    if (fbUser == null || email.isEmpty) {
      throw const AuthOtpException(
        'Please sign in with an email account before updating your password.',
      );
    }
    try {
      if (hasPasswordProvider()) {
        if (currentPassword != null && currentPassword.isNotEmpty) {
          final cred = EmailAuthProvider.credential(
            email: email,
            password: currentPassword,
          );
          await fbUser.reauthenticateWithCredential(cred);
        }
        await fbUser.updatePassword(newPassword);
      } else {
        try {
          await fbUser.linkWithCredential(
            EmailAuthProvider.credential(email: email, password: newPassword),
          );
        } on FirebaseAuthException catch (e) {
          if (e.code == 'provider-already-linked' ||
              e.code == 'credential-already-in-use') {
            await fbUser.updatePassword(newPassword);
          } else {
            rethrow;
          }
        }
      }
    } on FirebaseAuthException catch (e) {
      developer.log(
        'changePassword FirebaseAuthException: ${e.code} ${e.message}',
        name: 'rentiq.auth',
      );
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        throw const AuthOtpException('Current password is incorrect.');
      }
      if (e.code == 'weak-password') {
        throw const AuthOtpException(
          'Choose a stronger password (at least 8 characters).',
        );
      }
      if (e.code == 'requires-recent-login') {
        throw const AuthOtpException(
          'For security, please log out and sign in again before changing your password.',
        );
      }
      throw AuthOtpException(e.message ?? 'Unable to update password.');
    }
  }

  @override
  Future<void> deleteAccount({
    String? currentPassword,
    String? otpCode,
  }) async {
    if (Firebase.apps.isEmpty) {
      throw const AuthOtpException('Firebase is not initialized yet.');
    }
    final fbUser = FirebaseAuth.instance.currentUser;
    if (fbUser == null) {
      throw const AuthOtpException('No active user session found.');
    }
    final email = fbUser.email ?? '';

    try {
      // Fresh re-authentication before permanent account deletion.
      if (hasPasswordProvider() &&
          currentPassword != null &&
          currentPassword.isNotEmpty &&
          email.isNotEmpty) {
        await fbUser.reauthenticateWithCredential(
          EmailAuthProvider.credential(
            email: email,
            password: currentPassword,
          ),
        );
      } else if (otpCode != null && otpCode.isNotEmpty && email.isNotEmpty) {
        final role = fbUser.displayName == 'provider' ? 'provider' : 'user';
        final resp = await _apiClient.post(
          '/auth/verify-otp',
          authenticated: false,
          body: {'email': email, 'otp': otpCode.trim(), 'role': role},
        );
        final token = resp['customToken']?.toString() ?? '';
        if (token.isNotEmpty) {
          await FirebaseAuth.instance.signInWithCustomToken(token);
        }
      } else if (fbUser.providerData
          .any((p) => p.providerId == GoogleAuthProvider.PROVIDER_ID)) {
        if (kIsWeb) {
          await fbUser.reauthenticateWithPopup(GoogleAuthProvider());
        } else {
          if (!_googleInitialized) {
            await GoogleSignIn.instance.initialize(
              serverClientId: AppBackendConfig.googleServerClientId.isEmpty
                  ? null
                  : AppBackendConfig.googleServerClientId,
            );
            _googleInitialized = true;
          }
          final account = await GoogleSignIn.instance.authenticate();
          final idToken = account.authentication.idToken;
          if (idToken == null || idToken.isEmpty) {
            throw const AuthOtpException(
              'Google re-authentication could not be completed.',
            );
          }
          await fbUser.reauthenticateWithCredential(
            GoogleAuthProvider.credential(idToken: idToken),
          );
        }
      }

      await _apiClient.delete('/auth/account');
    } on ApiException catch (e) {
      throw AuthOtpException(e.message);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        throw const AuthOtpException('Current password is incorrect.');
      }
      if (e.code == 'requires-recent-login') {
        throw const AuthOtpException(
          'Please re-verify your sign-in before deleting your account.',
        );
      }
      throw AuthOtpException(e.message ?? 'Re-authentication failed.');
    }

    await _fcmService.deleteLocalTokenSafe();
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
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
        await _apiClient
            .post(
              '/auth/logout',
              body: {'fcmToken': ?token},
            )
            .timeout(const Duration(seconds: 3));
      }
    } catch (_) {
      // Proceed with local sign-out even when offline.
    }
    await _fcmService.deleteLocalTokenSafe();
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await FirebaseAuth.instance.signOut();
  }
}
