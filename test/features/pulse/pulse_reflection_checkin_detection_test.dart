import 'package:drift/drift.dart' show Value;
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
  group(
    'PulseWritingRepository reflection check-in detection (Spec 006 R6)',
    () {
      late AppDatabase db;
      late InMemoryPulseKeyStore keyStore;
      late PulseEncryptionService encryption;
      late FakeLocalDateClock clock;
      late HabitRepository habitRepository;
      late CheckInController checkInController;

      setUp(() {
        db = AppDatabase.forTesting(NativeDatabase.memory());
        keyStore = InMemoryPulseKeyStore();
        encryption = PulseEncryptionService();
        clock = FakeLocalDateClock(
          today: LocalDate(2026, 12, 30),
          nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
        );
        habitRepository = HabitRepository(database: db, clock: clock);
        checkInController = CheckInController(
          database: db,
          clock: clock,
          checkInRepository: CheckInRepository(database: db, clock: clock),
          badgeRepository: BadgeRepository(database: db, clock: clock),
          habitRepository: habitRepository,
        );
      });

      tearDown(() async {
        await db.close();
      });

      PulseWritingRepository createRepo({ReflectionHabitCheckIn? hook}) {
        return PulseWritingRepository(
          database: db,
          keyStore: keyStore,
          encryptionService: encryption,
          clock: clock,
          checkInReflectionHabit:
              hook ??
              (habitId) => checkInController.checkInToday(habitId: habitId),
        );
      }

      Future<Habit> createHabit({
        required String title,
        HabitKind kind = HabitKind.standard,
        String? createdAtOverride,
      }) async {
        if (createdAtOverride != null) {
          await db
              .into(db.habits)
              .insert(
                HabitsCompanion.insert(
                  id: 'habit-$title',
                  title: title,
                  iconKey: 'journal',
                  colorKey: 'ocean',
                  habitKind: Value(kind.wireValue),
                  frequencyType: FrequencyType.daily.wireValue,
                  targetDaysPerWeek: 7,
                  restDaysPerWeek: 0,
                  createdAt: createdAtOverride,
                  updatedAt: createdAtOverride,
                ),
              );
          return Habit.fromRow(
            await (db.select(
              db.habits,
            )..where((h) => h.id.equals('habit-$title'))).getSingle(),
          );
        }
        return habitRepository.createHabit(
          CreateHabitInput(
            title: title,
            iconKey: 'journal',
            colorKey: 'ocean',
            habitKind: kind,
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
      }

      test(
        'returns only active reflection habits with active today check-ins',
        () async {
          final activeRef = await habitRepository.createHabit(
            const CreateHabitInput(
              title: 'Active Reflection',
              iconKey: 'journal',
              colorKey: 'ocean',
              habitKind: HabitKind.reflection,
              frequencyType: FrequencyType.daily,
              targetDaysPerWeek: 7,
            ),
          );
          final undoneRef = await habitRepository.createHabit(
            const CreateHabitInput(
              title: 'Undone Reflection',
              iconKey: 'journal',
              colorKey: 'ocean',
              habitKind: HabitKind.reflection,
              frequencyType: FrequencyType.daily,
              targetDaysPerWeek: 7,
            ),
          );
          final standard = await habitRepository.createHabit(
            const CreateHabitInput(
              title: 'Standard Habit',
              iconKey: 'run',
              colorKey: 'ember',
              frequencyType: FrequencyType.daily,
              targetDaysPerWeek: 7,
            ),
          );
          final archivedRef = await habitRepository.createHabit(
            const CreateHabitInput(
              title: 'Archived Reflection',
              iconKey: 'journal',
              colorKey: 'ocean',
              habitKind: HabitKind.reflection,
              frequencyType: FrequencyType.daily,
              targetDaysPerWeek: 7,
            ),
          );
          await habitRepository.archiveHabit(archivedRef.id);

          await checkInController.checkInToday(habitId: activeRef.id);
          await checkInController.checkInToday(habitId: undoneRef.id);
          await checkInController.undoCheckInToday(habitId: undoneRef.id);
          await checkInController.checkInToday(habitId: standard.id);

          // Even if a direct same-day check-in row exists for an archived
          // reflection habit, it is excluded.
          final nowIso = clock.nowUtc().toIso8601String();
          await db
              .into(db.checkIns)
              .insert(
                CheckInsCompanion.insert(
                  id: 'archived-checkin',
                  habitId: archivedRef.id,
                  localDate: '2026-12-30',
                  createdAt: nowIso,
                  updatedAt: nowIso,
                ),
              );

          final repo = createRepo();
          expect(await repo.getActiveReflectionHabitIdsCheckedInToday(), [
            activeRef.id,
          ]);
        },
      );

      test(
        'orders duplicate active reflection habits by creation order',
        () async {
          final first = await createHabit(
            title: 'First',
            kind: HabitKind.reflection,
            createdAtOverride: '2026-12-30T09:00:00.000Z',
          );
          final second = await createHabit(
            title: 'Second',
            kind: HabitKind.reflection,
            createdAtOverride: '2026-12-30T09:05:00.000Z',
          );
          await checkInController.checkInToday(habitId: second.id);
          await checkInController.checkInToday(habitId: first.id);

          final repo = createRepo();
          expect(await repo.getActiveReflectionHabitIdsCheckedInToday(), [
            first.id,
            second.id,
          ]);
        },
      );

      test('returns empty when the check-in hook fails while writing and activity still persist', () async {
        final reflection = await habitRepository.createHabit(
          const CreateHabitInput(
            title: 'Reflection Habit',
            iconKey: 'journal',
            colorKey: 'ocean',
            habitKind: HabitKind.reflection,
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        final repo = createRepo(
          hook: (habitId) async => throw StateError('hook failed'),
        );

        final created = await repo.createWriting(
          authorId: 'local-user',
          bodyText: 'Writing survives hook failure.',
          syncState: PulseSyncState.localOnly,
        );
        expect(created.plaintext, 'Writing survives hook failure.');
        expect(await db.select(db.pulseWritings).get(), hasLength(1));
        expect(
          (await db.select(db.reflectionActivityDays).get())
              .map((row) => row.activityDate)
              .toList(),
          ['2026-12-30'],
        );
        expect(await db.select(db.checkIns).get(), isEmpty);
        expect(await repo.getActiveReflectionHabitIdsCheckedInToday(), isEmpty);

        await repo.extendWriting(
          writingId: created.metadata.id,
          bodyText: 'Extended writing survives hook failure.',
          syncState: PulseSyncState.localOnly,
        );
        expect(await db.select(db.checkIns).get(), isEmpty);
        expect(await repo.getActiveReflectionHabitIdsCheckedInToday(), isEmpty);
        expect(await db.select(db.pulseWritings).get(), hasLength(1));
        expect(reflection.habitKind, HabitKind.reflection);
      });

      test('save hook checks in every active reflection habit, skips archived, and is idempotent', () async {
        final first = await habitRepository.createHabit(
          const CreateHabitInput(
            title: 'Reflection One',
            iconKey: 'journal',
            colorKey: 'ocean',
            habitKind: HabitKind.reflection,
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        final second = await habitRepository.createHabit(
          const CreateHabitInput(
            title: 'Reflection Two',
            iconKey: 'journal',
            colorKey: 'ocean',
            habitKind: HabitKind.reflection,
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        final archived = await habitRepository.createHabit(
          const CreateHabitInput(
            title: 'Archived Reflection',
            iconKey: 'journal',
            colorKey: 'ocean',
            habitKind: HabitKind.reflection,
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        await habitRepository.archiveHabit(archived.id);

        final repo = createRepo();
        final created = await repo.createWriting(
          authorId: 'local-user',
          bodyText: 'First save.',
          syncState: PulseSyncState.localOnly,
        );
        expect(
          (await db.select(db.checkIns).get())
              .map((row) => row.habitId)
              .toSet(),
          {first.id, second.id},
        );

        // Extending re-runs the idempotent hook without duplicating rows.
        await repo.extendWriting(
          writingId: created.metadata.id,
          bodyText: 'Extended save.',
          syncState: PulseSyncState.localOnly,
        );
        expect(await db.select(db.checkIns).get(), hasLength(2));
        expect(
          await repo.getActiveReflectionHabitIdsCheckedInToday(),
          unorderedEquals([first.id, second.id]),
        );
      });
    },
  );
}
