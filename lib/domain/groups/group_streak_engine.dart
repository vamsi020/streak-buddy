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

/// Pure-Dart group streak and team shield engine (spec 005, ADR 015).
///
/// [evaluate] derives the shared streak, team shield pool, and per-period
/// history purely from the supplied membership and check-in snapshot. It never
/// writes to personal habits, check-ins, streaks, or shields, never performs
/// I/O or persistence, and never reads Pulse data.
///
/// Membership and judgment rules:
/// - Periods are chronological local-date intervals: one calendar day for
///   [GroupFrequency.daily] and one Monday–Sunday ISO week for
///   [GroupFrequency.weekly]. History starts at the earliest period a member
///   can affect, runs through the period containing
///   [GroupStreakInput.todayLocalDate], and stops at the first open period
///   (the current period awaiting its 12:00 UTC judgment gate).
/// - A period is judged only at/after 12:00 UTC on the day after its last date;
///   before then its status is [GroupPeriodStatus.open] with an empty
///   `completedMemberIds` list and no streak, shield, or earning-run change.
/// - Required members are members who were present for the whole period:
///   [GroupMember.joinedDate] is strictly before the period's first date
///   (joiners always count from the next period) and
///   [GroupMember.leftDate] is either null or on/after the period's last date
///   (inclusive). This applies identically to daily and weekly periods.
/// - A judged period with no required members is [GroupPeriodStatus.skipped]
///   and changes no accounting state.
/// - `requiredMemberIds` and `completedMemberIds` carry [GroupMember.id]
///   values sorted ascending. `completedMemberIds` is the subset of required
///   members who met the period target.
///
/// Counting and shield rules:
/// - Daily completion: every required member has an active group check-in on
///   the period date. Weekly completion: every required member has at least
///   `group.weeklyTarget` distinct active group check-in dates inside the
///   week. Tombstoned check-ins, duplicate dates, dates after
///   `todayLocalDate`, and check-ins outside the judged period never count.
/// - The shared shield pool starts at [GroupLimits.startShields] and caps at
///   [GroupLimits.maxShields]. Each run of 7 completed daily periods or 2
///   completed weekly periods earns one shield and resets the earning run; the
///   completing period sets `shieldEarned` even when the pool is already full.
/// - A missed judged period consumes one shield only when
///   `currentStreakPeriods > 0` and a shield is available: its status is
///   [GroupPeriodStatus.missedShielded], `shieldUsed` is true, and the streak
///   is kept unchanged (never incremented). Otherwise it is
///   [GroupPeriodStatus.missedReset] and resets the streak to `0` without
///   consuming a shield. Either kind of miss restarts the earning run at `0`.
abstract final class GroupStreakEngine {
  /// Evaluates the derived shared streak and shield state for [input].
  static GroupStreakSnapshot evaluate(GroupStreakInput input) {
    final ranges = _periodRanges(input);
    if (ranges.isEmpty) {
      return const GroupStreakSnapshot(
        currentStreakPeriods: 0,
        shieldsRemaining: GroupLimits.startShields,
        earningRunPeriods: 0,
        periods: [],
      );
    }

    final activeDatesByUser = _activeCheckInDatesByUser(input);
    final earnInterval = input.group.frequency == GroupFrequency.daily
        ? GroupLimits.dailyPeriodsPerShield
        : GroupLimits.weeklyPeriodsPerShield;

    var currentStreak = 0;
    var shields = GroupLimits.startShields;
    var earningRun = 0;
    final results = <GroupPeriodResult>[];

    for (final range in ranges) {
      final requiredMembers = _requiredMembers(input, range);
      final requiredIds = List<String>.unmodifiable(
        requiredMembers.map((member) => member.id),
      );
      final isJudged = _isJudged(range.end, input.nowUtc);

      if (!isJudged) {
        // An open period reports who will be required, but never claims
        // completion or mutates streak/shield/earning-run accounting. Later
        // periods are still in the future, so the history stops here.
        results.add(
          GroupPeriodResult(
            periodStart: range.start,
            periodEnd: range.end,
            status: GroupPeriodStatus.open,
            requiredMemberIds: requiredIds,
            completedMemberIds: const [],
          ),
        );
        break;
      }

      if (requiredMembers.isEmpty) {
        results.add(
          GroupPeriodResult(
            periodStart: range.start,
            periodEnd: range.end,
            status: GroupPeriodStatus.skipped,
            requiredMemberIds: requiredIds,
            completedMemberIds: const [],
          ),
        );
        continue;
      }

      final completedMembers = _completedMembers(
        input,
        range,
        requiredMembers,
        activeDatesByUser,
      );
      final completedIds = List<String>.unmodifiable(
        completedMembers.map((member) => member.id),
      );

      var status = GroupPeriodStatus.completed;
      var shieldUsed = false;
      var shieldEarned = false;

      if (completedMembers.length == requiredMembers.length) {
        currentStreak += 1;
        earningRun += 1;
        if (earningRun >= earnInterval) {
          earningRun = 0;
          shieldEarned = true;
          if (shields < GroupLimits.maxShields) {
            shields += 1;
          }
        }
      } else if (currentStreak > 0 && shields > 0) {
        shields -= 1;
        shieldUsed = true;
        status = GroupPeriodStatus.missedShielded;
        earningRun = 0;
      } else {
        currentStreak = 0;
        status = GroupPeriodStatus.missedReset;
        earningRun = 0;
      }

      results.add(
        GroupPeriodResult(
          periodStart: range.start,
          periodEnd: range.end,
          status: status,
          requiredMemberIds: requiredIds,
          completedMemberIds: completedIds,
          shieldUsed: shieldUsed,
          shieldEarned: shieldEarned,
        ),
      );
    }

    return GroupStreakSnapshot(
      currentStreakPeriods: currentStreak,
      shieldsRemaining: shields,
      earningRunPeriods: earningRun,
      periods: List<GroupPeriodResult>.unmodifiable(results),
    );
  }

  /// Builds chronological period ranges anchored at the first period a member
  /// can be required and ending with the period containing `todayLocalDate`.
  static List<_PeriodRange> _periodRanges(GroupStreakInput input) {
    if (input.members.isEmpty) return const [];

    var earliestJoined = input.members.first.joinedDate;
    for (final member in input.members.skip(1)) {
      if (member.joinedDate < earliestJoined) {
        earliestJoined = member.joinedDate;
      }
    }

    switch (input.group.frequency) {
      case GroupFrequency.daily:
        // Joiners count from the next period, so the first date anyone can be
        // required is the day after the earliest join date. Always include the
        // current open day even when everyone joined today or later.
        var start = earliestJoined.addDays(1);
        if (start > input.todayLocalDate) {
          start = input.todayLocalDate;
        }
        final ranges = <_PeriodRange>[];
        for (
          var date = start;
          date <= input.todayLocalDate;
          date = date.addDays(1)
        ) {
          ranges.add(_PeriodRange(date, date));
        }
        return ranges;

      case GroupFrequency.weekly:
        final currentWeekStart = input.todayLocalDate.isoWeekMonday();
        // Joiners count from the next period: the first week anyone can be
        // required is the first Monday strictly after the earliest join date,
        // which is always the Monday after the join date's ISO week. Always
        // include the current open week even when everyone joined this week.
        var start = earliestJoined.isoWeekMonday().addDays(7);
        if (start > currentWeekStart) {
          start = currentWeekStart;
        }
        final ranges = <_PeriodRange>[];
        for (
          var monday = start;
          monday <= currentWeekStart;
          monday = monday.addDays(7)
        ) {
          ranges.add(_PeriodRange(monday, monday.addDays(6)));
        }
        return ranges;
    }
  }

  /// Returns required members for [range], sorted by member id ascending.
  static List<GroupMember> _requiredMembers(
    GroupStreakInput input,
    _PeriodRange range,
  ) {
    final required = <GroupMember>[];
    for (final member in input.members) {
      if (member.joinedDate >= range.start) continue;
      final leftDate = member.leftDate;
      if (leftDate != null && leftDate < range.end) continue;
      required.add(member);
    }
    required.sort((a, b) => a.id.compareTo(b.id));
    return required;
  }

  /// Returns the required members who met the period target, preserving the
  /// ascending member-id order of [requiredMembers].
  static List<GroupMember> _completedMembers(
    GroupStreakInput input,
    _PeriodRange range,
    List<GroupMember> requiredMembers,
    Map<String, Set<LocalDate>> activeDatesByUser,
  ) {
    final isWeekly = input.group.frequency == GroupFrequency.weekly;
    final weeklyTarget = input.group.weeklyTarget < 1
        ? 1
        : input.group.weeklyTarget;
    final completed = <GroupMember>[];
    for (final member in requiredMembers) {
      final dates = activeDatesByUser[member.userId];
      if (dates == null || dates.isEmpty) continue;

      final bool metTarget;
      if (isWeekly) {
        var count = 0;
        for (final date in dates) {
          if (date >= range.start && date <= range.end) {
            count += 1;
            if (count >= weeklyTarget) break;
          }
        }
        metTarget = count >= weeklyTarget;
      } else {
        metTarget = dates.contains(range.start);
      }
      if (metTarget) completed.add(member);
    }
    return completed;
  }

  /// Groups distinct active, non-future check-in dates by user id.
  static Map<String, Set<LocalDate>> _activeCheckInDatesByUser(
    GroupStreakInput input,
  ) {
    final datesByUser = <String, Set<LocalDate>>{};
    for (final checkIn in input.checkIns) {
      if (!checkIn.isActive) continue;
      if (checkIn.localDate > input.todayLocalDate) continue;
      datesByUser
          .putIfAbsent(checkIn.userId, () => <LocalDate>{})
          .add(checkIn.localDate);
    }
    return datesByUser;
  }

  /// Whether [nowUtc] has reached 12:00 UTC on the day after [periodEnd].
  static bool _isJudged(LocalDate periodEnd, DateTime nowUtc) {
    final nextDay = periodEnd.addDays(1);
    final judgmentGate = DateTime.utc(
      nextDay.year,
      nextDay.month,
      nextDay.day,
      12,
    );
    return !nowUtc.toUtc().isBefore(judgmentGate);
  }
}

/// Inclusive local-date bounds of one judged or open group period.
final class _PeriodRange {
  final LocalDate start;
  final LocalDate end;

  const _PeriodRange(this.start, this.end);
}
