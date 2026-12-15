import 'package:firebase_core/firebase_core.dart';
import '../../firebase_options.dart';

/// Build-time environment (`dev` / `prod`), API URL, Firebase, and payment config.
///
/// Override any flag via `--dart-define`:
/// - `--dart-define=ENV=prod` (or `APP_ENV=prod` / `dev`)
/// - `--dart-define=API_BASE_URL=https://rentiq-api-0j75.onrender.com/api/v1`
///   (also accepts `RENTIQ_API_BASE_URL`)
/// - `--dart-define=USE_FIREBASE_EMULATOR=true`
/// - `--dart-define=EMULATOR_HOST=10.0.2.2`
/// - `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`
/// - `--dart-define=RECAPTCHA_SITE_KEY=...` (for Web App Check)
/// - `--dart-define=FCM_WEB_VAPID_KEY=...` (for Web push)
/// - Optional dev Firebase overrides:
///   `FIREBASE_PROJECT_ID`, `FIREBASE_API_KEY`, `FIREBASE_APP_ID`,
///   `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_AUTH_DOMAIN`, `FIREBASE_STORAGE_BUCKET`
abstract final class AppBackendConfig {
  static const String _envAlias = String.fromEnvironment(
    'ENV',
    defaultValue: '',
  );
  static const String _appEnvAlias = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'prod',
  );

  static String get appEnv =>
      _envAlias.trim().isNotEmpty ? _envAlias.trim() : _appEnvAlias.trim();

  static bool get isDev => appEnv.toLowerCase() == 'dev';

  static const String _apiBaseUrlAlias = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );
  static const String _rentiqApiBaseUrlAlias = String.fromEnvironment(
    'RENTIQ_API_BASE_URL',
    defaultValue: '',
  );

  static const String _prodApiBaseUrl =
      'https://rentiq-api-0j75.onrender.com/api/v1';

  static const String _devApiBaseUrl = 'http://10.0.2.2:8000/api/v1';

  /// Normalized API base URL ending with `/api/v1` (never a trailing slash).
  static String get apiBaseUrl {
    final explicit = _apiBaseUrlAlias.trim().isNotEmpty
        ? _apiBaseUrlAlias.trim()
        : _rentiqApiBaseUrlAlias.trim();
    var resolved =
        explicit.isNotEmpty ? explicit : (isDev ? _devApiBaseUrl : _prodApiBaseUrl);
    resolved = resolved.replaceAll(RegExp(r'/+$'), '');
    if (!resolved.endsWith('/api/v1')) {
      resolved = '$resolved/api/v1';
    }
    return resolved;
  }

  /// Root `/health` URL derived cleanly from [apiBaseUrl].
  static String get healthUrl {
    final root = apiBaseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');
    return '$root/health';
  }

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

  /// Web OAuth 2.0 client ID (`client_type: 3`) from `android/app/google-services.json`.
  /// Required by Android Credential Manager / Google Sign-In to issue an ID token.
  static const String _defaultGoogleWebClientId =
      '8627158144-v8l2dp0l3166rnoiesfeks2mvmfi0jkd.apps.googleusercontent.com';

  static String get effectiveGoogleServerClientId {
    final configured = googleServerClientId.trim();
    return configured.isNotEmpty ? configured : _defaultGoogleWebClientId;
  }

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

  /// 60s timeout accommodates Render free-tier 30-60s cold starts.
  static const Duration apiTimeout = Duration(seconds: 60);

  /// Exponential backoff for up to 3 automatic cold-start retries (2s, 4s, 8s).
  static const List<Duration> coldStartBackoff = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
  ];
}
