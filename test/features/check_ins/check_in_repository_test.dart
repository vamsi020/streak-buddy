import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/domain/badges/badge_catalog.dart';
import 'package:streak_buddy/domain/badges/badge_evaluator.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/habit_validation.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/badges/application/badge_providers.dart';
import 'package:streak_buddy/features/badges/data/badge_repository.dart';
import 'package:streak_buddy/features/check_ins/application/check_in_controller.dart';
import 'package:streak_buddy/features/check_ins/data/check_in_repository.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';

void main() {
  late AppDatabase db;
  late FakeLocalDateClock clock;
  late HabitRepository habitRepository;
  late CheckInRepository checkInRepository;
  late BadgeRepository badgeRepository;
  late CheckInController controller;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 4, 1),
      nowUtc: DateTime.utc(2026, 4, 1, 9, 0, 0),
    );
    habitRepository = HabitRepository(database: db, clock: clock);
    checkInRepository = CheckInRepository(database: db, clock: clock);
    badgeRepository = BadgeRepository(database: db, clock: clock);
    controller = CheckInController(
      database: db,
      clock: clock,
      checkInRepository: checkInRepository,
      badgeRepository: badgeRepository,
      habitRepository: habitRepository,
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<Habit> createDailyHabit({String title = 'Morning Run'}) {
    return habitRepository.createHabit(
      CreateHabitInput(
        title: title,
        iconKey: 'run',
        colorKey: 'ember',
        frequencyType: FrequencyType.daily,
        targetDaysPerWeek: 7,
      ),
    );
  }

  group('CheckInRepository', () {
    test(
      'checkInToday inserts check-in and transactional sync_outbox entry',
      () async {
        final habit = await createDailyHabit();

        final checkIn = await checkInRepository.checkInToday(
          habitId: habit.id,
          note: '  Felt great today!  ',
        );

        expect(checkIn.habitId, habit.id);
        expect(checkIn.localDate, LocalDate(2026, 4, 1));
        expect(checkIn.note, 'Felt great today!');
        expect(checkIn.isDeleted, isFalse);

        final activeCheckIns = await checkInRepository
            .watchCheckInsForHabit(habit.id)
            .first;
        expect(activeCheckIns, [checkIn]);

        final outboxRows = (await db.select(db.syncOutbox).get())
            .where((o) => o.entityType == 'check_in')
            .toList();
        expect(outboxRows, hasLength(1));
        expect(outboxRows.single.entityId, checkIn.id);
        expect(outboxRows.single.operation, 'upsert');
        final payload =
            jsonDecode(outboxRows.single.payloadJson) as Map<String, Object?>;
        expect(payload['local_date'], '2026-04-01');
        expect(payload['note'], 'Felt great today!');
        expect(payload['deleted_at'], isNull);
      },
    );

    test(
      'checkInToday is idempotent: preserves note when null, updates note when supplied',
      () async {
        final habit = await createDailyHabit();

        final first = await checkInRepository.checkInToday(
          habitId: habit.id,
          note: 'Initial note',
        );

        // Second call without note preserves existing note and creates no duplicate.
        clock.setNowUtc(DateTime.utc(2026, 4, 1, 9, 5, 0));
        final second = await checkInRepository.checkInToday(habitId: habit.id);
        expect(second.id, first.id);
        expect(second.note, 'Initial note');
        expect(second.updatedAt, first.updatedAt);

        // Third call with a new note updates note and updated_at on same row.
        clock.setNowUtc(DateTime.utc(2026, 4, 1, 9, 10, 0));
        final third = await checkInRepository.checkInToday(
          habitId: habit.id,
          note: 'Updated note',
        );
        expect(third.id, first.id);
        expect(third.note, 'Updated note');
        expect(third.updatedAt, DateTime.utc(2026, 4, 1, 9, 10, 0));

        final allRows = await db.select(db.checkIns).get();
        expect(allRows, hasLength(1));

        final checkInOutbox = (await db.select(db.syncOutbox).get())
            .where((o) => o.entityType == 'check_in')
            .toList();
        expect(checkInOutbox, hasLength(2));
        expect(checkInOutbox.last.operation, 'upsert');
      },
    );

    test(
      'checkInToday resurrection preserves previous note when note is null/blank and updates when supplied',
      () async {
        final habit = await createDailyHabit();

        final original = await checkInRepository.checkInToday(
          habitId: habit.id,
          note: 'Keep this reflection',
        );
        await checkInRepository.undoCheckInToday(habitId: habit.id);

        clock.setNowUtc(DateTime.utc(2026, 4, 1, 9, 15, 0));
        final resurrectedNull = await checkInRepository.checkInToday(
          habitId: habit.id,
        );
        expect(resurrectedNull.id, original.id);
        expect(resurrectedNull.isDeleted, isFalse);
        expect(resurrectedNull.note, 'Keep this reflection');

        await checkInRepository.undoCheckInToday(habitId: habit.id);
        clock.setNowUtc(DateTime.utc(2026, 4, 1, 9, 20, 0));
        final resurrectedBlank = await checkInRepository.checkInToday(
          habitId: habit.id,
          note: '   ',
        );
        expect(resurrectedBlank.note, 'Keep this reflection');

        await checkInRepository.undoCheckInToday(habitId: habit.id);
        clock.setNowUtc(DateTime.utc(2026, 4, 1, 9, 25, 0));
        final resurrectedWithNote = await checkInRepository.checkInToday(
          habitId: habit.id,
          note: 'Replacement note',
        );
        expect(resurrectedWithNote.id, original.id);
        expect(resurrectedWithNote.note, 'Replacement note');
        expect(
          (await db.select(db.checkIns).get()).single.note,
          'Replacement note',
        );
      },
    );

    test(
      'undoCheckInToday soft-deletes row and re-checking-in today resurrects the same row',
      () async {
        final habit = await createDailyHabit();

        // Undo before checking in is a clean no-op.
        await checkInRepository.undoCheckInToday(habitId: habit.id);
        expect(await db.select(db.checkIns).get(), isEmpty);

        final original = await checkInRepository.checkInToday(
          habitId: habit.id,
          note: 'First pass',
        );

        clock.setNowUtc(DateTime.utc(2026, 4, 1, 10, 0, 0));
        await checkInRepository.undoCheckInToday(habitId: habit.id);

        expect(
          await checkInRepository.watchCheckInsForHabit(habit.id).first,
          isEmpty,
        );
        final tombstoned = (await db.select(db.checkIns).get()).single;
        expect(tombstoned.id, original.id);
        expect(tombstoned.deletedAt, '2026-04-01T10:00:00.000Z');

        // Re-check-in today resurrects the exact same row without UNIQUE conflict.
        clock.setNowUtc(DateTime.utc(2026, 4, 1, 11, 0, 0));
        final resurrected = await checkInRepository.checkInToday(
          habitId: habit.id,
          note: 'Back on track',
        );

        expect(resurrected.id, original.id);
        expect(resurrected.isDeleted, isFalse);
        expect(resurrected.note, 'Back on track');
        expect(resurrected.updatedAt, DateTime.utc(2026, 4, 1, 11, 0, 0));
        expect(await db.select(db.checkIns).get(), hasLength(1));

        final checkInOutbox = (await db.select(db.syncOutbox).get())
            .where((o) => o.entityType == 'check_in')
            .toList();
        expect(checkInOutbox.map((o) => o.operation).toList(), [
          'upsert',
          'delete',
          'upsert',
        ]);
      },
    );

    test(
      'updateTodayNote updates or clears note and enforces active check-in & length',
      () async {
        final habit = await createDailyHabit();

        // Rejects when not checked in today.
        await expectLater(
          () => checkInRepository.updateTodayNote(
            habitId: habit.id,
            note: 'Hello',
          ),
          throwsA(
            isA<HabitStateException>().having(
              (e) => e.code,
              'code',
              'check_in_not_found',
            ),
          ),
        );

        await checkInRepository.checkInToday(habitId: habit.id);

        // Rejects > 280 chars.
        await expectLater(
          () => checkInRepository.updateTodayNote(
            habitId: habit.id,
            note: 'x' * 281,
          ),
          throwsA(
            isA<DomainValidationException>()
                .having((e) => e.field, 'field', 'note')
                .having((e) => e.code, 'code', 'note_too_long'),
          ),
        );

        clock.setNowUtc(DateTime.utc(2026, 4, 1, 12, 0, 0));
        final updated = await checkInRepository.updateTodayNote(
          habitId: habit.id,
          note: '  Strong finish  ',
        );
        expect(updated.note, 'Strong finish');

        clock.setNowUtc(DateTime.utc(2026, 4, 1, 12, 5, 0));
        final cleared = await checkInRepository.updateTodayNote(
          habitId: habit.id,
          note: '   ',
        );
        expect(cleared.note, isNull);
      },
    );

    test(
      'checkInToday rejects archived, soft-deleted, and missing habits with habit_not_active',
      () async {
        final archivedHabit = await createDailyHabit(title: 'Archived');
        await habitRepository.archiveHabit(archivedHabit.id);

        final deletedHabit = await createDailyHabit(title: 'Deleted');
        await habitRepository.softDeleteHabit(deletedHabit.id);

        for (final habitId in [archivedHabit.id, deletedHabit.id, 'missing']) {
          await expectLater(
            () => checkInRepository.checkInToday(habitId: habitId),
            throwsA(
              isA<HabitStateException>().having(
                (e) => e.code,
                'code',
                'habit_not_active',
              ),
            ),
          );
        }

        expect(await db.select(db.checkIns).get(), isEmpty);
      },
    );
  });

  group('CheckInController, automatic shields, and monotonic badges', () {
    test(
      'unlocks first_checkin and streak_3 automatically and never revokes on undo or habit delete',
      () async {
        final habit = await createDailyHabit();

        // Day 1 -> first_checkin unlocked.
        final day1 = await controller.checkInToday(habitId: habit.id);
        expect(day1.evaluation.snapshot.currentStreak, 1);
        expect(
          day1.newlyUnlockedBadges.map((b) => b.badgeId).toList(),
          [BadgeCatalog.firstCheckIn],
        );

        // Day 2 -> no new badge.
        clock.advanceDays(1);
        final day2 = await controller.checkInToday(habitId: habit.id);
        expect(day2.evaluation.snapshot.currentStreak, 2);
        expect(day2.newlyUnlockedBadges, isEmpty);

        // Day 3 -> streak_3 unlocked.
        clock.advanceDays(1);
        final day3 = await controller.checkInToday(habitId: habit.id);
        expect(day3.evaluation.snapshot.currentStreak, 3);
        expect(
          day3.newlyUnlockedBadges.map((b) => b.badgeId).toList(),
          [BadgeCatalog.streak3],
        );

        // Verify badge_unlock outbox entries exist.
        final badgeOutbox = (await db.select(db.syncOutbox).get())
            .where((o) => o.entityType == 'badge_unlock')
            .toList();
        expect(badgeOutbox.map((o) => o.entityId).toList(), [
          BadgeCatalog.firstCheckIn,
          BadgeCatalog.streak3,
        ]);
        expect(badgeOutbox.every((o) => o.operation == 'upsert'), isTrue);

        // Undo Day 3 check-in: badges remain unlocked (monotonic invariant).
        await controller.undoCheckInToday(habitId: habit.id);
        final badgesAfterUndo = await badgeRepository.getUnlockedBadges();
        expect(
          badgesAfterUndo.map((b) => b.badgeId).toSet(),
          {BadgeCatalog.firstCheckIn, BadgeCatalog.streak3},
        );

        // Soft-delete habit: badges STILL remain unlocked.
        await habitRepository.softDeleteHabit(habit.id);
        final badgesAfterDelete = await badgeRepository.getUnlockedBadges();
        expect(
          badgesAfterDelete.map((b) => b.badgeId).toSet(),
          {BadgeCatalog.firstCheckIn, BadgeCatalog.streak3},
        );
      },
    );

    test(
      'persists automatic shield_usages, updates shields_remaining, and unlocks shield_saver idempotently',
      () async {
        final habit = await createDailyHabit();

        // Check in for 7 consecutive days (April 1..7) -> earns +1 shield (total 2).
        for (var i = 0; i < 7; i++) {
          if (i > 0) clock.advanceDays(1);
          await controller.checkInToday(habitId: habit.id);
        }

        final habitAfterDay7 = await habitRepository.getHabitById(habit.id);
        expect(habitAfterDay7!.shieldsRemaining, 2);

        // Miss Day 8 (April 8), open app on Day 9 (April 9) and reconcile.
        clock.advanceDays(2);
        final reconciled = await controller.reconcileAllHabits();

        final eval = reconciled.evaluationsByHabitId[habit.id]!;
        expect(eval.snapshot.currentStreak, 7);
        expect(eval.snapshot.shieldsRemaining, 1);
        expect(eval.snapshot.streakStatus, StreakStatus.protected);
        expect(
          reconciled.newlyPersistedShieldsByHabitId[habit.id],
          [
            ShieldUsageRecord(
              coveredDate: LocalDate(2026, 4, 8),
              reason: ShieldUsageReason.missedDay,
            ),
          ],
        );
        expect(
          reconciled.newlyUnlockedBadges.map((b) => b.badgeId).toList(),
          [BadgeCatalog.shieldSaver],
        );

        // Verify shield_usages table, habits.shields_remaining, and sync_outbox.
        final persistedShields = await checkInRepository
            .watchShieldUsagesForHabit(habit.id)
            .first;
        expect(persistedShields, [
          ShieldUsageRecord(
            coveredDate: LocalDate(2026, 4, 8),
            reason: ShieldUsageReason.missedDay,
          ),
        ]);

        final habitAfterDay9 = await habitRepository.getHabitById(habit.id);
        expect(habitAfterDay9!.shieldsRemaining, 1);

        final shieldOutbox = (await db.select(db.syncOutbox).get())
            .where((o) => o.entityType == 'shield_usage')
            .toList();
        expect(shieldOutbox, hasLength(1));
        expect(shieldOutbox.single.operation, 'upsert');
        final shieldPayload =
            jsonDecode(shieldOutbox.single.payloadJson) as Map<String, Object?>;
        expect(shieldPayload['habit_id'], habit.id);
        expect(shieldPayload['covered_date'], '2026-04-08');
        expect(shieldPayload['reason'], 'missed_day');

        // Reconciling a second time on Day 9 is strictly idempotent.
        final outboxCountBefore = (await db.select(db.syncOutbox).get()).length;
        final secondReconcile = await controller.reconcileAllHabits();
        expect(secondReconcile.newlyPersistedShieldsByHabitId, isEmpty);
        expect(secondReconcile.newlyUnlockedBadges, isEmpty);
        expect(
          (await db.select(db.syncOutbox).get()).length,
          outboxCountBefore,
        );
      },
    );

    test('archive freezes progression and restore resumes without pause penalty', () async {
      final habit = await createDailyHabit();
      for (var i = 0; i < 7; i++) {
        if (i > 0) clock.advanceDays(1);
        await controller.checkInToday(habitId: habit.id);
      }

      await controller.archiveHabit(habitId: habit.id);
      clock.advanceDays(10);
      final archived = await controller.reconcileAllHabits();
      expect(archived.evaluationsByHabitId, isEmpty);
      expect(await db.select(db.shieldUsages).get(), isEmpty);

      final restored = await controller.unarchiveHabit(habitId: habit.id);
      final evaluation = restored.evaluationsByHabitId[habit.id]!;
      expect(evaluation.snapshot.currentStreak, 7);
      expect(evaluation.snapshot.shieldsRemaining, 2);
      expect(evaluation.appliedShieldUsages, isEmpty);
      final restoredHabit = await habitRepository.getHabitById(habit.id);
      expect(restoredHabit!.shieldsRemaining, 2);

      await controller.checkInToday(habitId: habit.id);
      final afterResume = await controller.reconcileAllHabits();
      expect(afterResume.evaluationsByHabitId[habit.id]!.snapshot.currentStreak, 8);
    });

    test(
      'archiveHabit persists pre-archive shield usage and badges at the archive boundary',
      () async {
        final habit = await createDailyHabit();
        for (var i = 0; i < 4; i++) {
          if (i > 0) clock.advanceDays(1);
          await controller.checkInToday(habitId: habit.id);
        }
        // Day 5 (2026-04-05) is missed; archive on day 6 (2026-04-06).
        clock.advanceDays(2);
        final archiveResult = await controller.archiveHabit(habitId: habit.id);

        final day5 = LocalDate(2026, 4, 5);
        expect(
          archiveResult.newlyPersistedShieldsByHabitId[habit.id],
          [
            ShieldUsageRecord(
              coveredDate: day5,
              reason: ShieldUsageReason.missedDay,
            ),
          ],
        );
        expect(
          archiveResult.newlyUnlockedBadges.map((b) => b.badgeId),
          contains(BadgeCatalog.shieldSaver),
        );

        final archivedHabit = await habitRepository.getHabitById(habit.id);
        expect(archivedHabit!.isArchived, isTrue);
        expect(archivedHabit.shieldsRemaining, 0);

        final persistedShields = await checkInRepository
            .watchShieldUsagesForHabit(habit.id)
            .first;
        expect(persistedShields, [
          ShieldUsageRecord(
            coveredDate: day5,
            reason: ShieldUsageReason.missedDay,
          ),
        ]);
        expect(
          (await db.select(db.badgeUnlocks).get()).map((b) => b.badgeId),
          containsAll([
            BadgeCatalog.firstCheckIn,
            BadgeCatalog.streak3,
            BadgeCatalog.shieldSaver,
          ]),
        );

        // unarchiveHabit reconciles immediately as of the restore date.
        clock.advanceDays(3);
        final restored = await controller.unarchiveHabit(habitId: habit.id);
        expect(restored.evaluationsByHabitId.containsKey(habit.id), isTrue);
        expect(
          restored.evaluationsByHabitId[habit.id]!.snapshot.currentStreak,
          4,
        );
        expect(
          restored.evaluationsByHabitId[habit.id]!.snapshot.shieldsRemaining,
          0,
        );
        expect(
          (await habitRepository.getHabitById(habit.id))!.shieldsRemaining,
          0,
        );
      },
    );

    test(
      'sync_outbox emits only the five documented entity types across all '
      'core write flows',
      () async {
        const documentedEntityTypes = <String>{
          'habit',
          'check_in',
          'shield_usage',
          'badge_unlock',
          'habit_pause_period',
        };

        final habit = await createDailyHabit();
        for (var i = 0; i < 7; i++) {
          if (i > 0) clock.advanceDays(1);
          await controller.checkInToday(habitId: habit.id);
        }
        clock.advanceDays(2); // miss a day -> shield_usage + shield_saver badge
        await controller.reconcileAllHabits();
        await controller.archiveHabit(habitId: habit.id);
        await controller.unarchiveHabit(habitId: habit.id);

        final outboxRows = await db.select(db.syncOutbox).get();
        final emittedTypes = outboxRows.map((r) => r.entityType).toSet();
        expect(emittedTypes, documentedEntityTypes);
        expect(documentedEntityTypes, hasLength(5));
      },
    );

    test('cadence edits remove stale shield rows deterministically', () async {
      final habit = await createDailyHabit();
      await controller.checkInToday(habitId: habit.id);
      clock.advanceDays(2);
      await controller.reconcileAllHabits();
      final original = (await db.select(db.shieldUsages).get()).single;
      expect(original.reason, 'missed_day');

      await habitRepository.updateHabit(
        habit.id,
        const UpdateHabitInput(
          title: 'Morning Run',
          iconKey: 'run',
          colorKey: 'ember',
          frequencyType: FrequencyType.weekly,
          targetDaysPerWeek: 1,
        ),
      );
      await controller.reconcileAllHabits();
      expect(await db.select(db.shieldUsages).get(), isEmpty);
      expect(
        (await db.select(db.syncOutbox).get()).where(
          (row) =>
              row.entityType == 'shield_usage' && row.operation == 'delete',
        ),
        hasLength(1),
      );
    });

    test('multiple archive cycles persist distinct pause ranges', () async {
      final habit = await createDailyHabit();
      await controller.checkInToday(habitId: habit.id);
      await habitRepository.archiveHabit(habit.id);
      clock.advanceDays(2);
      await habitRepository.unarchiveHabit(habit.id);
      await controller.checkInToday(habitId: habit.id);
      await habitRepository.archiveHabit(habit.id);
      clock.advanceDays(2);
      await habitRepository.unarchiveHabit(habit.id);

      final pauses = await habitRepository.getPauseRanges(habit.id);
      expect(pauses, hasLength(2));
      expect(pauses.first.endDate, isNotNull);
      expect(pauses.last.endDate, isNotNull);
      final reconciled = await controller.reconcileAllHabits();
      expect(reconciled.evaluationsByHabitId[habit.id]!.snapshot.currentStreak, 2);
      expect(await db.select(db.shieldUsages).get(), isEmpty);
    });

    test(
      'BadgeRepository.persistNewUnlocks ignores already-unlocked and duplicate candidates',
      () async {
        final habit = await createDailyHabit();

        final first = await badgeRepository.persistNewUnlocks([
          BadgeUnlockCandidate(
            badgeId: BadgeCatalog.firstCheckIn,
            habitId: habit.id,
          ),
          BadgeUnlockCandidate(
            badgeId: BadgeCatalog.firstCheckIn,
            habitId: habit.id,
          ),
        ]);
        expect(first, hasLength(1));

        final second = await badgeRepository.persistNewUnlocks([
          BadgeUnlockCandidate(
            badgeId: BadgeCatalog.firstCheckIn,
            habitId: habit.id,
          ),
        ]);
        expect(second, isEmpty);
      },
    );

    test(
      'Riverpod providers reactively reflect check-ins and unlocked badges',
      () async {
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            localDateClockProvider.overrideWithValue(clock),
          ],
        );
        addTearDown(container.dispose);

        final habit = await container.read(habitRepositoryProvider).createHabit(
          const CreateHabitInput(
            title: 'Read 20 Pages',
            iconKey: 'book',
            colorKey: 'forest',
            frequencyType: FrequencyType.weekly,
            targetDaysPerWeek: 4,
          ),
        );

        await container
            .read(checkInControllerProvider)
            .checkInToday(habitId: habit.id, note: 'Chapter 1');

        final dashboardSub = container.listen(
          activeHabitsWithStreaksProvider,
          (_, _) {},
        );
        addTearDown(dashboardSub.close);

        final dashboard = await container.read(
          activeHabitsWithStreaksProvider.future,
        );
        expect(dashboard, hasLength(1));
        expect(dashboard.single.todayCheckIn?.note, 'Chapter 1');
        expect(dashboard.single.snapshot.weeklyProgressCount, 1);
        expect(dashboard.single.snapshot.weeklyTarget, 4);

        final badgesSub = container.listen(badgesWithStatusProvider, (_, _) {});
        addTearDown(badgesSub.close);

        final badges = await container.read(badgesWithStatusProvider.future);
        expect(badges, hasLength(BadgeCatalog.all.length));
        expect(
          badges.where((b) => b.isUnlocked).map((b) => b.definition.id).toList(),
          [BadgeCatalog.firstCheckIn],
        );
      },
    );
  });
}
