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

    test('totalActiveWeeks counts distinct weeks across multiple dates', () {
      final today = LocalDate(2026, 12, 30);
      final snapshot = ReflectionStreakEngine.evaluate(
        activityDates: [
          LocalDate(2026, 12, 21),
          LocalDate(2026, 12, 28),
          LocalDate(2026, 12, 29),
          LocalDate(2026, 12, 30),
        ],
        todayLocalDate: today,
      );
      expect(snapshot.totalActiveWeeks, 2);
      expect(snapshot.currentStreakWeeks, 2);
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

    test('reflectionActivityDateFor strips time from local DateTime and rejects UTC', () {
      final local = DateTime(2026, 12, 30, 23, 59, 59);
      expect(local.isUtc, isFalse);
      expect(reflectionActivityDateFor(local), LocalDate(2026, 12, 30));

      expect(
        () => reflectionActivityDateFor(DateTime.utc(2026, 12, 30, 23, 59, 59)),
        throwsArgumentError,
      );
    });

    test(
      'pulse_reflection_streak.dart stays free of habit/UI dependencies',
      () {
        final file = File('lib/domain/pulse/pulse_reflection_streak.dart');
        expect(file.existsSync(), isTrue);
        final source = file.readAsStringSync();

        final directivePattern = RegExp(
          r'''^\s*(import|export|part(?:\s+of)?)\s+['"]([^'"]+)['"]''',
          multiLine: true,
        );
        final directives = directivePattern
            .allMatches(source)
            .map((match) => match.group(2)!)
            .toList(growable: false);
        expect(directives, isNotEmpty);

        const forbiddenFragments = <String>[
          'streak_engine',
          'habit_models',
          'features/',
          'package:flutter',
          'package:material_ui',
          'package:drift',
          'package:supabase',
          'dart:io',
          'dart:ffi',
          'dart:ui',
        ];
        for (final uri in directives) {
          for (final forbidden in forbiddenFragments) {
            expect(
              uri.contains(forbidden),
              isFalse,
              reason: 'pulse_reflection_streak.dart must not import "$uri"',
            );
          }
          expect(
            uri.startsWith('dart:') || uri.startsWith('package:'),
            isFalse,
            reason: 'pulse_reflection_streak.dart must stay pure relative Dart',
          );
        }
      },
    );

    test(
      'no cross-impact between StreakEngine habit streaks and reflection weeks',
      () {
        final today = LocalDate(2026, 12, 30);
        final habit = HabitConfig(
          id: 'h-daily',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
        );
        final reflectionKindHabit = HabitConfig(
          id: 'h-daily',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
          habitKind: HabitKind.reflection,
        );
        final habitDates = [for (var i = 0; i < 14; i++) today.addDays(-i)];

        final standardEvaluation = StreakEngine.evaluate(
          habit: habit,
          activeCheckInDates: habitDates,
          existingShieldUsages: const [],
          todayLocalDate: today,
        );
        // `habitKind` never changes StreakEngine streak/shield semantics.
        final reflectionKindEvaluation = StreakEngine.evaluate(
          habit: reflectionKindHabit,
          activeCheckInDates: habitDates,
          existingShieldUsages: const [],
          todayLocalDate: today,
        );
        expect(reflectionKindEvaluation.snapshot, standardEvaluation.snapshot);
        expect(standardEvaluation.snapshot.currentStreak, 14);
        expect(standardEvaluation.snapshot.shieldsRemaining, 3);
        expect(standardEvaluation.snapshot.streakStatus, StreakStatus.active);

        // A missed reflection week resets only the reflection streak.
        final missedReflectionSnapshot = ReflectionStreakEngine.evaluate(
          activityDates: [
            LocalDate(2026, 12, 1),
            LocalDate(2026, 12, 8),
            LocalDate(2026, 12, 15),
          ],
          todayLocalDate: today,
        );
        expect(missedReflectionSnapshot.currentStreakWeeks, 0);
        expect(missedReflectionSnapshot.longestStreakWeeks, 3);
        expect(standardEvaluation.snapshot.currentStreak, 14);
        expect(standardEvaluation.snapshot.shieldsRemaining, 3);

        // A missed habit day consumes a shield/breaks the habit run while the
        // reflection snapshot remains derived only from its activity dates.
        final missedHabitDates = [
          for (var i = 0; i < 14; i++)
            if (i != 1) today.addDays(-i),
        ];
        final missedHabitEvaluation = StreakEngine.evaluate(
          habit: habit,
          activeCheckInDates: missedHabitDates,
          existingShieldUsages: const [],
          todayLocalDate: today,
        );
        expect(missedHabitEvaluation.appliedShieldUsages, isNotEmpty);
        expect(
          missedHabitEvaluation.snapshot.shieldsRemaining,
          lessThan(standardEvaluation.snapshot.shieldsRemaining),
        );

        final reflectionSnapshot = ReflectionStreakEngine.evaluate(
          activityDates: [
            LocalDate(2026, 12, 16),
            LocalDate(2026, 12, 23),
            LocalDate(2026, 12, 30),
          ],
          todayLocalDate: today,
        );
        expect(reflectionSnapshot.currentStreakWeeks, 3);
        expect(reflectionSnapshot.hasActivityThisWeek, isTrue);
      },
    );
  });
}
