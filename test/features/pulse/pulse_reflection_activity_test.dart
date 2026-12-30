import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/features/badges/data/badge_repository.dart';
import 'package:streak_buddy/features/check_ins/application/check_in_controller.dart';
import 'package:streak_buddy/features/check_ins/data/check_in_repository.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_encryption_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/data/pulse_writing_repository.dart';

void main() {
  late AppDatabase db;
  late InMemoryPulseKeyStore keyStore;
  late PulseEncryptionService encryption;
  late FakeLocalDateClock clock;
  late HabitRepository habitRepository;
  late PulseWritingRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    keyStore = InMemoryPulseKeyStore();
    encryption = PulseEncryptionService();
    // Wednesday 2026-12-30 (ISO week Monday = 2026-12-28).
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
    );
    habitRepository = HabitRepository(database: db, clock: clock);
    repo = PulseWritingRepository(
      database: db,
      keyStore: keyStore,
      encryptionService: encryption,
      clock: clock,
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<Habit> createHabit({
    required String title,
    HabitKind kind = HabitKind.standard,
  }) {
    return habitRepository.createHabit(
      CreateHabitInput(
        title: title,
        iconKey: 'journal',
        colorKey: 'violet',
        habitKind: kind,
        frequencyType: FrequencyType.daily,
        targetDaysPerWeek: 7,
      ),
    );
  }

  Future<List<String>> activityDateStrings() async {
    final rows = await (db.select(
      db.reflectionActivityDays,
    )..orderBy([(t) => OrderingTerm.asc(t.activityDate)])).get();
    return rows.map((row) => row.activityDate).toList();
  }

  Future<List<CheckInRow>> activeCheckInsFor(String habitId) {
    return (db.select(db.checkIns)
          ..where((c) => c.habitId.equals(habitId) & c.deletedAt.isNull())
          ..orderBy([(c) => OrderingTerm.asc(c.localDate)]))
        .get();
  }

  group('reflection activity recording', () {
    test(
      'create and extend record today local date once; later-date extend adds '
      'a second row and advances the weekly streak',
      () async {
        final created = await repo.createWriting(
          authorId: 'anon-1',
          bodyText: 'Reflection one',
        );

        var rows = await db.select(db.reflectionActivityDays).get();
        expect(rows, hasLength(1));
        expect(rows.single.activityDate, '2026-12-30');
        expect(rows.single.syncedAt, isNull);

        // Extending the same local day is idempotent.
        await repo.extendWriting(
          writingId: created.metadata.id,
          bodyText: 'Reflection one extended',
        );
        expect(await activityDateStrings(), ['2026-12-30']);

        // Extending on a later local date adds exactly one new date row.
        clock.setToday(
          LocalDate(2027, 1, 6),
          nowUtc: DateTime.utc(2027, 1, 6, 9, 0),
        );
        await repo.extendWriting(
          writingId: created.metadata.id,
          bodyText: 'Reflection one extended next week',
        );
        expect(await activityDateStrings(), ['2026-12-30', '2027-01-06']);

        rows = await db.select(db.reflectionActivityDays).get();
        expect(rows.every((row) => row.syncedAt == null), isTrue);

        final streak = ReflectionStreakEngine.evaluate(
          activityDates: await repo.getReflectionActivityDates(),
          todayLocalDate: clock.todayLocalDate(),
        );
        expect(streak.currentStreakWeeks, 2);
      },
    );

    test(
      'validation, quota, locked key, and not-found failures leave no activity '
      'date behind',
      () async {
        await expectLater(
          () => repo.createWriting(authorId: 'anon-1', bodyText: '   '),
          throwsA(isA<PulseException>()),
        );
        expect(await db.select(db.reflectionActivityDays).get(), isEmpty);

        final w1 = await repo.createWriting(
          authorId: 'anon-1',
          bodyText: 'One',
        );
        await repo.createWriting(authorId: 'anon-1', bodyText: 'Two');
        await repo.createWriting(authorId: 'anon-1', bodyText: 'Three');
        expect(await activityDateStrings(), ['2026-12-30']);

        // Quota failure on a later local day within the same week must not
        // record that day's activity date.
        clock.setToday(
          LocalDate(2026, 12, 31),
          nowUtc: DateTime.utc(2026, 12, 31, 10, 0),
        );
        await expectLater(
          () => repo.createWriting(authorId: 'anon-1', bodyText: 'Four'),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.weeklyQuotaExceeded,
            ),
          ),
        );
        expect(await activityDateStrings(), ['2026-12-30']);

        // Locked / missing DEK on extend fails before the transaction.
        await keyStore.deleteDek();
        await expectLater(
          () => repo.extendWriting(
            writingId: w1.metadata.id,
            bodyText: 'Locked extension',
          ),
          throwsA(isA<PulseCryptoException>()),
        );
        expect(await activityDateStrings(), ['2026-12-30']);

        // Validation and missing-writing failures likewise record nothing.
        await expectLater(
          () => repo.extendWriting(writingId: w1.metadata.id, bodyText: '  '),
          throwsA(isA<PulseException>()),
        );
        clock.setToday(
          LocalDate(2027, 1, 6),
          nowUtc: DateTime.utc(2027, 1, 6, 10, 0),
        );
        await expectLater(
          () => repo.extendWriting(
            writingId: 'missing-writing-id',
            bodyText: 'No such writing',
          ),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.writingNotFound,
            ),
          ),
        );
        expect(await activityDateStrings(), ['2026-12-30']);
      },
    );

    test(
      'delete keeps the activity date and check-in; drafts record nothing',
      () async {
        const secret = 'SECRET_REFLECTION_BODY_NEVER_STORED_IN_ACTIVITY';
        final habit = await createHabit(
          title: 'Reflect',
          kind: HabitKind.reflection,
        );

        final created = await repo.createWriting(
          authorId: 'anon-1',
          questionId: 'q-sr-01',
          bodyText: secret,
        );

        final checkInsBefore = await activeCheckInsFor(habit.id);
        expect(checkInsBefore, hasLength(1));

        // Drafts are local-only and never record activity or check-ins.
        clock.setToday(
          LocalDate(2026, 12, 31),
          nowUtc: DateTime.utc(2026, 12, 31, 10, 0),
        );
        await repo.saveDraft(
          draftKey: 'draft-q-sr-01',
          bodyText: 'Unfinished draft',
        );
        expect(await activityDateStrings(), ['2026-12-30']);
        final checkInsAfterDraft = await activeCheckInsFor(habit.id);
        expect(checkInsAfterDraft, hasLength(1));
        expect(checkInsAfterDraft.single.localDate, '2026-12-30');

        clock.setToday(
          LocalDate(2026, 12, 30),
          nowUtc: DateTime.utc(2026, 12, 30, 11, 0),
        );
        await repo.deleteWriting(writingId: created.metadata.id);

        expect(await activityDateStrings(), ['2026-12-30']);
        final checkInsAfterDelete = await activeCheckInsFor(habit.id);
        expect(checkInsAfterDelete, hasLength(1));
        expect(checkInsAfterDelete.single.localDate, '2026-12-30');

        // Activity table has no plaintext, writing ID, or question/topic.
        final activityRows = await db.select(db.reflectionActivityDays).get();
        for (final row in activityRows) {
          final serialized = jsonEncode(row.toJson());
          expect(serialized, isNot(contains(secret)));
          expect(serialized, isNot(contains(created.metadata.id)));
          expect(serialized, isNot(contains('q-sr-01')));
        }
      },
    );

    test(
      'outbox insert failure rolls back the writing and activity date in the '
      'same transaction',
      () async {
        await db.customStatement(
          'CREATE TRIGGER e2e_fail_sync_outbox_insert '
          'BEFORE INSERT ON sync_outbox '
          "BEGIN SELECT RAISE(ABORT, 'sync_outbox insert blocked'); END;",
        );
        try {
          await expectLater(
            () => repo.createWriting(
              authorId: 'anon-1',
              bodyText: 'Rolled back with failed outbox insert',
            ),
            throwsA(anything),
          );
          expect(await db.select(db.pulseWritings).get(), isEmpty);
          expect(await db.select(db.reflectionActivityDays).get(), isEmpty);
          expect(await db.select(db.syncOutbox).get(), isEmpty);
        } finally {
          await db.customStatement('DROP TRIGGER e2e_fail_sync_outbox_insert');
        }
      },
    );

    test(
      'outbox insert failure on extend rolls back the writing update and new '
      'activity date',
      () async {
        final created = await repo.createWriting(
          authorId: 'anon-1',
          bodyText: 'Day one body',
        );
        expect(await activityDateStrings(), ['2026-12-30']);

        clock.setToday(
          LocalDate(2026, 12, 31),
          nowUtc: DateTime.utc(2026, 12, 31, 10, 0),
        );
        await db.customStatement(
          'CREATE TRIGGER e2e_fail_sync_outbox_insert_extend '
          'BEFORE INSERT ON sync_outbox '
          "BEGIN SELECT RAISE(ABORT, 'sync_outbox insert blocked'); END;",
        );
        try {
          await expectLater(
            () => repo.extendWriting(
              writingId: created.metadata.id,
              bodyText: 'Day two extension',
            ),
            throwsA(anything),
          );
          expect(await activityDateStrings(), ['2026-12-30']);
          final row = await db.select(db.pulseWritings).getSingle();
          expect(
            DateTime.parse(row.updatedAt).toUtc(),
            DateTime.utc(2026, 12, 30, 10, 0),
          );
          final decrypted = await repo.getDecryptedWriting(created.metadata.id);
          expect(decrypted?.plaintext, 'Day one body');
          expect(await db.select(db.syncOutbox).get(), hasLength(1));
        } finally {
          await db.customStatement(
            'DROP TRIGGER e2e_fail_sync_outbox_insert_extend',
          );
        }
      },
    );

    test('deleteWriting on a fresh clock date records no new activity date or '
        'check-in', () async {
      final habit = await createHabit(
        title: 'Reflect',
        kind: HabitKind.reflection,
      );
      final created = await repo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Created on day one',
      );
      expect(await activityDateStrings(), ['2026-12-30']);
      expect(await activeCheckInsFor(habit.id), hasLength(1));

      clock.setToday(
        LocalDate(2026, 12, 31),
        nowUtc: DateTime.utc(2026, 12, 31, 10, 0),
      );
      await repo.deleteWriting(writingId: created.metadata.id);

      expect(await activityDateStrings(), ['2026-12-30']);
      final activeCheckIns = await activeCheckInsFor(habit.id);
      expect(activeCheckIns, hasLength(1));
      expect(activeCheckIns.single.localDate, '2026-12-30');
      final allCheckIns = await db.select(db.checkIns).get();
      expect(allCheckIns.every((row) => row.localDate == '2026-12-30'), isTrue);
    });

    test('later-day extension with an active reflection habit records the new '
        'date and new-day check-in', () async {
      final habit = await createHabit(
        title: 'Reflect',
        kind: HabitKind.reflection,
      );
      final created = await repo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Day one reflection',
      );
      expect(await activityDateStrings(), ['2026-12-30']);
      expect(
        (await activeCheckInsFor(habit.id)).map((c) => c.localDate).toList(),
        ['2026-12-30'],
      );

      clock.setToday(
        LocalDate(2026, 12, 31),
        nowUtc: DateTime.utc(2026, 12, 31, 10, 0),
      );
      await repo.extendWriting(
        writingId: created.metadata.id,
        bodyText: 'Day two reflection extension',
      );

      expect(await activityDateStrings(), ['2026-12-30', '2026-12-31']);
      final checkIns = await activeCheckInsFor(habit.id);
      expect(checkIns.map((c) => c.localDate).toList(), [
        '2026-12-30',
        '2026-12-31',
      ]);
    });

    test('no plaintext leaks into reflection activity, habits, check-ins, or '
        'outbox', () async {
      const secret = 'REFLECTION_PRIVATE_PLAINTEXT_9182';
      await createHabit(title: 'Reflect', kind: HabitKind.reflection);
      final created = await repo.createWriting(
        authorId: 'anon-1',
        questionId: 'q-sr-02',
        bodyText: secret,
      );

      final activityRows = await db.select(db.reflectionActivityDays).get();
      final habitRows = await db.select(db.habits).get();
      final checkInRows = await db.select(db.checkIns).get();
      final outboxRows = await db.select(db.syncOutbox).get();

      expect(activityRows, isNotEmpty);
      expect(checkInRows, isNotEmpty);
      expect(outboxRows, isNotEmpty);
      for (final row in activityRows) {
        expect(jsonEncode(row.toJson()), isNot(contains(secret)));
      }
      for (final row in habitRows) {
        expect(jsonEncode(row.toJson()), isNot(contains(secret)));
      }
      for (final row in checkInRows) {
        expect(jsonEncode(row.toJson()), isNot(contains(secret)));
      }
      for (final row in outboxRows) {
        expect(row.payloadJson, isNot(contains(secret)));
        expect(
          row.entityType == PulseOutboxEntityType.writingUpsert ||
              row.entityType == 'habit' ||
              row.entityType == 'check_in' ||
              row.entityType == 'shield_usage' ||
              row.entityType == 'badge_unlock',
          isTrue,
        );
      }
      expect(
        outboxRows.any((row) => row.entityId == created.metadata.id),
        isTrue,
      );
    });
  });

  group('reflection habit check-in hook', () {
    test(
      'active reflection habits (including duplicates) are checked in on '
      'create/extend; standard, archived, and deleted habits are skipped',
      () async {
        final firstReflection = await createHabit(
          title: 'Reflect A',
          kind: HabitKind.reflection,
        );
        final secondReflection = await createHabit(
          title: 'Reflect B',
          kind: HabitKind.reflection,
        );
        final standard = await createHabit(title: 'Run');
        final archived = await createHabit(
          title: 'Archived Reflect',
          kind: HabitKind.reflection,
        );
        await habitRepository.archiveHabit(archived.id);
        final deleted = await createHabit(
          title: 'Deleted Reflect',
          kind: HabitKind.reflection,
        );
        await habitRepository.softDeleteHabit(deleted.id);

        final created = await repo.createWriting(
          authorId: 'anon-1',
          bodyText: 'First reflection',
        );

        expect(await activeCheckInsFor(firstReflection.id), hasLength(1));
        expect(await activeCheckInsFor(secondReflection.id), hasLength(1));
        expect(await activeCheckInsFor(standard.id), isEmpty);
        expect(await activeCheckInsFor(archived.id), isEmpty);
        expect(await activeCheckInsFor(deleted.id), isEmpty);

        // Repeat extend on the same day is idempotent.
        await repo.extendWriting(
          writingId: created.metadata.id,
          bodyText: 'First reflection extended',
        );
        expect(await activeCheckInsFor(firstReflection.id), hasLength(1));
        expect(await activeCheckInsFor(secondReflection.id), hasLength(1));
        expect(await db.select(db.checkIns).get(), hasLength(2));
      },
    );

    test('no reflection habits still records the activity date', () async {
      await createHabit(title: 'Run');

      await repo.createWriting(authorId: 'anon-1', bodyText: 'Solo reflection');

      expect(await activityDateStrings(), ['2026-12-30']);
      expect(await db.select(db.checkIns).get(), isEmpty);
    });

    test(
      'a failing check-in never fails or rolls back the writing/activity date '
      'and does not block other active reflection habits',
      () async {
        final failingHabit = await createHabit(
          title: 'Reflect Failing',
          kind: HabitKind.reflection,
        );
        final succeedingHabit = await createHabit(
          title: 'Reflect Succeeding',
          kind: HabitKind.reflection,
        );
        final realController = CheckInController(
          database: db,
          clock: clock,
          checkInRepository: CheckInRepository(database: db, clock: clock),
          badgeRepository: BadgeRepository(database: db, clock: clock),
          habitRepository: habitRepository,
        );
        final attempted = <String>[];
        final failingRepo = PulseWritingRepository(
          database: db,
          keyStore: keyStore,
          encryptionService: encryption,
          clock: clock,
          checkInReflectionHabit: (habitId) async {
            attempted.add(habitId);
            if (habitId == failingHabit.id) {
              throw StateError('Simulated check-in failure');
            }
            await realController.checkInToday(habitId: habitId);
          },
        );

        final created = await failingRepo.createWriting(
          authorId: 'anon-1',
          bodyText: 'Still saves despite check-in failure',
        );

        expect(created.plaintext, 'Still saves despite check-in failure');
        expect(
          await failingRepo.getDecryptedWriting(created.metadata.id),
          isNotNull,
        );
        expect(await activityDateStrings(), ['2026-12-30']);
        expect(attempted, containsAll([failingHabit.id, succeedingHabit.id]));
        expect(await activeCheckInsFor(failingHabit.id), isEmpty);
        expect(await activeCheckInsFor(succeedingHabit.id), hasLength(1));
      },
    );

    test(
      'undo works as before and a later writing save resurrects today check-in '
      'without duplicating rows or removing the activity date',
      () async {
        final reflection = await createHabit(
          title: 'Reflect',
          kind: HabitKind.reflection,
        );
        final controller = CheckInController(
          database: db,
          clock: clock,
          checkInRepository: CheckInRepository(database: db, clock: clock),
          badgeRepository: BadgeRepository(database: db, clock: clock),
          habitRepository: habitRepository,
        );
        final created = await repo.createWriting(
          authorId: 'anon-1',
          bodyText: 'Initial reflection',
        );
        final initialCheckIns = await activeCheckInsFor(reflection.id);
        expect(initialCheckIns, hasLength(1));
        final rowId = initialCheckIns.single.id;

        await controller.undoCheckInToday(habitId: reflection.id);
        expect(await activeCheckInsFor(reflection.id), isEmpty);
        final undone = await (db.select(
          db.checkIns,
        )..where((c) => c.id.equals(rowId))).getSingle();
        expect(undone.deletedAt, isNotNull);
        expect(await activityDateStrings(), ['2026-12-30']);

        await repo.extendWriting(
          writingId: created.metadata.id,
          bodyText: 'Extended reflection after undo',
        );
        final resurrected = await activeCheckInsFor(reflection.id);
        expect(resurrected, hasLength(1));
        expect(resurrected.single.id, rowId);
        expect(resurrected.single.deletedAt, isNull);
        expect(await db.select(db.checkIns).get(), hasLength(1));
        expect(await activityDateStrings(), ['2026-12-30']);
      },
    );
  });
}
