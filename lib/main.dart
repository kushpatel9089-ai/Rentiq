import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'app.dart';
import 'core/config/app_backend_config.dart';
import 'core/services/api_client.dart';
import 'core/services/firebase_bootstrap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseBootstrap.initialize();

  // Warm up the Render free-tier backend non-blockingly at app launch.
  if (kDebugMode) {
    developer.log(
      'Rentiq ENV=${AppBackendConfig.appEnv} API_BASE_URL=${AppBackendConfig.apiBaseUrl}',
      name: 'rentiq.boot',
    );
  }
  unawaited(ApiClient().warmUp());

  runApp(
    const ProviderScope(
      child: RentiqProviderApp(),
    ),
  );
}
