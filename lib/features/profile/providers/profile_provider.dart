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
  String _boundUid = '';
  Uint8List? _localAvatarBytes;

  @override
  ProviderProfile build() {
    final authUser = ref.watch(authProvider.select((s) => s.currentUser));
    if (authUser.id != _boundUid) {
      _boundUid = authUser.id;
      _localAvatarBytes = null;
    }
    final doc = ref.watch(_providerDocStreamProvider).value;
    if (doc != null) {
      return doc.copyWith(avatarBytes: _localAvatarBytes);
    }
    return ProviderProfile(
      id: authUser.id,
      businessName: authUser.companyName ?? authUser.name,
      ownerName: authUser.name,
      email: authUser.email,
      gstinNumber: authUser.gstin ?? '',
      avatarUrl: authUser.avatarPath ?? '',
      avatarBytes: _localAvatarBytes,
    );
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
    final body = <String, dynamic>{
      'businessName': businessName,
      'ownerName': ownerName,
      'email': email,
    };
    final allowGstinUpdate = !state.isKycApproved && !state.isKycPending;
    if (allowGstinUpdate) {
      body['gstin'] = gstinNumber;
    }
    final resp = await ref.read(apiClientProvider).patch(
          '/providers/me',
          body: body,
        );
    final nextKyc = resp['kycStatus']?.toString() ?? state.kycStatus;
    final nextBadge = switch (nextKyc.trim().toLowerCase()) {
      'verified' || 'gstin_verified' || 'approved' => 'KYC Approved',
      'rejected' => 'KYC Rejected',
      'not_uploaded' || 'not_submitted' => 'KYC Not Uploaded',
      _ => 'KYC Under Review',
    };
    state = state.copyWith(
      businessName: resp['businessName']?.toString() ?? businessName,
      ownerName: resp['ownerName']?.toString() ?? ownerName,
      gstinNumber: resp['gstin']?.toString() ??
          (allowGstinUpdate ? gstinNumber : state.gstinNumber),
      kycStatus: nextKyc,
      kycBadge: nextBadge,
      kycRejectedReason: resp['kycRejectedReason']?.toString() ?? '',
    );
    await ref.read(authProvider.notifier).updateProfile(
          name: ownerName,
          email: email,
          phone: ref.read(authProvider).currentUser.phone,
          companyName: businessName,
          gstin: allowGstinUpdate ? gstinNumber : state.gstinNumber,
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
    final payloadBank = <String, dynamic>{
      'bankName': bankName,
      'holderName': holderName,
      'ifscCode': ifscCode,
      'upiId': upiId,
    };
    if (cleanDigits.isNotEmpty) {
      // Sent over HTTPS to the Render API, which AES-256-GCM encrypts it
      // into providers/{uid}/private/bank and persists only the masked suffix publicly.
      payloadBank['accountNumber'] = cleanDigits;
      payloadBank['accountLast4'] = last4;
    }
    final resp = await ref.read(apiClientProvider).patch(
          '/providers/me',
          body: {'bankAccount': payloadBank},
        );
    final bankResp =
        (resp['bankAccount'] as Map?)?.cast<String, dynamic>() ?? const {};
    final nextLast4 = bankResp['accountLast4']?.toString() ?? last4;
    final nextMasked = bankResp['accountNumberMasked']?.toString() ??
        (nextLast4.isNotEmpty
            ? ProviderProfile.maskAccountNumber(nextLast4)
            : state.accountNumberMasked);
    state = state.copyWith(
      bankName: bankResp['bankName']?.toString() ?? bankName,
      accountHolderName: bankResp['holderName']?.toString() ?? holderName,
      accountLast4: nextLast4,
      accountNumberMasked: nextMasked,
      ifscCode: bankResp['ifscCode']?.toString() ?? ifscCode,
      upiId: bankResp['upiId']?.toString() ?? upiId,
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
