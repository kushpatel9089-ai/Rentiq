import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../models/provider_profile.dart';

final _providerDocStreamProvider = StreamProvider<ProviderProfile?>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  if (uid.isEmpty || Firebase.apps.isEmpty) {
    return Stream.value(null);
  }
  return FirebaseFirestore.instance
      .collection('providers')
      .doc(uid)
      .snapshots()
      .map((snap) {
    final data = snap.data();
    if (data == null) return null;
    return ProviderProfile.fromMap(snap.id, data);
  });
});

class ProfileNotifier extends Notifier<ProviderProfile> {
  Uint8List? _localAvatarBytes;
  bool _userModeSwitch = false;

  @override
  ProviderProfile build() {
    final authUser = ref.watch(authProvider.select((s) => s.currentUser));
    final doc = ref.watch(_providerDocStreamProvider).value;
    if (doc != null) {
      return doc.copyWith(
        avatarBytes: _localAvatarBytes,
        userModeSwitch: _userModeSwitch,
      );
    }
    return ProviderProfile(
      id: authUser.id,
      businessName: authUser.companyName ?? authUser.name,
      ownerName: authUser.name,
      email: authUser.email,
      gstinNumber: authUser.gstin ?? '',
      avatarUrl: authUser.avatarPath ?? '',
      avatarBytes: _localAvatarBytes,
      userModeSwitch: _userModeSwitch,
    );
  }

  void setUserModeSwitch(bool value) {
    _userModeSwitch = value;
    state = state.copyWith(userModeSwitch: value);
  }

  Future<void> updateAvatar(Uint8List bytes) async {
    _localAvatarBytes = bytes;
    state = state.copyWith(avatarBytes: bytes);
    final uid = ref.read(authProvider).currentUser.id;
    if (uid.isEmpty || Firebase.apps.isEmpty) return;
    final url = await StorageService.uploadAvatar(uid: uid, bytes: bytes);
    await ref.read(apiClientProvider).patch(
          '/providers/me',
          body: {'avatarUrl': url},
        );
    state = state.copyWith(avatarUrl: url, avatarBytes: bytes);
  }

  Future<void> updateBusinessDetails({
    required String businessName,
    required String ownerName,
    required String email,
    required String gstinNumber,
  }) async {
    await ref.read(apiClientProvider).patch(
          '/providers/me',
          body: {
            'businessName': businessName,
            'ownerName': ownerName,
            'email': email,
            'gstin': gstinNumber,
          },
        );
    await ref.read(authProvider.notifier).updateProfile(
          name: ownerName,
          email: email,
          phone: ref.read(authProvider).currentUser.phone,
          companyName: businessName,
          gstin: gstinNumber,
        );
  }

  Future<void> updateBankAccount({
    required String bankName,
    required String holderName,
    required String accountDigits,
    required String ifscCode,
    required String upiId,
  }) async {
    final cleanDigits = accountDigits.replaceAll(RegExp('[^0-9]'), '');
    final last4 = cleanDigits.length >= 4
        ? cleanDigits.substring(cleanDigits.length - 4)
        : cleanDigits;
    await ref.read(apiClientProvider).patch(
          '/providers/me',
          body: {
            'bankAccount': {
              'bankName': bankName,
              'holderName': holderName,
              'accountLast4': last4,
              'ifscCode': ifscCode,
              'upiId': upiId,
            },
          },
        );
  }

  Future<void> updatePickupZones({
    required String zone,
    required int radiusKm,
    required bool sameDayHandoff,
  }) async {
    await ref.read(apiClientProvider).patch(
          '/providers/me',
          body: {
            'pickupZone': zone,
            'serviceRadiusKm': radiusKm,
            'sameDayHandoff': sameDayHandoff,
          },
        );
  }
}

final profileProvider = NotifierProvider<ProfileNotifier, ProviderProfile>(
  ProfileNotifier.new,
);
