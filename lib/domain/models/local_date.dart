/// An immutable calendar date (`YYYY-MM-DD`) independent of time-of-day or
/// timezone offsets.
///
/// Calendar arithmetic uses pure Gregorian civil-date math (Howard Hinnant's
/// days-from-civil algorithm) so local Daylight Saving Time transitions can
/// never skip or duplicate a calendar day, and hot streak loops avoid
/// per-iteration `DateTime` allocations.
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
      throw ArgumentError('Invalid calendar date: $year-$month-$day');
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
      throw FormatException('Expected strict YYYY-MM-DD format', isoDate);
    }

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);

    if (!isValidDate(year, month, day)) {
      throw FormatException('Invalid calendar date', isoDate);
    }

    return LocalDate(year, month, day);
  }

  /// Returns `true` if ([year], [month], [day]) represents a valid Gregorian
  /// calendar date with [year] in `1..9999`.
  static bool isValidDate(int year, int month, int day) {
    if (year < 1 || year > 9999) return false;
    if (month < 1 || month > 12) return false;
    if (day < 1) return false;

    final maxDay = switch (month) {
      2 => isLeapYear(year) ? 29 : 28,
      4 || 6 || 9 || 11 => 30,
      _ => 31,
    };
    return day <= maxDay;
  }

  /// Whether [year] is a Gregorian leap year.
  static bool isLeapYear(int year) {
    return (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
  }

  /// Days since 1970-01-01 in the proleptic Gregorian calendar.
  static int _daysFromCivil(int year, int month, int day) {
    final adjustedYear = month <= 2 ? year - 1 : year;
    final era = (adjustedYear >= 0 ? adjustedYear : adjustedYear - 399) ~/ 400;
    final yearOfEra = adjustedYear - era * 400;
    final monthPrime = month > 2 ? month - 3 : month + 9;
    final dayOfYear = (153 * monthPrime + 2) ~/ 5 + day - 1;
    final dayOfEra =
        yearOfEra * 365 + yearOfEra ~/ 4 - yearOfEra ~/ 100 + dayOfYear;
    return era * 146097 + dayOfEra - 719468;
  }

  /// Converts days since 1970-01-01 back to Gregorian `(year, month, day)`.
  static (int, int, int) _civilFromDays(int daysSinceEpoch) {
    final z = daysSinceEpoch + 719468;
    final era = (z >= 0 ? z : z - 146096) ~/ 146097;
    final dayOfEra = z - era * 146097;
    final yearOfEra =
        (dayOfEra -
                dayOfEra ~/ 1460 +
                dayOfEra ~/ 36524 -
                dayOfEra ~/ 146096) ~/
            365;
    final year = yearOfEra + era * 400;
    final dayOfYear =
        dayOfEra - (365 * yearOfEra + yearOfEra ~/ 4 - yearOfEra ~/ 100);
    final monthPrime = (5 * dayOfYear + 2) ~/ 153;
    final day = dayOfYear - (153 * monthPrime + 2) ~/ 5 + 1;
    final month = monthPrime < 10 ? monthPrime + 3 : monthPrime - 9;
    return (month <= 2 ? year + 1 : year, month, day);
  }

  /// ISO-8601 day of week where Monday is `1` and Sunday is `7`.
  int get weekday {
    // 1970-01-01 was a Thursday (ISO weekday 4).
    return (_daysFromCivil(year, month, day) + 3) % 7 + 1;
  }

  /// Formats this date as a strict ISO-8601 `YYYY-MM-DD` string.
  String toIsoString() {
    final y = year.toString().padLeft(4, '0');
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static LocalDate _fromDaysSinceEpoch(int daysSinceEpoch) {
    final (shiftedYear, shiftedMonth, shiftedDay) = _civilFromDays(
      daysSinceEpoch,
    );
    return LocalDate(shiftedYear, shiftedMonth, shiftedDay);
  }

  /// Returns a new [LocalDate] shifted by [days] calendar days (positive or
  /// negative).
  LocalDate addDays(int days) {
    return _fromDaysSinceEpoch(_daysFromCivil(year, month, day) + days);
  }

  /// Returns the signed number of calendar days from [other] to `this`
  /// (`this - other`).
  int differenceInDays(LocalDate other) {
    return _daysFromCivil(year, month, day) -
        _daysFromCivil(other.year, other.month, other.day);
  }

  /// Returns the Monday of this date's ISO-8601 Monday–Sunday week.
  LocalDate isoWeekMonday() {
    final days = _daysFromCivil(year, month, day);
    final weekday = (days + 3) % 7 + 1;
    return _fromDaysSinceEpoch(days - (weekday - DateTime.monday));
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
  int get hashCode => year * 10000 + month * 100 + day;

  @override
  String toString() => toIsoString();
}
