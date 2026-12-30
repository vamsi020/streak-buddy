import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';

LocalDate _d(String iso) => LocalDate.parse(iso);

HabitWirePayload _habitJson({
  required String id,
  String? habitKindJson,
  Object? explicitKind,
  String title = 'Habit',
  DateTime? updatedAt,
  DateTime? createdAt,
}) {
  final base = <String, Object?>{
    'id': id,
    'title': title,
    'description': null,
    'icon_key': 'run',
    'color_key': 'ember',
    'frequency_type': 'daily',
    'target_days_per_week': 7,
    'rest_days_per_week': 0,
    'initial_shields': 1,
    'shields_remaining': 1,
    'created_at':
        (createdAt ?? DateTime.utc(2026, 12, 1)).toIso8601String(),
    'updated_at':
        (updatedAt ?? DateTime.utc(2026, 12, 2)).toIso8601String(),
    'archived_at': null,
    'deleted_at': null,
  };
  if (explicitKind != null) {
    base['habit_kind'] = explicitKind;
  } else if (habitKindJson != null) {
    base['habit_kind'] = habitKindJson;
  }
  return HabitWirePayload.fromJson(base);
}

void main() {
  group('ReflectionStreakEngine — weekly Monday–Sunday cadence (Spec 006 / ADR 014)', () {
    test('matches every deterministic vector in reflection_streak_vectors.json',
        () {
      final raw = File('test/fixtures/reflection_streak_vectors.json')
          .readAsStringSync();
      final fixture = jsonDecode(raw) as Map<String, Object?>;
      final cases = fixture['cases'] as List<Object?>;
      expect(cases, isNotEmpty);

      for (final entry in cases) {
        final testCase = entry as Map<String, Object?>;
        final name = testCase['name'] as String;
        final today = _d(testCase['today_local_date'] as String);
        final dates = [
          for (final date in testCase['activity_dates'] as List<Object?>)
            _d(date as String),
        ];
        final expected = testCase['expected'] as Map<String, Object?>;
        final snapshot = ReflectionStreakEngine.evaluate(
          activityDates: dates,
          todayLocalDate: today,
        );

        expect(snapshot.currentStreakWeeks, expected['current_streak_weeks'],
            reason: '$name current_streak_weeks');
        expect(snapshot.longestStreakWeeks, expected['longest_streak_weeks'],
            reason: '$name longest_streak_weeks');
        expect(snapshot.hasActivityThisWeek,
            expected['has_activity_this_week'],
            reason: '$name has_activity_this_week');
        expect(snapshot.hasActivityToday, expected['has_activity_today'],
            reason: '$name has_activity_today');
        expect(snapshot.currentWeekKey, _d(expected['current_week_key'] as String),
            reason: '$name current_week_key');
        expect(
          snapshot.activeWeekKeys
              .map((date) => date.toIsoString())
              .toList(growable: false),
          expected['active_week_keys'],
          reason: '$name active_week_keys',
        );
      }
    });

    test('one activity in each of three consecutive weeks yields a 3-week streak',
        () {
      // Wed 2026-12-16 (week Dec 14), Wed Dec 23 (week Dec 21), Wed Dec 30
      // (current week Dec 28).
      final snapshot = ReflectionStreakEngine.evaluate(
        activityDates: [_d('2026-12-16'), _d('2026-12-23'), _d('2026-12-30')],
        todayLocalDate: _d('2026-12-30'),
      );
      expect(snapshot.currentStreakWeeks, 3);
      expect(snapshot.longestStreakWeeks, 3);
      expect(snapshot.hasActivityThisWeek, isTrue);
      expect(snapshot.currentWeekKey, _d('2026-12-28'));
    });

    test('current week with no activity yet does not reset the streak', () {
      // Last activity was Sunday 2026-12-27; today is Monday 2026-12-28.
      final monday = ReflectionStreakEngine.evaluate(
        activityDates: [
          _d('2026-12-14'),
          _d('2026-12-21'),
          _d('2026-12-27'),
        ],
        todayLocalDate: _d('2026-12-28'),
      );
      expect(monday.currentStreakWeeks, 2);
      expect(monday.hasActivityThisWeek, isFalse);

      // Mid-week Wednesday in the still-open current week.
      final wednesday = ReflectionStreakEngine.evaluate(
        activityDates: [
          _d('2026-12-14'),
          _d('2026-12-21'),
          _d('2026-12-27'),
        ],
        todayLocalDate: _d('2026-12-30'),
      );
      expect(wednesday.currentStreakWeeks, 2);
      expect(wednesday.hasActivityThisWeek, isFalse);
    });

    test('missing a full Monday–Sunday week resets only the current streak', () {
      // Active weeks: Dec 1, Dec 8, Dec 15, then skip Dec 22, active Dec 29.
      final snapshot = ReflectionStreakEngine.evaluate(
        activityDates: [
          _d('2026-12-01'),
          _d('2026-12-08'),
          _d('2026-12-15'),
          _d('2026-12-29'),
        ],
        todayLocalDate: _d('2026-12-30'),
      );
      expect(snapshot.currentStreakWeeks, 1);
      expect(snapshot.longestStreakWeeks, 3);
      expect(snapshot.hasActivityThisWeek, isTrue);

      // While the week immediately after the last active week is only open,
      // the streak holds; once a second full week is also missed it is 0.
      final openNextWeek = ReflectionStreakEngine.evaluate(
        activityDates: [
          _d('2026-12-01'),
          _d('2026-12-08'),
          _d('2026-12-15'),
          _d('2026-12-29'),
        ],
        todayLocalDate: _d('2027-01-06'),
      );
      expect(openNextWeek.currentStreakWeeks, 1);

      final afterGapWeek = ReflectionStreakEngine.evaluate(
        activityDates: [
          _d('2026-12-01'),
          _d('2026-12-08'),
          _d('2026-12-15'),
          _d('2026-12-29'),
        ],
        todayLocalDate: _d('2027-01-13'),
      );
      expect(afterGapWeek.currentStreakWeeks, 0);
      expect(afterGapWeek.longestStreakWeeks, 3);
    });

    test('no shields: a missed past week is never protected', () {
      final snapshot = ReflectionStreakEngine.evaluate(
        activityDates: [_d('2026-12-01'), _d('2026-12-22')],
        todayLocalDate: _d('2026-12-30'),
      );
      // Dec 8 and Dec 15 were missed despite a real current streak; no shield
      // bridges the gap and the prior streak is not extended.
      expect(snapshot.currentStreakWeeks, 1);
      expect(snapshot.longestStreakWeeks, 1);
    });

    test('date-log helper rejects UTC timestamps and keeps local date only',
        () {
      expect(reflectionActivityDateFor(DateTime(2026, 12, 30, 23, 59)),
          _d('2026-12-30'));
      expect(
        () => reflectionActivityDateFor(DateTime.utc(2026, 12, 30)),
        throwsArgumentError,
      );
    });
  });

  group('HabitKind wire contract and immutable merge rules', () {
    test('habit_kind defaults to standard when absent or null', () {
      final absent = _habitJson(id: 'h-absent');
      expect(absent.habitKind, HabitKind.standard);

      final base = <String, Object?>{
        'id': 'h-null',
        'title': 'Null kind',
        'description': null,
        'icon_key': 'run',
        'color_key': 'ember',
        'habit_kind': null,
        'frequency_type': 'daily',
        'target_days_per_week': 7,
        'rest_days_per_week': 0,
        'initial_shields': 1,
        'shields_remaining': 1,
        'created_at': '2026-12-01T00:00:00.000Z',
        'updated_at': '2026-12-02T00:00:00.000Z',
        'archived_at': null,
        'deleted_at': null,
      };
      expect(HabitWirePayload.fromJson(base).habitKind, HabitKind.standard);
    });

    test('reflection kind round-trips and is emitted in wire JSON', () {
      final reflection = _habitJson(
        id: 'h-reflection',
        habitKindJson: 'reflection',
      );
      expect(reflection.habitKind, HabitKind.reflection);
      expect(reflection.toJson()['habit_kind'], 'reflection');

      final standard = _habitJson(id: 'h-standard', habitKindJson: 'standard');
      expect(standard.toJson()['habit_kind'], 'standard');
    });

    test('unknown or non-string habit_kind wire values are rejected', () {
      for (final invalid in <Object?>[123, 'Reflection', 'other', true]) {
        expect(
          () => _habitJson(id: 'h-bad', explicitKind: invalid),
          throwsA(
            isA<SyncException>().having(
              (e) => e.code,
              'code',
              SyncErrorCode.invalidPayload,
            ),
          ),
          reason: 'habit_kind=$invalid',
        );
      }
    });

    test('mergeHabit: new rows adopt incoming kind or default standard', () {
      final eventAt = DateTime.utc(2026, 12, 3);
      final fromDefault = _habitJson(id: 'h-new-default');
      final mergedDefault = SyncMergeRules.mergeHabit(
        local: null,
        incoming: fromDefault,
        operation: SyncOperation.upsert,
        eventCreatedAt: eventAt,
      );
      expect(mergedDefault.canonical.habitKind, HabitKind.standard);
      expect(mergedDefault.didChangeLocal, isTrue);

      final incomingReflection = _habitJson(
        id: 'h-new-reflect',
        habitKindJson: 'reflection',
      );
      final mergedReflection = SyncMergeRules.mergeHabit(
        local: null,
        incoming: incomingReflection,
        operation: SyncOperation.upsert,
        eventCreatedAt: eventAt,
      );
      expect(mergedReflection.canonical.habitKind, HabitKind.reflection);
    });

    test('mergeHabit: existing reflection kind survives omitted and resetting updates',
        () {
      final local = _habitJson(
        id: 'h-reflect',
        habitKindJson: 'reflection',
        title: 'Original',
        updatedAt: DateTime.utc(2026, 12, 1),
      );
      final newerOmitted = _habitJson(
        id: 'h-reflect',
        title: 'Older client update',
        updatedAt: DateTime.utc(2026, 12, 2),
      );
      final mergedOmitted = SyncMergeRules.mergeHabit(
        local: local,
        incoming: newerOmitted,
        operation: SyncOperation.upsert,
        eventCreatedAt: DateTime.utc(2026, 12, 2),
      );
      expect(mergedOmitted.canonical.title, 'Older client update');
      expect(mergedOmitted.canonical.habitKind, HabitKind.reflection);

      final newerExplicitStandard = _habitJson(
        id: 'h-reflect',
        habitKindJson: 'standard',
        title: 'Reset attempt',
        updatedAt: DateTime.utc(2026, 12, 3),
      );
      final mergedReset = SyncMergeRules.mergeHabit(
        local: local,
        incoming: newerExplicitStandard,
        operation: SyncOperation.upsert,
        eventCreatedAt: DateTime.utc(2026, 12, 3),
      );
      expect(mergedReset.canonical.title, 'Reset attempt');
      expect(mergedReset.canonical.habitKind, HabitKind.reflection);

      // A delete must not clear the immutable kind either.
      final deleteAttempt = _habitJson(
        id: 'h-reflect',
        habitKindJson: 'standard',
        updatedAt: DateTime.utc(2026, 12, 4),
      );
      final mergedDelete = SyncMergeRules.mergeHabit(
        local: local,
        incoming: deleteAttempt,
        operation: SyncOperation.delete,
        eventCreatedAt: DateTime.utc(2026, 12, 4),
      );
      expect(mergedDelete.canonical.deletedAt, isNotNull);
      expect(mergedDelete.canonical.habitKind, HabitKind.reflection);
    });

    test('mergeHabit: existing standard kind cannot become reflection on update',
        () {
      final local = _habitJson(
        id: 'h-std',
        habitKindJson: 'standard',
        title: 'Standard',
        updatedAt: DateTime.utc(2026, 12, 1),
      );
      final incoming = _habitJson(
        id: 'h-std',
        habitKindJson: 'reflection',
        title: 'Changed',
        updatedAt: DateTime.utc(2026, 12, 2),
      );
      final merged = SyncMergeRules.mergeHabit(
        local: local,
        incoming: incoming,
        operation: SyncOperation.upsert,
        eventCreatedAt: DateTime.utc(2026, 12, 2),
      );
      expect(merged.canonical.title, 'Changed');
      expect(merged.canonical.habitKind, HabitKind.standard);
    });
  });

  group('Weekly Reset question selector (first unread active question)', () {
    PulseQuestion question({
      required String id,
      required int sortOrder,
      bool active = true,
    }) {
      return PulseQuestion(
        id: id,
        prompt: 'Prompt $id',
        family: PulseQuestionFamily.selfReflection,
        defaultTopicId: 'topic-a',
        active: active,
        sortOrder: sortOrder,
        version: 1,
        syncedAt: DateTime.utc(2026, 12, 30),
      );
    }

    test('selects first active by sort_order ASC then id ASC', () {
      final questions = [
        question(id: 'q-z', sortOrder: 2),
        question(id: 'q-b', sortOrder: 1),
        question(id: 'q-a', sortOrder: 1),
        question(id: 'q-inactive', sortOrder: 0, active: false),
      ];
      final selected = firstUnreadQuestion(
        questions: questions,
        answeredQuestionIds: const <String>{},
      );
      expect(selected?.id, 'q-a');

      final withoutA = firstUnreadQuestion(
        questions: questions,
        answeredQuestionIds: const <String>{'q-a'},
      );
      expect(withoutA?.id, 'q-b');

      final withoutBoth = firstUnreadQuestion(
        questions: questions,
        answeredQuestionIds: const <String>{'q-a', 'q-b'},
      );
      expect(withoutBoth?.id, 'q-z');
    });

    test('returns null when all active questions are answered or pool empty',
        () {
      final questions = [question(id: 'q-a', sortOrder: 1)];
      expect(
        firstUnreadQuestion(
          questions: questions,
          answeredQuestionIds: const <String>{'q-a'},
        ),
        isNull,
      );
      expect(
        firstUnreadQuestion(
          questions: const <PulseQuestion>[],
          answeredQuestionIds: const <String>{},
        ),
        isNull,
      );
      expect(
        firstUnreadQuestion(
          questions: [
            question(id: 'q-inactive', sortOrder: 1, active: false),
          ],
          answeredQuestionIds: const <String>{},
        ),
        isNull,
      );
    });
  });

  group('pulse_activity_sync wire payload contract', () {
    test('request accepts 1,000 dates and rejects 1,001', () {
      final thousand = [
        for (var i = 0; i < 1000; i++) LocalDate(2020, 1, 1).addDays(i),
      ];
      final request = PulseActivitySyncRequest(dates: thousand);
      expect(request.toDateStrings(), hasLength(1000));
      expect(request.toJson().keys, ['dates']);
      expect(
        (request.toJson()['dates'] as List).first,
        '2020-01-01',
      );

      expect(
        () => PulseActivitySyncRequest(
          dates: [...thousand, LocalDate(2020, 1, 1).addDays(1000)],
        ),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.invalidPayload,
          ),
        ),
      );
    });

    test('request and response are strict date-only JSON with no extra fields',
        () {
      final response = PulseActivitySyncResponse.fromJson(<String, Object?>{
        'dates': ['2026-12-30', '2026-12-01', '2026-12-30'],
      });
      expect(
        response.dates.map((d) => d.toIsoString()).toList(),
        ['2026-12-01', '2026-12-30'],
      );
      expect(response.toJson(), <String, Object?>{
        'dates': ['2026-12-01', '2026-12-30'],
      });

      for (final bad in <Object?>[
        null,
        'not-a-list',
        <Object?>[123],
        <Object?>['2026-02-30'],
        <Object?>['2026-12-1'],
      ]) {
        expect(
          () => PulseActivitySyncResponse.fromJson(<String, Object?>{
            'dates': bad,
          }),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
          reason: 'dates=$bad',
        );
      }
    });
  });
}
