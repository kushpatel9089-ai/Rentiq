import 'dart:async';
import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/api_client.dart';
import '../../../../core/services/fcm_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../routes.dart';
import '../../../account/presentation/providers/account_provider.dart';
import '../../../booking/presentation/providers/booking_provider.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../earnings/providers/earnings_provider.dart';
import '../../../listings/providers/listings_provider.dart';
import '../../../messages/providers/messages_provider.dart';
import '../../../notifications/providers/provider_notifications_provider.dart';
import '../../../orders/providers/orders_provider.dart';
import '../../../profile/providers/profile_provider.dart';
import '../../data/auth_repository.dart';
import '../../data/session_storage.dart';
import '../../domain/auth_state.dart';

/// Notifies [GoRouter] whenever authentication, onboarding, or role changes.
class AuthRouterRefreshNotifier extends ChangeNotifier {
  void trigger() => notifyListeners();
}

final AuthRouterRefreshNotifier authRouterRefreshNotifier =
    AuthRouterRefreshNotifier();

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
  StreamSubscription<User?>? _authSub;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _listenersBound = false;
  bool _handlingInvalidSession = false;

  static const Set<String> _terminalAuthErrorCodes = {
    'user-disabled',
    'user-not-found',
    'user-token-expired',
    'invalid-user-token',
    'requires-recent-login',
  };

  @override
  AuthState build() {
    ref.read(apiClientProvider).onSessionInvalidated = handleSessionInvalidated;
    ref.onDispose(() {
      unawaited(_authSub?.cancel());
      unawaited(_connectivitySub?.cancel());
    });
    return const AuthState();
  }

  void _emit(AuthState next) {
    final shouldRefreshRouter = state.isInitialized != next.isInitialized ||
        state.hasSeenOnboarding != next.hasSeenOnboarding ||
        state.isAuthenticated != next.isAuthenticated ||
        state.currentUser.role != next.currentUser.role ||
        state.currentUser.needsProfileSetup != next.currentUser.needsProfileSetup;
    state = next;
    if (shouldRefreshRouter) {
      authRouterRefreshNotifier.trigger();
    }
  }

  Future<bool> _hasNetworkConnectivitySafe() async {
    try {
      final results = await Connectivity()
          .checkConnectivity()
          .timeout(const Duration(milliseconds: 400));
      if (results.isEmpty) return false;
      return results.any((r) => r != ConnectivityResult.none);
    } on TimeoutException {
      return true;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return true;
    }
  }

  Future<User?> _resolveLocalFirebaseUser() async {
    if (Firebase.apps.isEmpty) return null;
    final current = FirebaseAuth.instance.currentUser;
    if (current != null) return current;
    try {
      return await FirebaseAuth.instance
          .authStateChanges()
          .first
          .timeout(const Duration(milliseconds: 800));
    } catch (_) {
      return FirebaseAuth.instance.currentUser;
    }
  }

  /// Restores persisted Firebase Auth session + cached profile/role without blocking on network.
  Future<AuthState> initializeSession() async {
    StoredSessionData? stored;
    try {
      stored = await ref.read(sessionStorageProvider).readSession();
      final firebaseActive = Firebase.apps.isNotEmpty;

      if (firebaseActive) {
        if (kIsWeb) {
          try {
            final redirectUser = await ref
                .read(authRepositoryProvider)
                .consumeWebRedirectSignIn(
                  fallbackRole: stored.user?.role ?? state.selectedRole,
                );
            if (redirectUser != null) {
              final fbUser = FirebaseAuth.instance.currentUser;
              final token = (fbUser != null ? await fbUser.getIdToken() : null) ??
                  'firebase_${redirectUser.id}';
              await ref
                  .read(sessionStorageProvider)
                  .saveSession(user: redirectUser, token: token);
              final onlineNow = await _hasNetworkConnectivitySafe();
              final immediate = state.copyWith(
                isInitialized: true,
                hasSeenOnboarding: true,
                isAuthenticated: true,
                isOffline: !onlineNow,
                authToken: token,
                selectedRole: redirectUser.role,
                currentUser: redirectUser,
                clearSessionEndedMessage: true,
                clearPendingGoogleLink: true,
              );
              _emit(immediate);
              _bindAuthAndConnectivityListeners();
              _bindFcmForUser(redirectUser);
              return immediate;
            }
          } on AuthLinkAccountException catch (e) {
            await ref.read(sessionStorageProvider).clearSessionKeepingOnboarding();
            final linkPending = state.copyWith(
              isInitialized: true,
              hasSeenOnboarding: true,
              isAuthenticated: false,
              clearAuthToken: true,
              pendingGoogleEmail: e.email,
              pendingGoogleCredential: e.pendingCredential,
              sessionEndedMessage: e.message,
            );
            _emit(linkPending);
            _bindAuthAndConnectivityListeners();
            return linkPending;
          } on AuthOtpException catch (e) {
            await ref.read(sessionStorageProvider).clearSessionKeepingOnboarding();
            final blocked = state.copyWith(
              isInitialized: true,
              hasSeenOnboarding: true,
              isAuthenticated: false,
              clearAuthToken: true,
              sessionEndedMessage: e.message,
            );
            _emit(blocked);
            _bindAuthAndConnectivityListeners();
            return blocked;
          }
        }

        final fbUser = await _resolveLocalFirebaseUser();
        final online = await _hasNetworkConnectivitySafe();
        if (fbUser != null) {
          final cachedUser = (stored.user != null && stored.user!.id == fbUser.uid)
              ? stored.user!
              : AppUser(
                  id: fbUser.uid,
                  name: fbUser.displayName ?? '',
                  email: fbUser.email ?? '',
                  phone: fbUser.phoneNumber ?? '',
                  role: stored.user?.role ?? UserRole.user,
                  avatarPath: fbUser.photoURL,
                );
          final immediate = state.copyWith(
            isInitialized: true,
            hasSeenOnboarding: true,
            isAuthenticated: true,
            isOffline: !online,
            authToken: stored.authToken ?? 'firebase_${fbUser.uid}',
            selectedRole: cachedUser.role,
            currentUser: cachedUser,
            clearSessionEndedMessage: true,
          );
          _emit(immediate);
          _bindAuthAndConnectivityListeners();
          _bindFcmForUser(cachedUser);
          unawaited(
            _refreshSessionInBackground(fbUser, preferredRole: cachedUser.role),
          );
          return immediate;
        }

        // Firebase is active and reports no user -> Firebase is the source of truth.
        if (stored.user != null || stored.isLoggedIn) {
          await ref.read(sessionStorageProvider).clearSessionKeepingOnboarding();
        }
        final loggedOut = state.copyWith(
          isInitialized: true,
          hasSeenOnboarding: stored.onboardingCompleted,
          isAuthenticated: false,
          isOffline: !online,
          clearAuthToken: true,
        );
        _emit(loggedOut);
        _bindAuthAndConnectivityListeners();
        return loggedOut;
      }

      // Headless / test environment without Firebase initialized.
      if (stored.hasValidSession) {
        final restored = state.copyWith(
          isInitialized: true,
          hasSeenOnboarding: stored.onboardingCompleted,
          isAuthenticated: true,
          isOffline: false,
          authToken: stored.authToken,
          selectedRole: stored.user!.role,
          currentUser: stored.user!,
          clearSessionEndedMessage: true,
        );
        _emit(restored);
        _bindAuthAndConnectivityListeners();
        return restored;
      }

      final loggedOut = state.copyWith(
        isInitialized: true,
        hasSeenOnboarding: stored.onboardingCompleted,
        isAuthenticated: false,
        isOffline: false,
        clearAuthToken: true,
      );
      _emit(loggedOut);
      return loggedOut;
    } catch (err, st) {
      developer.log(
        'initializeSession warning: $err',
        name: 'rentiq.auth',
        stackTrace: st,
      );
      final fbUser = Firebase.apps.isNotEmpty
          ? FirebaseAuth.instance.currentUser
          : null;
      if (fbUser != null) {
        final fallbackUser = stored?.user ??
            AppUser(
              id: fbUser.uid,
              name: fbUser.displayName ?? '',
              email: fbUser.email ?? '',
              phone: fbUser.phoneNumber ?? '',
              role: UserRole.user,
              avatarPath: fbUser.photoURL,
            );
        final immediate = state.copyWith(
          isInitialized: true,
          hasSeenOnboarding: true,
          isAuthenticated: true,
          isOffline: true,
          selectedRole: fallbackUser.role,
          currentUser: fallbackUser,
        );
        _emit(immediate);
        return immediate;
      }
      final fallback = state.copyWith(
        isInitialized: true,
        hasSeenOnboarding: stored?.onboardingCompleted ?? state.hasSeenOnboarding,
        isAuthenticated: false,
        clearAuthToken: true,
      );
      _emit(fallback);
      return fallback;
    }
  }

  void _bindAuthAndConnectivityListeners() {
    if (_listenersBound) return;
    _listenersBound = true;

    try {
      _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
        final online =
            results.isNotEmpty && results.any((r) => r != ConnectivityResult.none);
        if (state.isOffline != !online) {
          _emit(state.copyWith(isOffline: !online));
        }
        if (online && state.isAuthenticated && Firebase.apps.isNotEmpty) {
          final fbUser = FirebaseAuth.instance.currentUser;
          if (fbUser != null) {
            unawaited(
              _refreshSessionInBackground(
                fbUser,
                preferredRole: state.currentUser.role,
              ),
            );
          }
        }
      });
    } on MissingPluginException {
      // Ignore in widget tests without connectivity channel.
    } catch (_) {}

    if (Firebase.apps.isNotEmpty) {
      _authSub = FirebaseAuth.instance.idTokenChanges().listen((fbUser) {
        if (_handlingInvalidSession) return;
        if (fbUser == null && state.isAuthenticated) {
          unawaited(
            handleSessionInvalidated(
              'Your session has ended. Please sign in again.',
            ),
          );
        } else if (fbUser != null &&
            state.isAuthenticated &&
            state.currentUser.id.isNotEmpty &&
            fbUser.uid != state.currentUser.id) {
          unawaited(_clearUserScopedStateAndPersistence());
        }
      });
    }
  }

  Future<void> _refreshSessionInBackground(
    User fbUser, {
    required UserRole preferredRole,
  }) async {
    try {
      final token = await fbUser.getIdToken();
      final repo = ref.read(authRepositoryProvider);
      final remoteUser = await repo.fetchCurrentUserProfile(
        preferredRole: preferredRole,
      );
      if (!state.isAuthenticated) return;

      final merged = (remoteUser ?? state.currentUser).copyWith(
        role: preferredRole,
        hasRole: remoteUser?.hasRole ?? state.currentUser.hasRole,
      );
      if (token != null && token.isNotEmpty) {
        await ref.read(sessionStorageProvider).saveSession(
              user: merged,
              token: token,
            );
      }
      _emit(
        state.copyWith(
          isOffline: false,
          authToken: token ?? state.authToken,
          currentUser: merged,
          selectedRole: merged.role,
        ),
      );
    } on FirebaseAuthException catch (e) {
      developer.log(
        'Background Firebase auth refresh failed (${e.code}): ${e.message}',
        name: 'rentiq.auth',
      );
      if (_terminalAuthErrorCodes.contains(e.code)) {
        await handleSessionInvalidated(
          'Your session expired or your account was disabled. Please sign in again.',
        );
        return;
      }
      if (e.code == 'network-request-failed') {
        _emit(state.copyWith(isOffline: true));
      }
    } on AuthSessionInvalidException catch (e) {
      await handleSessionInvalidated(e.message);
    } catch (e) {
      developer.log('Background profile sync skipped: $e', name: 'rentiq.auth');
      final online = await _hasNetworkConnectivitySafe();
      if (!online && state.isAuthenticated) {
        _emit(state.copyWith(isOffline: true));
      }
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
      _emit(
        state.copyWith(
          isInitialized: true,
          hasSeenOnboarding: true,
        ),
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
    _bindAuthAndConnectivityListeners();
    _bindFcmForUser(user);
    _emit(
      state.copyWith(
        isInitialized: true,
        hasSeenOnboarding: true,
        isAuthenticated: true,
        isOffline: false,
        authToken: token,
        selectedRole: user.role,
        currentUser: user,
        isLoading: false,
        isGoogleLoading: false,
        clearSessionEndedMessage: true,
        clearPendingGoogleLink: true,
      ),
    );
  }

  Future<void> sendOtp({
    required String email,
    UserRole? role,
  }) async {
    if (state.isLoading || state.isGoogleLoading) return;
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
    if (state.isLoading || state.isGoogleLoading) return;
    final effectiveRole = registration?.role ?? role ?? state.selectedRole;
    final pendingCred = state.pendingGoogleCredential;
    state = state.copyWith(isLoading: true, selectedRole: effectiveRole);
    try {
      final repo = ref.read(authRepositoryProvider);
      final user = await repo.verifyOtp(
            email: email,
            otp: otp,
            role: effectiveRole,
            registration: registration,
          );
      if (pendingCred != null) {
        await repo.linkPendingCredential(pendingCred);
      }
      await _saveAuthenticatedSession(user);
    } finally {
      if (state.isLoading) {
        state = state.copyWith(isLoading: false);
      }
    }
  }

  Future<void> signInWithGoogle({UserRole? role}) async {
    if (state.isGoogleLoading || state.isLoading) return;
    final effectiveRole = role ?? state.selectedRole;
    state = state.copyWith(
      isGoogleLoading: true,
      selectedRole: effectiveRole,
      clearPendingGoogleLink: true,
    );
    try {
      final user =
          await ref.read(authRepositoryProvider).signInWithGoogle(effectiveRole);
      await _saveAuthenticatedSession(user);
    } on AuthLinkAccountException catch (e) {
      state = state.copyWith(
        pendingGoogleEmail: e.email,
        pendingGoogleCredential: e.pendingCredential,
      );
      rethrow;
    } finally {
      if (state.isGoogleLoading) {
        state = state.copyWith(isGoogleLoading: false);
      }
    }
  }

  void clearPendingGoogleLink() {
    if (state.pendingGoogleCredential != null ||
        state.pendingGoogleEmail != null) {
      state = state.copyWith(clearPendingGoogleLink: true);
    }
  }

  /// Switches active panel in multi-role accounts and persists it across restarts.
  Future<void> switchRole(UserRole nextRole) async {
    final updatedUser = state.currentUser.copyWith(
      role: nextRole,
      hasRole: true,
    );
    _emit(
      state.copyWith(
        selectedRole: nextRole,
        currentUser: updatedUser,
      ),
    );
    if (state.isAuthenticated) {
      await ref.read(sessionStorageProvider).saveSession(
            user: updatedUser,
            token: state.authToken ?? 'session_${updatedUser.id}',
          );
      unawaited(ref.read(authRepositoryProvider).syncLastActiveRole(nextRole));
    }
  }

  Future<void> updateProfile({
    required String name,
    required String email,
    required String phone,
    String? avatarPath,
    List<int>? avatarBytes,
    String? companyName,
    String? gstin,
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
      hasRole: true,
      companyName: companyName ?? state.currentUser.companyName,
      gstin: gstin ?? state.currentUser.gstin,
      hasProviderProfile: (companyName ?? state.currentUser.companyName ?? '')
              .trim()
              .isNotEmpty ||
          state.currentUser.hasProviderProfile,
    );
    _emit(
      state.copyWith(
        avatarBytes: avatarBytes,
        currentUser: updatedUser,
      ),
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
      _emit(state.copyWith(currentUser: updated));
      await ref.read(authRepositoryProvider).syncProfile(
            name: updated.name,
            email: updated.email,
            phone: updated.phone,
            avatarUrl: url,
          );
      if (state.isAuthenticated) {
        await ref.read(sessionStorageProvider).saveSession(
              user: updated,
              token: state.authToken ?? 'session_${updated.id}',
            );
      }
    }
  }

  Future<void> _clearUserScopedStateAndPersistence() async {
    await ref.read(sessionStorageProvider).clearSessionKeepingOnboarding();

    ref.invalidate(profileProvider);
    ref.invalidate(ordersProvider);
    ref.invalidate(listingsProvider);
    ref.invalidate(earningsProvider);
    ref.invalidate(providerNotificationsProvider);
    ref.invalidate(bookingDraftProvider);
    ref.invalidate(bookingsStreamProvider);
    ref.invalidate(addressesProvider);
    ref.invalidate(paymentMethodsProvider);
    ref.invalidate(notificationsStreamProvider);
    ref.invalidate(notificationPreferencesProvider);
    ref.invalidate(kycProvider);
    ref.invalidate(wishlistProvider);
    ref.invalidate(searchFilterProvider);
    ref.invalidate(chatConversationsProvider);
    ref.invalidate(messagesProvider);

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance.terminate();
        await FirebaseFirestore.instance.clearPersistence();
      } catch (_) {
        // Ignore if Firestore was already terminated or in test/web mode.
      }
    }
  }

  Future<void> handleSessionInvalidated(String message) async {
    if (_handlingInvalidSession || !state.isAuthenticated) return;
    _handlingInvalidSession = true;
    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (_) {
    } finally {
      _emit(
        AuthState(
          isInitialized: true,
          hasSeenOnboarding: true,
          isAuthenticated: false,
          isOffline: state.isOffline,
          authToken: null,
          selectedRole: state.selectedRole,
          sessionEndedMessage: message,
        ),
      );
      await _clearUserScopedStateAndPersistence();
      _handlingInvalidSession = false;
    }
  }

  void clearSessionEndedMessage() {
    if (state.sessionEndedMessage != null) {
      state = state.copyWith(clearSessionEndedMessage: true);
    }
  }

  /// Signs out Firebase Auth + Google Sign-In, clears FCM token, clears persisted session,
  /// and keeps onboarding_completed = true so returning users go to Login.
  Future<void> logout() async {
    _handlingInvalidSession = true;
    try {
      await ref.read(authRepositoryProvider).logout();
      _emit(
        AuthState(
          isInitialized: true,
          hasSeenOnboarding: true,
          isAuthenticated: false,
          isOffline: state.isOffline,
          authToken: null,
          selectedRole: state.selectedRole,
        ),
      );
      await _clearUserScopedStateAndPersistence();
    } finally {
      _handlingInvalidSession = false;
    }
  }

  Future<void> signOut() => logout();
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
