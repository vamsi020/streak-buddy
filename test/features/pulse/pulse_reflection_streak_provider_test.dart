import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/badges/data/badge_repository.dart';
import 'package:streak_buddy/features/check_ins/application/check_in_controller.dart';
import 'package:streak_buddy/features/check_ins/data/check_in_repository.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_encryption_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';

Future<void> _waitFor(bool Function() condition, {String? reason}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail(reason ?? 'Timed out waiting for provider state');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

final class _FailingCheckInController implements CheckInController {
  final List<String> attemptedHabitIds = <String>[];

  @override
  Future<CheckInOutcome> checkInToday({
    required String habitId,
    String? note,
  }) async {
    attemptedHabitIds.add(habitId);
    throw StateError('Overridden check-in failure');
  }

  @override
  Future<ReconcileResult> reconcileAllHabits() {
    throw UnimplementedError();
  }

  @override
  Future<ReconcileResult> archiveHabit({required String habitId}) {
    throw UnimplementedError();
  }

  @override
  Future<ReconcileResult> unarchiveHabit({required String habitId}) {
    throw UnimplementedError();
  }

  @override
  Future<CheckIn> updateTodayNote({required String habitId, String? note}) {
    throw UnimplementedError();
  }

  @override
  Future<void> undoCheckInToday({required String habitId}) {
    throw UnimplementedError();
  }
}

void main() {
  late AppDatabase db;
  late InMemoryPulseKeyStore keyStore;
  late PulseEncryptionService encryption;
  late FakeLocalDateClock clock;
  late ProviderContainer container;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    keyStore = InMemoryPulseKeyStore();
    encryption = PulseEncryptionService();
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
    );
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        localDateClockProvider.overrideWithValue(clock),
        pulseKeyStoreProvider.overrideWithValue(keyStore),
        pulseEncryptionServiceProvider.overrideWithValue(encryption),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  void listenToReflectionProviders() {
    final datesSub = container.listen(
      reflectionActivityDatesProvider,
      (_, _) {},
    );
    final streakSub = container.listen(reflectionStreakProvider, (_, _) {});
    addTearDown(() {
      datesSub.close();
      streakSub.close();
    });
  }

  test('exposes ascending activity dates and derives the weekly reflection '
      'streak solely from dates and today local date', () async {
    listenToReflectionProviders();

    await _waitFor(
      () => container.read(reflectionActivityDatesProvider).asData != null,
      reason: 'Initial empty activity dates emission',
    );
    expect(
      container.read(reflectionActivityDatesProvider).asData!.value,
      isEmpty,
    );
    expect(container.read(reflectionStreakProvider).currentStreakWeeks, 0);

    final repo = container.read(pulseWritingRepositoryProvider);

    clock.setToday(
      LocalDate(2026, 12, 23),
      nowUtc: DateTime.utc(2026, 12, 23, 10, 0),
    );
    final first = await repo.createWriting(
      authorId: 'anon-1',
      bodyText: 'Week one reflection',
    );
    await _waitFor(
      () => container.read(reflectionStreakProvider).currentStreakWeeks == 1,
      reason: 'Streak provider should reflect first active week',
    );

    clock.setToday(
      LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
    );
    await repo.extendWriting(
      writingId: first.metadata.id,
      bodyText: 'Week two extension',
    );
    await _waitFor(
      () => container.read(reflectionStreakProvider).currentStreakWeeks == 2,
      reason: 'Streak provider should reflect consecutive active weeks',
    );

    expect(container.read(reflectionActivityDatesProvider).asData!.value, [
      LocalDate(2026, 12, 23),
      LocalDate(2026, 12, 30),
    ]);
    final streak = container.read(reflectionStreakProvider);
    expect(streak.longestStreakWeeks, 2);
    expect(streak.hasActivityThisWeek, isTrue);
    expect(streak.hasActivityToday, isTrue);
    expect(streak.currentWeekKey, LocalDate(2026, 12, 28));
    expect(streak.totalActiveWeeks, 2);

    // Completing an ordinary habit must not alter the reflection snapshot.
    final habitRepository = HabitRepository(database: db, clock: clock);
    final standardHabit = await habitRepository.createHabit(
      const CreateHabitInput(
        title: 'Morning Run',
        iconKey: 'run',
        colorKey: 'ember',
        frequencyType: FrequencyType.daily,
        targetDaysPerWeek: 7,
      ),
    );
    final checkInController = CheckInController(
      database: db,
      clock: clock,
      checkInRepository: CheckInRepository(database: db, clock: clock),
      badgeRepository: BadgeRepository(database: db, clock: clock),
      habitRepository: habitRepository,
    );
    await checkInController.checkInToday(habitId: standardHabit.id);
    await Future<void>.delayed(Duration.zero);

    expect(container.read(reflectionStreakProvider), streak);
    expect(container.read(reflectionActivityDatesProvider).asData!.value, [
      LocalDate(2026, 12, 23),
      LocalDate(2026, 12, 30),
    ]);
  });

  test(
    'activity dates stream is deterministically ordered ascending',
    () async {
      await db
          .into(db.reflectionActivityDays)
          .insert(
            ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-30'),
          );
      await db
          .into(db.reflectionActivityDays)
          .insert(
            ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-16'),
          );
      await db
          .into(db.reflectionActivityDays)
          .insert(
            ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-23'),
          );

      listenToReflectionProviders();
      await _waitFor(
        () =>
            container
                .read(reflectionActivityDatesProvider)
                .asData
                ?.value
                .length ==
            3,
        reason: 'Activity dates stream should emit all seeded dates',
      );

      expect(container.read(reflectionActivityDatesProvider).asData!.value, [
        LocalDate(2026, 12, 16),
        LocalDate(2026, 12, 23),
        LocalDate(2026, 12, 30),
      ]);
      expect(container.read(reflectionStreakProvider).currentStreakWeeks, 3);
    },
  );

  test('pulseWritingRepositoryProvider respects checkInControllerProvider '
      'overrides and swallows injected check-in failure', () async {
    final habitRepository = HabitRepository(database: db, clock: clock);
    final reflectionHabit = await habitRepository.createHabit(
      const CreateHabitInput(
        title: 'Reflect',
        iconKey: 'journal',
        colorKey: 'violet',
        habitKind: HabitKind.reflection,
        frequencyType: FrequencyType.daily,
        targetDaysPerWeek: 7,
      ),
    );
    final fakeController = _FailingCheckInController();
    final overridden = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        localDateClockProvider.overrideWithValue(clock),
        pulseKeyStoreProvider.overrideWithValue(keyStore),
        pulseEncryptionServiceProvider.overrideWithValue(encryption),
        checkInControllerProvider.overrideWithValue(fakeController),
      ],
    );
    addTearDown(overridden.dispose);

    final repo = overridden.read(pulseWritingRepositoryProvider);
    final created = await repo.createWriting(
      authorId: 'anon-1',
      bodyText: 'Writing survives overridden check-in failure',
    );

    expect(created.plaintext, 'Writing survives overridden check-in failure');
    expect(fakeController.attemptedHabitIds, [reflectionHabit.id]);
    expect(await repo.getReflectionActivityDates(), [LocalDate(2026, 12, 30)]);
    expect(await db.select(db.checkIns).get(), isEmpty);
  });
}
