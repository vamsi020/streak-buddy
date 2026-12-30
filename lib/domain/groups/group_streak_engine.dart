import '../models/local_date.dart';
import 'group_models.dart';

/// Outcome of one judged or open group period (spec 005).
///
/// Daily groups judge one calendar day; weekly groups judge one Monday–Sunday
/// ISO week. A period stays [open] until 12:00 UTC on the day after its last
/// date, so westward local dates cannot be judged early.
enum GroupPeriodStatus {
  /// Period has not ended everywhere yet; no streak/shield change applies.
  open('open'),

  /// Every required member met the period target.
  completed('completed'),

  /// Target missed, but one shield from the shared pool covered the period.
  missedShielded('missed_shielded'),

  /// Target missed with no shield left; the shared streak resets.
  missedReset('missed_reset'),

  /// No member was required for the whole period, so it is skipped.
  skipped('skipped');

  const GroupPeriodStatus(this.wireValue);

  final String wireValue;
}

/// Derived history for one group period; never persisted (recomputed on each
/// device so late syncs correct the shared streak and shield pool).
final class GroupPeriodResult {
  final LocalDate periodStart;
  final LocalDate periodEnd;
  final GroupPeriodStatus status;
  final List<String> requiredMemberIds;
  final List<String> completedMemberIds;
  final bool shieldUsed;
  final bool shieldEarned;

  const GroupPeriodResult({
    required this.periodStart,
    required this.periodEnd,
    required this.status,
    required this.requiredMemberIds,
    required this.completedMemberIds,
    this.shieldUsed = false,
    this.shieldEarned = false,
  });

  bool get isJudged => status != GroupPeriodStatus.open;
}

/// Complete pure-Dart input for the shared streak and shield evaluation.
///
/// [nowUtc] is the UTC instant used for the 12:00 UTC next-day judgment gate;
/// [todayLocalDate] is this device's local calendar date.
final class GroupStreakInput {
  final HabitGroup group;
  final List<GroupMember> members;
  final List<GroupCheckIn> checkIns;
  final LocalDate todayLocalDate;
  final DateTime nowUtc;

  const GroupStreakInput({
    required this.group,
    required this.members,
    required this.checkIns,
    required this.todayLocalDate,
    required this.nowUtc,
  });
}

/// Derived shared streak state for one group, computed purely from history.
final class GroupStreakSnapshot {
  /// Current consecutive completed/shield-covered period count (`0` after reset).
  final int currentStreakPeriods;

  /// Shared shield pool in `0..3` (starts at `1`, cap `3`).
  final int shieldsRemaining;

  /// Consecutive completed periods counting toward the next earned shield
  /// (7 daily or 2 weekly). Reset to `0` after a shield is used or streak reset.
  final int earningRunPeriods;

  /// Chronological period evaluations used by the overview UI.
  final List<GroupPeriodResult> periods;

  const GroupStreakSnapshot({
    required this.currentStreakPeriods,
    required this.shieldsRemaining,
    required this.earningRunPeriods,
    required this.periods,
  });
}

/// Pure-Dart group streak and team shield engine (spec 005).
///
/// **G1 frozen signature / G2 extension point.** G2 implements [evaluate]
/// against `test/fixtures/group_streak_vectors.json`; G1 intentionally does not
/// implement evaluation. The engine never writes to personal habits, check-ins,
/// streaks, or shields, and never reads Pulse data.
abstract final class GroupStreakEngine {
  static GroupStreakSnapshot evaluate(GroupStreakInput input) {
    throw UnimplementedError(
      'G2 implements GroupStreakEngine.evaluate for group ${input.group.id}',
    );
  }
}
