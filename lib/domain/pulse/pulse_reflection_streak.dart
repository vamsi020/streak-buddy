import '../models/local_date.dart';
import 'pulse_quota.dart';

/// Pure-Dart reflection streak snapshot derived solely from local activity
/// dates and today's local calendar date (ADR 014, D10).
///
/// Reflection streaks use a Monday–Sunday weekly cadence: consecutive weeks
/// each containing at least one activity date count toward the streak. The
/// current week stays open until it ends, no shields apply, and this engine is
/// strictly independent of habit `StreakEngine` state.
final class ReflectionStreakSnapshot {
  /// Number of consecutive active Monday–Sunday weeks ending with the current
  /// week (if it has activity) or the immediately preceding week (while the
  /// current week is still open without activity).
  final int currentStreakWeeks;

  /// Longest run of consecutive active Monday–Sunday weeks across all
  /// activity dates on or before today's local date.
  final int longestStreakWeeks;

  /// Whether any activity date falls in the current Monday–Sunday week.
  final bool hasActivityThisWeek;

  /// Whether today's local calendar date itself has recorded activity.
  final bool hasActivityToday;

  /// Monday `YYYY-MM-DD` week key of today's local calendar date.
  final LocalDate currentWeekKey;

  /// Distinct active Monday week keys on or before the current week, sorted
  /// ascending.
  final List<LocalDate> activeWeekKeys;

  const ReflectionStreakSnapshot({
    required this.currentStreakWeeks,
    required this.longestStreakWeeks,
    required this.hasActivityThisWeek,
    required this.hasActivityToday,
    required this.currentWeekKey,
    required this.activeWeekKeys,
  });

  /// Total distinct active reflection weeks on or before today.
  int get totalActiveWeeks => activeWeekKeys.length;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ReflectionStreakSnapshot) return false;
    if (other.currentStreakWeeks != currentStreakWeeks ||
        other.longestStreakWeeks != longestStreakWeeks ||
        other.hasActivityThisWeek != hasActivityThisWeek ||
        other.hasActivityToday != hasActivityToday ||
        other.currentWeekKey != currentWeekKey ||
        other.activeWeekKeys.length != activeWeekKeys.length) {
      return false;
    }
    for (var i = 0; i < activeWeekKeys.length; i++) {
      if (other.activeWeekKeys[i] != activeWeekKeys[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    currentStreakWeeks,
    longestStreakWeeks,
    hasActivityThisWeek,
    hasActivityToday,
    currentWeekKey,
    Object.hashAll(activeWeekKeys),
  );

  @override
  String toString() =>
      'ReflectionStreakSnapshot(currentStreakWeeks: $currentStreakWeeks, '
      'longestStreakWeeks: $longestStreakWeeks, '
      'hasActivityThisWeek: $hasActivityThisWeek, '
      'hasActivityToday: $hasActivityToday, currentWeekKey: $currentWeekKey, '
      'activeWeekKeys: $activeWeekKeys)';
}

/// Pure-Dart deterministic reflection streak engine (Spec 006 / ADR 014).
///
/// Computes the weekly Monday–Sunday reflection streak exclusively from local
/// activity dates and today's local date. It deliberately never imports or
/// consults `StreakEngine`, habits, check-ins, or shields (D10).
abstract final class ReflectionStreakEngine {
  /// Evaluates the reflection streak as of [todayLocalDate].
  ///
  /// - Duplicate dates in [activityDates] are deduplicated.
  /// - Dates strictly after [todayLocalDate] are ignored so westward timezone
  ///   travel or a slightly-ahead synced date cannot create a future streak.
  /// - Any number of activity dates within one Monday–Sunday week counts as
  ///   one active week.
  /// - A current week with no activity yet keeps the streak open: consecutive
  ///   activity in the immediately preceding weeks still counts and is not
  ///   reset until the current week ends without activity.
  /// - No shields or quotations with `StreakEngine` exist.
  static ReflectionStreakSnapshot evaluate({
    required Iterable<LocalDate> activityDates,
    required LocalDate todayLocalDate,
  }) {
    final currentWeekKey = weekKeyForLocalDate(todayLocalDate);

    final filteredDates = <LocalDate>{};
    for (final date in activityDates) {
      if (date > todayLocalDate) continue;
      filteredDates.add(date);
    }

    final activeWeekSet = <LocalDate>{
      for (final date in filteredDates) weekKeyForLocalDate(date),
    };
    final activeWeekKeys = activeWeekSet.toList()..sort();

    final hasActivityToday = filteredDates.contains(todayLocalDate);
    final hasActivityThisWeek = activeWeekSet.contains(currentWeekKey);

    var currentStreakWeeks = 0;
    var cursor = hasActivityThisWeek
        ? currentWeekKey
        : currentWeekKey.addDays(-7);
    while (activeWeekSet.contains(cursor)) {
      currentStreakWeeks++;
      cursor = cursor.addDays(-7);
    }

    var longestStreakWeeks = 0;
    var runLength = 0;
    LocalDate? previousWeek;
    for (final weekKey in activeWeekKeys) {
      if (previousWeek != null && weekKey.differenceInDays(previousWeek) == 7) {
        runLength++;
      } else {
        runLength = 1;
      }
      if (runLength > longestStreakWeeks) {
        longestStreakWeeks = runLength;
      }
      previousWeek = weekKey;
    }

    return ReflectionStreakSnapshot(
      currentStreakWeeks: currentStreakWeeks,
      longestStreakWeeks: longestStreakWeeks,
      hasActivityThisWeek: hasActivityThisWeek,
      hasActivityToday: hasActivityToday,
      currentWeekKey: currentWeekKey,
      activeWeekKeys: List.unmodifiable(activeWeekKeys),
    );
  }
}

/// Returns the local calendar date (`YYYY-MM-DD`) to record for a reflection
/// writing created or extended at [localDateTime].
///
/// [localDateTime] must be a device-local `DateTime` (`isUtc == false`).
/// Production code should prefer `LocalDateClock.todayLocalDate()` directly so
/// activity dates are always read from the device-local calendar clock; this
/// helper rejects UTC values with [ArgumentError] so a UTC date can never be
/// accidentally recorded as a local activity date.
///
/// Only the date portion is stored (never time, text, writing ID, or topic).
LocalDate reflectionActivityDateFor(DateTime localDateTime) {
  if (localDateTime.isUtc) {
    throw ArgumentError.value(
      localDateTime,
      'localDateTime',
      'Expected a local DateTime. Use LocalDateClock.todayLocalDate() instead '
          'of converting a UTC timestamp into an activity date.',
    );
  }
  return LocalDate.fromDateTime(localDateTime);
}
