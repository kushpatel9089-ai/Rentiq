import '../../../core/constants/app_constants.dart';
import '../../../core/utils/currency_formatter.dart';

enum PayoutDestinationKind { bank, upi }

enum WithdrawalStatus { pending, processing, completed, failed }

class WithdrawalRecord {
  const WithdrawalRecord({
    required this.id,
    required this.transactionId,
    required this.amount,
    required this.destination,
    required this.dateLabel,
    required this.status,
    required this.estimatedArrival,
    this.failureReason,
  });

  final String id;
  final String transactionId;
  final int amount;
  final String destination;
  final String dateLabel;
  final WithdrawalStatus status;
  final String estimatedArrival;
  final String? failureReason;

  String get statusLabel => switch (status) {
        WithdrawalStatus.pending => 'Pending',
        WithdrawalStatus.processing => 'Processing',
        WithdrawalStatus.completed => 'Completed',
        WithdrawalStatus.failed => 'Failed',
      };

  factory WithdrawalRecord.fromMap(Map<String, dynamic> map, {String? id}) {
    final rawStatus = map['status']?.toString() ?? 'pending';
    final parsedStatus = switch (rawStatus) {
      'processing' => WithdrawalStatus.processing,
      'completed' => WithdrawalStatus.completed,
      'failed' => WithdrawalStatus.failed,
      _ => WithdrawalStatus.pending,
    };
    final created = DateTime.tryParse(map['createdAt']?.toString() ?? '');
    final dateStr = created != null ? _formatShortDate(created) : 'Recent';
    final reason = map['failureReason']?.toString() ?? '';

    return WithdrawalRecord(
      id: id ?? map['id']?.toString() ?? '',
      transactionId: map['transactionId']?.toString() ?? '',
      amount: (map['amount'] as num?)?.toInt() ?? 0,
      destination: map['destination']?.toString() ?? '',
      dateLabel: dateStr,
      status: parsedStatus,
      estimatedArrival:
          map['estimatedArrival']?.toString() ?? '2–4 hours via IMPS',
      failureReason: reason.isEmpty ? null : reason,
    );
  }
}

/// Validates withdrawal amounts against minimum limit & available balance.
String? validateWithdrawalAmount(
  String? raw,
  int availableBalance, {
  int minAmount = AppConstants.minWithdrawalAmount,
}) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) {
    return 'Please enter an amount to withdraw.';
  }
  final parsed = int.tryParse(text.replaceAll(RegExp('[^0-9]'), ''));
  if (parsed == null || parsed <= 0) {
    return 'Withdrawal amount must be greater than zero.';
  }
  if (parsed > 999999) {
    return 'Withdrawal amount cannot exceed ₹9,99,999 (max 6 digits).';
  }
  if (parsed < minAmount) {
    return 'Minimum withdrawal amount is ${CurrencyFormatter.format(minAmount)}.';
  }
  if (parsed > availableBalance) {
    return 'Amount cannot exceed available balance (${CurrencyFormatter.format(availableBalance)}).';
  }
  return null;
}

String _formatShortDate(DateTime dt) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final local = dt.toLocal();
  final d = local.day.toString().padLeft(2, '0');
  return '$d ${months[local.month - 1]} ${local.year}';
}
