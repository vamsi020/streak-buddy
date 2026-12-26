import 'package:streak_buddy/domain/models/local_date.dart';

/// Abstraction over the device clock for deterministic testing of calendar
/// rollovers, ISO week boundaries, and UTC audit timestamps.
abstract interface class LocalDateClock {
  /// Returns the current calendar date in the device's local timezone.
  LocalDate todayLocalDate();

  /// Returns the current instant in UTC.
  DateTime nowUtc();
}

/// Production [LocalDateClock] backed by [DateTime.now].
final class SystemLocalDateClock implements LocalDateClock {
  const SystemLocalDateClock();

  @override
  LocalDate todayLocalDate() => LocalDate.fromDateTime(DateTime.now());

  @override
  DateTime nowUtc() => DateTime.now().toUtc();
}

/// Mutable [LocalDateClock] for deterministic unit, repository, and widget
/// tests.
final class FakeLocalDateClock implements LocalDateClock {
  LocalDate _today;
  DateTime _nowUtc;

  FakeLocalDateClock({
    required LocalDate today,
    DateTime? nowUtc,
  }) : _today = today,
       _nowUtc = (nowUtc ?? DateTime.utc(today.year, today.month, today.day, 12))
           .toUtc();

  @override
  LocalDate todayLocalDate() => _today;

  @override
  DateTime nowUtc() => _nowUtc;

  /// Sets the current local date and optionally updates the UTC timestamp.
  void setToday(LocalDate today, {DateTime? nowUtc}) {
    _today = today;
    _nowUtc = (nowUtc ?? DateTime.utc(today.year, today.month, today.day, 12))
        .toUtc();
  }

  /// Sets the current UTC instant without changing [todayLocalDate].
  void setNowUtc(DateTime nowUtc) {
    _nowUtc = nowUtc.toUtc();
  }

  /// Advances both [todayLocalDate] and [nowUtc] by [days] calendar days.
  void advanceDays(int days) {
    _today = _today.addDays(days);
    _nowUtc = _nowUtc.add(Duration(days: days));
  }
}
