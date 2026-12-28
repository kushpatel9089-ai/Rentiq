import 'booking.dart';

/// Resolved UI capabilities for a booking based on its authoritative server stage.
/// Shared across My Rentals, Rental Details, and Delivery Tracking so button
/// visibility and privacy rules never drift apart.
class BookingActionPolicy {
  const BookingActionPolicy({
    required this.showMap,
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

/// Computes allowed actions and privacy visibility for any [rawStage] string.
///
/// Rules confirmed by user:
/// - **Map visibility**:
///   - Before delivery completes (`requested`..`out_for_delivery`): **SHOW** map.
///   - After delivery completes (`delivered`/`in_use`/`overdue`): **HIDE** map.
///   - When return pickup starts (`return_requested`/`return_inspection`): **SHOW** map again.
///   - After return completes (`returned`/`completed`) or `cancelled`: **HIDE** map.
/// - **Cancel cutoff**: allowed up to and including `out_for_delivery` (before `in_use`/delivered).
/// - **Return**: allowed during `delivered`/`in_use`/`overdue`.
/// - **Contact phone privacy**: hidden once Cancelled, Returned, or Completed;
///   provider sees renter phone only after `confirmed`.
BookingActionPolicy resolveBookingActions({
  required String rawStage,
  bool hasReviewed = false,
  bool allowCancelAtOutForDelivery = true,
}) {
  final stage = rawStage.trim().toLowerCase();

  if (stage == 'cancelled') {
    return const BookingActionPolicy(
      showMap: false,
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

  if (stage == 'return_requested' || stage == 'return_inspection') {
    return const BookingActionPolicy(
      showMap: true,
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

  // `requested` / initial placed state: renter may see provider contact; provider
  // does NOT see renter phone until order is confirmed.
  return const BookingActionPolicy(
    showMap: true,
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
    hasReviewed: booking.hasReviewed,
  );
}

/// Computes late return fee as a percentage of daily rental rate (default 50%).
/// Early returns inside the booked period incur ₹0 fee and ₹0 early refund.
({int daysDelta, int lateDays, bool isEarly, bool isLate, int earlyRefundAmount, int lateFeeAmount})
    computeReturnAdjustmentClient({
  required DateTime rentalEndDate,
  required DateTime returnDate,
  required int dailyRate,
  int earlyReturnRefundPercent = 0,
  int lateFeePercentOfDailyRate = 50,
}) {
  final endDay = DateTime(rentalEndDate.year, rentalEndDate.month, rentalEndDate.day);
  final retDay = DateTime(returnDate.year, returnDate.month, returnDate.day);
  final delta = retDay.difference(endDay).inDays;
  final safeRate = dailyRate < 0 ? 0 : dailyRate;
  final isEarly = delta < 0;
  final isLate = delta > 0;
  final lateDays = delta > 0 ? delta : 0;
  final lateFee = isLate
      ? (lateDays * safeRate * (lateFeePercentOfDailyRate.clamp(0, 500) / 100.0)).round()
      : 0;
  return (
    daysDelta: delta,
    lateDays: lateDays,
    isEarly: isEarly,
    isLate: isLate,
    earlyRefundAmount: 0,
    lateFeeAmount: lateFee,
  );
}
