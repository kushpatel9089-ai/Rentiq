import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'core/router/app_router.dart';
import 'core/theme/admin_theme.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  await Firebase.initializeApp(options: AdminFirebaseOptions.currentPlatform);
  runApp(const ProviderScope(child: RentiqAdminApp()));
}

class RentiqAdminApp extends ConsumerWidget {
  const RentiqAdminApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(adminRouterProvider);
    return MaterialApp.router(
      title: 'Rentiq Admin',
      debugShowCheckedModeBanner: false,
      theme: AdminTheme.light,
      routerConfig: router,
    );
  }
}
