import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'firestore_quota_guard.dart';

const String kDefaultMaintenanceMessage =
    'We are performing scheduled maintenance to improve Rentiq. Please try again shortly.';

const String kDefaultAdminApkUrl =
    'https://github.com/kushpatel9089-ai/Rentiq/releases/download/admin-latest/rentiq-admin-release.apk';

class RuntimeAppConfig {
  const RuntimeAppConfig({
    this.helplinePhone = '',
    this.minWithdrawalAmount = 500,
    this.gstRate = 18,
    this.carouselIntervalSeconds = 3,
    this.saleCountdownSeconds = 16335,
    this.appVersion = '1.0.0',
    this.latestVersion = '',
    this.apkUrl = '',
    this.adminApkUrl = '',
    this.legalTerms = '',
    this.privacyPolicy = '',
    this.rentalTerms = '',
    this.aboutDescription = '',
    this.ordersServedLabel = '1K+ Orders',
    this.instantUpiCheckout = true,
    this.emergencyMaintenance = false,
    this.maintenanceMessage = kDefaultMaintenanceMessage,
    this.showDemoReviews = false,
    this.notificationNavigationEnabled = false,
    this.returnPolicy = const {},
    this.heroBanner = const {},
    this.policyCards = const [],
    this.impactMetrics = const [],
  });

  final String helplinePhone;
  final int minWithdrawalAmount;
  final int gstRate;
  final int carouselIntervalSeconds;
  final int saleCountdownSeconds;
  final String appVersion;
  final String latestVersion;
  final String apkUrl;
  final String adminApkUrl;
  final String legalTerms;
  final String privacyPolicy;
  final String rentalTerms;
  final String aboutDescription;
  final String ordersServedLabel;
  final bool instantUpiCheckout;
  final bool emergencyMaintenance;
  final String maintenanceMessage;
  final bool showDemoReviews;
  final bool notificationNavigationEnabled;
  final Map<String, dynamic> returnPolicy;
  final Map<String, dynamic> heroBanner;
  final List<Map<String, dynamic>> policyCards;
  final List<Map<String, dynamic>> impactMetrics;

  Duration get carouselDuration => Duration(
        seconds: carouselIntervalSeconds.clamp(1, 30),
      );

  Duration get saleCountdownDuration => Duration(
        seconds: saleCountdownSeconds.clamp(60, 86400 * 7),
      );

  /// Compares dotted semantic versions AND optional build numbers,
  /// e.g. `v1.0.15` > `1.0.14`, and `1.0.14+16` > `1.0.14+15`.
  static bool isVersionNewer(String latest, String current) {
    final cleanedLatest = latest.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final cleanedCurrent = current.trim().replaceFirst(RegExp(r'^[vV]'), '');
    if (cleanedLatest.isEmpty || cleanedCurrent.isEmpty) return false;

    final latestParts = cleanedLatest.split('+');
    final currentParts = cleanedCurrent.split('+');

    final lp = latestParts.first
        .split('.')
        .map((s) => int.tryParse(s.trim()) ?? 0)
        .toList();
    final cp = currentParts.first
        .split('.')
        .map((s) => int.tryParse(s.trim()) ?? 0)
        .toList();
    final len = lp.length > cp.length ? lp.length : cp.length;
    for (var i = 0; i < len; i++) {
      final a = i < lp.length ? lp[i] : 0;
      final b = i < cp.length ? cp[i] : 0;
      if (a > b) return true;
      if (a < b) return false;
    }

    // Equal semantic version — compare +build number if both are present.
    final lb =
        latestParts.length > 1 ? int.tryParse(latestParts[1].trim()) : null;
    final cb =
        currentParts.length > 1 ? int.tryParse(currentParts[1].trim()) : null;
    if (lb != null && cb != null) {
      return lb > cb;
    }
    return false;
  }

  factory RuntimeAppConfig.fromMap(Map<String, dynamic> map) {
    final versionStr = map['appVersion']?.toString() ?? '1.0.0';
    final latestStr = map['latest_version']?.toString().trim() ??
        map['latestVersion']?.toString().trim() ??
        '';
    final apkStr = map['apk_url']?.toString().trim() ??
        map['apkUrl']?.toString().trim() ??
        '';
    final adminApkStr = map['admin_apk_url']?.toString().trim() ??
        map['adminApkUrl']?.toString().trim() ??
        '';
    return RuntimeAppConfig(
      helplinePhone: map['helplinePhone']?.toString() ?? '',
      minWithdrawalAmount:
          (map['minWithdrawalAmount'] as num?)?.toInt() ?? 500,
      gstRate: (map['gstRate'] as num?)?.toInt() ?? 18,
      carouselIntervalSeconds:
          (map['carouselIntervalSeconds'] as num?)?.toInt() ?? 3,
      saleCountdownSeconds:
          (map['saleCountdownSeconds'] as num?)?.toInt() ?? 16335,
      appVersion: versionStr,
      latestVersion: latestStr.isNotEmpty ? latestStr : versionStr,
      apkUrl: apkStr,
      adminApkUrl: adminApkStr,
      legalTerms: map['legalTerms']?.toString() ?? '',
      privacyPolicy: map['privacyPolicy']?.toString() ?? '',
      rentalTerms: map['rentalTerms']?.toString() ?? '',
      aboutDescription: map['aboutDescription']?.toString() ??
          map['description']?.toString() ??
          '',
      ordersServedLabel: map['ordersServedLabel']?.toString().trim().isNotEmpty ==
              true
          ? map['ordersServedLabel'].toString().trim()
          : '1K+ Orders',
      instantUpiCheckout: map['instantUpiCheckout'] as bool? ?? true,
      emergencyMaintenance: map['emergencyMaintenance'] as bool? ?? false,
      maintenanceMessage:
          (map['maintenanceMessage']?.toString().trim().isNotEmpty == true)
              ? map['maintenanceMessage'].toString().trim()
              : kDefaultMaintenanceMessage,
      showDemoReviews: map['showDemoReviews'] as bool? ?? false,
      notificationNavigationEnabled:
          map['notificationNavigationEnabled'] as bool? ?? false,
      returnPolicy: map['returnPolicy'] is Map
          ? (map['returnPolicy'] as Map).cast<String, dynamic>()
          : const {},
      heroBanner: map['heroBanner'] is Map
          ? (map['heroBanner'] as Map).cast<String, dynamic>()
          : const {},
      policyCards: (map['policies'] is List)
          ? (map['policies'] as List)
              .whereType<Map>()
              .map((m) => m.cast<String, dynamic>())
              .toList()
          : const [],
      impactMetrics: _parseImpactMetrics(map),
    );
  }

  static List<Map<String, dynamic>> _parseImpactMetrics(
    Map<String, dynamic> map,
  ) {
    final raw = map['impactMetrics'] ??
        ((map['impact'] is Map) ? (map['impact'] as Map)['metrics'] : null);
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .where((m) => (m['value']?.toString().trim() ?? '').isNotEmpty)
        .take(3)
        .toList();
  }
}

/// Cached stream of `app_config/public` synced from the Admin Panel (1h TTL).
final runtimeAppConfigProvider = StreamProvider<RuntimeAppConfig>((ref) {
  if (Firebase.apps.isEmpty) {
    return Stream.value(const RuntimeAppConfig());
  }
  return Stream.fromFuture(
    FirestoreQuotaGuard.getDocCached<RuntimeAppConfig>(
      cacheKey: 'app_config_public',
      ttl: FirestoreCacheTtl.appConfig,
      docRef: FirebaseFirestore.instance.collection('app_config').doc('public'),
      mapSnapshot: (snap) {
        final data = snap.data();
        if (data == null) return const RuntimeAppConfig();
        return RuntimeAppConfig.fromMap(data);
      },
    ).then((v) => v ?? const RuntimeAppConfig()),
  );
});

/// Strictly filters `app_config/impact.items` to only enabled entries with real
/// non-empty values (and a documented calculationMethod for CO₂ entries).
List<Map<String, dynamic>> filterValidImpactItems(List<dynamic> rawItems) {
  final out = <Map<String, dynamic>>[];
  for (final raw in rawItems) {
    if (raw is! Map) continue;
    final m = raw.cast<String, dynamic>();
    if (m['enabled'] != true) continue;
    final value = m['value']?.toString().trim() ?? '';
    if (value.isEmpty) continue;
    final key = (m['key']?.toString() ?? '').toLowerCase();
    final unit = (m['unit']?.toString() ?? '').toLowerCase();
    final caption = (m['caption']?.toString() ?? '').toLowerCase();
    final isCo2 = key.contains('co2') ||
        unit.contains('co2') ||
        unit.contains('co₂') ||
        caption.contains('co₂') ||
        caption.contains('co2');
    if (isCo2 && (m['calculationMethod']?.toString().trim() ?? '').isEmpty) {
      continue;
    }
    out.add(m);
    if (out.length >= 3) break;
  }
  return out;
}

/// Cached stream of `app_config/impact` (separate doc so older app versions are unaffected).
final impactConfigProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  if (Firebase.apps.isEmpty) {
    return Stream.value(const []);
  }
  return Stream.fromFuture(
    FirestoreQuotaGuard.getDocCached<List<Map<String, dynamic>>>(
      cacheKey: 'app_config_impact',
      ttl: FirestoreCacheTtl.appConfig,
      docRef: FirebaseFirestore.instance.collection('app_config').doc('impact'),
      mapSnapshot: (snap) {
        final data = snap.data();
        if (data == null) return const <Map<String, dynamic>>[];
        final rawItems = data['items'];
        if (rawItems is! List) return const <Map<String, dynamic>>[];
        return filterValidImpactItems(rawItems);
      },
    ).then((v) => v ?? const <Map<String, dynamic>>[]),
  );
});
