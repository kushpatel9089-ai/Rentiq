import 'package:material_ui/material_ui.dart';
import 'core/theme/app_theme.dart';
import 'routes/app_router.dart';

/// Root widget for the Rentiq Flutter app.
class RentiqProviderApp extends StatelessWidget {
  const RentiqProviderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Rentiq',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: appRouter,
    );
  }
}
