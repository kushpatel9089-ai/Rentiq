import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class RuntimeAppConfig {
  const RuntimeAppConfig({
    this.helplinePhone = '',
    this.minWithdrawalAmount = 500,
    this.gstRate = 18,
    this.carouselIntervalSeconds = 3,
    this.saleCountdownSeconds = 16335,
    this.appVersion = '1.0.0',
    this.legalTerms = '',
    this.privacyPolicy = '',
    this.rentalTerms = '',
    this.instantUpiCheckout = true,
    this.emergencyMaintenance = false,
  });

  final String helplinePhone;
  final int minWithdrawalAmount;
  final int gstRate;
  final int carouselIntervalSeconds;
  final int saleCountdownSeconds;
  final String appVersion;
  final String legalTerms;
  final String privacyPolicy;
  final String rentalTerms;
  final bool instantUpiCheckout;
  final bool emergencyMaintenance;

  Duration get carouselDuration => Duration(
        seconds: carouselIntervalSeconds.clamp(1, 30),
      );

  Duration get saleCountdownDuration => Duration(
        seconds: saleCountdownSeconds.clamp(60, 86400 * 7),
      );

  factory RuntimeAppConfig.fromMap(Map<String, dynamic> map) {
    return RuntimeAppConfig(
      helplinePhone: map['helplinePhone']?.toString() ?? '',
      minWithdrawalAmount:
          (map['minWithdrawalAmount'] as num?)?.toInt() ?? 500,
      gstRate: (map['gstRate'] as num?)?.toInt() ?? 18,
      carouselIntervalSeconds:
          (map['carouselIntervalSeconds'] as num?)?.toInt() ?? 3,
      saleCountdownSeconds:
          (map['saleCountdownSeconds'] as num?)?.toInt() ?? 16335,
      appVersion: map['appVersion']?.toString() ?? '1.0.0',
      legalTerms: map['legalTerms']?.toString() ?? '',
      privacyPolicy: map['privacyPolicy']?.toString() ?? '',
      rentalTerms: map['rentalTerms']?.toString() ?? '',
      instantUpiCheckout: map['instantUpiCheckout'] as bool? ?? true,
      emergencyMaintenance: map['emergencyMaintenance'] as bool? ?? false,
    );
  }
}

/// Realtime stream of `app_config/public` synced from the Admin Panel.
final runtimeAppConfigProvider = StreamProvider<RuntimeAppConfig>((ref) {
  if (Firebase.apps.isEmpty) {
    return Stream.value(const RuntimeAppConfig());
  }
  return FirebaseFirestore.instance
      .collection('app_config')
      .doc('public')
      .snapshots()
      .map((snap) {
        final data = snap.data();
        if (data == null) return const RuntimeAppConfig();
        return RuntimeAppConfig.fromMap(data);
      });
});
