import 'dart:math' as math;

import '../models/habit_models.dart';
import '../models/local_date.dart';

/// Default starting shield balance granted when a habit is created.
const int kDefaultInitialShields = 1;

/// Maximum number of streak shields a habit can hold at once.
const int kMaxShields = 3;

/// Number of consecutive checked-in days required to earn +1 shield on a
/// `daily` habit.
const int kDailyShieldEarnInterval = 7;

/// Number of consecutive completed target weeks required to earn +1 shield on
/// a `weekly` habit.
const int kWeeklyShieldEarnInterval = 2;

/// Pure-Dart, deterministic Streak Engine for daily and weekly habits.
///
/// Computes streaks, weekly progress, automatic shield consumption, shield
/// replenishment, and [StreakStatus] purely from explicit inputs so results
/// are identical across platforms, timezones, and offline/sync merges.
abstract final class StreakEngine {
  /// Evaluates the full streak state for [habit] as of [todayLocalDate].
  ///
  /// - Duplicate dates in [activeCheckInDates] are deduplicated.
  /// - Dates strictly after [todayLocalDate] are ignored for streak-break and
  ///   check-in count evaluation (preventing westward timezone travel from
  ///   throwing or corrupting history).
  /// - [pauseRanges] are inclusive local-calendar intervals exempt from
  ///   penalties: a missed paused day/week never consumes a shield and never
  ///   resets the streak, while check-ins on paused dates still count normally.
  /// - [StreakSnapshot.totalCheckIns] counts distinct active check-in dates on
  ///   or before [todayLocalDate].
  /// - [StreakSnapshot.effectiveWeeklyTarget] is
  ///   `min(weeklyTarget, 7 - pausedDaysInCurrentIsoWeek)` for both daily and
  ///   weekly habits, including the empty-history return path.
  /// - [StreakEvaluationResult.newlyAppliedShieldUsages] contains the subset
  ///   of deterministically consumed shields whose `coveredDate` is absent from
  ///   [existingShieldUsages].
  static StreakEvaluationResult evaluate({
    required HabitConfig habit,
    required Iterable<LocalDate> activeCheckInDates,
    required Iterable<ShieldUsageRecord> existingShieldUsages,
    required LocalDate todayLocalDate,
    Iterable<PauseRange> pauseRanges = const [],
  }) {
    final initialShields = math.min(
      kMaxShields,
      math.max(0, habit.initialShields),
    );

    final filteredDates = <LocalDate>{};
    LocalDate? earliestDate;
    for (final date in activeCheckInDates) {
      if (date > todayLocalDate) continue;
      if (filteredDates.add(date)) {
        if (earliestDate == null || date < earliestDate) {
          earliestDate = date;
        }
      }
    }

    final pauses = pauseRanges.toList(growable: false);
    final effectiveTarget = _adjustedWeeklyTarget(
      weekMonday: todayLocalDate.isoWeekMonday(),
      target: habit.targetDaysPerWeek,
      pauseRanges: pauses,
    );

    if (filteredDates.isEmpty || earliestDate == null) {
      return StreakEvaluationResult(
        snapshot: StreakSnapshot(
          currentStreak: 0,
          longestStreak: 0,
          isCompletedToday: false,
          weeklyProgressCount: 0,
          weeklyTarget: habit.targetDaysPerWeek,
          effectiveWeeklyTarget: effectiveTarget,
          shieldsRemaining: initialShields,
          streakStatus: StreakStatus.broken,
          totalCheckIns: 0,
        ),
        appliedShieldUsages: const [],
        newlyAppliedShieldUsages: const [],
      );
    }

    final isCompletedToday = filteredDates.contains(todayLocalDate);
    final wToday = todayLocalDate.isoWeekMonday();

    final existingCoveredKeys = <String>{
      for (final usage in existingShieldUsages)
        '${usage.coveredDate.toIsoString()}|${usage.reason.wireValue}',
    };

    return switch (habit.frequencyType) {
      FrequencyType.daily => _evaluateDaily(
        habit: habit,
        filteredDates: filteredDates,
        earliestDate: earliestDate,
        todayLocalDate: todayLocalDate,
        wToday: wToday,
        isCompletedToday: isCompletedToday,
        initialShields: initialShields,
        existingCoveredKeys: existingCoveredKeys,
        pauseRanges: pauses,
        effectiveWeeklyTarget: effectiveTarget,
      ),
      FrequencyType.weekly => _evaluateWeekly(
        habit: habit,
        filteredDates: filteredDates,
        earliestDate: earliestDate,
        todayLocalDate: todayLocalDate,
        wToday: wToday,
        isCompletedToday: isCompletedToday,
        initialShields: initialShields,
        existingCoveredKeys: existingCoveredKeys,
        pauseRanges: pauses,
        effectiveWeeklyTarget: effectiveTarget,
      ),
    };
  }

  static StreakEvaluationResult _evaluateDaily({
    required HabitConfig habit,
    required Set<LocalDate> filteredDates,
    required LocalDate earliestDate,
    required LocalDate todayLocalDate,
    required LocalDate wToday,
    required bool isCompletedToday,
    required int initialShields,
    required Set<String> existingCoveredKeys,
    required List<PauseRange> pauseRanges,
    required int effectiveWeeklyTarget,
  }) {
    var shields = initialShields;
    var runningStreak = 0;
    var longestStreak = 0;
    var consecutiveSinceLastEarn = 0;
    var weeklyProgressCount = 0;
    final hasPauses = pauseRanges.isNotEmpty;

    final appliedShields = <ShieldUsageRecord>[];
    final appliedShieldDates = <LocalDate>{};

    for (var d = earliestDate; d <= todayLocalDate; d = d.addDays(1)) {
      final hasCheckIn = filteredDates.contains(d);
      // Paused dates without a check-in are skipped entirely: no shield is
      // consumed and the running streak / earn cadence stays frozen. A
      // check-in on a paused date still counts normally (handled below).
      if (!hasCheckIn &&
          hasPauses &&
          pauseRanges.any((range) => range.contains(d))) {
        continue;
      }
      if (hasCheckIn) {
        if (d >= wToday) {
          weeklyProgressCount += 1;
        }
        runningStreak += 1;
        if (runningStreak > longestStreak) {
          longestStreak = runningStreak;
        }
        consecutiveSinceLastEarn += 1;
        if (consecutiveSinceLastEarn == kDailyShieldEarnInterval) {
          consecutiveSinceLastEarn = 0;
          if (shields < kMaxShields) {
            shields += 1;
          }
        }
      } else if (d < todayLocalDate) {
        if (runningStreak > 0 && shields > 0) {
          shields -= 1;
          final usage = ShieldUsageRecord(
            coveredDate: d,
            reason: ShieldUsageReason.missedDay,
          );
          appliedShields.add(usage);
          appliedShieldDates.add(d);
        } else {
          runningStreak = 0;
          consecutiveSinceLastEarn = 0;
        }
      }
      // When d == todayLocalDate and not checked in yet, leave the day open:
      // do not consume a shield and do not reset runningStreak.
    }

    final StreakStatus streakStatus;
    if (isCompletedToday) {
      streakStatus = StreakStatus.active;
    } else if (runningStreak == 0) {
      streakStatus = StreakStatus.broken;
    } else if (appliedShieldDates.contains(todayLocalDate.addDays(-1))) {
      streakStatus = StreakStatus.protected;
    } else {
      streakStatus = StreakStatus.atRisk;
    }

    final newlyApplied = appliedShields
        .where(
          (usage) => !existingCoveredKeys.contains(
            '${usage.coveredDate.toIsoString()}|${usage.reason.wireValue}',
          ),
        )
        .toList(growable: false);

    return StreakEvaluationResult(
      snapshot: StreakSnapshot(
        currentStreak: runningStreak,
        longestStreak: longestStreak,
        isCompletedToday: isCompletedToday,
        weeklyProgressCount: weeklyProgressCount,
        weeklyTarget: habit.targetDaysPerWeek,
        effectiveWeeklyTarget: effectiveWeeklyTarget,
        shieldsRemaining: shields,
        streakStatus: streakStatus,
        totalCheckIns: filteredDates.length,
      ),
      appliedShieldUsages: List<ShieldUsageRecord>.unmodifiable(appliedShields),
      newlyAppliedShieldUsages: List<ShieldUsageRecord>.unmodifiable(
        newlyApplied,
      ),
    );
  }

  static StreakEvaluationResult _evaluateWeekly({
    required HabitConfig habit,
    required Set<LocalDate> filteredDates,
    required LocalDate earliestDate,
    required LocalDate todayLocalDate,
    required LocalDate wToday,
    required bool isCompletedToday,
    required int initialShields,
    required Set<String> existingCoveredKeys,
    required List<PauseRange> pauseRanges,
    required int effectiveWeeklyTarget,
  }) {
    // Bucket distinct active check-ins (all <= todayLocalDate) by ISO Monday.
    final countsByWeekMonday = <LocalDate, int>{};
    for (final date in filteredDates) {
      final monday = date.isoWeekMonday();
      countsByWeekMonday[monday] = (countsByWeekMonday[monday] ?? 0) + 1;
    }

    final w0 = earliestDate.isoWeekMonday();
    var shields = initialShields;
    var runningStreak = 0;
    var longestStreak = 0;
    var consecutiveWeeksSinceEarn = 0;
    var weeklyProgressCount = 0;
    final hasPauses = pauseRanges.isNotEmpty;

    final appliedShields = <ShieldUsageRecord>[];
    final appliedShieldDates = <LocalDate>{};

    for (var w = w0; w <= wToday; w = w.addDays(7)) {
      final count = countsByWeekMonday[w] ?? 0;
      var pausedDays = 0;
      if (hasPauses) {
        for (var offset = 0; offset < 7; offset += 1) {
          final day = w.addDays(offset);
          if (pauseRanges.any((range) => range.contains(day))) {
            pausedDays += 1;
          }
        }
      }

      if (w < wToday) {
        // A fully paused past week is frozen: it neither increments nor
        // resets the streak, never consumes a shield, and never advances the
        // shield-earn cadence.
        if (pausedDays == 7) {
          continue;
        }
        final adjustedTarget = math.min(habit.targetDaysPerWeek, 7 - pausedDays);
        if (count >= adjustedTarget) {
          runningStreak += 1;
          if (runningStreak > longestStreak) {
            longestStreak = runningStreak;
          }
          consecutiveWeeksSinceEarn += 1;
          if (consecutiveWeeksSinceEarn == kWeeklyShieldEarnInterval) {
            consecutiveWeeksSinceEarn = 0;
            if (shields < kMaxShields) {
              shields += 1;
            }
          }
        } else {
          if (runningStreak > 0 && shields > 0) {
            shields -= 1;
            final usage = ShieldUsageRecord(
              coveredDate: w,
              reason: ShieldUsageReason.missedWeek,
            );
            appliedShields.add(usage);
            appliedShieldDates.add(w);
          } else {
            runningStreak = 0;
            consecutiveWeeksSinceEarn = 0;
          }
        }
      } else {
        // Current in-progress ISO week (w == wToday). Progress always reports
        // the distinct active check-in count in the current ISO week, even
        // when the week is fully paused.
        weeklyProgressCount = count;
        if (pausedDays == 7) {
          // Fully paused current week: freeze streak/shields/earn cadence.
          // Status resolves to `active` below because effective target is 0.
          continue;
        }
        final adjustedTarget = math.min(habit.targetDaysPerWeek, 7 - pausedDays);
        if (count >= adjustedTarget) {
          runningStreak += 1;
          if (runningStreak > longestStreak) {
            longestStreak = runningStreak;
          }
          if (consecutiveWeeksSinceEarn + 1 == kWeeklyShieldEarnInterval &&
              shields < kMaxShields) {
            shields += 1;
          }
        }
        // Otherwise keep the current week open without consuming a shield or
        // resetting runningStreak.
      }
    }

    final StreakStatus streakStatus;
    if (weeklyProgressCount >= effectiveWeeklyTarget) {
      streakStatus = StreakStatus.active;
    } else if (runningStreak == 0 && weeklyProgressCount == 0) {
      streakStatus = StreakStatus.broken;
    } else if (runningStreak > 0 &&
        appliedShieldDates.contains(wToday.addDays(-7))) {
      streakStatus = StreakStatus.protected;
    } else {
      streakStatus = StreakStatus.atRisk;
    }

    final newlyApplied = appliedShields
        .where(
          (usage) => !existingCoveredKeys.contains(
            '${usage.coveredDate.toIsoString()}|${usage.reason.wireValue}',
          ),
        )
        .toList(growable: false);

    return StreakEvaluationResult(
      snapshot: StreakSnapshot(
        currentStreak: runningStreak,
        longestStreak: longestStreak,
        isCompletedToday: isCompletedToday,
        weeklyProgressCount: weeklyProgressCount,
        weeklyTarget: habit.targetDaysPerWeek,
        effectiveWeeklyTarget: effectiveWeeklyTarget,
        shieldsRemaining: shields,
        streakStatus: streakStatus,
        totalCheckIns: filteredDates.length,
      ),
      appliedShieldUsages: List<ShieldUsageRecord>.unmodifiable(appliedShields),
      newlyAppliedShieldUsages: List<ShieldUsageRecord>.unmodifiable(
        newlyApplied,
      ),
    );
  }

  static int _adjustedWeeklyTarget({
    required LocalDate weekMonday,
    required int target,
    required List<PauseRange> pauseRanges,
  }) {
    var pausedDays = 0;
    for (var offset = 0; offset < 7; offset += 1) {
      final date = weekMonday.addDays(offset);
      if (pauseRanges.any((range) => range.contains(date))) {
        pausedDays += 1;
      }
    }
    return math.min(target, 7 - pausedDays);
  }
}
