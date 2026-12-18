/// Shared input validation helpers used across Auth, Profile, Checkout, and Provider forms.
abstract final class AppValidators {
  static final RegExp _emailRegex = RegExp(
    r'^[\w.\+\-]+@[\w\-]+(\.[\w\-]+)+$',
  );

  static String? email(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Please enter your email address';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Please enter a valid email address';
    }
    return null;
  }

  static String? phone(String? value, {String? message}) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      return message ?? 'Please enter a valid 10-digit phone number';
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

  static final RegExp _ifscRegex = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');

  static String? ifsc(String? value) {
    final trimmed = (value ?? '').trim().toUpperCase();
    if (!_ifscRegex.hasMatch(trimmed)) {
      return 'Enter valid 11-character IFSC (e.g. SBIN0001234)';
    }
    return null;
  }

  static String? bankAccountNumber(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length < 9 || digits.length > 18) {
      return 'Enter valid 9–18 digit account number';
    }
    return null;
  }

  static String? accountHolderName(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.length < 2) {
      return 'Enter account holder full name';
    }
    return null;
  }
}
