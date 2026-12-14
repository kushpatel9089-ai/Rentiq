import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'core/constants/app_constants.dart';
import 'core/services/runtime_config_provider.dart';
import 'core/theme/app_theme.dart';
import 'routes/app_router.dart';

/// Root widget for the Rentiq Flutter app with Firestore-driven update prompt.
class RentiqProviderApp extends ConsumerStatefulWidget {
  const RentiqProviderApp({super.key});

  @override
  ConsumerState<RentiqProviderApp> createState() => _RentiqProviderAppState();
}

class _RentiqProviderAppState extends ConsumerState<RentiqProviderApp> {
  String _promptedVersion = '';

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<RuntimeAppConfig>>(runtimeAppConfigProvider, (
      _,
      next,
    ) {
      if (kIsWeb) return;
      final cfg = next.value;
      if (cfg == null) return;
      final latest = cfg.latestVersion;
      final apkUrl = cfg.apkUrl;
      if (apkUrl.isEmpty || latest == _promptedVersion) return;
      if (!RuntimeAppConfig.isVersionNewer(latest, AppConstants.appVersion)) {
        return;
      }

      _promptedVersion = latest;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final navCtx = appRouter.routerDelegate.navigatorKey.currentContext;
        if (navCtx == null || !navCtx.mounted) return;
        showDialog<void>(
          context: navCtx,
          builder: (dialogCtx) => AlertDialog(
            title: const Text('Update Available'),
            content: Text(
              'A newer version of Rentiq ($latest) is ready. Download the latest APK to get the newest fixes and features.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Later'),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.of(dialogCtx).pop();
                  final uri = Uri.tryParse(apkUrl);
                  if (uri != null) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                child: const Text('Download Update'),
              ),
            ],
          ),
        );
      });
    });

    return MaterialApp.router(
      title: 'Rentiq',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: appRouter,
    );
  }
}
