/// Shared Asia/Kolkata (IST, UTC+05:30) timestamp conversion helpers.
/// India does not observe Daylight Saving Time, so a fixed +05:30 offset is exact.
const Duration kIstOffset = Duration(hours: 5, minutes: 30);

/// Convert any [DateTime] into an equivalent wall-clock [DateTime] in IST.
/// Note: The returned object uses UTC flag internally so `DateFormat` outputs
/// exact IST date/time fields regardless of the user's device timezone.
DateTime toIst(DateTime value) {
  return value.toUtc().add(kIstOffset);
}

/// Parse an ISO-8601 string and convert to IST wall-clock time, or null.
DateTime? parseIst(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final parsed = DateTime.tryParse(raw.trim());
  if (parsed == null) return null;
  return toIst(parsed);
}
