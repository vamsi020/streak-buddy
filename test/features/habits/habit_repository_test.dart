import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/habit_validation.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';

void main() {
  late AppDatabase db;
  late FakeLocalDateClock clock;
  late HabitRepository repository;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 3, 10),
      nowUtc: DateTime.utc(2026, 3, 10, 8, 0, 0),
    );
    repository = HabitRepository(database: db, clock: clock);
  });

  tearDown(() async {
    await db.close();
  });

  group('HabitRepository CRUD & validation', () {
    test('createHabit persists daily habit, derives restDaysPerWeek=0, and writes sync_outbox', () async {
      final created = await repository.createHabit(
        const CreateHabitInput(
          title: '  Morning Run  ',
          description: '  5k around the park  ',
          iconKey: 'run',
          colorKey: 'ember',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
        ),
      );

      expect(created.id, isNotEmpty);
      expect(created.title, 'Morning Run');
      expect(created.description, '5k around the park');
      expect(created.frequencyType, FrequencyType.daily);
      expect(created.targetDaysPerWeek, 7);
      expect(created.restDaysPerWeek, 0);
      expect(created.initialShields, 1);
      expect(created.shieldsRemaining, 1);
      expect(created.isActive, isTrue);

      final active = await repository.watchActiveHabits().first;
      expect(active, [created]);

      final outboxRows = await db.select(db.syncOutbox).get();
      expect(outboxRows, hasLength(1));
      final outbox = outboxRows.single;
      expect(outbox.entityType, 'habit');
      expect(outbox.entityId, created.id);
      expect(outbox.operation, 'upsert');
      expect(outbox.attempts, 0);

      final payload = jsonDecode(outbox.payloadJson) as Map<String, Object?>;
      expect(payload['id'], created.id);
      expect(payload['title'], 'Morning Run');
      expect(payload['description'], '5k around the park');
      expect(payload['frequency_type'], 'daily');
      expect(payload['target_days_per_week'], 7);
      expect(payload['rest_days_per_week'], 0);
      expect(payload['initial_shields'], 1);
      expect(payload['shields_remaining'], 1);
      expect(payload['archived_at'], isNull);
      expect(payload['deleted_at'], isNull);
    });

    test('createHabit derives restDaysPerWeek for weekly habits and normalizes blank description', () async {
      final created = await repository.createHabit(
        const CreateHabitInput(
          title: 'Strength Training',
          description: '   ',
          iconKey: 'gym',
          colorKey: 'ocean',
          frequencyType: FrequencyType.weekly,
          targetDaysPerWeek: 4,
        ),
      );

      expect(created.description, isNull);
      expect(created.frequencyType, FrequencyType.weekly);
      expect(created.targetDaysPerWeek, 4);
      expect(created.restDaysPerWeek, 3);
    });

    test('createHabit rejects invalid inputs with DomainValidationException and writes zero rows', () async {
      final invalidInputs = <(CreateHabitInput, String, String)>[
        (
          const CreateHabitInput(
            title: '   ',
            iconKey: 'flame',
            colorKey: 'ember',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
          'title',
          'title_empty',
        ),
        (
          CreateHabitInput(
            title: 'a' * 61,
            iconKey: 'flame',
            colorKey: 'ember',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
          'title',
          'title_too_long',
        ),
        (
          CreateHabitInput(
            title: 'Read',
            description: 'd' * 201,
            iconKey: 'book',
            colorKey: 'forest',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
          'description',
          'description_too_long',
        ),
        (
          const CreateHabitInput(
            title: 'Read',
            iconKey: 'rocket',
            colorKey: 'forest',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
          'iconKey',
          'invalid_icon_key',
        ),
        (
          const CreateHabitInput(
            title: 'Read',
            iconKey: 'book',
            colorKey: 'neon_pink',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
          'colorKey',
          'invalid_color_key',
        ),
        (
          const CreateHabitInput(
            title: 'Read',
            iconKey: 'book',
            colorKey: 'forest',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 5,
          ),
          'targetDaysPerWeek',
          'invalid_target_days',
        ),
        (
          const CreateHabitInput(
            title: 'Read',
            iconKey: 'book',
            colorKey: 'forest',
            frequencyType: FrequencyType.weekly,
            targetDaysPerWeek: 7,
          ),
          'targetDaysPerWeek',
          'invalid_target_days',
        ),
        (
          const CreateHabitInput(
            title: 'Read',
            iconKey: 'book',
            colorKey: 'forest',
            frequencyType: FrequencyType.weekly,
            targetDaysPerWeek: 0,
          ),
          'targetDaysPerWeek',
          'invalid_target_days',
        ),
        (
          const CreateHabitInput(
            title: 'Read',
            iconKey: 'book',
            colorKey: 'forest',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
            initialShields: 4,
          ),
          'initialShields',
          'invalid_initial_shields',
        ),
      ];

      for (final (input, expectedField, expectedCode) in invalidInputs) {
        await expectLater(
          () => repository.createHabit(input),
          throwsA(
            isA<DomainValidationException>()
                .having((e) => e.field, 'field', expectedField)
                .having((e) => e.code, 'code', expectedCode),
          ),
        );
      }

      expect(await db.select(db.habits).get(), isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    });

    test('updateHabit updates fields, recomputes restDaysPerWeek, and appends upsert outbox', () async {
      final created = await repository.createHabit(
        const CreateHabitInput(
          title: 'Morning Run',
          iconKey: 'run',
          colorKey: 'ember',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
        ),
      );

      clock.setNowUtc(DateTime.utc(2026, 3, 10, 9, 30, 0));

      final updated = await repository.updateHabit(
        created.id,
        const UpdateHabitInput(
          title: 'Evening Jog',
          description: 'Easy pace',
          iconKey: 'walk',
          colorKey: 'violet',
          frequencyType: FrequencyType.weekly,
          targetDaysPerWeek: 5,
        ),
      );

      expect(updated.id, created.id);
      expect(updated.title, 'Evening Jog');
      expect(updated.description, 'Easy pace');
      expect(updated.iconKey, 'walk');
      expect(updated.colorKey, 'violet');
      expect(updated.frequencyType, FrequencyType.weekly);
      expect(updated.targetDaysPerWeek, 5);
      expect(updated.restDaysPerWeek, 2);
      expect(updated.updatedAt, DateTime.utc(2026, 3, 10, 9, 30, 0));

      final outboxRows = await db.select(db.syncOutbox).get();
      expect(outboxRows, hasLength(2));
      expect(outboxRows.last.entityType, 'habit');
      expect(outboxRows.last.operation, 'upsert');
      final payload =
          jsonDecode(outboxRows.last.payloadJson) as Map<String, Object?>;
      expect(payload['title'], 'Evening Jog');
      expect(payload['rest_days_per_week'], 2);
    });

    test('createHabit persists habitKind and emits habit_kind in outbox payload', () async {
      final standard = await repository.createHabit(
        const CreateHabitInput(
          title: 'Morning Run',
          iconKey: 'run',
          colorKey: 'ember',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
        ),
      );
      expect(standard.habitKind, HabitKind.standard);

      final reflection = await repository.createHabit(
        const CreateHabitInput(
          title: 'Daily Reflection',
          iconKey: 'journal',
          colorKey: 'violet',
          habitKind: HabitKind.reflection,
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
        ),
      );
      expect(reflection.habitKind, HabitKind.reflection);
      expect(reflection.toHabitConfig().habitKind, HabitKind.reflection);

      final rows = await db.select(db.habits).get();
      expect(rows.map((row) => row.habitKind).toList(), [
        'standard',
        'reflection',
      ]);

      final outboxRows = await db.select(db.syncOutbox).get();
      expect(outboxRows, hasLength(2));
      final standardPayload =
          jsonDecode(outboxRows.first.payloadJson) as Map<String, Object?>;
      expect(standardPayload['habit_kind'], 'standard');
      final reflectionPayload =
          jsonDecode(outboxRows.last.payloadJson) as Map<String, Object?>;
      expect(reflectionPayload['habit_kind'], 'reflection');
    });

    test(
      'update, archive, restore, and soft-delete preserve habitKind in row and outbox',
      () async {
        final created = await repository.createHabit(
          const CreateHabitInput(
            title: 'Reflect',
            iconKey: 'journal',
            colorKey: 'violet',
            habitKind: HabitKind.reflection,
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );

        clock.setNowUtc(DateTime.utc(2026, 3, 10, 9, 0, 0));
        final updated = await repository.updateHabit(
          created.id,
          const UpdateHabitInput(
            title: 'Reflect Longer',
            iconKey: 'journal',
            colorKey: 'violet',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        expect(updated.habitKind, HabitKind.reflection);

        clock.setToday(
          LocalDate(2026, 3, 11),
          nowUtc: DateTime.utc(2026, 3, 11, 9, 0, 0),
        );
        await repository.archiveHabit(created.id);
        final archived = await repository.getHabitById(created.id);
        expect(archived?.habitKind, HabitKind.reflection);
        expect(archived?.isArchived, isTrue);

        clock.setToday(
          LocalDate(2026, 3, 12),
          nowUtc: DateTime.utc(2026, 3, 12, 9, 0, 0),
        );
        await repository.unarchiveHabit(created.id);
        final restored = await repository.getHabitById(created.id);
        expect(restored?.habitKind, HabitKind.reflection);
        expect(restored?.isArchived, isFalse);

        clock.setNowUtc(DateTime.utc(2026, 3, 12, 10, 0, 0));
        await repository.softDeleteHabit(created.id);
        final raw = (await db.select(db.habits).get()).single;
        expect(raw.habitKind, 'reflection');

        final habitEvents = (await db.select(db.syncOutbox).get())
            .where((row) => row.entityType == 'habit')
            .toList();
        expect(habitEvents, hasLength(5));
        for (final event in habitEvents) {
          final payload =
              jsonDecode(event.payloadJson) as Map<String, Object?>;
          expect(
            payload['habit_kind'],
            'reflection',
            reason: 'habit event operation=${event.operation}',
          );
        }
      },
    );

    test('updateHabit throws HabitStateException for missing or soft-deleted habits', () async {
      await expectLater(
        () => repository.updateHabit(
          'non-existent-id',
          const UpdateHabitInput(
            title: 'Valid',
            iconKey: 'flame',
            colorKey: 'ember',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        ),
        throwsA(
          isA<HabitStateException>().having(
            (e) => e.code,
            'code',
            'habit_not_found',
          ),
        ),
      );

      final habit = await repository.createHabit(
        const CreateHabitInput(
          title: 'To Delete',
          iconKey: 'flame',
          colorKey: 'ember',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
        ),
      );
      await repository.softDeleteHabit(habit.id);

      await expectLater(
        () => repository.updateHabit(
          habit.id,
          const UpdateHabitInput(
            title: 'Updated',
            iconKey: 'flame',
            colorKey: 'ember',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        ),
        throwsA(
          isA<HabitStateException>().having(
            (e) => e.code,
            'code',
            'habit_not_active',
          ),
        ),
      );
    });
  });

  group(
    'HabitRepository lifecycle (archive, unarchive, soft-delete, ordering)',
    () {
      test('watchActiveHabits orders created_at ASC and watchArchivedHabits orders archived_at DESC', () async {
        clock.setNowUtc(DateTime.utc(2026, 3, 10, 8, 0, 0));
        final first = await repository.createHabit(
          const CreateHabitInput(
            title: 'First',
            iconKey: 'flame',
            colorKey: 'ember',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );

        clock.setNowUtc(DateTime.utc(2026, 3, 10, 8, 5, 0));
        final second = await repository.createHabit(
          const CreateHabitInput(
            title: 'Second',
            iconKey: 'book',
            colorKey: 'ocean',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );

        final active = await repository.watchActiveHabits().first;
        expect(active.map((h) => h.id).toList(), [first.id, second.id]);

        clock.setNowUtc(DateTime.utc(2026, 3, 10, 9, 0, 0));
        await repository.archiveHabit(first.id);

        clock.setNowUtc(DateTime.utc(2026, 3, 10, 9, 10, 0));
        await repository.archiveHabit(second.id);

        expect(await repository.watchActiveHabits().first, isEmpty);
        final archived = await repository.watchArchivedHabits().first;
        expect(archived.map((h) => h.id).toList(), [second.id, first.id]);

        clock.setNowUtc(DateTime.utc(2026, 3, 10, 9, 20, 0));
        await repository.unarchiveHabit(first.id);

        final activeAfterUnarchive = await repository.watchActiveHabits().first;
        expect(activeAfterUnarchive.map((h) => h.id).toList(), [first.id]);
        final archivedAfterUnarchive = await repository
            .watchArchivedHabits()
            .first;
        expect(archivedAfterUnarchive.map((h) => h.id).toList(), [second.id]);
      });

      test(
        'archive and unarchive emit exact pause outbox payload replay',
        () async {
          final habit = await repository.createHabit(
            const CreateHabitInput(
              title: 'Read',
              iconKey: 'book',
              colorKey: 'ocean',
              frequencyType: FrequencyType.daily,
              targetDaysPerWeek: 7,
            ),
          );
          clock.setToday(
            LocalDate(2026, 3, 11),
            nowUtc: DateTime.utc(2026, 3, 11, 9, 30),
          );

          await repository.archiveHabit(habit.id);
          final pauseRows = await db.select(db.habitPausePeriods).get();
          expect(pauseRows, hasLength(1));
          final archiveOutbox = (await db.select(db.syncOutbox).get())
              .where((row) => row.entityType == 'habit_pause_period')
              .last;
          expect(archiveOutbox.entityType, 'habit_pause_period');
          expect(archiveOutbox.entityId, pauseRows.single.id);
          expect(archiveOutbox.operation, 'upsert');
          expect(jsonDecode(archiveOutbox.payloadJson), <String, Object?>{
            'id': pauseRows.single.id,
            'habit_id': habit.id,
            'start_date': '2026-03-11',
            'end_date': null,
            'started_at': '2026-03-11T09:30:00.000Z',
            'ended_at': null,
            'created_at': '2026-03-11T09:30:00.000Z',
          });

          clock.setToday(
            LocalDate(2026, 3, 13),
            nowUtc: DateTime.utc(2026, 3, 13, 14),
          );
          await repository.unarchiveHabit(habit.id);
          final outbox = await db.select(db.syncOutbox).get();
          final unarchiveOutbox = outbox
              .where((row) => row.entityType == 'habit_pause_period')
              .last;
          expect(unarchiveOutbox.entityType, 'habit_pause_period');
          expect(unarchiveOutbox.entityId, pauseRows.single.id);
          expect(unarchiveOutbox.operation, 'upsert');
          expect(jsonDecode(unarchiveOutbox.payloadJson), <String, Object?>{
            'id': pauseRows.single.id,
            'habit_id': habit.id,
            'start_date': '2026-03-11',
            'end_date': '2026-03-13',
            'started_at': '2026-03-11T09:30:00.000Z',
            'ended_at': '2026-03-13T14:00:00.000Z',
            'created_at': '2026-03-11T09:30:00.000Z',
          });
        },
      );

      test(
        'unarchive without an open pause fails and preserves archived state',
        () async {
          final habit = await repository.createHabit(
            const CreateHabitInput(
              title: 'Corrupt archive',
              iconKey: 'flame',
              colorKey: 'ember',
              frequencyType: FrequencyType.daily,
              targetDaysPerWeek: 7,
            ),
          );
          await repository.archiveHabit(habit.id);
          await db.delete(db.habitPausePeriods).go();

          await expectLater(
            repository.unarchiveHabit(habit.id),
            throwsA(
              isA<HabitStateException>().having(
                (e) => e.code,
                'code',
                'pause_period_not_found',
              ),
            ),
          );
          final archived = await repository.getHabitById(habit.id);
          expect(archived?.archivedAt, isNotNull);
        },
      );

      test('watchPauseRanges streams live pause intervals across archive and unarchive', () async {
        final habit = await repository.createHabit(
          const CreateHabitInput(
            title: 'Read',
            iconKey: 'book',
            colorKey: 'ocean',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );

        final emissions = <List<PauseRange>>[];
        final sub = repository.watchPauseRanges(habit.id).listen(emissions.add);
        addTearDown(sub.cancel);
        await Future<void>.delayed(Duration.zero);
        expect(emissions.last, isEmpty);

        clock.setToday(
          LocalDate(2026, 3, 11),
          nowUtc: DateTime.utc(2026, 3, 11, 9, 30),
        );
        await repository.archiveHabit(habit.id);
        await Future<void>.delayed(Duration.zero);
        expect(emissions.last, [
          PauseRange(
            startDate: LocalDate(2026, 3, 11),
            endDate: null,
          ),
        ]);

        clock.setToday(
          LocalDate(2026, 3, 13),
          nowUtc: DateTime.utc(2026, 3, 13, 14),
        );
        await repository.unarchiveHabit(habit.id);
        await Future<void>.delayed(Duration.zero);
        expect(emissions.last, [
          PauseRange(
            startDate: LocalDate(2026, 3, 11),
            endDate: LocalDate(2026, 3, 13),
          ),
        ]);
      });

      test(
        'softDeleteHabit on an archived habit closes its open pause and emits '
        'pause + habit delete outbox events atomically',
        () async {
          final habit = await repository.createHabit(
            const CreateHabitInput(
              title: 'Meditate',
              iconKey: 'meditate',
              colorKey: 'violet',
              frequencyType: FrequencyType.daily,
              targetDaysPerWeek: 7,
            ),
          );
          clock.setToday(
            LocalDate(2026, 3, 11),
            nowUtc: DateTime.utc(2026, 3, 11, 9, 0),
          );
          await repository.archiveHabit(habit.id);
          final openPause = await db.select(db.habitPausePeriods).getSingle();
          expect(openPause.endDate, isNull);
          expect(openPause.endedAt, isNull);

          clock.setToday(
            LocalDate(2026, 3, 12),
            nowUtc: DateTime.utc(2026, 3, 12, 10, 15),
          );
          await repository.softDeleteHabit(habit.id);

          final closedPause = await db.select(db.habitPausePeriods).getSingle();
          expect(closedPause.id, openPause.id);
          expect(closedPause.endDate, '2026-03-12');
          expect(closedPause.endedAt, '2026-03-12T10:15:00.000Z');

          final outbox = await db.select(db.syncOutbox).get();
          final pauseOutbox = outbox.where(
            (row) =>
                row.entityType == 'habit_pause_period' &&
                row.entityId == openPause.id,
          );
          expect(pauseOutbox, hasLength(2)); // open on archive + close on delete
          final closeEvent = pauseOutbox.last;
          expect(closeEvent.operation, 'upsert');
          expect(jsonDecode(closeEvent.payloadJson), <String, Object?>{
            'id': openPause.id,
            'habit_id': habit.id,
            'start_date': '2026-03-11',
            'end_date': '2026-03-12',
            'started_at': '2026-03-11T09:00:00.000Z',
            'ended_at': '2026-03-12T10:15:00.000Z',
            'created_at': '2026-03-11T09:00:00.000Z',
          });

          final deleteEvent = outbox.last;
          expect(deleteEvent.entityType, 'habit');
          expect(deleteEvent.entityId, habit.id);
          expect(deleteEvent.operation, 'delete');
        },
      );

      test('softDeleteHabit writes tombstone, hides from streams, and appends delete outbox', () async {
        final habit = await repository.createHabit(
          const CreateHabitInput(
            title: 'Meditate',
            iconKey: 'meditate',
            colorKey: 'violet',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );

        clock.setNowUtc(DateTime.utc(2026, 3, 10, 10, 0, 0));
        await repository.softDeleteHabit(habit.id);

        expect(await repository.watchActiveHabits().first, isEmpty);
        expect(await repository.watchArchivedHabits().first, isEmpty);
        expect(await repository.watchHabitById(habit.id).first, isNull);

        // Tombstone remains in SQLite for Slice 2 sync propagation.
        final rawRows = await db.select(db.habits).get();
        expect(rawRows, hasLength(1));
        expect(rawRows.single.deletedAt, '2026-03-10T10:00:00.000Z');

        final outboxRows = await db.select(db.syncOutbox).get();
        expect(outboxRows, hasLength(2));
        expect(outboxRows.last.entityType, 'habit');
        expect(outboxRows.last.entityId, habit.id);
        expect(outboxRows.last.operation, 'delete');
        final payload =
            jsonDecode(outboxRows.last.payloadJson) as Map<String, Object?>;
        expect(payload['deleted_at'], '2026-03-10T10:00:00.000Z');

        // Idempotent second soft-delete does not duplicate outbox entries.
        await repository.softDeleteHabit(habit.id);
        expect(await db.select(db.syncOutbox).get(), hasLength(2));
      });
    },
  );

  group('Habit Riverpod providers', () {
    test('activeHabitsWithStreaksProvider and habitWithStreakProvider compute live snapshots', () async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          localDateClockProvider.overrideWithValue(clock),
        ],
      );
      addTearDown(container.dispose);

      final habitRepo = container.read(habitRepositoryProvider);
      final habit = await habitRepo.createHabit(
        const CreateHabitInput(
          title: 'Hydrate',
          iconKey: 'water',
          colorKey: 'ocean',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
        ),
      );

      final dashboardSub = container.listen(
        activeHabitsWithStreaksProvider,
        (_, _) {},
      );
      addTearDown(dashboardSub.close);

      final dashboardItems = await container.read(
        activeHabitsWithStreaksProvider.future,
      );
      expect(dashboardItems, hasLength(1));
      expect(dashboardItems.single.habit.id, habit.id);
      expect(dashboardItems.single.snapshot.currentStreak, 0);
      expect(dashboardItems.single.snapshot.streakStatus, StreakStatus.broken);
      expect(dashboardItems.single.todayCheckIn, isNull);

      final detailSub = container.listen(
        habitWithStreakProvider(habit.id),
        (_, _) {},
      );
      addTearDown(detailSub.close);

      final detailItem = await container.read(
        habitWithStreakProvider(habit.id).future,
      );
      expect(detailItem, isNotNull);
      expect(detailItem!.habit.id, habit.id);
      expect(detailItem.snapshot.shieldsRemaining, 1);
    });
  });
}
