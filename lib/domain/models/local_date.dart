/// An immutable calendar date (`YYYY-MM-DD`) independent of time-of-day and
/// timezone offsets.
///
/// All calendar arithmetic uses UTC midnight internally so local Daylight
/// Saving Time transitions can never skip or duplicate a calendar day.
final class LocalDate implements Comparable<LocalDate> {
  static final RegExp _isoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// Calendar year in range `1..9999`.
  final int year;

  /// Calendar month in range `1..12`.
  final int month;

  /// Day of month in range `1..31`, validated against [year] and [month].
  final int day;

  /// Creates a validated [LocalDate].
  ///
  /// Throws [ArgumentError] if ([year], [month], [day]) is not a real
  /// Gregorian calendar date or [year] is outside `1..9999`.
  LocalDate(this.year, this.month, this.day) {
    if (!isValidDate(year, month, day)) {
      throw ArgumentError(
        'Invalid calendar date: $year-$month-$day',
      );
    }
  }

  /// Creates a [LocalDate] from the calendar components of [dateTime].
  factory LocalDate.fromDateTime(DateTime dateTime) {
    return LocalDate(dateTime.year, dateTime.month, dateTime.day);
  }

  /// Parses a strict ISO-8601 calendar date string (`YYYY-MM-DD`).
  ///
  /// Rejects malformed strings and non-existent calendar dates (such as
  /// `2026-02-30` or `2025-02-29`) with a [FormatException].
  factory LocalDate.parse(String isoDate) {
    final match = _isoDatePattern.firstMatch(isoDate);
    if (match == null) {
      throw FormatException(
        'Expected strict YYYY-MM-DD format',
        isoDate,
      );
    }

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);

    if (!isValidDate(year, month, day)) {
      throw FormatException(
        'Invalid calendar date',
        isoDate,
      );
    }

    return LocalDate(year, month, day);
  }

  /// Returns `true` if ([year], [month], [day]) represents a valid Gregorian
  /// calendar date with [year] in `1..9999`.
  static bool isValidDate(int year, int month, int day) {
    if (year < 1 || year > 9999) return false;
    if (month < 1 || month > 12) return false;
    if (day < 1 || day > 31) return false;

    final utc = DateTime.utc(year, month, day);
    return utc.year == year && utc.month == month && utc.day == day;
  }

  /// ISO-8601 day of week where Monday is `1` and Sunday is `7`.
  int get weekday => DateTime.utc(year, month, day).weekday;

  /// Formats this date as a strict ISO-8601 `YYYY-MM-DD` string.
  String toIsoString() {
    final y = year.toString().padLeft(4, '0');
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Returns a new [LocalDate] shifted by [days] calendar days (positive or
  /// negative).
  LocalDate addDays(int days) {
    final shifted = DateTime.utc(year, month, day + days);
    return LocalDate(shifted.year, shifted.month, shifted.day);
  }

  /// Returns the signed number of calendar days from [other] to `this`
  /// (`this - other`).
  int differenceInDays(LocalDate other) {
    final selfUtc = DateTime.utc(year, month, day);
    final otherUtc = DateTime.utc(other.year, other.month, other.day);
    return selfUtc.difference(otherUtc).inDays;
  }

  /// Returns the Monday of this date's ISO-8601 Monday–Sunday week.
  LocalDate isoWeekMonday() {
    return addDays(-(weekday - DateTime.monday));
  }

  @override
  int compareTo(LocalDate other) {
    final yearDiff = year.compareTo(other.year);
    if (yearDiff != 0) return yearDiff;
    final monthDiff = month.compareTo(other.month);
    if (monthDiff != 0) return monthDiff;
    return day.compareTo(other.day);
  }

  bool operator <(LocalDate other) => compareTo(other) < 0;
  bool operator <=(LocalDate other) => compareTo(other) <= 0;
  bool operator >(LocalDate other) => compareTo(other) > 0;
  bool operator >=(LocalDate other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is LocalDate &&
            other.year == year &&
            other.month == month &&
            other.day == day);
  }

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIsoString();
}
