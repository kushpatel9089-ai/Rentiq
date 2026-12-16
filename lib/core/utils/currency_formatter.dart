import 'package:intl/intl.dart';

/// Formats INR currency strings (`₹1,24,500`, `+₹1,497`, `-₹25,000`).
abstract final class CurrencyFormatter {
  static final NumberFormat _inr = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static String format(num amount) => _inr.format(amount);

  static String formatSigned(num amount) {
    final absFormatted = _inr.format(amount.abs());
    return amount >= 0 ? '+$absFormatted' : '-$absFormatted';
  }
}
