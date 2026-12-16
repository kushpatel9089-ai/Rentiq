import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../config/app_backend_config.dart';

/// Initializes Firebase Core, Firestore offline persistence, Emulator hooks, and App Check.
abstract final class FirebaseBootstrap {
  static bool _initialized = false;
  static String? initializationError;

  static bool get isReady => _initialized && Firebase.apps.isNotEmpty;

  static Future<void> initialize() async {
    if (_initialized) return;
    try {
      if (Firebase.apps.isEmpty) {
        if (AppBackendConfig.useFirebaseEmulator) {
          try {
            await Firebase.initializeApp(
              options: AppBackendConfig.resolveFirebaseOptions(),
            );
          } catch (_) {
            await Firebase.initializeApp(demoProjectId: 'demo-rentiq');
          }
        } else {
          await Firebase.initializeApp(
            options: AppBackendConfig.resolveFirebaseOptions(),
          );
        }
      }

      final firestore = FirebaseFirestore.instance;
      firestore.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );

      if (kIsWeb) {
        try {
          await FirebaseAuth.instance.setPersistence(Persistence.LOCAL);
        } catch (_) {}
      }

      if (AppBackendConfig.useFirebaseEmulator) {
        final host = AppBackendConfig.emulatorHost;
        firestore.useFirestoreEmulator(
          host,
          AppBackendConfig.firestoreEmulatorPort,
        );
        await FirebaseAuth.instance.useAuthEmulator(
          host,
          AppBackendConfig.authEmulatorPort,
        );
      } else if (!kIsWeb || AppBackendConfig.webRecaptchaSiteKey.isNotEmpty) {
        try {
          await FirebaseAppCheck.instance.activate(
            providerWeb: AppBackendConfig.webRecaptchaSiteKey.isNotEmpty
                ? ReCaptchaV3Provider(AppBackendConfig.webRecaptchaSiteKey)
                : null,
            providerAndroid: kDebugMode
                ? const AndroidDebugProvider()
                : const AndroidPlayIntegrityProvider(),
            providerApple: kDebugMode
                ? const AppleDebugProvider()
                : const AppleAppAttestWithDeviceCheckFallbackProvider(),
          );
        } catch (err) {
          debugPrint('AppCheck activation skipped: $err');
        }
      }

      _initialized = true;
      initializationError = null;
    } catch (err) {
      initializationError = err.toString();
      debugPrint('FirebaseBootstrap initialize warning: $err');
    }
  }
}
