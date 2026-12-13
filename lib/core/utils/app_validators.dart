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
    if (digits.length < 10 || digits.length > 13) {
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
}
