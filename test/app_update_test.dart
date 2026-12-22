import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/services/app_update_service.dart';
import 'package:rentiq/core/services/runtime_config_provider.dart';

void main() {
  group('App update version comparison & evaluation', () {
    test('compares semantic versions, v-prefixes, and build numbers', () {
      expect(RuntimeAppConfig.isVersionNewer('1.0.15', '1.0.14'), isTrue);
      expect(RuntimeAppConfig.isVersionNewer('v1.0.15', '1.0.14'), isTrue);
      expect(RuntimeAppConfig.isVersionNewer('1.0.14+16', '1.0.14+15'), isTrue);
      expect(RuntimeAppConfig.isVersionNewer('1.0.14+15', '1.0.14+15'), isFalse);
      expect(RuntimeAppConfig.isVersionNewer('1.0.13', '1.0.14'), isFalse);
      expect(RuntimeAppConfig.isVersionNewer('1.1.0', '1.0.99'), isTrue);
    });

    test('uses GitHub release fallback when Firestore app_config is stale', () {
      const staleFirestore = RuntimeAppConfig(
        appVersion: '1.0.0',
        latestVersion: '1.0.0',
        apkUrl: '',
      );
      final info = evaluateAppUpdate(
        currentVersion: '1.0.13+14',
        runtimeConfig: staleFirestore,
        githubLatestVersion: 'v1.0.14',
        githubApkUrl:
            'https://github.com/kushpatel9089-ai/Rentiq/releases/download/v1.0.14/app-release.apk',
      );
      expect(info.hasUpdate, isTrue);
      expect(info.latestVersion, '1.0.14');
      expect(info.source, 'github');
      expect(info.downloadUrl, contains('v1.0.14/app-release.apk'));
    });

    test('falls back to default APK URL when Firestore apk_url is blank', () {
      const cfg = RuntimeAppConfig(
        appVersion: '1.0.14',
        latestVersion: '1.0.15',
        apkUrl: '',
      );
      final info = evaluateAppUpdate(
        currentVersion: '1.0.14',
        runtimeConfig: cfg,
      );
      expect(info.hasUpdate, isTrue);
      expect(info.downloadUrl, isNotEmpty);
    });
  });

  testWidgets('AppUpdateCard shows Update now when update exists and Check otherwise',
      (tester) async {
    var updateTapped = false;
    var checkTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppUpdateCard(
            info: const AppUpdateInfo(
              currentVersion: '1.0.13',
              latestVersion: '1.0.14',
              downloadUrl: AppUpdateConstants.defaultApkUrl,
              hasUpdate: true,
            ),
            onUpdateTap: () => updateTapped = true,
            onCheckTap: () => checkTapped = true,
          ),
        ),
      ),
    );
    expect(find.text('Update available (v1.0.14)'), findsOneWidget);
    await tester.tap(find.text('Update now'));
    expect(updateTapped, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppUpdateCard(
            info: const AppUpdateInfo(
              currentVersion: '1.0.14',
              latestVersion: '1.0.14',
              downloadUrl: AppUpdateConstants.defaultApkUrl,
              hasUpdate: false,
            ),
            onUpdateTap: () => updateTapped = true,
            onCheckTap: () => checkTapped = true,
          ),
        ),
      ),
    );
    expect(find.text('App updates'), findsOneWidget);
    await tester.tap(find.text('Check'));
    expect(checkTapped, isTrue);
  });
}
