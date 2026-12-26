import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_typography.dart';
import 'app_apk_downloader_stub.dart'
    if (dart.library.io) 'app_apk_downloader_io.dart';
import 'app_apk_downloader_types.dart';
import 'firestore_quota_guard.dart';
import 'runtime_config_provider.dart';

/// Canonical release download fallbacks used when Firestore `app_config/public`
/// omits `apk_url` or is behind the latest GitHub Release tag.
abstract final class AppUpdateConstants {
  static const String githubLatestReleaseApi =
      'https://api.github.com/repos/kushpatel9089-ai/Rentiq/releases/latest';
  static const String defaultApkUrl =
      'https://github.com/kushpatel9089-ai/Rentiq/releases/latest/download/app-release.apk';
  static const String downloadPageUrl = 'https://rentiq-download-8220f.web.app';
  static const MethodChannel deviceChannel =
      MethodChannel('com.rentiq.rentiq/device');
  static const String dismissedVersionPrefKey =
      'rentiq_dismissed_update_version';
}

/// Reads the version string the user dismissed with "Later", if any.
Future<String> getDismissedUpdateVersion() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return AppUpdateInfo.normalizeTag(
      prefs.getString(AppUpdateConstants.dismissedVersionPrefKey) ?? '',
    );
  } catch (_) {
    return '';
  }
}

/// Persists a dismissed update tag so tapping "Later" suppresses repeat popups
/// for the same version until a newer release is published.
Future<void> setDismissedUpdateVersion(String version) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      AppUpdateConstants.dismissedVersionPrefKey,
      AppUpdateInfo.normalizeTag(version),
    );
  } catch (_) {}
}

/// Maps an Android CPU ABI (`arm64-v8a`, `armeabi-v7a`, `x86_64`) to its
/// matching split APK asset (~50% smaller than the universal `app-release.apk`).
String selectBestApkAssetName(String? abi) {
  final normalized = (abi ?? '').trim().toLowerCase();
  if (normalized.contains('arm64')) return 'app-arm64-v8a-release.apk';
  if (normalized.contains('armeabi')) return 'app-armeabi-v7a-release.apk';
  if (normalized.contains('x86_64')) return 'app-x86_64-release.apk';
  return 'app-release.apk';
}

/// Rewrites any Rentiq GitHub release or download-host APK URL (universal or
/// split) to the phone's matching split APK when [abi] is known.
String rewriteToBestSplitApkUrl(String url, String? abi) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return trimmed;
  final targetAsset = selectBestApkAssetName(abi);
  if (targetAsset == 'app-release.apk') return trimmed;
  final apkSuffix = RegExp(r'/app-[^/]+\.apk$');
  if (trimmed.contains('github.com/kushpatel9089-ai/Rentiq/releases/') &&
      apkSuffix.hasMatch(trimmed)) {
    return trimmed.replaceFirst(apkSuffix, '/$targetAsset');
  }
  if (trimmed.contains('rentiq-download-8220f.web.app/') &&
      apkSuffix.hasMatch(trimmed)) {
    final hostAsset = (targetAsset == 'app-armeabi-v7a-release.apk')
        ? 'app-armeabi-v7a-release.apk'
        : 'app-arm64-v8a-release.apk';
    return trimmed.replaceFirst(apkSuffix, '/$hostAsset');
  }
  return trimmed;
}

/// Reads the device's primary Android ABI via [AppUpdateConstants.deviceChannel].
/// Returns `null` on web/desktop/headless test environments.
Future<String?> getDevicePrimaryAbi() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    final abi = await AppUpdateConstants.deviceChannel
        .invokeMethod<String>('getPrimaryAbi');
    final trimmed = (abi ?? '').trim();
    return trimmed.isNotEmpty ? trimmed : null;
  } catch (_) {
    return null;
  }
}

/// Formats bytes into a readable MB string (e.g. `43.6 MB`).
String formatMegabytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  final mb = bytes / (1024 * 1024);
  return '${mb.toStringAsFixed(1)} MB';
}

/// Snapshot describing whether an app update is available from Firestore
/// `app_config/public` or GitHub Releases.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.downloadUrl,
    required this.hasUpdate,
    this.downloadSizeBytes,
    this.releaseNotes = '',
    this.source = 'local',
  });

  final String currentVersion;
  final String latestVersion;
  final String downloadUrl;
  final bool hasUpdate;
  final int? downloadSizeBytes;
  final String releaseNotes;
  final String source;

  String get downloadSizeLabel => formatMegabytes(downloadSizeBytes);

  static String normalizeTag(String raw) =>
      raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
}

/// Resolves installed package version (`version+build`), falling back to [AppConstants.appVersion].
Future<String> getInstalledVersionString() async {
  try {
    final info = await PackageInfo.fromPlatform();
    final ver = info.version.trim();
    final build = info.buildNumber.trim();
    if (ver.isNotEmpty) {
      return build.isNotEmpty ? '$ver+$build' : ver;
    }
  } catch (_) {}
  return AppConstants.appVersion;
}

typedef GithubReleaseSummary = ({
  String version,
  String downloadUrl,
  int? sizeBytes,
  String notes,
});

/// Checks GitHub's latest published release safely and selects the split APK
/// matching the device's CPU ABI (falling back to universal `app-release.apk`).
Future<GithubReleaseSummary?> fetchLatestGithubRelease({
  http.Client? client,
  String? deviceAbi,
}) async {
  final httpClient = client ?? http.Client();
  final shouldClose = client == null;
  try {
    final abi = deviceAbi ?? await getDevicePrimaryAbi();
    final preferredAsset = selectBestApkAssetName(abi);

    final resp = await httpClient
        .get(
          Uri.parse(AppUpdateConstants.githubLatestReleaseApi),
          headers: const {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200 || resp.body.isEmpty) return null;
    final raw = jsonDecode(resp.body);
    if (raw is! Map<String, dynamic>) return null;
    final tag = AppUpdateInfo.normalizeTag(raw['tag_name']?.toString() ?? '');
    if (tag.isEmpty) return null;

    var selectedUrl =
        rewriteToBestSplitApkUrl(AppUpdateConstants.defaultApkUrl, abi);
    int? selectedSize;

    final assets = raw['assets'];
    if (assets is List) {
      final apkMap = <String, ({String url, int? size})>{};
      for (final asset in assets) {
        if (asset is Map) {
          final name = asset['name']?.toString().toLowerCase() ?? '';
          final url = asset['browser_download_url']?.toString().trim() ?? '';
          final size = (asset['size'] as num?)?.toInt();
          if (name.endsWith('.apk') && url.startsWith('http')) {
            apkMap[name] = (url: url, size: size);
          }
        }
      }
      final match = apkMap[preferredAsset] ?? apkMap['app-release.apk'];
      if (match != null) {
        selectedUrl = match.url;
        selectedSize = match.size;
      }
    }

    return (
      version: tag,
      downloadUrl: selectedUrl,
      sizeBytes: selectedSize,
      notes: raw['body']?.toString().trim() ?? '',
    );
  } catch (_) {
    return null;
  } finally {
    if (shouldClose) httpClient.close();
  }
}

/// Evaluates update availability combining Firestore `app_config/public` and
/// GitHub Releases latest tag (whichever is newer), always preferring the
/// ABI-matched split APK on Android.
AppUpdateInfo evaluateAppUpdate({
  required String currentVersion,
  required RuntimeAppConfig runtimeConfig,
  String? deviceAbi,
  String? githubLatestVersion,
  String? githubApkUrl,
  int? githubApkSizeBytes,
  String? githubNotes,
}) {
  final cur = AppUpdateInfo.normalizeTag(
    currentVersion.trim().isNotEmpty
        ? currentVersion
        : AppConstants.appVersion,
  );
  final fsVersion = AppUpdateInfo.normalizeTag(runtimeConfig.latestVersion);
  final ghVersion = AppUpdateInfo.normalizeTag(githubLatestVersion ?? '');

  var bestVersion = cur;
  var bestUrl = kIsWeb
      ? AppUpdateConstants.downloadPageUrl
      : rewriteToBestSplitApkUrl(AppUpdateConstants.defaultApkUrl, deviceAbi);
  int? bestSize;
  var source = 'local';
  var notes = '';

  if (fsVersion.isNotEmpty &&
      RuntimeAppConfig.isVersionNewer(fsVersion, bestVersion)) {
    bestVersion = fsVersion;
    bestUrl = runtimeConfig.apkUrl.trim().isNotEmpty
        ? (kIsWeb
            ? runtimeConfig.apkUrl.trim()
            : rewriteToBestSplitApkUrl(runtimeConfig.apkUrl.trim(), deviceAbi))
        : (kIsWeb
            ? AppUpdateConstants.downloadPageUrl
            : rewriteToBestSplitApkUrl(
                AppUpdateConstants.defaultApkUrl,
                deviceAbi,
              ));
    source = 'firestore';
  }

  if (ghVersion.isNotEmpty &&
      RuntimeAppConfig.isVersionNewer(ghVersion, bestVersion)) {
    bestVersion = ghVersion;
    bestUrl = (githubApkUrl != null && githubApkUrl.trim().isNotEmpty)
        ? (kIsWeb
            ? AppUpdateConstants.downloadPageUrl
            : rewriteToBestSplitApkUrl(githubApkUrl.trim(), deviceAbi))
        : (kIsWeb
            ? AppUpdateConstants.downloadPageUrl
            : rewriteToBestSplitApkUrl(
                AppUpdateConstants.defaultApkUrl,
                deviceAbi,
              ));
    bestSize = githubApkSizeBytes;
    source = 'github';
    notes = githubNotes ?? '';
  }

  final hasUpdate = RuntimeAppConfig.isVersionNewer(bestVersion, cur);
  return AppUpdateInfo(
    currentVersion: cur,
    latestVersion: bestVersion,
    downloadUrl: bestUrl,
    hasUpdate: hasUpdate,
    downloadSizeBytes: bestSize,
    releaseNotes: notes,
    source: source,
  );
}

/// Cached device primary CPU ABI (null on web/non-Android).
final deviceAbiProvider = FutureProvider<String?>((ref) async {
  return getDevicePrimaryAbi();
});

/// Fetches GitHub latest release metadata once per session (refreshable via `ref.invalidate`).
final githubLatestReleaseProvider =
    FutureProvider<GithubReleaseSummary?>((ref) async {
  final abi = await ref.watch(deviceAbiProvider.future);
  return fetchLatestGithubRelease(deviceAbi: abi);
});

/// Reads the real installed platform version (`version+build`) via `package_info_plus`
/// so updates never loop when `AppConstants.appVersion` lags behind `pubspec.yaml`.
final installedAppVersionProvider = FutureProvider<String>((ref) async {
  return getInstalledVersionString();
});

/// Single reactive update check provider consumed across the root app,
/// Renter Profile, Provider Profile, and About screen.
///
/// Waits until [installedAppVersionProvider] resolves before reporting
/// `hasUpdate: true` so the popup can never misfire against a stale constant.
final appUpdateInfoProvider = Provider<AppUpdateInfo>((ref) {
  final installedAsync = ref.watch(installedAppVersionProvider);
  final installed = installedAsync.value;
  if (installed == null || installed.trim().isEmpty) {
    return const AppUpdateInfo(
      currentVersion: AppConstants.appVersion,
      latestVersion: AppConstants.appVersion,
      downloadUrl: AppUpdateConstants.defaultApkUrl,
      hasUpdate: false,
      source: 'loading',
    );
  }
  final cfg =
      ref.watch(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
  final abi = ref.watch(deviceAbiProvider).value;
  final gh = ref.watch(githubLatestReleaseProvider).value;
  return evaluateAppUpdate(
    currentVersion: installed,
    runtimeConfig: cfg,
    deviceAbi: abi,
    githubLatestVersion: gh?.version,
    githubApkUrl: gh?.downloadUrl,
    githubApkSizeBytes: gh?.sizeBytes,
    githubNotes: gh?.notes,
  );
});

/// Formats bytes/sec into readable speed (e.g. `4.2 MB/s` or `620 KB/s`).
String formatDownloadSpeed(double bytesPerSec) {
  if (bytesPerSec <= 0) return '';
  final mb = bytesPerSec / (1024 * 1024);
  if (mb >= 1.0) return '${mb.toStringAsFixed(1)} MB/s';
  final kb = bytesPerSec / 1024;
  return '${kb.toStringAsFixed(0)} KB/s';
}

/// Opens the fast in-app 4-chunk parallel APK downloader dialog on Android
/// (with live %, MB/s speed, cancel, browser fallback, and auto-install launch),
/// or opens the link externally on Web / non-APK URLs.
Future<void> launchAppUpdateUrl(BuildContext context, String url) async {
  final target = url.trim().isNotEmpty
      ? url.trim()
      : (kIsWeb
          ? AppUpdateConstants.downloadPageUrl
          : AppUpdateConstants.defaultApkUrl);
  final shouldInAppDownload = !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      target.toLowerCase().contains('.apk');
  if (shouldInAppDownload) {
    await showAppUpdateDownloadDialog(context, downloadUrl: target);
    return;
  }
  await _openExternalUrl(context, target);
}

Future<void> _openExternalUrl(BuildContext context, String target) async {
  final uri = Uri.tryParse(target);
  if (uri == null) return;
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the update link. Please try again.'),
        ),
      );
    }
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not open the update link. Please try again.'),
      ),
    );
  }
}

bool _isUpdateDialogOpen = false;
bool _isDownloadDialogOpen = false;

/// Returns `true` when an update prompt or APK download dialog is already visible.
bool get isAnyAppUpdateDialogOpen =>
    _isUpdateDialogOpen || _isDownloadDialogOpen;

/// Modal progress dialog for the 4-parallel-chunk HTTP Range APK downloader.
Future<void> showAppUpdateDownloadDialog(
  BuildContext context, {
  required String downloadUrl,
}) async {
  if (_isDownloadDialogOpen || !context.mounted) return;
  _isDownloadDialogOpen = true;

  var cancelToken = ApkDownloadCancelToken();
  var started = false;
  var completed = false;
  String? errorText;
  String? savedPath;
  ApkDownloadProgress progress = (
    receivedBytes: 0,
    totalBytes: 0,
    speedBytesPerSec: 0,
    activeChunks: 4,
  );

  Future<String?> triggerInstall(BuildContext outerCtx, String path) async {
    try {
      final res = await AppUpdateConstants.deviceChannel
          .invokeMethod<String>('installApk', {'path': path});
      if (!outerCtx.mounted) return null;
      if (res == 'NEEDS_PERMISSION') {
        ScaffoldMessenger.of(outerCtx).showSnackBar(
          const SnackBar(
            content: Text(
              'Please allow "Install unknown apps" for Rentiq, then tap Install.',
            ),
            duration: Duration(seconds: 5),
          ),
        );
      }
      return null;
    } on PlatformException catch (e) {
      if (e.code == 'INVALID_APK' || e.code == 'NOT_FOUND') {
        return e.message ??
            'The downloaded update file is invalid. Please tap Retry or Open in Browser.';
      }
      if (outerCtx.mounted) {
        ScaffoldMessenger.of(outerCtx).showSnackBar(
          SnackBar(content: Text('Could not start installer: ${e.message ?? e.code}')),
        );
      }
      return null;
    } catch (e) {
      if (outerCtx.mounted) {
        ScaffoldMessenger.of(outerCtx).showSnackBar(
          SnackBar(content: Text('Could not start installer: $e')),
        );
      }
      return null;
    }
  }

  try {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setState) {
          void startDownload() {
            final currentToken = cancelToken;
            Future<void>.microtask(() async {
              try {
                final path = await downloadApkWithParallelChunks(
                  url: downloadUrl,
                  cancelToken: currentToken,
                  chunkCount: 4,
                  onProgress: (p) {
                    if (dialogCtx.mounted && !currentToken.isCancelled) {
                      setState(() => progress = p);
                    }
                  },
                );
                if (currentToken.isCancelled || !dialogCtx.mounted) return;
                if (path == null) {
                  Navigator.of(dialogCtx).pop();
                  return;
                }
                setState(() {
                  completed = true;
                  savedPath = path;
                });
                if (!context.mounted) return;
                final installErr = await triggerInstall(context, path);
                if (installErr != null && dialogCtx.mounted) {
                  setState(() {
                    completed = false;
                    savedPath = null;
                    errorText = installErr;
                  });
                }
              } catch (e) {
                if (!currentToken.isCancelled && dialogCtx.mounted) {
                  setState(() {
                    completed = false;
                    savedPath = null;
                    errorText = 'Download failed: $e';
                  });
                }
              }
            });
          }

          if (!started) {
            started = true;
            startDownload();
          }

          final ratio = progress.totalBytes > 0
              ? (progress.receivedBytes / progress.totalBytes).clamp(0.0, 1.0)
              : null;
          final pct =
              ratio != null ? '${(ratio * 100).toStringAsFixed(0)}%' : '';
          final recvLabel = formatMegabytes(progress.receivedBytes);
          final totalLabel = formatMegabytes(progress.totalBytes);
          final speedLabel = formatDownloadSpeed(progress.speedBytesPerSec);

          return AlertDialog(
            backgroundColor: AppColors.surface,
            shape: const RoundedRectangleBorder(borderRadius: AppRadius.brLg),
            title: Row(
              children: [
                const Icon(
                  Icons.downloading_rounded,
                  color: AppColors.primaryBlue,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    completed
                        ? 'Ready to Install'
                        : (errorText != null
                            ? 'Update Failed'
                            : 'Downloading Update'),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (errorText != null)
                  Text(
                    errorText!,
                    style: AppTypography.bodySmall(color: AppColors.dangerRed),
                  )
                else ...[
                  LinearProgressIndicator(
                    value: completed ? 1.0 : ratio,
                    minHeight: 8,
                    borderRadius: AppRadius.brPill,
                    backgroundColor: AppColors.surfaceTile,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.primaryBlue,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        totalLabel.isNotEmpty
                            ? '$recvLabel / $totalLabel'
                            : (recvLabel.isNotEmpty
                                ? recvLabel
                                : 'Connecting...'),
                        style: AppTypography.caption(
                          color: AppColors.textSecondary,
                        ).copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        completed
                            ? '100%'
                            : [
                                if (pct.isNotEmpty) pct,
                                if (speedLabel.isNotEmpty) speedLabel,
                              ].join(' · '),
                        style: AppTypography.caption(
                          color: AppColors.primaryBlue,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  if (!completed) ...[
                    const SizedBox(height: 6),
                    Text(
                      progress.activeChunks > 1
                          ? 'Accelerated ${progress.activeChunks}-stream download'
                          : 'Standard reliable download',
                      style: AppTypography.caption(color: AppColors.textMuted),
                    ),
                  ],
                ],
              ],
            ),
            actions: [
              if (!completed)
                TextButton(
                  onPressed: () {
                    cancelToken.cancel();
                    Navigator.of(dialogCtx).pop();
                  },
                  child: const Text('Cancel'),
                ),
              if (errorText != null) ...[
                TextButton(
                  onPressed: () {
                    cancelToken.cancel();
                    cancelToken = ApkDownloadCancelToken();
                    setState(() {
                      errorText = null;
                      completed = false;
                      savedPath = null;
                      progress = (
                        receivedBytes: 0,
                        totalBytes: 0,
                        speedBytesPerSec: 0,
                        activeChunks: 4,
                      );
                    });
                    startDownload();
                  },
                  child: const Text('Retry'),
                ),
                TextButton(
                  onPressed: () async {
                    Navigator.of(dialogCtx).pop();
                    if (!context.mounted) return;
                    await _openExternalUrl(context, downloadUrl);
                  },
                  child: const Text('Open in Browser'),
                ),
              ],
              if (completed && savedPath != null) ...[
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Close'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: AppColors.surface,
                  ),
                  onPressed: () async {
                    final installErr =
                        await triggerInstall(context, savedPath!);
                    if (installErr != null && dialogCtx.mounted) {
                      setState(() {
                        completed = false;
                        savedPath = null;
                        errorText = installErr;
                      });
                    }
                  },
                  child: const Text('Install'),
                ),
              ],
            ],
          );
        },
      ),
    );
  } finally {
    cancelToken.cancel();
    _isDownloadDialogOpen = false;
  }
}

/// Shows the unified in-app Update Available dialog.
Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdateInfo info,
}) async {
  if (_isUpdateDialogOpen || _isDownloadDialogOpen || !context.mounted) {
    return;
  }
  _isUpdateDialogOpen = true;
  var startDownloadAfterClose = false;

  final sizeSuffix = info.downloadSizeLabel.isNotEmpty
      ? ' (~${info.downloadSizeLabel})'
      : '';
  try {
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.brLg),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: AppColors.primaryBlue,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.system_update_rounded,
                color: AppColors.surface,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Text('Update Available')),
          ],
        ),
        content: Text(
          kIsWeb
              ? 'A newer version of Rentiq (v${info.latestVersion}) is available. Refresh or open the download page to get the latest updates.'
              : 'A newer version of Rentiq (v${info.latestVersion})$sizeSuffix is ready (you have v${info.currentVersion}). Tap Update Now to download the optimized update for your phone.',
          style: AppTypography.bodySmall(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await setDismissedUpdateVersion(info.latestVersion);
              if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
            },
            child: const Text('Later'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: AppColors.surface,
            ),
            onPressed: () {
              startDownloadAfterClose = true;
              Navigator.of(dialogCtx).pop();
            },
            child: const Text('Update Now'),
          ),
        ],
      ),
    );
  } finally {
    _isUpdateDialogOpen = false;
  }

  if (startDownloadAfterClose && context.mounted) {
    await launchAppUpdateUrl(context, info.downloadUrl);
  }
}

/// Manual "Check for updates" action for Profile & About screens.
Future<void> runManualUpdateCheck(
  BuildContext context,
  WidgetRef ref,
) async {
  await FirestoreQuotaGuard.invalidate('app_config_public');
  ref.invalidate(runtimeAppConfigProvider);
  ref.invalidate(githubLatestReleaseProvider);

  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('Checking for updates...'),
        duration: Duration(seconds: 2),
      ),
    );

  final current = await getInstalledVersionString();
  final abi = await getDevicePrimaryAbi();
  final gh = await fetchLatestGithubRelease(deviceAbi: abi);
  RuntimeAppConfig cfg;
  try {
    cfg = await ref.read(runtimeAppConfigProvider.future);
  } catch (_) {
    cfg = const RuntimeAppConfig();
  }
  final info = evaluateAppUpdate(
    currentVersion: current,
    runtimeConfig: cfg,
    deviceAbi: abi,
    githubLatestVersion: gh?.version,
    githubApkUrl: gh?.downloadUrl,
    githubApkSizeBytes: gh?.sizeBytes,
    githubNotes: gh?.notes,
  );

  if (!context.mounted) return;
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  if (info.hasUpdate) {
    await showAppUpdateDialog(context, info: info);
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "You're on the latest version (v${info.currentVersion}).",
        ),
      ),
    );
  }
}

/// Reusable rounded card showing update status or "Check for updates" on Profile screens.
class AppUpdateCard extends StatelessWidget {
  const AppUpdateCard({
    super.key,
    required this.info,
    required this.onUpdateTap,
    required this.onCheckTap,
  });

  final AppUpdateInfo info;
  final VoidCallback onUpdateTap;
  final VoidCallback onCheckTap;

  @override
  Widget build(BuildContext context) {
    final hasUpdate = info.hasUpdate;
    final sizeText = hasUpdate && info.downloadSizeLabel.isNotEmpty
        ? ' · ${info.downloadSizeLabel}'
        : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.brLg,
        boxShadow: AppShadows.cardSubtle,
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: hasUpdate
                  ? AppColors.primaryAction
                  : AppColors.walletBadgeFill,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              hasUpdate
                  ? Icons.system_update_rounded
                  : Icons.check_circle_outline_rounded,
              size: 18,
              color: hasUpdate
                  ? AppColors.surface
                  : AppColors.walletBadgeAccent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasUpdate
                      ? 'Update available (v${info.latestVersion}$sizeText)'
                      : 'App updates',
                  style: AppTypography.cardTitle(color: AppColors.textPrimary)
                      .copyWith(fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  hasUpdate
                      ? 'Tap Update now for the optimized update.'
                      : 'Current version v${info.currentVersion}',
                  style: AppTypography.caption(color: AppColors.textMuted)
                      .copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: hasUpdate ? onUpdateTap : onCheckTap,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primaryAction,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, AppSpacing.minTapTarget),
            ),
            child: Text(
              hasUpdate ? 'Update now' : 'Check',
              style: AppTypography.button(color: AppColors.primaryAction)
                  .copyWith(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
