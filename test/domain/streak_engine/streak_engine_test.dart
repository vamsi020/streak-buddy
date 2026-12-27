import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/streak_engine/streak_engine.dart';

HabitConfig _dailyHabit({String id = 'h-daily', int initialShields = 1}) {
  return HabitConfig(
    id: id,
    frequencyType: FrequencyType.daily,
    targetDaysPerWeek: 7,
    initialShields: initialShields,
  );
}

HabitConfig _weeklyHabit({
  String id = 'h-weekly',
  required int targetDaysPerWeek,
  int initialShields = 1,
}) {
  return HabitConfig(
    id: id,
    frequencyType: FrequencyType.weekly,
    targetDaysPerWeek: targetDaysPerWeek,
    initialShields: initialShields,
  );
}

List<LocalDate> _consecutiveDays(LocalDate start, int count) {
  return List<LocalDate>.generate(count, (i) => start.addDays(i));
}

void main() {
  group('StreakEngine constants & empty history', () {
    test('exposes spec mathematical constants', () {
      expect(kDefaultInitialShields, 1);
      expect(kMaxShields, 3);
      expect(kDailyShieldEarnInterval, 7);
      expect(kWeeklyShieldEarnInterval, 2);
    });

    test(
      'returns broken snapshot and clamped initial shields on empty history',
      () {
        final today = LocalDate(2026, 6, 10);

        final result = StreakEngine.evaluate(
          habit: _dailyHabit(initialShields: 1),
          activeCheckInDates: const [],
          existingShieldUsages: const [],
          todayLocalDate: today,
        );

        expect(
          result.snapshot,
          const StreakSnapshot(
            currentStreak: 0,
            longestStreak: 0,
            isCompletedToday: false,
            weeklyProgressCount: 0,
            weeklyTarget: 7,
            effectiveWeeklyTarget: 7,
            shieldsRemaining: 1,
            streakStatus: StreakStatus.broken,
            totalCheckIns: 0,
          ),
        );
        expect(result.appliedShieldUsages, isEmpty);
        expect(result.newlyAppliedShieldUsages, isEmpty);

        // Clamp initialShields to 0..3.
        final clampedHigh = StreakEngine.evaluate(
          habit: _dailyHabit(initialShields: 9),
          activeCheckInDates: const [],
          existingShieldUsages: const [],
          todayLocalDate: today,
        );
        expect(clampedHigh.snapshot.shieldsRemaining, 3);

        final clampedLow = StreakEngine.evaluate(
          habit: _dailyHabit(initialShields: -2),
          activeCheckInDates: const [],
          existingShieldUsages: const [],
          todayLocalDate: today,
        );
        expect(clampedLow.snapshot.shieldsRemaining, 0);
      },
    );
  });

  group('StreakEngine — Daily habits', () {
    test('single check-in today produces streak 1 and active status', () {
      final today = LocalDate(2026, 6, 10); // Wednesday
      final result = StreakEngine.evaluate(
        habit: _dailyHabit(),
        activeCheckInDates: [today],
        existingShieldUsages: const [],
        todayLocalDate: today,
      );

      expect(result.snapshot.currentStreak, 1);
      expect(result.snapshot.longestStreak, 1);
      expect(result.snapshot.isCompletedToday, isTrue);
      expect(result.snapshot.weeklyProgressCount, 1);
      expect(result.snapshot.weeklyTarget, 7);
      expect(result.snapshot.shieldsRemaining, 1);
      expect(result.snapshot.streakStatus, StreakStatus.active);
      expect(result.snapshot.totalCheckIns, 1);
      expect(result.appliedShieldUsages, isEmpty);
    });

    test('multi-day consecutive streak with open today is atRisk', () {
      final start = LocalDate(2026, 6, 1); // Monday
      final today = LocalDate(2026, 6, 5); // Friday (not checked in yet)

      final result = StreakEngine.evaluate(
        habit: _dailyHabit(),
        activeCheckInDates: _consecutiveDays(start, 4), // Mon..Thu
        existingShieldUsages: const [],
        todayLocalDate: today,
      );

      expect(result.snapshot.currentStreak, 4);
      expect(result.snapshot.longestStreak, 4);
      expect(result.snapshot.isCompletedToday, isFalse);
      expect(result.snapshot.weeklyProgressCount, 4);
      expect(result.snapshot.shieldsRemaining, 1);
      expect(result.snapshot.streakStatus, StreakStatus.atRisk);
      expect(result.appliedShieldUsages, isEmpty);
    });

    test(
      'earns +1 shield at 7 consecutive days, auto-consumes on missed day 8, '
      'and marks day 9 as protected',
      () {
        // Spec 001 Acceptance Scenario:
        // initialShields == 1, 7 consecutive check-ins -> shields == 2,
        // miss day 8, evaluate on day 9 -> shield consumed for day 8,
        // shieldsRemaining == 1, currentStreak == 7, streakStatus == protected.
        final day1 = LocalDate(2026, 6, 1);
        final day8 = day1.addDays(7);
        final day9 = day1.addDays(8);

        final result = StreakEngine.evaluate(
          habit: _dailyHabit(initialShields: 1),
          activeCheckInDates: _consecutiveDays(day1, 7),
          existingShieldUsages: const [],
          todayLocalDate: day9,
        );

        expect(result.snapshot.currentStreak, 7);
        expect(result.snapshot.longestStreak, 7);
        expect(result.snapshot.isCompletedToday, isFalse);
        expect(result.snapshot.shieldsRemaining, 1);
        expect(result.snapshot.streakStatus, StreakStatus.protected);
        expect(result.appliedShieldUsages, [
          ShieldUsageRecord(
            coveredDate: day8,
            reason: ShieldUsageReason.missedDay,
          ),
        ]);
        expect(result.newlyAppliedShieldUsages, result.appliedShieldUsages);
      },
    );

    test('caps earned shields at kMaxShields (3)', () {
      final start = LocalDate(2026, 1, 1);
      // 28 consecutive days -> earns on days 7, 14, 21, 28, but capped at 3.
      final result = StreakEngine.evaluate(
        habit: _dailyHabit(initialShields: 1),
        activeCheckInDates: _consecutiveDays(start, 28),
        existingShieldUsages: const [],
        todayLocalDate: start.addDays(27),
      );

      expect(result.snapshot.currentStreak, 28);
      expect(result.snapshot.longestStreak, 28);
      expect(result.snapshot.shieldsRemaining, 3);
      expect(result.snapshot.streakStatus, StreakStatus.active);
    });

    test('shield consumption preserves consecutiveSinceLastEarn progress', () {
      // Days 1..4 checked in (consecutiveSinceLastEarn = 4),
      // Day 5 missed -> shield consumed (shields 1 -> 0, consecutiveSinceLastEarn still 4),
      // Days 6..8 checked in -> day 8 is 7th checked-in day -> earns +1 shield (0 -> 1).
      final day1 = LocalDate(2026, 6, 1);
      final checkIns = [
        ..._consecutiveDays(day1, 4), // days 1..4
        ..._consecutiveDays(day1.addDays(5), 3), // days 6..8
      ];

      final result = StreakEngine.evaluate(
        habit: _dailyHabit(initialShields: 1),
        activeCheckInDates: checkIns,
        existingShieldUsages: const [],
        todayLocalDate: day1.addDays(7), // day 8
      );

      expect(result.snapshot.currentStreak, 7);
      expect(result.snapshot.longestStreak, 7);
      expect(result.snapshot.shieldsRemaining, 1);
      expect(result.snapshot.streakStatus, StreakStatus.active);
      expect(result.appliedShieldUsages, [
        ShieldUsageRecord(
          coveredDate: day1.addDays(4), // day 5
          reason: ShieldUsageReason.missedDay,
        ),
      ]);
    });

    test('multi-day misses exhaust shields, break streak, and preserve longestStreak', () {
      // Days 1..5 checked in (streak 5, shields 1).
      // Day 6 missed -> shield consumed (shields 0, streak 5).
      // Day 7 missed -> no shield left -> streak resets to 0!
      // Day 8 (today) not checked in -> broken.
      final day1 = LocalDate(2026, 6, 1);
      final result = StreakEngine.evaluate(
        habit: _dailyHabit(initialShields: 1),
        activeCheckInDates: _consecutiveDays(day1, 5),
        existingShieldUsages: const [],
        todayLocalDate: day1.addDays(7), // day 8
      );

      expect(result.snapshot.currentStreak, 0);
      expect(result.snapshot.longestStreak, 5);
      expect(result.snapshot.shieldsRemaining, 0);
      expect(result.snapshot.streakStatus, StreakStatus.broken);
      expect(result.appliedShieldUsages, [
        ShieldUsageRecord(
          coveredDate: day1.addDays(5), // day 6
          reason: ShieldUsageReason.missedDay,
        ),
      ]);
    });

    test('status transitions from protected to atRisk after checking in on next day', () {
      // Day 1 checked in, Day 2 missed (shielded), Day 3 checked in, Day 4 open.
      final day1 = LocalDate(2026, 6, 1);
      final result = StreakEngine.evaluate(
        habit: _dailyHabit(initialShields: 1),
        activeCheckInDates: [day1, day1.addDays(2)],
        existingShieldUsages: const [],
        todayLocalDate: day1.addDays(3), // day 4
      );

      expect(result.snapshot.currentStreak, 2);
      expect(result.snapshot.shieldsRemaining, 0);
      expect(result.snapshot.streakStatus, StreakStatus.atRisk);
    });
  });

  group('StreakEngine — Weekly habits', () {
    test(
      'completing target days in current ISO week sets streak 1 and active',
      () {
        // Spec 001 Acceptance Scenario:
        // targetDaysPerWeek == 4, check-ins Mon, Wed, Fri, Sat -> progress 4, streak 1, active.
        final mon = LocalDate(2026, 6, 1);
        final sat = LocalDate(2026, 6, 6);

        final result = StreakEngine.evaluate(
          habit: _weeklyHabit(targetDaysPerWeek: 4),
          activeCheckInDates: [
            mon,
            mon.addDays(2), // Wed
            mon.addDays(4), // Fri
            sat,
          ],
          existingShieldUsages: const [],
          todayLocalDate: sat,
        );

        expect(result.snapshot.currentStreak, 1);
        expect(result.snapshot.longestStreak, 1);
        expect(result.snapshot.isCompletedToday, isTrue);
        expect(result.snapshot.weeklyProgressCount, 4);
        expect(result.snapshot.weeklyTarget, 4);
        expect(result.snapshot.shieldsRemaining, 1);
        expect(result.snapshot.streakStatus, StreakStatus.active);
        expect(result.snapshot.totalCheckIns, 4);
      },
    );

    test('supports all valid weekly targets 1..6', () {
      final mon = LocalDate(2026, 6, 1);
      final sun = LocalDate(2026, 6, 7);

      for (var target = 1; target <= 6; target++) {
        final met = StreakEngine.evaluate(
          habit: _weeklyHabit(targetDaysPerWeek: target),
          activeCheckInDates: _consecutiveDays(mon, target),
          existingShieldUsages: const [],
          todayLocalDate: sun,
        );
        expect(met.snapshot.currentStreak, 1);
        expect(met.snapshot.weeklyProgressCount, target);
        expect(met.snapshot.streakStatus, StreakStatus.active);

        if (target > 1) {
          final partial = StreakEngine.evaluate(
            habit: _weeklyHabit(targetDaysPerWeek: target),
            activeCheckInDates: _consecutiveDays(mon, target - 1),
            existingShieldUsages: const [],
            todayLocalDate: sun,
          );
          expect(partial.snapshot.currentStreak, 0);
          expect(partial.snapshot.weeklyProgressCount, target - 1);
          expect(partial.snapshot.streakStatus, StreakStatus.atRisk);
        }
      }
    });

    test('handles ISO Mon-Sun week boundaries across Dec 31 / Jan 1 year rollover', () {
      // ISO Week spanning year boundary: Mon 2025-12-29 .. Sun 2026-01-04.
      // Target: 3 days/week. Check in Dec 30 (Tue), Dec 31 (Wed), Jan 2 (Fri).
      // Next week: Mon 2026-01-05 .. Sun 2026-01-11. Check in Jan 5, Jan 7, Jan 9.
      final result = StreakEngine.evaluate(
        habit: _weeklyHabit(targetDaysPerWeek: 3, initialShields: 1),
        activeCheckInDates: [
          LocalDate(2025, 12, 30),
          LocalDate(2025, 12, 31),
          LocalDate(2026, 1, 2),
          LocalDate(2026, 1, 5),
          LocalDate(2026, 1, 7),
          LocalDate(2026, 1, 9),
        ],
        existingShieldUsages: const [],
        todayLocalDate: LocalDate(2026, 1, 10), // Saturday of week 2
      );

      expect(result.snapshot.currentStreak, 2);
      expect(result.snapshot.longestStreak, 2);
      expect(result.snapshot.weeklyProgressCount, 3);
      // 2 consecutive completed target weeks -> earned +1 shield (1 -> 2).
      expect(result.snapshot.shieldsRemaining, 2);
      expect(result.snapshot.streakStatus, StreakStatus.active);
      expect(result.appliedShieldUsages, isEmpty);
    });

    test('preserves streak during mid-week in-progress window without consuming shield', () {
      // Week 1 (Mon 2026-06-01): 3 check-ins (target 3) -> streak 1.
      // Week 2 (Mon 2026-06-08): today is Wed 2026-06-10, 1 check-in so far.
      final w1 = LocalDate(2026, 6, 1);
      final w2 = LocalDate(2026, 6, 8);

      final result = StreakEngine.evaluate(
        habit: _weeklyHabit(targetDaysPerWeek: 3, initialShields: 1),
        activeCheckInDates: [w1, w1.addDays(2), w1.addDays(4), w2],
        existingShieldUsages: const [],
        todayLocalDate: w2.addDays(2), // Wednesday
      );

      expect(result.snapshot.currentStreak, 1);
      expect(result.snapshot.longestStreak, 1);
      expect(result.snapshot.weeklyProgressCount, 1);
      expect(result.snapshot.shieldsRemaining, 1);
      expect(result.snapshot.streakStatus, StreakStatus.atRisk);
      expect(result.appliedShieldUsages, isEmpty);
    });

    test('auto-consumes weekly shield on missed past week with coveredDate == weekMonday '
        'and marks current week protected', () {
      // Week 1 (Mon 2026-06-01): target 2 met -> streak 1.
      // Week 2 (Mon 2026-06-08): only 1 check-in -> missed week -> shield consumed!
      // Week 3 (Mon 2026-06-15): today is Tue 2026-06-16, 0 check-ins yet -> protected.
      final w1 = LocalDate(2026, 6, 1);
      final w2 = LocalDate(2026, 6, 8);
      final w3 = LocalDate(2026, 6, 15);

      final result = StreakEngine.evaluate(
        habit: _weeklyHabit(targetDaysPerWeek: 2, initialShields: 1),
        activeCheckInDates: [
          w1,
          w1.addDays(3),
          w2.addDays(1), // only 1 in week 2
        ],
        existingShieldUsages: const [],
        todayLocalDate: w3.addDays(1),
      );

      expect(result.snapshot.currentStreak, 1);
      expect(result.snapshot.longestStreak, 1);
      expect(result.snapshot.weeklyProgressCount, 0);
      expect(result.snapshot.shieldsRemaining, 0);
      expect(result.snapshot.streakStatus, StreakStatus.protected);
      expect(result.appliedShieldUsages, [
        ShieldUsageRecord(
          coveredDate: w2,
          reason: ShieldUsageReason.missedWeek,
        ),
      ]);
    });

    test('weekly streak breaks when shields are exhausted and current week has 0 check-ins', () {
      final w1 = LocalDate(2026, 6, 1);
      final w2 = LocalDate(2026, 6, 8);
      final w3 = LocalDate(2026, 6, 15);
      final w4 = LocalDate(2026, 6, 22);

      final result = StreakEngine.evaluate(
        habit: _weeklyHabit(targetDaysPerWeek: 2, initialShields: 1),
        activeCheckInDates: [w1, w1.addDays(1)], // only week 1 met
        existingShieldUsages: const [],
        todayLocalDate: w4.addDays(2),
      );

      // Week 2 shielded, week 3 broke streak, week 4 has 0 progress -> broken.
      expect(result.snapshot.currentStreak, 0);
      expect(result.snapshot.longestStreak, 1);
      expect(result.snapshot.weeklyProgressCount, 0);
      expect(result.snapshot.shieldsRemaining, 0);
      expect(result.snapshot.streakStatus, StreakStatus.broken);
      expect(result.appliedShieldUsages, [
        ShieldUsageRecord(
          coveredDate: w2,
          reason: ShieldUsageReason.missedWeek,
        ),
      ]);
      // Confirm w3 did not record a shield since shields == 0.
      expect(
        result.appliedShieldUsages.any((u) => u.coveredDate == w3),
        isFalse,
      );
    });

    test(
      'earns +1 shield every 2 consecutive completed target weeks up to cap 3',
      () {
        final w1 = LocalDate(2026, 1, 5); // Monday
        final checkIns = <LocalDate>[];
        // 6 consecutive weeks, each with 2 check-ins (target 2).
        // Starts at 1 shield -> earns at week 2 (2), week 4 (3), week 6 (capped at 3).
        for (var week = 0; week < 6; week++) {
          final monday = w1.addDays(week * 7);
          checkIns.add(monday);
          checkIns.add(monday.addDays(2));
        }

        final result = StreakEngine.evaluate(
          habit: _weeklyHabit(targetDaysPerWeek: 2, initialShields: 1),
          activeCheckInDates: checkIns,
          existingShieldUsages: const [],
          todayLocalDate: w1.addDays(5 * 7 + 4), // Friday of week 6
        );

        expect(result.snapshot.currentStreak, 6);
        expect(result.snapshot.longestStreak, 6);
        expect(result.snapshot.shieldsRemaining, 3);
        expect(result.snapshot.streakStatus, StreakStatus.active);
      },
    );
  });

  group('StreakEngine — Delta shields, deduplication, future guard & performance', () {
    test(
      'computes newlyAppliedShieldUsages as delta against existingShieldUsages',
      () {
        final day1 = LocalDate(2026, 6, 1);
        final day2 = day1.addDays(1); // missed -> shield 1
        final day3 = day1.addDays(2); // checked in
        final day4 = day1.addDays(3); // missed -> shield 2
        final day5 = day1.addDays(4); // today

        final existing = [
          ShieldUsageRecord(
            coveredDate: day2,
            reason: ShieldUsageReason.missedDay,
          ),
        ];

        final result = StreakEngine.evaluate(
          habit: _dailyHabit(initialShields: 2),
          activeCheckInDates: [day1, day3],
          existingShieldUsages: existing,
          todayLocalDate: day5,
        );

        expect(result.appliedShieldUsages, [
          ShieldUsageRecord(
            coveredDate: day2,
            reason: ShieldUsageReason.missedDay,
          ),
          ShieldUsageRecord(
            coveredDate: day4,
            reason: ShieldUsageReason.missedDay,
          ),
        ]);
        expect(result.newlyAppliedShieldUsages, [
          ShieldUsageRecord(
            coveredDate: day4,
            reason: ShieldUsageReason.missedDay,
          ),
        ]);

        // Passing all applied shields as existing produces empty newlyApplied.
        final rerun = StreakEngine.evaluate(
          habit: _dailyHabit(initialShields: 2),
          activeCheckInDates: [day1, day3],
          existingShieldUsages: result.appliedShieldUsages,
          todayLocalDate: day5,
        );
        expect(rerun.newlyAppliedShieldUsages, isEmpty);
      },
    );

    test(
      'pause ranges freeze daily progression and repeated archive cycles',
      () {
        final start = LocalDate(2026, 6, 1);
        final result = StreakEngine.evaluate(
          habit: _dailyHabit(),
          activeCheckInDates: [
            ..._consecutiveDays(start, 7),
            start.addDays(15),
          ],
          existingShieldUsages: const [],
          pauseRanges: [
            PauseRange(startDate: start.addDays(7), endDate: start.addDays(11)),
            PauseRange(
              startDate: start.addDays(12),
              endDate: start.addDays(14),
            ),
          ],
          todayLocalDate: start.addDays(15),
        );

        expect(result.snapshot.currentStreak, 8);
        expect(result.snapshot.longestStreak, 8);
        expect(result.snapshot.shieldsRemaining, 2);
        expect(result.appliedShieldUsages, isEmpty);
      },
    );

    test(
      'weekly pause prorates partial weeks and exposes fully paused target',
      () {
        final monday = LocalDate(2026, 6, 1);
        final fullyPaused = StreakEngine.evaluate(
          habit: _weeklyHabit(targetDaysPerWeek: 3),
          activeCheckInDates: [monday],
          existingShieldUsages: const [],
          pauseRanges: [
            PauseRange(
              startDate: monday.addDays(7),
              endDate: monday.addDays(13),
            ),
          ],
          todayLocalDate: monday.addDays(8),
        );
        expect(fullyPaused.snapshot.effectiveWeeklyTarget, 0);
        expect(fullyPaused.snapshot.weeklyProgressCount, 0);

        final result = StreakEngine.evaluate(
          habit: _weeklyHabit(targetDaysPerWeek: 3),
          activeCheckInDates: [
            monday,
            monday.addDays(1),
            monday.addDays(2),
            monday.addDays(14),
            monday.addDays(15),
          ],
          existingShieldUsages: const [],
          pauseRanges: [
            PauseRange(
              startDate: monday.addDays(7),
              endDate: monday.addDays(13),
            ),
          ],
          todayLocalDate: monday.addDays(20),
        );

        expect(result.snapshot.currentStreak, 1);
        expect(result.snapshot.longestStreak, 1);
        expect(result.snapshot.weeklyProgressCount, 2);
        expect(result.snapshot.weeklyTarget, 3);
        expect(result.snapshot.effectiveWeeklyTarget, 3);
        expect(result.appliedShieldUsages, isEmpty);
      },
    );

    test(
      'daily paused current week reduces effectiveWeeklyTarget and empty '
      'history still reports paused target',
      () {
        final today = LocalDate(2026, 6, 10); // Wednesday
        final monday = today.isoWeekMonday(); // 2026-06-08
        final pauses = [
          PauseRange(startDate: monday, endDate: monday.addDays(1)),
        ];

        final withHistory = StreakEngine.evaluate(
          habit: _dailyHabit(),
          activeCheckInDates: [today],
          existingShieldUsages: const [],
          pauseRanges: pauses,
          todayLocalDate: today,
        );
        // 7 - 2 paused days in the current ISO week.
        expect(withHistory.snapshot.weeklyTarget, 7);
        expect(withHistory.snapshot.effectiveWeeklyTarget, 5);
        expect(withHistory.snapshot.weeklyProgressCount, 1);
        expect(withHistory.snapshot.streakStatus, StreakStatus.active);

        final emptyHistory = StreakEngine.evaluate(
          habit: _dailyHabit(),
          activeCheckInDates: const [],
          existingShieldUsages: const [],
          pauseRanges: pauses,
          todayLocalDate: today,
        );
        expect(emptyHistory.snapshot.effectiveWeeklyTarget, 5);
        expect(emptyHistory.snapshot.weeklyProgressCount, 0);
        expect(emptyHistory.snapshot.streakStatus, StreakStatus.broken);
      },
    );

    test(
      'daily check-in on a paused date still counts while a missed paused day '
      'never consumes a shield',
      () {
        final start = LocalDate(2026, 6, 1);
        final result = StreakEngine.evaluate(
          habit: _dailyHabit(initialShields: 1),
          activeCheckInDates: [
            start,
            start.addDays(2), // paused date check-in still counts normally
          ],
          existingShieldUsages: const [],
          pauseRanges: [
            PauseRange(startDate: start.addDays(1), endDate: start.addDays(3)),
          ],
          todayLocalDate: start.addDays(3),
        );

        expect(result.snapshot.currentStreak, 2);
        expect(result.snapshot.longestStreak, 2);
        expect(result.snapshot.shieldsRemaining, 1);
        expect(result.appliedShieldUsages, isEmpty);
        expect(result.snapshot.totalCheckIns, 2);
      },
    );

    test(
      'weekly partial-pause current week uses adjusted target for BOTH '
      'progress and status',
      () {
        final monday = LocalDate(2026, 6, 1);
        final today = monday.addDays(3); // Thursday
        final result = StreakEngine.evaluate(
          habit: _weeklyHabit(targetDaysPerWeek: 6),
          activeCheckInDates: [monday.addDays(2), monday.addDays(3)],
          existingShieldUsages: const [],
          pauseRanges: [
            PauseRange(startDate: monday, endDate: monday.addDays(1)),
          ],
          todayLocalDate: today,
        );

        expect(result.snapshot.weeklyTarget, 6);
        expect(result.snapshot.effectiveWeeklyTarget, 5); // min(6, 7 - 2)
        expect(result.snapshot.weeklyProgressCount, 2);
        expect(result.snapshot.streakStatus, StreakStatus.atRisk);
        expect(result.appliedShieldUsages, isEmpty);
      },
    );

    test(
      'weekly fully-paused current week reports actual progress, freezes '
      'streak/shields, and is active',
      () {
        final w1 = LocalDate(2026, 6, 1);
        final w2 = w1.addDays(7);
        final result = StreakEngine.evaluate(
          habit: _weeklyHabit(targetDaysPerWeek: 2, initialShields: 1),
          activeCheckInDates: [
            w1,
            w1.addDays(1), // week 1 completed -> streak 1
            w2.addDays(2), // check-in on a fully paused current week
          ],
          existingShieldUsages: const [],
          pauseRanges: [
            PauseRange(startDate: w2, endDate: w2.addDays(6)),
          ],
          todayLocalDate: w2.addDays(4),
        );

        expect(result.snapshot.effectiveWeeklyTarget, 0);
        expect(result.snapshot.weeklyProgressCount, 1);
        expect(result.snapshot.currentStreak, 1);
        expect(result.snapshot.longestStreak, 1);
        expect(result.snapshot.shieldsRemaining, 1);
        expect(result.snapshot.streakStatus, StreakStatus.active);
        expect(result.appliedShieldUsages, isEmpty);

        // Fully paused current week with zero check-ins still reports active
        // via 0 >= effectiveWeeklyTarget 0 while preserving prior streak.
        final zeroProgress = StreakEngine.evaluate(
          habit: _weeklyHabit(targetDaysPerWeek: 2, initialShields: 1),
          activeCheckInDates: [w1, w1.addDays(1)],
          existingShieldUsages: const [],
          pauseRanges: [
            PauseRange(startDate: w2, endDate: w2.addDays(6)),
          ],
          todayLocalDate: w2.addDays(4),
        );
        expect(zeroProgress.snapshot.effectiveWeeklyTarget, 0);
        expect(zeroProgress.snapshot.weeklyProgressCount, 0);
        expect(zeroProgress.snapshot.currentStreak, 1);
        expect(zeroProgress.snapshot.streakStatus, StreakStatus.active);
      },
    );

    test(
      'weekly fully-paused past week is frozen: no streak increment, no '
      'shield consumption, no reset',
      () {
        final w1 = LocalDate(2026, 6, 1);
        final w2 = w1.addDays(7);
        final w3 = w1.addDays(14);
        final pauses = [
          PauseRange(startDate: w2, endDate: w2.addDays(6)),
        ];

        final withShield = StreakEngine.evaluate(
          habit: _weeklyHabit(targetDaysPerWeek: 2, initialShields: 1),
          activeCheckInDates: [w1, w1.addDays(1)],
          existingShieldUsages: const [],
          pauseRanges: pauses,
          todayLocalDate: w3.addDays(2),
        );
        expect(withShield.snapshot.currentStreak, 1);
        expect(withShield.snapshot.longestStreak, 1);
        expect(withShield.snapshot.shieldsRemaining, 1);
        expect(withShield.snapshot.weeklyProgressCount, 0);
        expect(withShield.snapshot.streakStatus, StreakStatus.atRisk);
        expect(withShield.appliedShieldUsages, isEmpty);

        // With zero shields, a fully paused week must still not break streak.
        final zeroShield = StreakEngine.evaluate(
          habit: _weeklyHabit(targetDaysPerWeek: 2, initialShields: 0),
          activeCheckInDates: [w1, w1.addDays(1)],
          existingShieldUsages: const [],
          pauseRanges: pauses,
          todayLocalDate: w3.addDays(2),
        );
        expect(zeroShield.snapshot.currentStreak, 1);
        expect(zeroShield.snapshot.shieldsRemaining, 0);
        expect(zeroShield.appliedShieldUsages, isEmpty);
      },
    );

    test('deduplicates duplicate check-in dates', () {
      final day1 = LocalDate(2026, 6, 1);
      final day2 = LocalDate(2026, 6, 2);

      final result = StreakEngine.evaluate(
        habit: _dailyHabit(),
        activeCheckInDates: [day1, day1, day2, day2, day2],
        existingShieldUsages: const [],
        todayLocalDate: day2,
      );

      expect(result.snapshot.currentStreak, 2);
      expect(result.snapshot.longestStreak, 2);
      expect(result.snapshot.totalCheckIns, 2);
      expect(result.snapshot.weeklyProgressCount, 2);
    });

    test(
      'ignores future check-in dates (> todayLocalDate) without throwing',
      () {
        final today = LocalDate(2026, 6, 10);
        final yesterday = today.addDays(-1);
        final tomorrow = today.addDays(1);

        final mixed = StreakEngine.evaluate(
          habit: _dailyHabit(),
          activeCheckInDates: [yesterday, today, tomorrow],
          existingShieldUsages: const [],
          todayLocalDate: today,
        );

        expect(mixed.snapshot.currentStreak, 2);
        expect(mixed.snapshot.isCompletedToday, isTrue);
        expect(mixed.snapshot.totalCheckIns, 2);

        // Only future check-ins -> treated as empty history.
        final onlyFuture = StreakEngine.evaluate(
          habit: _dailyHabit(),
          activeCheckInDates: [tomorrow, tomorrow.addDays(1)],
          existingShieldUsages: const [],
          todayLocalDate: today,
        );

        expect(onlyFuture.snapshot.currentStreak, 0);
        expect(onlyFuture.snapshot.isCompletedToday, isFalse);
        expect(onlyFuture.snapshot.totalCheckIns, 0);
        expect(onlyFuture.snapshot.streakStatus, StreakStatus.broken);
      },
    );

    test(
      'evaluates 400 days of daily history well under performance budget',
      () {
        final start = LocalDate(2025, 1, 1);
        final today = start.addDays(399);
        // Skip every 15th day so shields are earned and consumed repeatedly.
        final checkIns = <LocalDate>[
          for (var i = 0; i < 400; i++)
            if (i % 15 != 14) start.addDays(i),
        ];

        // Warm up JIT once before measuring.
        StreakEngine.evaluate(
          habit: _dailyHabit(initialShields: 1),
          activeCheckInDates: checkIns,
          existingShieldUsages: const [],
          todayLocalDate: today,
        );

        const iterations = 10;
        final stopwatch = Stopwatch()..start();
        late StreakEvaluationResult result;
        for (var i = 0; i < iterations; i += 1) {
          result = StreakEngine.evaluate(
            habit: _dailyHabit(initialShields: 1),
            activeCheckInDates: checkIns,
            existingShieldUsages: const [],
            todayLocalDate: today,
          );
        }
        stopwatch.stop();
        final averageMicroseconds = stopwatch.elapsedMicroseconds / iterations;

        stdout.writeln(
          'StreakEngine 400-day daily average evaluation: '
          '${averageMicroseconds.toStringAsFixed(1)} µs '
          '(${(averageMicroseconds / 1000).toStringAsFixed(3)} ms)',
        );

        expect(result.snapshot.totalCheckIns, checkIns.length);
        expect(result.snapshot.currentStreak, greaterThan(300));
        expect(averageMicroseconds, lessThan(5000));
      },
    );
  });
}
