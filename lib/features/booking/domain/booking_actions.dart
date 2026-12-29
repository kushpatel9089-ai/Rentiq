import 'booking.dart';

/// Resolved UI capabilities for a booking based on its authoritative server stage.
class BookingActionPolicy {
  const BookingActionPolicy({
    required this.showMap,
    required this.showMovingMarker,
    required this.showTrack,
    required this.showCancel,
    required this.showReturn,
    required this.showTrackReturn,
    required this.showExtend,
    required this.showInvoice,
    required this.showRate,
    required this.showRentAgain,
    required this.showProviderPhone,
    required this.showRenterPhone,
  });

  final bool showMap;
  final bool showMovingMarker;
  final bool showTrack;
  final bool showCancel;
  final bool showReturn;
  final bool showTrackReturn;
  final bool showExtend;
  final bool showInvoice;
  final bool showRate;
  final bool showRentAgain;
  final bool showProviderPhone;
  final bool showRenterPhone;
}

/// Computes allowed actions, map visibility, and privacy rules for any [rawStage].
///
/// Exact rules:
/// - **Map before delivery** (`requested`..`out_for_delivery`): shown; moving truck +
///   "Estimated progress" badge ONLY on `out_for_delivery` / `in_transit`.
/// - **After delivery** (`delivered`/`in_use`/`overdue`): map **hidden**.
/// - **Return requested / pickup_scheduled**: map **hidden** until provider starts pickup.
/// - **Pickup started** (`pickup_started`): map **shown** with moving marker ONLY for
///   `provider_pickup` (never for `self_handover`).
/// - **Picked up / Inspected / Returned / Completed / Cancelled**: map **hidden**.
BookingActionPolicy resolveBookingActions({
  required String rawStage,
  String returnMode = 'provider_pickup',
  bool hasReviewed = false,
  bool allowCancelAtOutForDelivery = true,
}) {
  final stage = rawStage.trim().toLowerCase();
  final isSelfHandover = returnMode.trim().toLowerCase() == 'self_handover';

  if (stage == 'cancelled') {
    return const BookingActionPolicy(
      showMap: false,
      showMovingMarker: false,
      showTrack: false,
      showCancel: false,
      showReturn: false,
      showTrackReturn: false,
      showExtend: false,
      showInvoice: false,
      showRate: false,
      showRentAgain: false,
      showProviderPhone: false,
      showRenterPhone: false,
    );
  }

  if (stage == 'returned' || stage == 'completed') {
    return BookingActionPolicy(
      showMap: false,
      showMovingMarker: false,
      showTrack: false,
      showCancel: false,
      showReturn: false,
      showTrackReturn: false,
      showExtend: false,
      showInvoice: true,
      showRate: !hasReviewed,
      showRentAgain: true,
      showProviderPhone: false,
      showRenterPhone: false,
    );
  }

  if (stage == 'pickup_started') {
    final showPickupMap = !isSelfHandover;
    return BookingActionPolicy(
      showMap: showPickupMap,
      showMovingMarker: showPickupMap,
      showTrack: false,
      showCancel: false,
      showReturn: false,
      showTrackReturn: true,
      showExtend: false,
      showInvoice: false,
      showRate: false,
      showRentAgain: false,
      showProviderPhone: true,
      showRenterPhone: true,
    );
  }

  if (stage == 'return_requested' ||
      stage == 'pickup_scheduled' ||
      stage == 'picked_up' ||
      stage == 'return_inspection') {
    return const BookingActionPolicy(
      showMap: false,
      showMovingMarker: false,
      showTrack: false,
      showCancel: false,
      showReturn: false,
      showTrackReturn: true,
      showExtend: false,
      showInvoice: false,
      showRate: false,
      showRentAgain: false,
      showProviderPhone: true,
      showRenterPhone: true,
    );
  }

  if (stage == 'in_use' || stage == 'delivered' || stage == 'overdue') {
    return const BookingActionPolicy(
      showMap: false,
      showMovingMarker: false,
      showTrack: true,
      showCancel: false,
      showReturn: true,
      showTrackReturn: false,
      showExtend: true,
      showInvoice: false,
      showRate: false,
      showRentAgain: false,
      showProviderPhone: true,
      showRenterPhone: true,
    );
  }

  if (stage == 'out_for_delivery' || stage == 'in_transit') {
    return BookingActionPolicy(
      showMap: true,
      showMovingMarker: true,
      showTrack: true,
      showCancel: allowCancelAtOutForDelivery,
      showReturn: false,
      showTrackReturn: false,
      showExtend: false,
      showInvoice: false,
      showRate: false,
      showRentAgain: false,
      showProviderPhone: true,
      showRenterPhone: true,
    );
  }

  if (stage == 'qr_verified' ||
      stage == 'quality_check' ||
      stage == 'quality_checked' ||
      stage == 'pending_handover' ||
      stage == 'confirmed') {
    return const BookingActionPolicy(
      showMap: true,
      showMovingMarker: false,
      showTrack: true,
      showCancel: true,
      showReturn: false,
      showTrackReturn: false,
      showExtend: false,
      showInvoice: false,
      showRate: false,
      showRentAgain: false,
      showProviderPhone: true,
      showRenterPhone: true,
    );
  }

  // `requested` / initial placed state
  return const BookingActionPolicy(
    showMap: true,
    showMovingMarker: false,
    showTrack: true,
    showCancel: true,
    showReturn: false,
    showTrackReturn: false,
    showExtend: false,
    showInvoice: false,
    showRate: false,
    showRentAgain: false,
    showProviderPhone: true,
    showRenterPhone: false,
  );
}

/// Convenience helper deriving the raw stage string from a [RentalBooking].
BookingActionPolicy resolveActionsForBooking(RentalBooking booking) {
  final raw = booking.rawStage.isNotEmpty
      ? booking.rawStage
      : switch (booking.status) {
          BookingStatus.requested => 'requested',
          BookingStatus.confirmed => 'confirmed',
          BookingStatus.qualityChecked => 'qr_verified',
          BookingStatus.outForDelivery => 'out_for_delivery',
          BookingStatus.delivered => 'in_use',
          BookingStatus.returned => 'returned',
          BookingStatus.cancelled => 'cancelled',
        };
  return resolveBookingActions(
    rawStage: raw,
    returnMode: booking.returnMode,
    hasReviewed: booking.hasReviewed,
  );
}

/// Computes late return fee as a percentage of daily rental rate (default 50%),
/// rounded to a whole rupee. Early returns inside the booked period incur ₹0 fee
/// and ₹0 early refund.
({
  int daysDelta,
  int lateDays,
  bool isEarly,
  bool isLate,
  int perDayLateFee,
  int earlyRefundAmount,
  int lateFeeAmount,
}) computeReturnAdjustmentClient({
  required DateTime rentalEndDate,
  required DateTime returnDate,
  required int dailyRate,
  int earlyReturnRefundPercent = 0,
  int lateFeePercentOfDailyRate = 50,
}) {
  final endDay =
      DateTime(rentalEndDate.year, rentalEndDate.month, rentalEndDate.day);
  final retDay = DateTime(returnDate.year, returnDate.month, returnDate.day);
  final delta = retDay.difference(endDay).inDays;
  final safeRate = dailyRate < 0 ? 0 : dailyRate;
  final isEarly = delta < 0;
  final isLate = delta > 0;
  final lateDays = delta > 0 ? delta : 0;
  final pct = lateFeePercentOfDailyRate.clamp(0, 500) / 100.0;
  final perDayFee = (safeRate * pct).round();
  final lateFee = isLate ? (lateDays * safeRate * pct).round() : 0;
  return (
    daysDelta: delta,
    lateDays: lateDays,
    isEarly: isEarly,
    isLate: isLate,
    perDayLateFee: perDayFee,
    earlyRefundAmount: 0,
    lateFeeAmount: lateFee,
  );
}
