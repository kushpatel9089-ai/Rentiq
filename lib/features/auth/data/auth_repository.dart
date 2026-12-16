import 'dart:async';
import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/app_backend_config.dart';
import '../../../core/services/api_client.dart';
import '../../../core/services/fcm_service.dart';
import '../../../core/utils/web_platform.dart';
import '../domain/auth_state.dart';
import 'session_storage.dart';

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

  Future<AppUser?> consumeWebRedirectSignIn({
    UserRole fallbackRole = UserRole.user,
  }) async =>
      null;

  Future<void> linkPendingCredential(Object credential) async {}

  Future<AppUser?> fetchCurrentUserProfile({UserRole? preferredRole});

  Future<void> syncProfile({
    required String name,
    required String email,
    required String phone,
    String? avatarUrl,
  });

  Future<void> syncLastActiveRole(UserRole role) async {}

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
  Future<void> linkPendingCredential(Object credential) async {
    if (Firebase.apps.isEmpty || credential is! AuthCredential) return;
    final fbUser = FirebaseAuth.instance.currentUser;
    if (fbUser == null) return;
    try {
      await fbUser.linkWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'provider-already-linked' ||
          e.code == 'credential-already-in-use') {
        return;
      }
      developer.log(
        'linkPendingCredential (${e.code}): ${e.message}',
        name: 'rentiq.auth',
      );
    } catch (e) {
      developer.log('linkPendingCredential skipped: $e', name: 'rentiq.auth');
    }
  }

  Future<void> _signOutFirebaseAndGoogleSilently() async {
    if (!kIsWeb) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
  }

  Future<void> _ensureOnlineForGoogleAuth() async {
    try {
      final results = await Connectivity()
          .checkConnectivity()
          .timeout(const Duration(milliseconds: 500));
      if (results.isEmpty ||
          results.every((r) => r == ConnectivityResult.none)) {
        throw const AuthOtpException(
          'No internet connection. Please check your network and try again.',
        );
      }
    } on TimeoutException {
      // Proceed if platform plugin stalled
    } on MissingPluginException {
      // Ignore in headless tests
    }
  }

  AuthOtpException _mapGoogleSignInError(GoogleSignInException e) {
    final codeLower = e.code.name.toLowerCase();
    final descLower = (e.description ?? '').toLowerCase();
    if (e.code == GoogleSignInExceptionCode.canceled ||
        codeLower.contains('cancel')) {
      return const AuthGoogleCancelledException();
    }
    if (descLower.contains('network') || descLower.contains('offline')) {
      return const AuthOtpException(
        'No internet connection. Please check your network and try again.',
      );
    }
    if (e.code == GoogleSignInExceptionCode.clientConfigurationError ||
        descLower.contains('apiexception: 10') ||
        descLower.contains('developer_error') ||
        descLower.contains('sign_in_failed') ||
        descLower.contains('reauth')) {
      return const AuthOtpException(
        'Google Sign-In failed (ApiException 10 / SHA-1 mismatch). Verify SHA-1 & SHA-256 keys in Firebase Console.',
      );
    }
    return const AuthOtpException(
      'Google Sign-In could not complete. Please verify network access and try again.',
    );
  }

  Future<AppUser> _fallbackProvisionGoogleUserInFirestore({
    required User fbUser,
    required UserRole role,
  }) async {
    final db = FirebaseFirestore.instance;
    final userRef = db.collection('users').doc(fbUser.uid);
    final provRef = db.collection('providers').doc(fbUser.uid);
    final userSnap = await userRef.get();
    final provSnap = await provRef.get();

    final decision = evaluateAccountAccessDecision(
      userDoc: userSnap.data(),
      providerDoc: provSnap.data(),
      selectedRole: role,
    );
    if (decision != null) {
      await _signOutFirebaseAndGoogleSilently();
      throw AuthOtpException(decision);
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final displayName = (fbUser.displayName ?? '').trim().isNotEmpty
        ? fbUser.displayName!.trim()
        : ((fbUser.email ?? '').split('@').first);
    final photoUrl = (fbUser.photoURL ?? '').trim();
    final isProvider = role == UserRole.provider;
    final roleStr = _roleString(role);

    var userMap = userSnap.data();
    if (userMap == null || !userSnap.exists) {
      userMap = <String, dynamic>{
        'id': fbUser.uid,
        'uid': fbUser.uid,
        'name': displayName,
        'email': fbUser.email ?? '',
        'phone': fbUser.phoneNumber ?? '',
        'city': '',
        'role': roleStr,
        'provider': 'google',
        'kycStatus': isProvider ? 'not_uploaded' : 'not_submitted',
        'depositHeld': 0,
        'trustScore': 85,
        'status': 'active',
        'avatar': photoUrl,
        'photoUrl': photoUrl,
        'createdAt': now,
        'updatedAt': now,
      };
      await userRef.set(userMap);
    }

    var provMap = provSnap.data();
    if (isProvider && (provMap == null || !provSnap.exists)) {
      provMap = <String, dynamic>{
        'id': fbUser.uid,
        'ownerUid': fbUser.uid,
        'role': 'provider',
        'provider': 'google',
        'businessName': '',
        'ownerName': userMap['name'] ?? displayName,
        'email': userMap['email'] ?? fbUser.email ?? '',
        'phone': userMap['phone'] ?? fbUser.phoneNumber ?? '',
        'avatarUrl': photoUrl,
        'photoUrl': photoUrl,
        'kycStatus': 'not_uploaded',
        'status': 'active',
        'createdAt': now,
        'updatedAt': now,
      };
      await provRef.set(provMap);
    }

    return AppUser.fromMap(
      userMap,
      fallbackUid: fbUser.uid,
      fallbackRole: role,
      providerData: provMap,
    );
  }

  Future<AppUser> _finalizeGoogleSignInSession({
    required User fbUser,
    required UserRole role,
  }) async {
    // Check Firestore role conflict / suspended / banned before calling backend.
    try {
      final db = FirebaseFirestore.instance;
      final userSnap = await db.collection('users').doc(fbUser.uid).get();
      final provSnap = await db.collection('providers').doc(fbUser.uid).get();
      final decision = evaluateAccountAccessDecision(
        userDoc: userSnap.data(),
        providerDoc: provSnap.data(),
        selectedRole: role,
      );
      if (decision != null) {
        await _signOutFirebaseAndGoogleSilently();
        throw AuthOtpException(decision);
      }
    } on AuthOtpException {
      rethrow;
    } catch (e) {
      developer.log(
        'Pre-sync Firestore access check skipped: $e',
        name: 'rentiq.auth',
      );
    }

    final fcmToken = await _fcmService.getCurrentTokenSafe();
    try {
      final resp = await _apiClient.post(
        '/auth/session',
        body: {
          'role': _roleString(role),
          'provider': 'google',
          if ((fbUser.photoURL ?? '').isNotEmpty) 'photoUrl': fbUser.photoURL,
          'fcmToken': ?fcmToken,
        },
      );
      final userData =
          (resp['user'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
      final provData = (resp['provider'] as Map?)?.cast<String, dynamic>();
      final decision = evaluateAccountAccessDecision(
        userDoc: userData,
        providerDoc: provData,
        selectedRole: role,
      );
      if (decision != null) {
        await _signOutFirebaseAndGoogleSilently();
        throw AuthOtpException(decision);
      }
      return AppUser.fromMap(
        userData,
        fallbackUid: fbUser.uid,
        fallbackRole: role,
        providerData: provData,
      );
    } on ApiException catch (e) {
      developer.log(
        'Google Sign-In session ApiException (${e.kind}, status=${e.statusCode}): ${e.technicalDetails ?? e.message}',
        name: 'rentiq.auth',
      );
      if (e.statusCode == 403 ||
          e.statusCode == 409 ||
          e.kind == ApiErrorKind.authError ||
          e.kind == ApiErrorKind.noInternet) {
        await _signOutFirebaseAndGoogleSilently();
        throw AuthOtpException(e.message);
      }
      return await _fallbackProvisionGoogleUserInFirestore(
        fbUser: fbUser,
        role: role,
      );
    }
  }

  @override
  Future<AppUser?> consumeWebRedirectSignIn({
    UserRole fallbackRole = UserRole.user,
  }) async {
    if (!kIsWeb || Firebase.apps.isEmpty) return null;
    final storedRole = await SessionStorage().consumePendingGoogleRedirectRole();
    final role = storedRole ?? fallbackRole;
    try {
      final result = await FirebaseAuth.instance
          .getRedirectResult()
          .timeout(const Duration(seconds: 4));
      final fbUser = result.user;
      if (fbUser == null) return null;
      return await _finalizeGoogleSignInSession(fbUser: fbUser, role: role);
    } on AuthOtpException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'account-exists-with-different-credential') {
        throw AuthLinkAccountException(
          email: (e.email ?? '').trim(),
          pendingCredential: e.credential,
        );
      }
      developer.log(
        'consumeWebRedirectSignIn (${e.code}): ${e.message}',
        name: 'rentiq.auth',
      );
      return null;
    } catch (e) {
      developer.log(
        'consumeWebRedirectSignIn skipped: $e',
        name: 'rentiq.auth',
      );
      return null;
    }
  }

  @override
  Future<AppUser> signInWithGoogle(UserRole role) async {
    if (Firebase.apps.isEmpty) {
      throw const AuthOtpException(
        'Firebase is not initialized yet. Configure Firebase for Android/iOS first.',
      );
    }
    await _ensureOnlineForGoogleAuth();

    String? attemptedEmail;
    AuthCredential? attemptedCredential;

    try {
      if (kIsWeb) {
        final provider = GoogleAuthProvider()
          ..setCustomParameters({'prompt': 'select_account'});
        if (isIOSOrStandaloneWeb) {
          await SessionStorage().savePendingGoogleRedirectRole(role);
          await FirebaseAuth.instance.signInWithRedirect(provider);
          throw const AuthGoogleRedirectStartedException();
        }
        try {
          await FirebaseAuth.instance.signInWithPopup(provider);
        } on FirebaseAuthException catch (e) {
          if (e.code == 'popup-blocked' ||
              e.code == 'operation-not-supported-in-this-environment') {
            await SessionStorage().savePendingGoogleRedirectRole(role);
            await FirebaseAuth.instance.signInWithRedirect(provider);
            throw const AuthGoogleRedirectStartedException();
          }
          rethrow;
        }
      } else {
        if (!_googleInitialized) {
          await GoogleSignIn.instance.initialize(
            serverClientId: AppBackendConfig.effectiveGoogleServerClientId,
          );
          _googleInitialized = true;
        }

        // Force account chooser every time so users can pick any Google account.
        try {
          await GoogleSignIn.instance.signOut();
        } catch (_) {}

        final googleAccount = await GoogleSignIn.instance.authenticate();
        attemptedEmail = googleAccount.email;
        final idToken = googleAccount.authentication.idToken;
        if (idToken == null || idToken.isEmpty) {
          throw const AuthOtpException(
            'Google Sign-In did not return an ID token. Check Firebase Web Client ID setup.',
          );
        }

        final cred = GoogleAuthProvider.credential(idToken: idToken);
        attemptedCredential = cred;
        await FirebaseAuth.instance.signInWithCredential(cred);
      }

      final fbUser = FirebaseAuth.instance.currentUser;
      if (fbUser == null) {
        throw const AuthOtpException(
          'Google Sign-In could not restore a Firebase user.',
        );
      }

      return await _finalizeGoogleSignInSession(fbUser: fbUser, role: role);
    } on AuthOtpException {
      rethrow;
    } on GoogleSignInException catch (e) {
      developer.log(
        'GoogleSignInException (${e.code}): ${e.description}',
        name: 'rentiq.auth',
      );
      throw _mapGoogleSignInError(e);
    } on FirebaseAuthException catch (e) {
      developer.log(
        'Google FirebaseAuthException: ${e.code} ${e.message}',
        name: 'rentiq.auth',
      );
      if (e.code == 'account-exists-with-different-credential') {
        throw AuthLinkAccountException(
          email: (e.email ?? attemptedEmail ?? '').trim(),
          pendingCredential: e.credential ?? attemptedCredential,
        );
      }
      if (e.code == 'user-disabled') {
        await _signOutFirebaseAndGoogleSilently();
        throw const AuthOtpException(
          'Your account has been disabled or suspended. Please contact support.',
        );
      }
      if (e.code == 'network-request-failed') {
        throw const AuthOtpException(
          'No internet connection. Please check your network and try again.',
        );
      }
      throw AuthOtpException(e.message ?? 'Google authentication failed.');
    } on PlatformException catch (e) {
      developer.log(
        'Google PlatformException (${e.code}): ${e.message}',
        name: 'rentiq.auth',
      );
      final combined = '${e.code} ${e.message ?? ''}'.toLowerCase();
      if (combined.contains('cancel')) {
        throw const AuthGoogleCancelledException();
      }
      if (combined.contains('network')) {
        throw const AuthOtpException(
          'No internet connection. Please check your network and try again.',
        );
      }
      if (combined.contains('10') ||
          combined.contains('sign_in_failed') ||
          combined.contains('developer_error')) {
        throw const AuthOtpException(
          'Google Sign-In failed (ApiException 10 / SHA-1 mismatch). Verify SHA-1 & SHA-256 keys in Firebase Console.',
        );
      }
      throw AuthOtpException(
        e.message ?? 'Google Sign-In failed. Please try again.',
      );
    } catch (e, st) {
      developer.log(
        'Google Sign-In unexpected error: $e',
        name: 'rentiq.auth',
        stackTrace: st,
      );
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
    final blocked = evaluateAccountBlockMessage(
      userDoc: userData,
      providerDoc: provSnap.data(),
    );
    if (blocked != null) {
      throw AuthSessionInvalidException(blocked);
    }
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
