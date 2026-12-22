import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'app.dart';
import 'core/config/app_backend_config.dart';
import 'core/services/api_client.dart';
import 'core/services/firebase_bootstrap.dart';
import 'features/account/presentation/providers/account_provider.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/catalog/presentation/providers/catalog_provider.dart';
import 'routes/app_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseBootstrap.initialize();

  // Resolve persisted Firebase Auth + cached role/profile and local settings
  // before first frame so the native splash holds cleanly and opens ready.
  final container = ProviderContainer();
  await container
      .read(notificationPreferencesProvider.notifier)
      .loadLocalCache();
  final initialAuth =
      await container.read(authProvider.notifier).initializeSession();
  await container
      .read(selectedCityProvider.notifier)
      .loadSavedCity(uid: initialAuth.currentUser.id);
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
