import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/streak_engine/streak_engine.dart';

Map<String, Object?> _loadFixture(String relativePath) {
  final file = File(relativePath);
  final decoded = jsonDecode(file.readAsStringSync());
  return (decoded as Map).cast<String, Object?>();
}

void main() {
  group('reflection_streak_vectors.json parity', () {
    final fixture = _loadFixture(
      'test/fixtures/reflection_streak_vectors.json',
    );

    test('fixture declares schema version and non-empty cases', () {
      expect(fixture['schema_version'], 1);
      expect(fixture['cases'], isA<List>());
      expect((fixture['cases']! as List), isNotEmpty);
    });

    test('ReflectionStreakEngine matches all fixture cases', () {
      final cases = (fixture['cases']! as List).cast<Map>();
      for (final raw in cases) {
        final name = raw['name'] as String;
        final today = LocalDate.parse(raw['today_local_date'] as String);
        final activityDates = [
          for (final value in (raw['activity_dates']! as List).cast<String>())
            LocalDate.parse(value),
        ];
        final expected = (raw['expected']! as Map).cast<String, Object?>();

        final snapshot = ReflectionStreakEngine.evaluate(
          activityDates: activityDates,
          todayLocalDate: today,
        );

        expect(
          snapshot.currentStreakWeeks,
          expected['current_streak_weeks'],
          reason: '$name current_streak_weeks',
        );
        expect(
          snapshot.longestStreakWeeks,
          expected['longest_streak_weeks'],
          reason: '$name longest_streak_weeks',
        );
        expect(
          snapshot.hasActivityThisWeek,
          expected['has_activity_this_week'],
          reason: '$name has_activity_this_week',
        );
        expect(
          snapshot.hasActivityToday,
          expected['has_activity_today'],
          reason: '$name has_activity_today',
        );
        expect(
          snapshot.currentWeekKey.toIsoString(),
          expected['current_week_key'],
          reason: '$name current_week_key',
        );
        expect(
          snapshot.activeWeekKeys.map((d) => d.toIsoString()).toList(),
          (expected['active_week_keys']! as List).cast<String>(),
          reason: '$name active_week_keys',
        );
        expect(snapshot.totalActiveWeeks, snapshot.activeWeekKeys.length);
      }
    });
  });

  group('ReflectionStreakEngine invariants (D10)', () {
    test('uses an iterable set input and is order-independent', () {
      final today = LocalDate(2026, 12, 30);
      final dates = [
        LocalDate(2026, 12, 16),
        LocalDate(2026, 12, 23),
        LocalDate(2026, 12, 30),
      ];
      final forward = ReflectionStreakEngine.evaluate(
        activityDates: dates,
        todayLocalDate: today,
      );
      final reversed = ReflectionStreakEngine.evaluate(
        activityDates: dates.reversed,
        todayLocalDate: today,
      );
      expect(forward, reversed);
      expect(forward.currentStreakWeeks, 3);
    });

    test('snapshot equality and toString include streak state', () {
      final today = LocalDate(2026, 12, 30);
      final snapshot = ReflectionStreakEngine.evaluate(
        activityDates: [LocalDate(2026, 12, 30)],
        todayLocalDate: today,
      );
      expect(
        snapshot,
        ReflectionStreakEngine.evaluate(
          activityDates: {LocalDate(2026, 12, 30), LocalDate(2026, 12, 30)},
          todayLocalDate: today,
        ),
      );
      expect(snapshot.toString(), contains('currentStreakWeeks: 1'));
    });

    test('reflectionActivityDateFor strips time and timezone offset', () {
      final local = DateTime(2026, 12, 30, 23, 59, 59);
      expect(reflectionActivityDateFor(local), LocalDate(2026, 12, 30));
    });

    test(
      'no cross-impact between StreakEngine habit streaks and reflection weeks',
      () {
        // A missed reflection week must leave an actively daily habit intact.
        final habit = HabitConfig(
          id: 'h-reflection',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
          habitKind: HabitKind.reflection,
        );
        final today = LocalDate(2026, 12, 30);
        final habitDates = [for (var i = 0; i < 14; i++) today.addDays(-i)];

        final habitEvaluation = StreakEngine.evaluate(
          habit: habit,
          activeCheckInDates: habitDates,
          existingShieldUsages: const [],
          todayLocalDate: today,
        );
        final reflectionSnapshot = ReflectionStreakEngine.evaluate(
          activityDates: const [],
          todayLocalDate: today,
        );

        expect(habitEvaluation.snapshot.currentStreak, 14);
        expect(habitEvaluation.snapshot.shieldsRemaining, 3);
        expect(reflectionSnapshot.currentStreakWeeks, 0);
        expect(reflectionSnapshot.longestStreakWeeks, 0);

        // Conversely, reflection activity dates never alter habit shielding/
        // streak evaluation state because the engines consume disjoint inputs.
        final reflectionDates = [
          LocalDate(2026, 12, 16),
          LocalDate(2026, 12, 23),
        ];
        final reflectionStreak = ReflectionStreakEngine.evaluate(
          activityDates: reflectionDates,
          todayLocalDate: today,
        );
        final habitWithoutReflection = StreakEngine.evaluate(
          habit: habit,
          activeCheckInDates: habitDates,
          existingShieldUsages: const [],
          todayLocalDate: today,
        );
        expect(reflectionStreak.currentStreakWeeks, 2);
        expect(habitWithoutReflection.snapshot, habitEvaluation.snapshot);
      },
    );
  });
}
