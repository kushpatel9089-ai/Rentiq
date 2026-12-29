/// Status of an incoming renter request shown on Dashboard & Rental Requests.
enum RentalRequestStatus { pending, approved, declined }

/// Lifecycle stage of a confirmed rental order (Screens 05, 06, 07).
enum OrderStage { readyForHandover, inUse, upcoming, completed }

/// Inspection outcome choices on Return & Inspection (Screen 07).
enum InspectionCondition { good, minorWear, damaged }

/// Incoming rental request model mapped from Firestore `bookings`.
class RentalRequestItem {
  const RentalRequestItem({
    required this.id,
    required this.renterName,
    required this.renterAvatar,
    required this.kycVerified,
    required this.productId,
    required this.productTitle,
    required this.productImage,
    required this.dateRange,
    required this.days,
    required this.payoutAmount,
    required this.depositAmount,
    required this.status,
  });

  final String id;
  final String renterName;
  final String renterAvatar;
  final bool kycVerified;
  final String productId;
  final String productTitle;
  final String productImage;
  final String dateRange;
  final int days;
  final int payoutAmount;
  final int depositAmount;
  final RentalRequestStatus status;

  factory RentalRequestItem.fromBookingMap(
    String id,
    Map<String, dynamic> map,
  ) {
    final stageStr = map['stage']?.toString() ?? 'requested';
    final status = switch (stageStr) {
      'requested' => RentalRequestStatus.pending,
      'cancelled' => RentalRequestStatus.declined,
      _ => RentalRequestStatus.approved,
    };

    final start = map['startDate']?.toString() ?? '';
    final end = map['endDate']?.toString() ?? '';
    final range =
        (start.isNotEmpty && end.isNotEmpty) ? '$start – $end' : start;

    return RentalRequestItem(
      id: id,
      renterName: map['userName']?.toString() ?? 'Customer',
      renterAvatar: map['userAvatar']?.toString() ?? '',
      kycVerified: (map['renterKycVerified'] as bool?) ?? false,
      productId: map['productId']?.toString() ?? '',
      productTitle: map['productTitle']?.toString() ?? '',
      productImage: map['productImage']?.toString() ?? '',
      dateRange: range,
      days: (map['days'] as num?)?.toInt() ?? 1,
      payoutAmount:
          (map['netRentalPayout'] as num?)?.toInt() ??
          (map['subtotal'] as num?)?.toInt() ??
          (map['totalAmount'] as num?)?.toInt() ??
          0,
      depositAmount: (map['escrowAmount'] as num?)?.toInt() ?? 0,
      status: status,
    );
  }

  RentalRequestItem copyWith({RentalRequestStatus? status}) {
    return RentalRequestItem(
      id: id,
      renterName: renterName,
      renterAvatar: renterAvatar,
      kycVerified: kycVerified,
      productId: productId,
      productTitle: productTitle,
      productImage: productImage,
      dateRange: dateRange,
      days: days,
      payoutAmount: payoutAmount,
      depositAmount: depositAmount,
      status: status ?? this.status,
    );
  }
}

/// Active / upcoming / completed provider rental order model mapped from Firestore `bookings`.
class ProviderOrder {
  const ProviderOrder({
    required this.id,
    required this.code,
    required this.productId,
    required this.productTitle,
    required this.productImage,
    required this.renterName,
    required this.renterAvatar,
    required this.dateRangeShort,
    required this.startDateIso,
    required this.endDateIso,
    required this.stage,
    required this.statusLabel,
    required this.depositAmount,
    required this.payoutAmount,
    required this.handoverOtp,
    required this.checklistItems,
    required this.checklistChecked,
    required this.inspectionCondition,
    required this.refundFullDeposit,
    required this.damageFee,
    this.returnPhotos = const [],
    this.lateDays = 0,
    this.lateFeeAmount = 0,
    this.rawStage = '',
    this.returnMode = 'provider_pickup',
  });

  final String id;
  final String code;
  final String productId;
  final String productTitle;
  final String productImage;
  final String renterName;
  final String renterAvatar;
  final String dateRangeShort;
  final String startDateIso;
  final String endDateIso;
  final OrderStage stage;
  final String statusLabel;
  final int depositAmount;
  final int payoutAmount;
  final String handoverOtp;
  final List<String> checklistItems;
  final List<bool> checklistChecked;
  final InspectionCondition inspectionCondition;
  final bool refundFullDeposit;
  final int damageFee;
  final List<String> returnPhotos;
  final int lateDays;
  final int lateFeeAmount;
  final String rawStage;
  final String returnMode;

  bool get canStartReturnPickup =>
      (rawStage == 'return_requested' || rawStage == 'pickup_scheduled') &&
      returnMode != 'self_handover';

  /// True when the booking start date is still in the future (before today).
  bool get isFutureScheduled {
    if (stage == OrderStage.inUse || stage == OrderStage.completed) return false;
    final raw = startDateIso.trim();
    if (raw.isEmpty) return false;
    final parsed = DateTime.tryParse(raw.length >= 10 ? raw.substring(0, 10) : raw);
    if (parsed == null) return false;
    final now = DateTime.now();
    final todayDay = DateTime(now.year, now.month, now.day);
    final startDay = DateTime(parsed.year, parsed.month, parsed.day);
    return todayDay.isBefore(startDay);
  }

  factory ProviderOrder.fromBookingMap(String id, Map<String, dynamic> map) {
    final stageStr = map['stage']?.toString() ?? 'confirmed';
    final startIso = map['startDateIso']?.toString() ?? '';
    final endIso = map['endDateIso']?.toString() ?? '';
    final startDisplay = map['startDate']?.toString() ?? '';
    final endDisplay = map['endDate']?.toString() ?? '';
    final shortRange = (startDisplay.isNotEmpty && endDisplay.isNotEmpty)
        ? '$startDisplay – $endDisplay'
        : startDisplay;

    final startParsed = DateTime.tryParse(startIso);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isFuturePickup =
        startParsed != null && startParsed.isAfter(today.add(const Duration(days: 1)));

    final OrderStage orderStage;
    final String statusText;
    switch (stageStr) {
      case 'in_use':
        orderStage = OrderStage.inUse;
        statusText = 'In Use • Active Rental';
      case 'completed':
      case 'returned':
        orderStage = OrderStage.completed;
        final dmg = (map['damageDeduction'] as num?)?.toInt() ?? 0;
        statusText = dmg > 0
            ? 'Completed • ₹$dmg Deducted'
            : 'Completed • Deposit Released';
      case 'out_for_delivery':
      case 'qr_verified':
        orderStage = OrderStage.readyForHandover;
        statusText = 'Ready for Handover';
      default:
        if (isFuturePickup) {
          orderStage = OrderStage.upcoming;
          statusText = 'Confirmed • Pickup $startDisplay';
        } else {
          orderStage = OrderStage.readyForHandover;
          statusText = 'Ready for Handover';
        }
    }

    final rawChecklist = (map['handoverChecklist'] as List?)
            ?.map((e) => (e as Map).cast<String, dynamic>())
            .toList() ??
        const [];
    final items = rawChecklist.isNotEmpty
        ? rawChecklist.map((e) => e['title']?.toString() ?? '').toList()
        : const [
            'Device Powered & Tested',
            'Original Charger Included',
            'Condition Photos Saved',
          ];
    final checks = rawChecklist.isNotEmpty
        ? rawChecklist.map((e) => (e['checked'] as bool?) ?? false).toList()
        : const [false, false, false];

    final rawCond = map['returnCondition']?.toString() ?? 'good';
    final cond = switch (rawCond) {
      'minorWear' || 'minor_wear' => InspectionCondition.minorWear,
      'damaged' => InspectionCondition.damaged,
      _ => InspectionCondition.good,
    };
    final damageDeduction = (map['damageDeduction'] as num?)?.toInt() ?? 0;

    return ProviderOrder(
      id: id,
      code: map['orderCode']?.toString() ?? '#$id',
      productId: map['productId']?.toString() ?? '',
      productTitle: map['productTitle']?.toString() ?? '',
      productImage: map['productImage']?.toString() ?? '',
      renterName: map['userName']?.toString() ?? 'Customer',
      renterAvatar: map['userAvatar']?.toString() ?? '',
      dateRangeShort: shortRange,
      startDateIso: startIso,
      endDateIso: endIso,
      stage: orderStage,
      statusLabel: statusText,
      depositAmount: (map['escrowAmount'] as num?)?.toInt() ?? 0,
      payoutAmount:
          (map['netRentalPayout'] as num?)?.toInt() ??
          (map['subtotal'] as num?)?.toInt() ??
          (map['totalAmount'] as num?)?.toInt() ??
          0,
      handoverOtp: map['handoverOtpCode']?.toString() ?? '',
      checklistItems: items,
      checklistChecked: checks,
      inspectionCondition: cond,
      refundFullDeposit: damageDeduction == 0,
      damageFee: damageDeduction,
      returnPhotos: (map['returnPhotos'] as List?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const <String>[],
      lateDays: (map['lateDays'] as num?)?.toInt() ?? 0,
      lateFeeAmount: (map['lateFeeAmount'] as num?)?.toInt() ?? 0,
      rawStage: stageStr,
      returnMode: map['returnMode']?.toString() ?? 'provider_pickup',
    );
  }

  ProviderOrder copyWith({
    OrderStage? stage,
    String? statusLabel,
    String? handoverOtp,
    List<bool>? checklistChecked,
    InspectionCondition? inspectionCondition,
    bool? refundFullDeposit,
    int? damageFee,
  }) {
    return ProviderOrder(
      id: id,
      code: code,
      productId: productId,
      productTitle: productTitle,
      productImage: productImage,
      renterName: renterName,
      renterAvatar: renterAvatar,
      dateRangeShort: dateRangeShort,
      startDateIso: startDateIso,
      endDateIso: endDateIso,
      stage: stage ?? this.stage,
      statusLabel: statusLabel ?? this.statusLabel,
      depositAmount: depositAmount,
      payoutAmount: payoutAmount,
      handoverOtp: handoverOtp ?? this.handoverOtp,
      checklistItems: checklistItems,
      checklistChecked: checklistChecked ?? this.checklistChecked,
      inspectionCondition: inspectionCondition ?? this.inspectionCondition,
      refundFullDeposit: refundFullDeposit ?? this.refundFullDeposit,
      damageFee: damageFee ?? this.damageFee,
      returnPhotos: returnPhotos,
      lateDays: lateDays,
      lateFeeAmount: lateFeeAmount,
      rawStage: rawStage,
      returnMode: returnMode,
    );
  }
}
