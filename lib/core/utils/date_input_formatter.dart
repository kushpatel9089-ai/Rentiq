import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// Single constant controlling typed date display format across the entire app.
/// Change to `'dd/MM/yyyy'` if zero-padded dates are ever preferred.
const String kDateDisplayFormat = 'd/M/yyyy';

final DateFormat _displayFormatter = DateFormat(kDateDisplayFormat);

/// Formats a calendar date using [kDateDisplayFormat] (e.g. `21/5/2027`).
String formatAppDate(DateTime date) =>
    _displayFormatter.format(DateTime(date.year, date.month, date.day));

/// Result of parsing a digits-only or slash-formatted date string.
class SmartDateParseResult {
  const SmartDateParseResult({
    this.date,
    this.formatted = '',
    this.error,
  });

  final DateTime? date;
  final String formatted;
  final String? error;

  bool get isValid => date != null && error == null;
}

bool _isValidCalendarDate(int year, int month, int day) {
  if (year < 1900 || year > 2100) return false;
  if (month < 1 || month > 12) return false;
  if (day < 1 || day > 31) return false;
  final dt = DateTime(year, month, day);
  return dt.year == year && dt.month == month && dt.day == day;
}

/// Splits raw digits (5..8 chars) using the rule:
/// - Last 4 digits = year
/// - Remaining 1..4 digits split into `(day, month)`
/// - Choose a split that produces a valid calendar date
/// - Prefer a 2-digit day when more than one split is valid
///
/// Examples:
/// - `2152027` -> `21/5/2027` (day=21, month=5, year=2027)
/// - `1122027` -> `11/2/2027` (both 11/2 and 1/12 valid; prefers 2-digit day!)
/// - `3022027` -> invalid (no valid calendar split)
/// - `2922028` -> `29/2/2028` (valid leap day)
/// - `2922027` -> invalid (2027 is not a leap year)
SmartDateParseResult parseSmartDate(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return const SmartDateParseResult(error: 'Enter a date.');
  }

  // If user explicitly supplied slashes (e.g. "21/5/2027" or "1/12/2027"), honour it directly.
  if (trimmed.contains('/')) {
    final parts = trimmed.split('/');
    if (parts.length == 3 &&
        parts[0].isNotEmpty &&
        parts[1].isNotEmpty &&
        parts[2].length == 4) {
      final d = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final y = int.tryParse(parts[2]);
      if (d != null && m != null && y != null && _isValidCalendarDate(y, m, d)) {
        final date = DateTime(y, m, d);
        return SmartDateParseResult(
          date: date,
          formatted: formatAppDate(date),
        );
      }
      return const SmartDateParseResult(error: 'Enter a valid calendar date.');
    }
  }

  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 6) {
    return const SmartDateParseResult(
      error: 'Enter a full date (e.g. 21/5/2027).',
    );
  }
  if (digits.length > 8) {
    return const SmartDateParseResult(error: 'Enter a valid date (d/M/yyyy).');
  }

  final year = int.tryParse(digits.substring(digits.length - 4));
  if (year == null || year < 1900 || year > 2100) {
    return const SmartDateParseResult(error: 'Enter a valid 4-digit year.');
  }

  final dm = digits.substring(0, digits.length - 4);
  if (dm.length < 2 || dm.length > 4) {
    return const SmartDateParseResult(error: 'Enter a valid day and month.');
  }

  // Try splits preferring a 2-digit day first (e.g. splitAt=2 before splitAt=1).
  final splitOrder = switch (dm.length) {
    2 => const [1],
    3 => const [2, 1],
    4 => const [2],
    _ => const <int>[],
  };

  for (final splitAt in splitOrder) {
    final dayStr = dm.substring(0, splitAt);
    final monthStr = dm.substring(splitAt);
    if (dayStr.isEmpty || monthStr.isEmpty) continue;
    // Reject ambiguous 3-digit inputs where the 1-digit day fallback forces a
    // leading-zero month (e.g. "3022027" intended as Feb 30 should be invalid).
    if (dm.length == 3 && splitAt == 1 && monthStr.startsWith('0')) continue;
    final day = int.tryParse(dayStr);
    final month = int.tryParse(monthStr);
    if (day == null || month == null) continue;
    if (_isValidCalendarDate(year, month, day)) {
      final date = DateTime(year, month, day);
      return SmartDateParseResult(
        date: date,
        formatted: formatAppDate(date),
      );
    }
  }

  return const SmartDateParseResult(
    error: 'Invalid calendar date. Check day, month and leap year.',
  );
}

/// Validates a typed rental date against past dates, range bounds, max duration,
/// and unavailable/booked dates.
String? validateRentalDate({
  required String raw,
  bool isEndDate = false,
  DateTime? startDate,
  int maxRentalDays = 90,
  Set<DateTime> blockedDates = const {},
}) {
  final parsed = parseSmartDate(raw);
  if (!parsed.isValid) return parsed.error;
  final date = parsed.date!;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  if (date.isBefore(today)) {
    return 'Past dates are not allowed for rentals.';
  }

  final normalizedBlocked = blockedDates
      .map((d) => DateTime(d.year, d.month, d.day))
      .toSet();
  if (normalizedBlocked.contains(date)) {
    return 'This date is unavailable for the selected item.';
  }

  if (isEndDate && startDate != null) {
    final s = DateTime(startDate.year, startDate.month, startDate.day);
    if (date.isBefore(s)) {
      return 'End date cannot be before start date.';
    }
    final duration = date.difference(s).inDays;
    if (duration > maxRentalDays) {
      return 'Maximum rental duration is $maxRentalDays days.';
    }
    for (var i = 0; i < duration; i++) {
      final cursor = s.add(Duration(days: i));
      if (normalizedBlocked.contains(cursor)) {
        return 'Selected range includes an already booked date (${formatAppDate(cursor)}).';
      }
    }
  }

  return null;
}

/// Validates a typed Date of Birth field (must be a real past date).
String? validateDobDate(String raw, {int minAgeYears = 13}) {
  final parsed = parseSmartDate(raw);
  if (!parsed.isValid) return parsed.error;
  final dob = parsed.date!;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  if (!dob.isBefore(today)) {
    return 'Date of birth must be in the past.';
  }
  final minAllowed = DateTime(today.year - minAgeYears, today.month, today.day);
  if (dob.isAfter(minAllowed)) {
    return 'You must be at least $minAgeYears years old.';
  }
  return null;
}

/// Auto-formats typed digits into `d/M/yyyy` while preserving cursor position
/// across typing, backspace, paste, and hardware keyboard entry.
class SmartDateInputFormatter extends TextInputFormatter {
  const SmartDateInputFormatter();

  String _formatDigits(String digits) {
    final limited = digits.length > 8 ? digits.substring(0, 8) : digits;
    if (limited.length >= 6) {
      final parsed = parseSmartDate(limited);
      if (parsed.isValid) return parsed.formatted;
      // Not yet valid or invalid calendar date: still show readable d/M/yyyy slashes.
      final year = limited.substring(limited.length - 4);
      final dm = limited.substring(0, limited.length - 4);
      if (dm.length == 2) return '${dm[0]}/${dm[1]}/$year';
      if (dm.length == 3) return '${dm.substring(0, 2)}/${dm[2]}/$year';
      return '${dm.substring(0, 2)}/${dm.substring(2)}/$year';
    }
    if (limited.length <= 2) return limited;
    if (limited.length <= 4) {
      return '${limited.substring(0, 2)}/${limited.substring(2)}';
    }
    return '${limited.substring(0, 2)}/${limited.substring(2, 4)}/${limited.substring(4)}';
  }

  int _countDigitsBefore(String text, int offset) {
    final clamped = offset.clamp(0, text.length);
    var count = 0;
    for (var i = 0; i < clamped; i++) {
      final code = text.codeUnitAt(i);
      if (code >= 48 && code <= 57) count++;
    }
    return count;
  }

  int _offsetForDigitCount(String formatted, int targetDigits) {
    if (targetDigits <= 0) return 0;
    var count = 0;
    for (var i = 0; i < formatted.length; i++) {
      final code = formatted.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        count++;
        if (count == targetDigits) return i + 1;
      }
    }
    return formatted.length;
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    // Allow explicit valid slash-entry pastes / edits with 1-digit day like "1/12/2027".
    final slashOnly = raw.replaceAll(RegExp(r'[^0-9/]'), '');
    final slashParts = slashOnly.split('/');
    final hasExplicitCompleteSlash = slashParts.length == 3 &&
        slashParts[0].isNotEmpty &&
        slashParts[0].length <= 2 &&
        slashParts[1].isNotEmpty &&
        slashParts[1].length <= 2 &&
        slashParts[2].length == 4;

    if (hasExplicitCompleteSlash) {
      final formatted =
          '${slashParts[0]}/${slashParts[1]}/${slashParts[2]}';
      final digitsBefore = _countDigitsBefore(raw, newValue.selection.end);
      final newOffset = _offsetForDigitCount(formatted, digitsBefore);
      return TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: newOffset),
      );
    }

    final digits = raw.replaceAll(RegExp(r'\D'), '');
    final limitedDigits = digits.length > 8 ? digits.substring(0, 8) : digits;
    final digitsBeforeCursor =
        _countDigitsBefore(raw, newValue.selection.end).clamp(0, limitedDigits.length);

    final formatted = _formatDigits(limitedDigits);
    final newOffset = _offsetForDigitCount(formatted, digitsBeforeCursor);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newOffset),
    );
  }
}
