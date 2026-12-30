import 'local_date.dart';

/// Semantic kind of a habit (Spec 006).
///
/// A `reflection` habit's check-in opens the private Social Pulse editor and
/// completing a writing (new or extension) records today's check-in. Its kind
/// is fixed at creation and never alters `StreakEngine` rules.
enum HabitKind {
  /// Ordinary activity habit evaluated by `StreakEngine`.
  standard('standard'),

  /// Habit linked to private reflection writing in the Pulse editor.
  reflection('reflection');

  /// Stable wire/database representation.
  final String wireValue;

  const HabitKind(this.wireValue);

  /// Whether this habit is linked to reflection writing.
  bool get isReflection => this == HabitKind.reflection;

  /// Parses a persisted [wireValue] into a [HabitKind].
  ///
  /// Throws [ArgumentError] if [value] is not `'standard'` or `'reflection'`.
  static HabitKind fromWireValue(String value) {
    return switch (value) {
      'standard' => HabitKind.standard,
      'reflection' => HabitKind.reflection,
      _ => throw ArgumentError.value(value, 'value', 'Unknown HabitKind'),
    };
  }

  /// Lenient parser for **local persisted rows only** (Drift `habits` rows).
  ///
  /// Unknown, null, or non-string column values fall back to
  /// [HabitKind.standard] so legacy/corrupt local data never breaks.
  ///
  /// Never use this for wire/sync payloads: `HabitWirePayload.fromJson`
  /// decodes `habit_kind` strictly, defaulting only absent/null to
  /// [HabitKind.standard] and rejecting unknown or non-string values with
  /// `invalid_payload`.
  static HabitKind parseOrDefault(Object? value) {
    if (value is String) {
      return switch (value) {
        'reflection' => HabitKind.reflection,
        'standard' => HabitKind.standard,
        _ => HabitKind.standard,
      };
    }
    return HabitKind.standard;
  }
}

/// Supported habit cadence types.
enum FrequencyType {
  /// Habit must be completed every calendar day (`targetDaysPerWeek == 7`).
  daily('daily'),

  /// Habit must be completed `1..6` distinct days per ISO-8601 Monday–Sunday
  /// week.
  weekly('weekly');

  /// Stable wire/database representation.
  final String wireValue;

  const FrequencyType(this.wireValue);

  /// Parses a persisted [wireValue] into a [FrequencyType].
  ///
  /// Throws [ArgumentError] if [value] is not `'daily'` or `'weekly'`.
  static FrequencyType fromWireValue(String value) {
    return switch (value) {
      'daily' => FrequencyType.daily,
      'weekly' => FrequencyType.weekly,
      _ => throw ArgumentError.value(value, 'value', 'Unknown FrequencyType'),
    };
  }
}

/// Visual and behavioral health status of a habit's current streak.
enum StreakStatus {
  /// Target is already satisfied for the current day (`daily`) or ISO week
  /// (`weekly`).
  active('active'),

  /// Active streak exists (or weekly progress has started) and the current
  /// period is still open without having met the target yet.
  atRisk('at_risk'),

  /// Streak was preserved by an automatically consumed shield on the
  /// immediately preceding day (`daily`) or ISO week (`weekly`).
  protected('protected'),

  /// No active streak and no progress in the current period.
  broken('broken');

  /// Stable wire/database representation.
  final String wireValue;

  const StreakStatus(this.wireValue);

  /// Parses a persisted [wireValue] into a [StreakStatus].
  ///
  /// Throws [ArgumentError] if [value] is unrecognized.
  static StreakStatus fromWireValue(String value) {
    return switch (value) {
      'active' => StreakStatus.active,
      'at_risk' => StreakStatus.atRisk,
      'protected' => StreakStatus.protected,
      'broken' => StreakStatus.broken,
      _ => throw ArgumentError.value(value, 'value', 'Unknown StreakStatus'),
    };
  }
}

/// Reason a streak shield was automatically consumed.
enum ShieldUsageReason {
  /// A missed calendar day on a `daily` habit.
  missedDay('missed_day'),

  /// A missed ISO-8601 week target on a `weekly` habit.
  missedWeek('missed_week');

  /// Stable wire/database representation.
  final String wireValue;

  const ShieldUsageReason(this.wireValue);

  /// Parses a persisted [wireValue] into a [ShieldUsageReason].
  ///
  /// Throws [ArgumentError] if [value] is unrecognized.
  static ShieldUsageReason fromWireValue(String value) {
    return switch (value) {
      'missed_day' => ShieldUsageReason.missedDay,
      'missed_week' => ShieldUsageReason.missedWeek,
      _ => throw ArgumentError.value(
        value,
        'value',
        'Unknown ShieldUsageReason',
      ),
    };
  }
}

/// Minimal immutable habit configuration required by the pure-Dart Streak
/// Engine.
final class HabitConfig {
  /// Unique habit identifier (UUID v4).
  final String id;

  /// Cadence type (`daily` or `weekly`).
  final FrequencyType frequencyType;

  /// Target distinct check-in days per ISO week (`7` for `daily`, `1..6` for
  /// `weekly`).
  final int targetDaysPerWeek;

  /// Starting shield balance at habit creation (clamped to `0..3` during
  /// evaluation).
  final int initialShields;

  /// Semantic habit kind; defaults to [HabitKind.standard] so existing callers
  /// keep standard streak behavior unchanged.
  final HabitKind habitKind;

  const HabitConfig({
    required this.id,
    required this.frequencyType,
    required this.targetDaysPerWeek,
    this.initialShields = 1,
    this.habitKind = HabitKind.standard,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is HabitConfig &&
            other.id == id &&
            other.frequencyType == frequencyType &&
            other.targetDaysPerWeek == targetDaysPerWeek &&
            other.initialShields == initialShields &&
            other.habitKind == habitKind);
  }

  @override
  int get hashCode => Object.hash(
    id,
    frequencyType,
    targetDaysPerWeek,
    initialShields,
    habitKind,
  );

  @override
  String toString() =>
      'HabitConfig(id: $id, frequencyType: $frequencyType, '
      'targetDaysPerWeek: $targetDaysPerWeek, initialShields: $initialShields, '
      'habitKind: ${habitKind.wireValue})';
}

/// Inclusive local-calendar interval during which streak progression is frozen.
///
/// Callers persist and consume the explicit device-local calendar dates.
final class PauseRange {
  final LocalDate startDate;
  final LocalDate? endDate;

  const PauseRange({required this.startDate, this.endDate});

  bool contains(LocalDate date) =>
      date >= startDate && (endDate == null || date <= endDate!);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PauseRange &&
          other.startDate == startDate &&
          other.endDate == endDate);

  @override
  int get hashCode => Object.hash(startDate, endDate);
}

/// Record of a single streak shield consumed to protect a missed day or week.
final class ShieldUsageRecord {
  /// The missed calendar date (`daily`) or ISO Monday of the missed week
  /// (`weekly`).
  final LocalDate coveredDate;

  /// Whether this shield covered a missed day or a missed week.
  final ShieldUsageReason reason;

  const ShieldUsageRecord({required this.coveredDate, required this.reason});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ShieldUsageRecord &&
            other.coveredDate == coveredDate &&
            other.reason == reason);
  }

  @override
  int get hashCode => Object.hash(coveredDate, reason);

  @override
  String toString() =>
      'ShieldUsageRecord(coveredDate: $coveredDate, reason: ${reason.wireValue})';
}

/// Derived deterministic streak summary for a habit as of `todayLocalDate`.
final class StreakSnapshot {
  /// Current active streak length (days for `daily`, weeks for `weekly`).
  final int currentStreak;

  /// All-time longest streak length (days for `daily`, weeks for `weekly`).
  final int longestStreak;

  /// Whether the habit has an active check-in on `todayLocalDate`.
  final bool isCompletedToday;

  /// Distinct active check-in days in `todayLocalDate`'s ISO week (`0..7`).
  final int weeklyProgressCount;

  /// Configured target days per week (`habit.targetDaysPerWeek`).
  final int weeklyTarget;

  /// Target for the current week after paused calendar days are removed.
  final int effectiveWeeklyTarget;

  /// Current available shield balance (`0..3`).
  final int shieldsRemaining;

  /// Health status of the streak as of `todayLocalDate`.
  final StreakStatus streakStatus;

  /// Total distinct active check-in dates on or before `todayLocalDate`.
  final int totalCheckIns;

  const StreakSnapshot({
    required this.currentStreak,
    required this.longestStreak,
    required this.isCompletedToday,
    required this.weeklyProgressCount,
    required this.weeklyTarget,
    required this.effectiveWeeklyTarget,
    required this.shieldsRemaining,
    required this.streakStatus,
    required this.totalCheckIns,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is StreakSnapshot &&
            other.currentStreak == currentStreak &&
            other.longestStreak == longestStreak &&
            other.isCompletedToday == isCompletedToday &&
            other.weeklyProgressCount == weeklyProgressCount &&
            other.weeklyTarget == weeklyTarget &&
            other.effectiveWeeklyTarget == effectiveWeeklyTarget &&
            other.shieldsRemaining == shieldsRemaining &&
            other.streakStatus == streakStatus &&
            other.totalCheckIns == totalCheckIns);
  }

  @override
  int get hashCode => Object.hash(
    currentStreak,
    longestStreak,
    isCompletedToday,
    weeklyProgressCount,
    weeklyTarget,
    effectiveWeeklyTarget,
    shieldsRemaining,
    streakStatus,
    totalCheckIns,
  );

  @override
  String toString() =>
      'StreakSnapshot(currentStreak: $currentStreak, '
      'longestStreak: $longestStreak, isCompletedToday: $isCompletedToday, '
      'weeklyProgressCount: $weeklyProgressCount, weeklyTarget: $weeklyTarget, '
      'effectiveWeeklyTarget: $effectiveWeeklyTarget, shieldsRemaining: $shieldsRemaining, '
      'streakStatus: $streakStatus, '
      'totalCheckIns: $totalCheckIns)';
}

/// Complete output of a single `StreakEngine.evaluate` pass.
final class StreakEvaluationResult {
  /// Derived streak metrics and status.
  final StreakSnapshot snapshot;

  /// Complete deterministic list of all shields consumed across history.
  final List<ShieldUsageRecord> appliedShieldUsages;

  /// Subset of [appliedShieldUsages] whose `coveredDate` is not yet present in
  /// the caller's `existingShieldUsages`, ready for persistence.
  final List<ShieldUsageRecord> newlyAppliedShieldUsages;

  const StreakEvaluationResult({
    required this.snapshot,
    required this.appliedShieldUsages,
    required this.newlyAppliedShieldUsages,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is StreakEvaluationResult &&
            other.snapshot == snapshot &&
            _listEquals(other.appliedShieldUsages, appliedShieldUsages) &&
            _listEquals(
              other.newlyAppliedShieldUsages,
              newlyAppliedShieldUsages,
            ));
  }

  @override
  int get hashCode => Object.hash(
    snapshot,
    Object.hashAll(appliedShieldUsages),
    Object.hashAll(newlyAppliedShieldUsages),
  );

  @override
  String toString() =>
      'StreakEvaluationResult(snapshot: $snapshot, '
      'appliedShieldUsages: $appliedShieldUsages, '
      'newlyAppliedShieldUsages: $newlyAppliedShieldUsages)';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
