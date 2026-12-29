import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/admin_security.dart';

class AdminAuthState {
  const AdminAuthState({
    this.user,
    this.roleLabel = 'Admin',
    this.loading = false,
    this.isAllowed = false,
    this.error,
  });

  final User? user;
  final String roleLabel;
  final bool loading;
  final bool isAllowed;
  final String? error;
}

class AdminAuthNotifier extends Notifier<AdminAuthState> {
  StreamSubscription<User?>? _sub;

  @override
  AdminAuthState build() {
    _listen();
    ref.onDispose(() => _sub?.cancel());
    return const AdminAuthState(loading: true);
  }

  void _listen() {
    try {
      _sub = FirebaseAuth.instance.authStateChanges().listen((user) async {
        if (user == null) {
          state = const AdminAuthState(loading: false, isAllowed: false);
          return;
        }
        await _verifyUser(user);
      });
    } catch (_) {
      state = const AdminAuthState(loading: false, isAllowed: false);
    }
  }

  Future<void> _verifyUser(User user) async {
    try {
      final tokenRes = await user.getIdTokenResult(true);
      final claims = tokenRes.claims;
      if (!isAllowedAdminClaims(claims)) {
        await FirebaseAuth.instance.signOut();
        state = const AdminAuthState(
          loading: false,
          isAllowed: false,
          error: 'This account is not allowed to open Rentiq Admin.',
        );
        return;
      }
      final role = claims?['role']?.toString().toLowerCase() ?? 'admin';
      const labels = {
        'super_admin': 'Owner / Main Admin',
        'admin': 'Admin',
        'kyc_officer': 'ID Checker',
        'finance_ops': 'Money Helper',
        'support_lead': 'Support Helper',
      };
      state = AdminAuthState(
        user: user,
        roleLabel: labels[role] ?? 'Admin',
        loading: false,
        isAllowed: true,
      );
    } catch (_) {
      state = const AdminAuthState(
        loading: false,
        isAllowed: false,
        error: 'We couldn\'t verify your account. Check your internet and try again.',
      );
    }
  }

  Future<void> signInWithEmail(String email, String password) async {
    state = const AdminAuthState(loading: true);
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      if (cred.user != null) {
        await _verifyUser(cred.user!);
      }
    } on FirebaseAuthException catch (e) {
      String msg = 'We couldn\'t sign you in. Check your email and password.';
      if (e.code == 'network-request-failed') {
        msg = 'Check your internet connection and try again.';
      } else if (e.code == 'too-many-requests') {
        msg = 'Too many tries. Please wait a minute and try again.';
      }
      state = AdminAuthState(loading: false, isAllowed: false, error: msg);
    } catch (_) {
      state = const AdminAuthState(
        loading: false,
        isAllowed: false,
        error: 'Something went wrong while signing in. Please try again.',
      );
    }
  }

  Future<void> signOut({String? reason}) async {
    await FirebaseAuth.instance.signOut();
    state = AdminAuthState(loading: false, isAllowed: false, error: reason);
  }
}

final adminAuthProvider = NotifierProvider<AdminAuthNotifier, AdminAuthState>(
  AdminAuthNotifier.new,
);
