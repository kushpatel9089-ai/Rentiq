import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/services/app_apk_downloader_types.dart';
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

    test('does not loop when installed PackageInfo matches latest release tag',
        () {
      const cfg = RuntimeAppConfig(
        appVersion: '1.0.16',
        latestVersion: '1.0.16',
        apkUrl: AppUpdateConstants.defaultApkUrl,
      );
      final info = evaluateAppUpdate(
        currentVersion: '1.0.18+19',
        runtimeConfig: cfg,
        githubLatestVersion: 'v1.0.18',
      );
      expect(info.hasUpdate, isFalse);
      expect(info.currentVersion, '1.0.18+19');
    });

    test('selects half-size ABI-matched split APK URLs automatically', () {
      expect(selectBestApkAssetName('arm64-v8a'), 'app-arm64-v8a-release.apk');
      expect(
        selectBestApkAssetName('armeabi-v7a'),
        'app-armeabi-v7a-release.apk',
      );
      expect(selectBestApkAssetName('x86_64'), 'app-x86_64-release.apk');
      expect(selectBestApkAssetName(null), 'app-release.apk');

      expect(
        rewriteToBestSplitApkUrl(
          'https://github.com/kushpatel9089-ai/Rentiq/releases/latest/download/app-release.apk',
          'arm64-v8a',
        ),
        'https://github.com/kushpatel9089-ai/Rentiq/releases/latest/download/app-arm64-v8a-release.apk',
      );
      expect(formatMegabytes(45677087), '43.6 MB');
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

  group('Parallel 4-chunk APK downloader helpers', () {
    test('buildByteRanges partitions file completely with no gaps or overlap', () {
      final ranges = buildByteRanges(1000, 4);
      expect(ranges.length, 4);
      expect(ranges.first.start, 0);
      expect(ranges.last.end, 999);
      for (var i = 1; i < ranges.length; i++) {
        expect(ranges[i].start, ranges[i - 1].end + 1);
      }

      // Odd byte size
      final odd = buildByteRanges(1003, 4);
      expect(odd.first.start, 0);
      expect(odd.last.end, 1002);
      expect(odd.fold<int>(0, (s, r) => s + (r.end - r.start + 1)), 1003);
    });

    test('formatDownloadSpeed prints MB/s and KB/s cleanly', () {
      expect(formatDownloadSpeed(0), '');
      expect(formatDownloadSpeed(512 * 1024), '512 KB/s');
      expect(formatDownloadSpeed(3.5 * 1024 * 1024), '3.5 MB/s');
    });

    test('ApkDownloadCancelToken invokes listeners once', () {
      final token = ApkDownloadCancelToken();
      var count = 0;
      token.addListener(() => count++);
      token.cancel();
      token.cancel();
      expect(token.isCancelled, isTrue);
      expect(count, 1);
      token.addListener(() => count++);
      expect(count, 2);
    });
  });
}
