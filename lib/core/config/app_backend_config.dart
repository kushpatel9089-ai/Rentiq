/// Build-time backend, Firebase Emulator, and payment configuration.
///
/// Override any flag via `--dart-define`:
/// - `--dart-define=RENTIQ_API_BASE_URL=https://rentlux-admin-api.onrender.com/api/v1`
/// - `--dart-define=USE_FIREBASE_EMULATOR=true`
/// - `--dart-define=EMULATOR_HOST=10.0.2.2`
/// - `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`
abstract final class AppBackendConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'RENTIQ_API_BASE_URL',
    defaultValue: 'https://rentlux-admin-api.onrender.com/api/v1',
  );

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

  static const int storageEmulatorPort = int.fromEnvironment(
    'STORAGE_EMULATOR_PORT',
    defaultValue: 9199,
  );

  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '',
  );

  static const Duration apiTimeout = Duration(seconds: 30);
  static const List<Duration> coldStartBackoff = [
    Duration(milliseconds: 1500),
    Duration(milliseconds: 3500),
  ];
}
