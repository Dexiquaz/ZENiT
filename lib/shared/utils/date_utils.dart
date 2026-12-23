bool isSameDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Returns a local calendar day key formatted as `YYYY-MM-DD`.
String localDateKey(DateTime date) {
  final local = date.isUtc ? date.toLocal() : date;
  final year = local.year.toString().padLeft(4, '0');
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Parses a strict `YYYY-MM-DD` local calendar day key, rejecting rollovers.
DateTime? parseLocalDateKey(String? raw) {
  if (raw == null || raw.length != 10) return null;
  if (raw.codeUnitAt(4) != 0x2D || raw.codeUnitAt(7) != 0x2D) return null;
  final year = _parseAsciiDigits(raw, 0, 4);
  final month = _parseAsciiDigits(raw, 5, 7);
  final day = _parseAsciiDigits(raw, 8, 10);
  if (year == null || month == null || day == null) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final parsed = DateTime(year, month, day);
  if (parsed.year != year || parsed.month != month || parsed.day != day) {
    return null;
  }
  return parsed;
}

int? _parseAsciiDigits(String value, int start, int end) {
  var result = 0;
  for (var i = start; i < end; i++) {
    final unit = value.codeUnitAt(i);
    if (unit < 0x30 || unit > 0x39) return null;
    result = result * 10 + (unit - 0x30);
  }
  return result;
}

DateTime startOfLocalDay(DateTime date) {
  final local = date.isUtc ? date.toLocal() : date;
  return DateTime(local.year, local.month, local.day);
}

DateTime endOfLocalDayExclusive(DateTime date) {
  final local = date.isUtc ? date.toLocal() : date;
  return DateTime(local.year, local.month, local.day + 1);
}
