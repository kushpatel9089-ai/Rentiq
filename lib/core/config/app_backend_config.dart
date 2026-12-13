import 'package:firebase_core/firebase_core.dart';
import '../../firebase_options.dart';

/// Build-time environment (`dev` / `prod`), API URL, Firebase, and payment config.
///
/// Override any flag via `--dart-define`:
/// - `--dart-define=APP_ENV=prod` (or `dev`)
/// - `--dart-define=RENTIQ_API_BASE_URL=https://rentlux-admin-api.onrender.com/api/v1`
/// - `--dart-define=USE_FIREBASE_EMULATOR=true`
/// - `--dart-define=EMULATOR_HOST=10.0.2.2`
/// - `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`
/// - `--dart-define=RECAPTCHA_SITE_KEY=...` (for Web App Check)
/// - `--dart-define=FCM_WEB_VAPID_KEY=...` (for Web push)
/// - Optional dev Firebase overrides:
///   `FIREBASE_PROJECT_ID`, `FIREBASE_API_KEY`, `FIREBASE_APP_ID`,
///   `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_AUTH_DOMAIN`, `FIREBASE_STORAGE_BUCKET`
abstract final class AppBackendConfig {
  static const String appEnv = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'prod',
  );

  static bool get isDev => appEnv.toLowerCase() == 'dev';

  static const String _explicitApiBaseUrl = String.fromEnvironment(
    'RENTIQ_API_BASE_URL',
    defaultValue: '',
  );

  static const String _prodApiBaseUrl =
      'https://rentlux-admin-api.onrender.com/api/v1';

  static const String _devApiBaseUrl = 'http://10.0.2.2:8000/api/v1';

  static String get apiBaseUrl => _explicitApiBaseUrl.isNotEmpty
      ? _explicitApiBaseUrl
      : (isDev ? _devApiBaseUrl : _prodApiBaseUrl);

  static const bool useFirebaseEmulator = bool.fromEnvironment(
    'USE_FIREBASE_EMULATOR',
    defaultValue: false,
  );

  static const String emulatorHost = String.fromEnvironment(
    'EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );

  static const int firestoreEmulatorPort = int.fromEnvironment(
    'FIRESTORE_EMULATOR_PORT',
    defaultValue: 8080,
  );

  static const int authEmulatorPort = int.fromEnvironment(
    'AUTH_EMULATOR_PORT',
    defaultValue: 9099,
  );

  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '',
  );

  static const String webRecaptchaSiteKey = String.fromEnvironment(
    'RECAPTCHA_SITE_KEY',
    defaultValue: '',
  );

  static const String webVapidKey = String.fromEnvironment(
    'FCM_WEB_VAPID_KEY',
    defaultValue: '',
  );

  static const String _fbProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: '',
  );
  static const String _fbApiKey = String.fromEnvironment(
    'FIREBASE_API_KEY',
    defaultValue: '',
  );
  static const String _fbAppId = String.fromEnvironment(
    'FIREBASE_APP_ID',
    defaultValue: '',
  );
  static const String _fbSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
    defaultValue: '',
  );
  static const String _fbAuthDomain = String.fromEnvironment(
    'FIREBASE_AUTH_DOMAIN',
    defaultValue: '',
  );
  static const String _fbStorageBucket = String.fromEnvironment(
    'FIREBASE_STORAGE_BUCKET',
    defaultValue: '',
  );

  /// Uses `--dart-define` Firebase project values when testing a separate `dev`
  /// Firebase project; otherwise defaults to `DefaultFirebaseOptions.currentPlatform`.
  static FirebaseOptions resolveFirebaseOptions() {
    if (_fbProjectId.isNotEmpty &&
        _fbApiKey.isNotEmpty &&
        _fbAppId.isNotEmpty &&
        _fbSenderId.isNotEmpty) {
      return FirebaseOptions(
        apiKey: _fbApiKey,
        appId: _fbAppId,
        messagingSenderId: _fbSenderId,
        projectId: _fbProjectId,
        authDomain: _fbAuthDomain.isEmpty ? null : _fbAuthDomain,
        storageBucket: _fbStorageBucket.isEmpty ? null : _fbStorageBucket,
      );
    }
    return DefaultFirebaseOptions.currentPlatform;
  }

  static const Duration apiTimeout = Duration(seconds: 30);
  static const List<Duration> coldStartBackoff = [
    Duration(milliseconds: 1500),
    Duration(milliseconds: 3500),
  ];
}
