import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';

/// Unified payment status used across Orders list, Order details, Tracking, and Invoice PDF.
enum AppPaymentStatus {
  paid('Paid'),
  pending('Pending'),
  failed('Failed'),
  refunded('Refunded'),
  cod('Cash on Delivery');

  const AppPaymentStatus(this.label);
  final String label;

  Color get color => switch (this) {
        AppPaymentStatus.paid => AppColors.walletBadgeAccent,
        AppPaymentStatus.pending => AppColors.ordersAccentOrange,
        AppPaymentStatus.failed => AppColors.dangerRed,
        AppPaymentStatus.refunded => AppColors.primaryBlue,
        AppPaymentStatus.cod => AppColors.accentPurple,
      };

  Color get backgroundColor => switch (this) {
        AppPaymentStatus.paid => AppColors.walletBadgeFill,
        AppPaymentStatus.pending => AppColors.accentOrangeTint,
        AppPaymentStatus.failed => AppColors.dangerSoft,
        AppPaymentStatus.refunded => AppColors.lavenderPayable,
        AppPaymentStatus.cod => AppColors.accentPurpleTint,
      };
}

/// Maps raw booking/payment fields from Firestore or API into a single canonical [AppPaymentStatus].
///
/// Checks `paymentStatus`, `paymentState`, `paymentMethod`, and `bookingStatus`
/// so paid/confirmed/refunded orders never wrongly fall back to `"Pending"`.
AppPaymentStatus resolvePaymentStatus({
  String? rawPaymentStatus,
  String? rawPaymentMethod,
  String? rawBookingStatus,
  String? paymentId,
}) {
  final pStatus = (rawPaymentStatus ?? '').trim().toLowerCase();
  final pMethod = (rawPaymentMethod ?? '').trim().toLowerCase();
  final bStatus = (rawBookingStatus ?? '').trim().toLowerCase();
  final hasPaymentId = (paymentId ?? '').trim().isNotEmpty;

  if (pStatus.contains('refund') || bStatus.contains('refund')) {
    return AppPaymentStatus.refunded;
  }
  if (pStatus == 'failed' || pStatus == 'payment_failed' || pStatus == 'declined') {
    return AppPaymentStatus.failed;
  }
  if (pStatus == 'paid' ||
      pStatus == 'captured' ||
      pStatus == 'success' ||
      pStatus == 'succeeded' ||
      pStatus == 'completed' ||
      pStatus == 'authorized' ||
      pStatus == 'settled' ||
      pStatus == 'verified' ||
      pStatus == 'held' ||
      pStatus == 'escrow_held') {
    return AppPaymentStatus.paid;
  }
  if (pMethod == 'cod' ||
      pMethod.contains('cash on delivery') ||
      pStatus == 'cod') {
    if (bStatus == 'completed' || bStatus == 'returned' || bStatus == 'delivered') {
      return AppPaymentStatus.paid;
    }
    return AppPaymentStatus.cod;
  }
  if (bStatus == 'cancelled' || bStatus == 'canceled') {
    if (hasPaymentId) return AppPaymentStatus.refunded;
    return AppPaymentStatus.failed;
  }
  // If a real payment ID was recorded or the order already moved past pending,
  // it was paid even on legacy booking documents missing `paymentStatus`.
  if (hasPaymentId ||
      bStatus == 'confirmed' ||
      bStatus == 'quality_check' ||
      bStatus == 'out_for_delivery' ||
      bStatus == 'delivered' ||
      bStatus == 'active' ||
      bStatus == 'in_use' ||
      bStatus == 'completed' ||
      bStatus == 'returned') {
    return AppPaymentStatus.paid;
  }
  return AppPaymentStatus.pending;
}
