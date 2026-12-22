import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_typography.dart';
import 'runtime_config_provider.dart';

/// Canonical release download fallbacks used when Firestore `app_config/public`
/// omits `apk_url` or is behind the latest GitHub Release tag.
abstract final class AppUpdateConstants {
  static const String githubLatestReleaseApi =
      'https://api.github.com/repos/kushpatel9089-ai/Rentiq/releases/latest';
  static const String defaultApkUrl =
      'https://github.com/kushpatel9089-ai/Rentiq/releases/latest/download/app-release.apk';
  static const String downloadPageUrl = 'https://rentiq-download-8220f.web.app';
}

/// Snapshot describing whether an app update is available from Firestore
/// `app_config/public` or GitHub Releases.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.downloadUrl,
    required this.hasUpdate,
    this.releaseNotes = '',
    this.source = 'local',
  });

  final String currentVersion;
  final String latestVersion;
  final String downloadUrl;
  final bool hasUpdate;
  final String releaseNotes;
  final String source;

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

/// Checks GitHub's latest published release safely (returns `null` on offline/error/test).
Future<({String version, String downloadUrl, String notes})?>
    fetchLatestGithubRelease({http.Client? client}) async {
  final httpClient = client ?? http.Client();
  final shouldClose = client == null;
  try {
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

    var apkUrl = AppUpdateConstants.defaultApkUrl;
    final assets = raw['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is Map &&
            asset['name']?.toString().toLowerCase() == 'app-release.apk') {
          final url = asset['browser_download_url']?.toString().trim() ?? '';
          if (url.startsWith('http')) {
            apkUrl = url;
            break;
          }
        }
      }
    }
    return (
      version: tag,
      downloadUrl: apkUrl,
      notes: raw['body']?.toString().trim() ?? '',
    );
  } catch (_) {
    return null;
  } finally {
    if (shouldClose) httpClient.close();
  }
}

/// Evaluates update availability combining Firestore `app_config/public` and
/// GitHub Releases latest tag (whichever is newer).
AppUpdateInfo evaluateAppUpdate({
  required String currentVersion,
  required RuntimeAppConfig runtimeConfig,
  String? githubLatestVersion,
  String? githubApkUrl,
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
      : AppUpdateConstants.defaultApkUrl;
  var source = 'local';
  var notes = '';

  if (fsVersion.isNotEmpty && RuntimeAppConfig.isVersionNewer(fsVersion, bestVersion)) {
    bestVersion = fsVersion;
    bestUrl = runtimeConfig.apkUrl.trim().isNotEmpty
        ? runtimeConfig.apkUrl.trim()
        : (kIsWeb
            ? AppUpdateConstants.downloadPageUrl
            : AppUpdateConstants.defaultApkUrl);
    source = 'firestore';
  }

  if (ghVersion.isNotEmpty && RuntimeAppConfig.isVersionNewer(ghVersion, bestVersion)) {
    bestVersion = ghVersion;
    bestUrl = (githubApkUrl != null && githubApkUrl.trim().isNotEmpty)
        ? githubApkUrl.trim()
        : (kIsWeb
            ? AppUpdateConstants.downloadPageUrl
            : AppUpdateConstants.defaultApkUrl);
    source = 'github';
    notes = githubNotes ?? '';
  }

  final hasUpdate = RuntimeAppConfig.isVersionNewer(bestVersion, cur);
  return AppUpdateInfo(
    currentVersion: cur,
    latestVersion: bestVersion,
    downloadUrl: bestUrl,
    hasUpdate: hasUpdate,
    releaseNotes: notes,
    source: source,
  );
}

/// Fetches GitHub latest release metadata once per session (refreshable via `ref.invalidate`).
final githubLatestReleaseProvider =
    FutureProvider<({String version, String downloadUrl, String notes})?>(
        (ref) async {
  return fetchLatestGithubRelease();
});

/// Single reactive update check provider consumed across the root app,
/// Renter Profile, Provider Profile, and About screen.
final appUpdateInfoProvider = Provider<AppUpdateInfo>((ref) {
  final cfg =
      ref.watch(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
  final gh = ref.watch(githubLatestReleaseProvider).value;
  final current = AppConstants.appVersion;
  return evaluateAppUpdate(
    currentVersion: current,
    runtimeConfig: cfg,
    githubLatestVersion: gh?.version,
    githubApkUrl: gh?.downloadUrl,
    githubNotes: gh?.notes,
  );
});

/// Opens the update APK URL (or download page fallback) externally.
Future<void> launchAppUpdateUrl(BuildContext context, String url) async {
  final target = url.trim().isNotEmpty
      ? url.trim()
      : (kIsWeb
          ? AppUpdateConstants.downloadPageUrl
          : AppUpdateConstants.defaultApkUrl);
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

/// Shows the unified in-app Update Available dialog.
Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdateInfo info,
}) async {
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
            : 'A newer version of Rentiq (v${info.latestVersion}) is ready (you have v${info.currentVersion}). Tap Update Now to download and install the latest APK.',
        style: AppTypography.bodySmall(color: AppColors.textSecondary),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(),
          child: const Text('Later'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryBlue,
            foregroundColor: AppColors.surface,
          ),
          onPressed: () async {
            Navigator.of(dialogCtx).pop();
            await launchAppUpdateUrl(context, info.downloadUrl);
          },
          child: const Text('Update Now'),
        ),
      ],
    ),
  );
}

/// Manual "Check for updates" action for Profile & About screens.
Future<void> runManualUpdateCheck(
  BuildContext context,
  WidgetRef ref,
) async {
  ref.invalidate(runtimeAppConfigProvider);
  ref.invalidate(githubLatestReleaseProvider);

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('Checking for updates...'),
        duration: Duration(seconds: 2),
      ),
    );

  final current = await getInstalledVersionString();
  final gh = await fetchLatestGithubRelease();
  final cfg =
      ref.read(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
  final info = evaluateAppUpdate(
    currentVersion: current,
    runtimeConfig: cfg,
    githubLatestVersion: gh?.version,
    githubApkUrl: gh?.downloadUrl,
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
                      ? 'Update available (v${info.latestVersion})'
                      : 'App updates',
                  style: AppTypography.cardTitle(color: AppColors.textPrimary)
                      .copyWith(fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  hasUpdate
                      ? 'Tap Update now to install the latest version.'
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
