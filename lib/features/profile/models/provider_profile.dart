import 'dart:typed_data';

/// Provider identity, bank payout account & delivery settings backed by Firestore `providers`.
class ProviderProfile {
  const ProviderProfile({
    this.id = '',
    this.businessName = '',
    this.ownerName = '',
    this.email = '',
    this.kycStatus = 'pending_kyc',
    this.kycBadge = 'KYC Pending',
    this.kycRejectedReason = '',
    this.rating = 0.0,
    this.reviewCount = 0,
    this.gstinNumber = '',
    this.bankName = '',
    this.accountHolderName = '',
    this.accountNumberMasked = '',
    this.accountLast4 = '',
    this.ifscCode = '',
    this.upiId = '',
    this.pickupZone = '',
    this.serviceRadiusKm = 15,
    this.sameDayHandoff = true,
    this.avatarUrl = '',
    this.avatarBytes,
  });

  final String id;
  final String businessName;
  final String ownerName;
  final String email;
  final String kycStatus;
  final String kycBadge;
  final String kycRejectedReason;
  final double rating;
  final int reviewCount;
  final String gstinNumber;
  final String bankName;
  final String accountHolderName;
  final String accountNumberMasked;
  final String accountLast4;
  final String ifscCode;
  final String upiId;
  final String pickupZone;
  final int serviceRadiusKm;
  final bool sameDayHandoff;
  final String avatarUrl;
  final Uint8List? avatarBytes;

  bool get isKycApproved {
    final s = kycStatus.trim().toLowerCase();
    return s == 'verified' || s == 'gstin_verified' || s == 'approved';
  }

  bool get isKycPending {
    final s = kycStatus.trim().toLowerCase();
    return s == 'pending' || s == 'kyc_pending' || s == 'under_review';
  }

  bool get isKycRejected => kycStatus.trim().toLowerCase() == 'rejected';

  bool get hasBankAccount =>
      bankName.trim().isNotEmpty &&
      accountHolderName.trim().isNotEmpty &&
      accountLast4.trim().isNotEmpty &&
      ifscCode.trim().isNotEmpty;

  /// Formats a bank account number or last-4 suffix as `XXXXXX1234`.
  static String maskAccountNumber(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    if (digits.length <= 4) return 'XXXXXX$digits';
    return '${'X' * (digits.length - 4)}${digits.substring(digits.length - 4)}';
  }

  String get bankSummary {
    if (bankName.isEmpty && accountNumberMasked.isEmpty) {
      return 'Bank Account Not Linked';
    }
    if (accountNumberMasked.isEmpty) return bankName;
    return '$bankName • $accountNumberMasked';
  }

  factory ProviderProfile.fromMap(String id, Map<String, dynamic> map) {
    final bank = (map['bankAccount'] as Map?)?.cast<String, dynamic>() ?? const {};
    final last4 = bank['accountLast4']?.toString() ?? '';
    final serverMasked = bank['accountNumberMasked']?.toString() ?? '';
    final masked = serverMasked.isNotEmpty
        ? serverMasked
        : (last4.isNotEmpty ? maskAccountNumber(last4) : '');
    final kyc = map['kycStatus']?.toString() ?? 'not_uploaded';
    final badge = switch (kyc.trim().toLowerCase()) {
      'verified' || 'gstin_verified' || 'approved' => 'KYC & GSTIN Verified',
      'rejected' => 'KYC Rejected',
      'not_uploaded' || 'not_submitted' => 'KYC Not Uploaded',
      _ => 'KYC Under Review',
    };

    return ProviderProfile(
      id: id,
      businessName: map['businessName']?.toString() ?? '',
      ownerName: map['ownerName']?.toString() ?? '',
      email: map['email']?.toString() ?? '',
      kycStatus: kyc,
      kycBadge: badge,
      kycRejectedReason: map['kycRejectedReason']?.toString() ?? '',
      rating: (map['rating'] as num?)?.toDouble() ?? 0.0,
      reviewCount: (map['reviewCount'] as num?)?.toInt() ?? 0,
      gstinNumber: map['gstin']?.toString() ?? '',
      bankName: bank['bankName']?.toString() ?? '',
      accountHolderName: bank['holderName']?.toString() ?? '',
      accountNumberMasked: masked,
      accountLast4: last4,
      ifscCode: bank['ifscCode']?.toString() ?? '',
      upiId: bank['upiId']?.toString() ?? '',
      pickupZone: map['pickupZone']?.toString() ?? '',
      serviceRadiusKm: (map['serviceRadiusKm'] as num?)?.toInt() ?? 15,
      sameDayHandoff: map['sameDayHandoff'] as bool? ?? true,
      avatarUrl: map['avatarUrl']?.toString() ?? '',
    );
  }

  ProviderProfile copyWith({
    String? businessName,
    String? ownerName,
    String? email,
    String? kycStatus,
    String? kycBadge,
    String? kycRejectedReason,
    double? rating,
    int? reviewCount,
    String? gstinNumber,
    String? bankName,
    String? accountHolderName,
    String? accountNumberMasked,
    String? accountLast4,
    String? ifscCode,
    String? upiId,
    String? pickupZone,
    int? serviceRadiusKm,
    bool? sameDayHandoff,
    String? avatarUrl,
    Uint8List? avatarBytes,
  }) {
    return ProviderProfile(
      id: id,
      businessName: businessName ?? this.businessName,
      ownerName: ownerName ?? this.ownerName,
      email: email ?? this.email,
      kycStatus: kycStatus ?? this.kycStatus,
      kycBadge: kycBadge ?? this.kycBadge,
      kycRejectedReason: kycRejectedReason ?? this.kycRejectedReason,
      rating: rating ?? this.rating,
      reviewCount: reviewCount ?? this.reviewCount,
      gstinNumber: gstinNumber ?? this.gstinNumber,
      bankName: bankName ?? this.bankName,
      accountHolderName: accountHolderName ?? this.accountHolderName,
      accountNumberMasked: accountNumberMasked ?? this.accountNumberMasked,
      accountLast4: accountLast4 ?? this.accountLast4,
      ifscCode: ifscCode ?? this.ifscCode,
      upiId: upiId ?? this.upiId,
      pickupZone: pickupZone ?? this.pickupZone,
      serviceRadiusKm: serviceRadiusKm ?? this.serviceRadiusKm,
      sameDayHandoff: sameDayHandoff ?? this.sameDayHandoff,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      avatarBytes: avatarBytes ?? this.avatarBytes,
    );
  }
}
