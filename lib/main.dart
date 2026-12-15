import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'app.dart';
import 'core/config/app_backend_config.dart';
import 'core/services/api_client.dart';
import 'core/services/firebase_bootstrap.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'routes/app_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseBootstrap.initialize();

  // Resolve persisted Firebase Auth + cached role/profile locally before first frame
  // so the native splash holds cleanly and the dashboard opens with zero login flash.
  final container = ProviderContainer();
  final initialAuth =
      await container.read(authProvider.notifier).initializeSession();
  appRouter.go(resolvePostAuthRoute(initialAuth));

  if (kDebugMode) {
    developer.log(
      'Rentiq ENV=${AppBackendConfig.appEnv} API_BASE_URL=${AppBackendConfig.apiBaseUrl}',
      name: 'rentiq.boot',
    );
  }
  unawaited(ApiClient().warmUp());

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const RentiqProviderApp(),
    ),
  );
}
