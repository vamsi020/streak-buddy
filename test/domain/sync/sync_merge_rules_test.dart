import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';

Map<String, Object?> _asMap(Object? value) => Map<String, Object?>.from(
  value! as Map,
);

List<Map<String, Object?>> _asMapList(Object? value) => (value! as List)
    .map(_asMap)
    .toList();

void main() {
  final fixtureFile = File('test/fixtures/sync_merge_vectors.json');
  final fixture = jsonDecode(fixtureFile.readAsStringSync())
      as Map<String, Object?>;

  group('Shared fixture schema', () {
    test('sync_merge_vectors.json contains all required sections', () {
      expect(fixture['schema_version'], 1);
      for (final section in <String>[
        'habit',
        'habit_pause_period',
        'pause_normalization',
        'check_in',
        'shield_usage',
        'badge_unlock',
        'profile',
      ]) {
        expect(
          fixture[section],
          isA<List<Object?>>().having((l) => l.isNotEmpty, 'non-empty', true),
          reason: 'Expected non-empty "$section" section in fixture',
        );
      }
    });
  });

  group('SyncMergeRules shared vectors', () {
    test('habit vectors', () {
      for (final v in _asMapList(fixture['habit'])) {
        final name = v['name']! as String;
        final local = HabitWirePayload.fromJson(_asMap(v['local']));
        final incoming = HabitWirePayload.fromJson(_asMap(v['incoming']));
        final op = SyncOperation.parse(v['operation']! as String);
        final eventCreatedAt = DateTime.parse(v['event_created_at']! as String);
        final expected = HabitWirePayload.fromJson(_asMap(v['expected']));

        final result = SyncMergeRules.mergeHabit(
          local: local,
          incoming: incoming,
          operation: op,
          eventCreatedAt: eventCreatedAt,
        );
        expect(result.canonical, expected, reason: 'vector: $name');
        expect(result.compensatingIntents, isEmpty, reason: 'vector: $name');

        if (v['check_permuted'] == true) {
          final permuted = SyncMergeRules.mergeHabit(
            local: incoming,
            incoming: local,
            operation: op,
            eventCreatedAt: eventCreatedAt,
          );
          expect(
            permuted.canonical,
            expected,
            reason: 'permuted vector: $name',
          );
        }
      }
    });

    test('habit_pause_period vectors', () {
      for (final v in _asMapList(fixture['habit_pause_period'])) {
        final name = v['name']! as String;
        final local = HabitPausePeriodWirePayload.fromJson(_asMap(v['local']));
        final incoming = HabitPausePeriodWirePayload.fromJson(
          _asMap(v['incoming']),
        );

        final expectedError = v['expected_error'] as String?;
        if (expectedError != null) {
          expect(
            () => SyncMergeRules.mergePausePeriod(
              local: local,
              incoming: incoming,
            ),
            throwsA(
              isA<SyncException>().having(
                (e) => e.code,
                'code',
                expectedError,
              ),
            ),
            reason: 'vector: $name',
          );
          continue;
        }

        final expected = HabitPausePeriodWirePayload.fromJson(
          _asMap(v['expected']),
        );
        final result = SyncMergeRules.mergePausePeriod(
          local: local,
          incoming: incoming,
        );
        expect(result.canonical, expected, reason: 'vector: $name');
        expect(result.compensatingIntents, isEmpty, reason: 'vector: $name');

        if (v['check_permuted'] == true) {
          final permuted = SyncMergeRules.mergePausePeriod(
            local: incoming,
            incoming: local,
          );
          expect(
            permuted.canonical,
            expected,
            reason: 'permuted vector: $name',
          );
        }
      }
    });

    test('pause_normalization vectors', () {
      for (final v in _asMapList(fixture['pause_normalization'])) {
        final name = v['name']! as String;
        final habit = HabitWirePayload.fromJson(_asMap(v['habit']));
        final pauses = _asMapList(v['pauses'])
            .map(HabitPausePeriodWirePayload.fromJson)
            .toList();
        final expectedPauses = _asMapList(v['expected_pauses'])
            .map(HabitPausePeriodWirePayload.fromJson)
            .toList();
        final expectedCompIds = (v['expected_compensating_ids']! as List)
            .cast<String>();

        final result = SyncMergeRules.normalizeOpenPausesForHabit(
          habit,
          pauses,
        );
        expect(result.pauses, expectedPauses, reason: 'vector: $name');
        expect(
          result.compensatingIntents.map((i) => i.entityId).toList(),
          expectedCompIds,
          reason: 'vector: $name',
        );
        for (final intent in result.compensatingIntents) {
          expect(intent.entityType, SyncEntityType.habitPausePeriod);
          expect(intent.operation, SyncOperation.upsert);
        }
      }
    });

    test('check_in vectors', () {
      for (final v in _asMapList(fixture['check_in'])) {
        final name = v['name']! as String;
        final local = CheckInWirePayload.fromJson(_asMap(v['local']));
        final incoming = CheckInWirePayload.fromJson(_asMap(v['incoming']));
        final op = SyncOperation.parse(v['operation']! as String);
        final eventCreatedAt = DateTime.parse(v['event_created_at']! as String);
        final expected = CheckInWirePayload.fromJson(_asMap(v['expected']));

        final result = SyncMergeRules.mergeCheckIn(
          local: local,
          incoming: incoming,
          operation: op,
          eventCreatedAt: eventCreatedAt,
        );
        expect(result.canonical, expected, reason: 'vector: $name');

        if (v['check_permuted'] == true) {
          final permuted = SyncMergeRules.mergeCheckIn(
            local: incoming,
            incoming: local,
            operation: op,
            eventCreatedAt: eventCreatedAt,
          );
          expect(
            permuted.canonical,
            expected,
            reason: 'permuted vector: $name',
          );
        }
      }
    });

    test('shield_usage vectors', () {
      for (final v in _asMapList(fixture['shield_usage'])) {
        final name = v['name']! as String;
        final local = ShieldUsageWirePayload.fromJson(_asMap(v['local']));
        final incoming = ShieldUsageWirePayload.fromJson(_asMap(v['incoming']));
        final op = SyncOperation.parse(v['operation']! as String);
        final eventCreatedAt = DateTime.parse(v['event_created_at']! as String);
        final expected = ShieldUsageWirePayload.fromJson(_asMap(v['expected']));

        final result = SyncMergeRules.mergeShieldUsage(
          local: local,
          incoming: incoming,
          operation: op,
          eventCreatedAt: eventCreatedAt,
        );
        expect(result.canonical, expected, reason: 'vector: $name');

        if (v['check_permuted'] == true) {
          final permuted = SyncMergeRules.mergeShieldUsage(
            local: incoming,
            incoming: local,
            operation: op,
            eventCreatedAt: eventCreatedAt,
          );
          expect(
            permuted.canonical,
            expected,
            reason: 'permuted vector: $name',
          );
        }
      }
    });

    test('badge_unlock vectors', () {
      for (final v in _asMapList(fixture['badge_unlock'])) {
        final name = v['name']! as String;
        final local = BadgeUnlockWirePayload.fromJson(_asMap(v['local']));
        final incoming = BadgeUnlockWirePayload.fromJson(_asMap(v['incoming']));
        final expected = BadgeUnlockWirePayload.fromJson(_asMap(v['expected']));

        final result = SyncMergeRules.mergeBadgeUnlock(
          local: local,
          incoming: incoming,
        );
        expect(result.canonical, expected, reason: 'vector: $name');

        if (v['check_permuted'] == true) {
          final permuted = SyncMergeRules.mergeBadgeUnlock(
            local: incoming,
            incoming: local,
          );
          expect(
            permuted.canonical,
            expected,
            reason: 'permuted vector: $name',
          );
        }
      }
    });

    test('profile vectors', () {
      for (final v in _asMapList(fixture['profile'])) {
        final name = v['name']! as String;
        final local = ProfileWirePayload.fromJson(_asMap(v['local']));
        final incoming = ProfileWirePayload.fromJson(_asMap(v['incoming']));
        final expected = ProfileWirePayload.fromJson(_asMap(v['expected']));

        final result = SyncMergeRules.applyProfileTier(
          local: local,
          incoming: incoming,
        );
        expect(result.canonical, expected, reason: 'vector: $name');

        if (v['check_permuted'] == true) {
          final permuted = SyncMergeRules.applyProfileTier(
            local: incoming,
            incoming: local,
          );
          expect(
            permuted.canonical,
            expected,
            reason: 'permuted vector: $name',
          );
        }
      }
    });
  });

  group('Edge cases and error rejections', () {
    final t0 = DateTime.utc(2026, 12, 1, 8);
    final t1 = DateTime.utc(2026, 12, 2, 8);
    final t2 = DateTime.utc(2026, 12, 3, 8);
    final d1 = LocalDate(2026, 12, 1);
    final d2 = LocalDate(2026, 12, 2);

    HabitWirePayload makeHabit({
      String id = 'h1',
      String title = 'Read',
      DateTime? updatedAt,
      DateTime? archivedAt,
      DateTime? deletedAt,
    }) => HabitWirePayload(
      id: id,
      title: title,
      iconKey: 'book',
      colorKey: 'cobalt',
      frequencyType: 'daily',
      targetDaysPerWeek: 7,
      restDaysPerWeek: 0,
      initialShields: 1,
      shieldsRemaining: 1,
      createdAt: t0,
      updatedAt: updatedAt ?? t1,
      archivedAt: archivedAt,
      deletedAt: deletedAt,
    );

    test('mergeHabit makes habit_kind immutable after insert', () {
      HabitWirePayload habit({
        String id = 'h-kind',
        String title = 'Reflect',
        required DateTime updatedAt,
        HabitKind habitKind = HabitKind.standard,
        DateTime? deletedAt,
      }) => HabitWirePayload(
        id: id,
        title: title,
        iconKey: 'journal',
        colorKey: 'violet',
        habitKind: habitKind,
        frequencyType: 'daily',
        targetDaysPerWeek: 7,
        restDaysPerWeek: 0,
        initialShields: 1,
        shieldsRemaining: 1,
        createdAt: t0,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      );

      // New row (local == null) adopts the incoming kind.
      final insertedReflection = SyncMergeRules.mergeHabit(
        local: null,
        incoming: habit(updatedAt: t1, habitKind: HabitKind.reflection),
        operation: SyncOperation.upsert,
        eventCreatedAt: t1,
      );
      expect(insertedReflection.canonical.habitKind, HabitKind.reflection);
      expect(insertedReflection.didChangeLocal, isTrue);

      // New row with omitted wire field decodes to standard.
      final insertedStandard = SyncMergeRules.mergeHabit(
        local: null,
        incoming: HabitWirePayload.fromJson(
          habit(updatedAt: t1).toJson()..remove('habit_kind'),
        ),
        operation: SyncOperation.upsert,
        eventCreatedAt: t1,
      );
      expect(insertedStandard.canonical.habitKind, HabitKind.standard);

      // Existing reflection row ignores a newer standard/omitted update.
      final reflectionLocal = habit(
        updatedAt: t1,
        habitKind: HabitKind.reflection,
      );
      final standardIncoming = habit(
        updatedAt: t2,
        title: 'Updated title',
        habitKind: HabitKind.standard,
      );
      final preserved = SyncMergeRules.mergeHabit(
        local: reflectionLocal,
        incoming: standardIncoming,
        operation: SyncOperation.upsert,
        eventCreatedAt: t2,
      );
      expect(preserved.canonical.title, 'Updated title');
      expect(preserved.canonical.habitKind, HabitKind.reflection);
      expect(preserved.didChangeLocal, isTrue);

      // Tie with only a kind difference keeps the exact existing row.
      final tieLocal = habit(updatedAt: t2, habitKind: HabitKind.reflection);
      final kindOnlyIncoming = habit(
        updatedAt: t2,
        habitKind: HabitKind.standard,
      );
      final kindOnly = SyncMergeRules.mergeHabit(
        local: tieLocal,
        incoming: kindOnlyIncoming,
        operation: SyncOperation.upsert,
        eventCreatedAt: t2,
      );
      expect(kindOnly.canonical, tieLocal);
      expect(kindOnly.didChangeLocal, isFalse);

      // Existing reflection row kept even when a tombstone wins.
      final tombstoned = SyncMergeRules.mergeHabit(
        local: reflectionLocal,
        incoming: habit(updatedAt: t2, habitKind: HabitKind.standard),
        operation: SyncOperation.delete,
        eventCreatedAt: t2,
      );
      expect(tombstoned.canonical.deletedAt, t2);
      expect(tombstoned.canonical.habitKind, HabitKind.reflection);
    });

    test('mergeHabit handles null local, explicit delete, and id mismatch', () {
      final h = makeHabit();
      final inserted = SyncMergeRules.mergeHabit(
        local: null,
        incoming: h,
        operation: SyncOperation.upsert,
        eventCreatedAt: t1,
      );
      expect(inserted.didChangeLocal, isTrue);
      expect(inserted.canonical, h);

      final deleted = SyncMergeRules.mergeHabit(
        local: h,
        incoming: makeHabit(updatedAt: t2),
        operation: SyncOperation.delete,
        eventCreatedAt: t2,
      );
      expect(deleted.canonical.deletedAt, t2);
      expect(deleted.didChangeLocal, isTrue);

      final bothDeleted = SyncMergeRules.mergeHabit(
        local: makeHabit(updatedAt: t1, deletedAt: t1),
        incoming: makeHabit(updatedAt: t2, deletedAt: t2),
        operation: SyncOperation.upsert,
        eventCreatedAt: t2,
      );
      expect(bothDeleted.canonical.deletedAt, t1);

      final noChange = SyncMergeRules.mergeHabit(
        local: makeHabit(updatedAt: t2),
        incoming: makeHabit(updatedAt: t1, title: 'Older'),
        operation: SyncOperation.upsert,
        eventCreatedAt: t1,
      );
      expect(noChange.didChangeLocal, isFalse);
      expect(noChange.canonical.title, 'Read');

      expect(
        () => SyncMergeRules.mergeHabit(
          local: makeHabit(id: 'h1'),
          incoming: makeHabit(id: 'h2'),
          operation: SyncOperation.upsert,
          eventCreatedAt: t1,
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );
    });

    test('mergePausePeriod validates immutables, end_date, and normalizes', () {
      final base = HabitPausePeriodWirePayload(
        id: 'p1',
        habitId: 'h1',
        startDate: d1,
        startedAt: t0,
        createdAt: t0,
      );

      // Mismatched id
      expect(
        () => SyncMergeRules.mergePausePeriod(
          local: base,
          incoming: HabitPausePeriodWirePayload(
            id: 'p2',
            habitId: 'h1',
            startDate: d1,
            startedAt: t0,
            createdAt: t0,
          ),
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );

      // Mismatched started_at
      expect(
        () => SyncMergeRules.mergePausePeriod(
          local: base,
          incoming: HabitPausePeriodWirePayload(
            id: 'p1',
            habitId: 'h1',
            startDate: d1,
            startedAt: t1,
            createdAt: t0,
          ),
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );

      // Mismatched created_at
      expect(
        () => SyncMergeRules.mergePausePeriod(
          local: base,
          incoming: HabitPausePeriodWirePayload(
            id: 'p1',
            habitId: 'h1',
            startDate: d1,
            startedAt: t0,
            createdAt: t1,
          ),
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );

      // Invalid end_date < start_date
      expect(
        () => SyncMergeRules.mergePausePeriod(
          local: null,
          incoming: HabitPausePeriodWirePayload(
            id: 'p1',
            habitId: 'h1',
            startDate: d2,
            endDate: d1,
            startedAt: t0,
            endedAt: t1,
            createdAt: t0,
          ),
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );

      // Stale open pause normalized when mergedHabit is active
      final normalized = SyncMergeRules.mergePausePeriod(
        local: null,
        incoming: base,
        mergedHabit: makeHabit(id: 'h1', updatedAt: t2, archivedAt: null),
      );
      expect(normalized.canonical.endDate, d1);
      expect(normalized.canonical.endedAt, t2);
      expect(normalized.compensatingIntents, hasLength(1));
      expect(
        normalized.compensatingIntents.first.operation,
        SyncOperation.upsert,
      );
      expect(
        normalized.compensatingIntents.first.entityId,
        'p1',
      );

      // Other habit's open pause and deleted open pause untouched by helper
      final otherHabitPause = HabitPausePeriodWirePayload(
        id: 'p-other',
        habitId: 'h2',
        startDate: d1,
        startedAt: t0,
        createdAt: t0,
      );
      final deletedPause = HabitPausePeriodWirePayload(
        id: 'p-del',
        habitId: 'h1',
        startDate: d1,
        startedAt: t0,
        createdAt: t0,
        deletedAt: t1,
      );
      final normList = SyncMergeRules.normalizeOpenPausesForHabit(
        makeHabit(id: 'h1', updatedAt: t2, archivedAt: null),
        <HabitPausePeriodWirePayload>[otherHabitPause, deletedPause],
      );
      expect(normList.pauses, <HabitPausePeriodWirePayload>[
        otherHabitPause,
        deletedPause,
      ]);
      expect(normList.compensatingIntents, isEmpty);
    });

    test('mergeCheckIn handles null local, delete op, ties, and mismatch', () {
      final ci1 = CheckInWirePayload(
        id: 'c2',
        habitId: 'h1',
        localDate: d1,
        note: 'Local',
        createdAt: t0,
        updatedAt: t1,
      );
      final ci2 = CheckInWirePayload(
        id: 'c1',
        habitId: 'h1',
        localDate: d1,
        note: 'Incoming',
        createdAt: t0,
        updatedAt: t1,
      );

      // Both active tie keeps local note, id = min
      final activeTie = SyncMergeRules.mergeCheckIn(
        local: ci1,
        incoming: ci2,
        operation: SyncOperation.upsert,
        eventCreatedAt: t1,
      );
      expect(activeTie.canonical.id, 'c1');
      expect(activeTie.canonical.note, 'Local');
      expect(activeTie.canonical.deletedAt, isNull);

      // Explicit delete sets deleted_at and updated_at to eventCreatedAt
      final del = SyncMergeRules.mergeCheckIn(
        local: ci1,
        incoming: ci2,
        operation: SyncOperation.delete,
        eventCreatedAt: t2,
      );
      expect(del.canonical.deletedAt, t2);
      expect(del.canonical.updatedAt, t2);
      expect(del.canonical.id, 'c1');

      // Mismatched sync identity
      expect(
        () => SyncMergeRules.mergeCheckIn(
          local: ci1,
          incoming: CheckInWirePayload(
            id: 'c3',
            habitId: 'h1',
            localDate: d2,
            createdAt: t0,
            updatedAt: t1,
          ),
          operation: SyncOperation.upsert,
          eventCreatedAt: t1,
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );
    });

    test('mergeShieldUsage handles null local, delete op, and mismatch', () {
      final s1 = ShieldUsageWirePayload(
        id: 's2',
        habitId: 'h1',
        coveredDate: d1,
        reason: 'missed_day',
        createdAt: t0,
      );
      final s2 = ShieldUsageWirePayload(
        id: 's1',
        habitId: 'h1',
        coveredDate: d1,
        reason: 'missed_week',
        createdAt: t0,
      );

      final inserted = SyncMergeRules.mergeShieldUsage(
        local: null,
        incoming: s1,
        operation: SyncOperation.upsert,
        eventCreatedAt: t0,
      );
      expect(inserted.didChangeLocal, isTrue);

      final tieActive = SyncMergeRules.mergeShieldUsage(
        local: s1,
        incoming: s2,
        operation: SyncOperation.upsert,
        eventCreatedAt: t0,
      );
      expect(tieActive.canonical.id, 's1');
      expect(tieActive.canonical.reason, 'missed_day');

      final del = SyncMergeRules.mergeShieldUsage(
        local: s1,
        incoming: s2,
        operation: SyncOperation.delete,
        eventCreatedAt: t2,
      );
      expect(del.canonical.id, 's1');
      expect(del.canonical.deletedAt, t2);

      expect(
        () => SyncMergeRules.mergeShieldUsage(
          local: s1,
          incoming: ShieldUsageWirePayload(
            id: 's3',
            habitId: 'h1',
            coveredDate: d2,
            reason: 'missed_day',
            createdAt: t0,
          ),
          operation: SyncOperation.upsert,
          eventCreatedAt: t0,
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );
    });

    test('mergeBadgeUnlock handles null local, both-null tie, and mismatch', () {
      final b1 = BadgeUnlockWirePayload(
        badgeId: 'streak_7',
        habitId: null,
        unlockedAt: t1,
      );
      final inserted = SyncMergeRules.mergeBadgeUnlock(
        local: null,
        incoming: b1,
      );
      expect(inserted.didChangeLocal, isTrue);

      final bothNull = SyncMergeRules.mergeBadgeUnlock(
        local: b1,
        incoming: b1,
      );
      expect(bothNull.didChangeLocal, isFalse);
      expect(bothNull.canonical.habitId, isNull);

      expect(
        () => SyncMergeRules.mergeBadgeUnlock(
          local: b1,
          incoming: BadgeUnlockWirePayload(
            badgeId: 'streak_30',
            habitId: 'h1',
            unlockedAt: t0,
          ),
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );
    });

    test('applyProfileTier handles null local and non-UTC instant comparison', () {
      final local = ProfileWirePayload(
        visibilityTier: VisibilityTier.anonymous,
        updatedAt: DateTime.utc(2026, 12, 1, 10),
      );
      final inserted = SyncMergeRules.applyProfileTier(
        local: null,
        incoming: local,
      );
      expect(inserted.didChangeLocal, isTrue);

      // Same instant in local timezone offset (+02:00) == UTC 10:00 -> tie
      final localOffsetSameInstant = DateTime.parse('2026-12-01T12:00:00+02:00');
      final tieResult = SyncMergeRules.applyProfileTier(
        local: local,
        incoming: ProfileWirePayload(
          visibilityTier: VisibilityTier.public,
          updatedAt: localOffsetSameInstant,
        ),
      );
      expect(tieResult.canonical.visibilityTier, VisibilityTier.anonymous);
      expect(tieResult.canonical.updatedAt.isUtc, isTrue);
      expect(tieResult.didChangeLocal, isFalse);
    });
  });
}
