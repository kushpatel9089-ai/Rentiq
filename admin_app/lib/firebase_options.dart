import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Firebase options for `rentiq-8220f` (same project as user/provider apps).
/// Override environment targets at build time with `--dart-define`:
///   --dart-define=APP_ENV=prod|dev
///   --dart-define=API_URL=https://rentiq-api-0j75.onrender.com/api/v1
class AdminFirebaseOptions {
  static const String appEnv = String.fromEnvironment('APP_ENV', defaultValue: 'prod');
  static const String apiBaseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://rentiq-api-0j75.onrender.com/api/v1',
  );

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBjJpRX-fzlD62hdtp4ArmwCQ1yK8cQS8I',
    appId: '1:8627158144:web:799c973f3f9cd04c427a65',
    messagingSenderId: '8627158144',
    projectId: 'rentiq-8220f',
    authDomain: 'rentiq-8220f.firebaseapp.com',
    storageBucket: 'rentiq-8220f.firebasestorage.app',
    measurementId: 'G-GQR7375K1W',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBiw_J8Wj-Aj0cgio4uTQHz_f-E1ZK5ahQ',
    appId: '1:8627158144:android:8c11e99c63d60fd1427a65',
    messagingSenderId: '8627158144',
    projectId: 'rentiq-8220f',
    storageBucket: 'rentiq-8220f.firebasestorage.app',
  );
}
