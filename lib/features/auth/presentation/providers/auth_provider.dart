import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/api_client.dart';
import '../../../../core/services/fcm_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../routes.dart';
import '../../data/auth_repository.dart';
import '../../data/session_storage.dart';
import '../../domain/auth_state.dart';

final fcmServiceProvider = Provider<FcmService>((ref) {
  final service = FcmService(ref.read(apiClientProvider));
  ref.onDispose(service.dispose);
  return service;
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return FirebaseApiAuthRepository(
    ref.read(apiClientProvider),
    ref.read(fcmServiceProvider),
  );
});

final sessionStorageProvider = Provider<SessionStorage>((ref) {
  return SessionStorage();
});

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();

  /// Loads onboarding flag and restores active Firebase Auth / cached session.
  Future<AuthState> initializeSession() async {
    try {
      final stored = await ref.read(sessionStorageProvider).readSession();
      final firebaseSignedIn = Firebase.apps.isNotEmpty &&
          FirebaseAuth.instance.currentUser != null;

      if (firebaseSignedIn) {
        final fbUser = FirebaseAuth.instance.currentUser!;
        final token = await fbUser.getIdToken();
        final repo = ref.read(authRepositoryProvider);
        final remoteUser = await repo.fetchCurrentUserProfile(
          preferredRole: stored.user?.role,
        );
        final resolvedUser = remoteUser ??
            stored.user ??
            AppUser(
              id: fbUser.uid,
              name: fbUser.displayName ?? '',
              email: fbUser.email ?? '',
              phone: fbUser.phoneNumber ?? '',
              role: UserRole.user,
            );
        if (token != null && token.isNotEmpty) {
          await ref
              .read(sessionStorageProvider)
              .saveSession(user: resolvedUser, token: token);
        }
        _bindFcmForUser(resolvedUser);
        final next = state.copyWith(
          isInitialized: true,
          hasSeenOnboarding: true,
          isAuthenticated: true,
          authToken: token ?? stored.authToken,
          selectedRole: resolvedUser.role,
          currentUser: resolvedUser,
        );
        state = next;
        return next;
      }

      if (stored.hasValidSession && Firebase.apps.isEmpty) {
        final next = state.copyWith(
          isInitialized: true,
          hasSeenOnboarding: stored.onboardingCompleted,
          isAuthenticated: true,
          authToken: stored.authToken,
          selectedRole: stored.user!.role,
          currentUser: stored.user!,
        );
        state = next;
        return next;
      }

      final next = state.copyWith(
        isInitialized: true,
        hasSeenOnboarding: stored.onboardingCompleted,
        isAuthenticated: false,
        clearAuthToken: true,
      );
      state = next;
      return next;
    } catch (_) {
      final fallback = state.copyWith(
        isInitialized: true,
        hasSeenOnboarding: false,
        isAuthenticated: false,
        clearAuthToken: true,
      );
      state = fallback;
      return fallback;
    }
  }

  void _bindFcmForUser(AppUser user) {
    final roleStr = user.role == UserRole.provider ? 'provider' : 'user';
    ref.read(fcmServiceProvider).initializeForUser(
          role: roleStr,
          onNavigateRoute: (route) {
            appRouter.push(route);
          },
        );
  }

  /// Marks onboarding complete while leaving login state untouched.
  Future<void> completeOnboarding() async {
    try {
      await ref.read(sessionStorageProvider).setOnboardingCompleted(true);
    } finally {
      state = state.copyWith(
        isInitialized: true,
        hasSeenOnboarding: true,
      );
    }
  }

  void setRole(UserRole role) {
    state = state.copyWith(selectedRole: role);
  }

  Future<void> _saveAuthenticatedSession(AppUser user) async {
    final token = (Firebase.apps.isNotEmpty &&
            FirebaseAuth.instance.currentUser != null)
        ? (await FirebaseAuth.instance.currentUser!.getIdToken()) ??
            'firebase_${user.id}'
        : 'session_${user.id}';

    await ref.read(sessionStorageProvider).saveSession(user: user, token: token);
    _bindFcmForUser(user);
    state = state.copyWith(
      isInitialized: true,
      hasSeenOnboarding: true,
      isAuthenticated: true,
      authToken: token,
      selectedRole: user.role,
      currentUser: user,
      isLoading: false,
    );
  }

  Future<void> sendOtp({
    required String email,
    UserRole? role,
  }) async {
    final effectiveRole = role ?? state.selectedRole;
    state = state.copyWith(isLoading: true, selectedRole: effectiveRole);
    try {
      await ref.read(authRepositoryProvider).sendOtp(
            email: email,
            role: effectiveRole,
          );
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> verifyOtp({
    required String email,
    required String otp,
    UserRole? role,
    PendingRegistrationData? registration,
  }) async {
    final effectiveRole = registration?.role ?? role ?? state.selectedRole;
    state = state.copyWith(isLoading: true, selectedRole: effectiveRole);
    try {
      final user = await ref.read(authRepositoryProvider).verifyOtp(
            email: email,
            otp: otp,
            role: effectiveRole,
            registration: registration,
          );
      await _saveAuthenticatedSession(user);
    } finally {
      if (state.isLoading) {
        state = state.copyWith(isLoading: false);
      }
    }
  }

  Future<void> signInWithGoogle({UserRole? role}) async {
    final effectiveRole = role ?? state.selectedRole;
    state = state.copyWith(isLoading: true, selectedRole: effectiveRole);
    try {
      final user =
          await ref.read(authRepositoryProvider).signInWithGoogle(effectiveRole);
      await _saveAuthenticatedSession(user);
    } finally {
      if (state.isLoading) {
        state = state.copyWith(isLoading: false);
      }
    }
  }

  Future<void> switchRole(UserRole nextRole) async {
    final updatedUser = state.currentUser.copyWith(role: nextRole);
    state = state.copyWith(
      selectedRole: nextRole,
      currentUser: updatedUser,
    );
    if (state.isAuthenticated) {
      await ref.read(sessionStorageProvider).saveSession(
            user: updatedUser,
            token: state.authToken ?? 'session_${updatedUser.id}',
          );
    }
  }

  Future<void> updateProfile({
    required String name,
    required String email,
    required String phone,
    String? avatarPath,
    List<int>? avatarBytes,
  }) async {
    String? remoteUrl = avatarPath;
    if (avatarBytes != null &&
        Firebase.apps.isNotEmpty &&
        state.currentUser.id.isNotEmpty) {
      remoteUrl = await StorageService.uploadAvatar(
        uid: state.currentUser.id,
        bytes: avatarBytes is Uint8List ? avatarBytes : Uint8List.fromList(avatarBytes),
      );
    }

    final updatedUser = state.currentUser.copyWith(
      name: name,
      email: email,
      phone: phone,
      avatarPath: remoteUrl,
    );
    state = state.copyWith(
      avatarBytes: avatarBytes,
      currentUser: updatedUser,
    );
    await ref.read(authRepositoryProvider).syncProfile(
          name: name,
          email: email,
          phone: phone,
          avatarUrl: remoteUrl,
        );
    if (state.isAuthenticated) {
      await ref.read(sessionStorageProvider).saveSession(
            user: updatedUser,
            token: state.authToken ?? 'session_${updatedUser.id}',
          );
    }
  }

  Future<void> updateAvatarBytes(List<int> bytes, {String? path}) async {
    state = state.copyWith(
      avatarBytes: bytes,
      currentUser: state.currentUser.copyWith(avatarPath: path),
    );
    if (Firebase.apps.isNotEmpty && state.currentUser.id.isNotEmpty) {
      final url = await StorageService.uploadAvatar(
        uid: state.currentUser.id,
        bytes: bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      );
      final updated = state.currentUser.copyWith(avatarPath: url);
      state = state.copyWith(currentUser: updated);
      await ref.read(authRepositoryProvider).syncProfile(
            name: updated.name,
            email: updated.email,
            phone: updated.phone,
            avatarUrl: url,
          );
    }
  }

  /// Signs out Firebase Auth + Google Sign-In, clears FCM token, clears persisted session,
  /// and keeps onboarding_completed = true so returning users go to Login.
  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    await ref.read(sessionStorageProvider).clearSessionKeepingOnboarding();
    state = AuthState(
      isInitialized: true,
      hasSeenOnboarding: true,
      isAuthenticated: false,
      authToken: null,
      selectedRole: state.selectedRole,
    );
  }

  Future<void> signOut() => logout();
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
