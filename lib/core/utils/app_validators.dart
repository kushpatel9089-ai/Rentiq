/// Shared input validation helpers used across Auth, Profile, Checkout, and Provider forms.
abstract final class AppValidators {
  static final RegExp _emailRegex = RegExp(
    r'^[\w.\+\-]+@[\w\-]+(\.[\w\-]+)*\.[a-zA-Z]{2,}$',
  );

  static String? email(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Please enter your email address';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Please enter a valid email address (e.g. name@domain.in)';
    }
    return null;
  }

  static final RegExp _phone10Regex = RegExp(r'^[0-9]{10}$');
  static final RegExp _price6Regex = RegExp(r'^[0-9]{1,6}$');
  static const int maxPriceValue = 999999;

  static String? phone(String? value, {String? message}) {
    final raw = value ?? '';
    if (!_phone10Regex.hasMatch(raw)) {
      return message ?? 'Please enter exactly 10 digits (numbers only)';
    }
    return null;
  }

  /// Strict 10-digit numeric-only phone validator (no spaces, symbols, or prefixes).
  static String? phone10(String? value, {String? message}) {
    final raw = value ?? '';
    if (!_phone10Regex.hasMatch(raw)) {
      return message ?? 'Phone number must be exactly 10 digits';
    }
    return null;
  }

  /// Numeric-only price validator capped at 6 digits (0–999999).
  static String? price6(
    String? value, {
    int min = 1,
    String label = 'Price',
  }) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) {
      return 'Enter $label';
    }
    if (!_price6Regex.hasMatch(raw)) {
      return '$label must be numbers only (max 6 digits)';
    }
    final parsed = int.tryParse(raw);
    if (parsed == null || parsed < min || parsed > maxPriceValue) {
      return '$label must be between ₹$min and ₹$maxPriceValue';
    }
    return null;
  }

  /// Strips non-digits and leading Indian country/trunk prefix (+91/91/0) when
  /// initializing a 10-digit phone input from previously saved data.
  static String normalizePhone10(String? value) {
    var digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    } else if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    if (digits.length > 10) {
      digits = digits.substring(digits.length - 10);
    }
    return digits;
  }

  /// Validates that rental end date is strictly after start date (min 1 full day).
  static String? rentalDateRange(DateTime start, DateTime end) {
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    if (!e.isAfter(s)) {
      return 'End date must be at least 1 day after start date';
    }
    return null;
  }

  static String? requiredField(String? value, String message) {
    if ((value ?? '').trim().isEmpty) {
      return message;
    }
    return null;
  }

  static String? minLengthField(
    String? value, {
    required int min,
    required String emptyMessage,
    required String shortMessage,
  }) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return emptyMessage;
    }
    if (trimmed.length < min) {
      return shortMessage;
    }
    return null;
  }

  static String? pincode(String? value) {
    final trimmed = (value ?? '').trim();
    if (!RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      return 'Enter a valid 6-digit pincode';
    }
    return null;
  }

  /// Indian IFSC validator: 4 letters, then '0', then 6 alphanumeric chars.
  static String? ifsc(String? value) {
    final normalized = (value ?? '').trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(normalized)) {
      return 'Enter valid 11-character IFSC code (e.g. SBIN0001234)';
    }
    return null;
  }

  static String? bankAccountNumber(String? value) {
    final digits = (value ?? '').trim();
    if (!RegExp(r'^\d{9,18}$').hasMatch(digits)) {
      return 'Enter valid 9–18 digit account number';
    }
    return null;
  }

  static String? accountHolderName(String? value) {
    return minLengthField(
      value,
      min: 2,
      emptyMessage: 'Enter account holder name',
      shortMessage: 'Enter full account holder name',
    );
  }

  /// UPI ID validator requiring `name@bank` format.
  static String? upi(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Please enter a UPI ID (e.g. name@bank)';
    }
    if (!RegExp(r'^[a-zA-Z0-9.\-_]{2,}@[a-zA-Z]{2,}$').hasMatch(trimmed)) {
      return 'Enter a valid UPI ID in name@bank format';
    }
    return null;
  }
}
