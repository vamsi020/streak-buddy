import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/streak_engine/streak_engine.dart';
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
  late CheckInRepository checkInRepository;
  late BadgeRepository badgeRepository;
  late CheckInController checkInController;
  late PulseWritingRepository writingRepository;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    keyStore = InMemoryPulseKeyStore();
    encryption = PulseEncryptionService();
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
    );
    habitRepository = HabitRepository(database: db, clock: clock);
    checkInRepository = CheckInRepository(database: db, clock: clock);
    badgeRepository = BadgeRepository(database: db, clock: clock);
    checkInController = CheckInController(
      database: db,
      clock: clock,
      checkInRepository: checkInRepository,
      badgeRepository: badgeRepository,
      habitRepository: habitRepository,
    );
    writingRepository = PulseWritingRepository(
      database: db,
      keyStore: keyStore,
      encryptionService: encryption,
      clock: clock,
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<Habit> createStandardDailyHabit() {
    return habitRepository.createHabit(
      const CreateHabitInput(
        title: 'Morning Run',
        iconKey: 'run',
        colorKey: 'ember',
        frequencyType: FrequencyType.daily,
        targetDaysPerWeek: 7,
      ),
    );
  }

  Future<String> habitSideTableState() async {
    final habits = (await db.select(db.habits).get())
        .map((row) => row.toJson())
        .toList();
    final checkIns = (await db.select(db.checkIns).get())
        .map((row) => row.toJson())
        .toList();
    final shields = (await db.select(db.shieldUsages).get())
        .map((row) => row.toJson())
        .toList();
    final badges = (await db.select(db.badgeUnlocks).get())
        .map((row) => row.toJson())
        .toList();

    String encodeRows(List<Map<String, dynamic>> rows) {
      final encoded = rows.map(jsonEncode).toList()..sort();
      return jsonEncode(encoded);
    }

    return jsonEncode(<String, Object?>{
      'habits': encodeRows(habits),
      'check_ins': encodeRows(checkIns),
      'shield_usages': encodeRows(shields),
      'badge_unlocks': encodeRows(badges),
    });
  }

  Future<List<String>> nonPulseOutboxState() async {
    final rows = await db.select(db.syncOutbox).get();
    final encoded = <String>[
      for (final row in rows)
        if (!row.entityType.startsWith('pulse_')) jsonEncode(row.toJson()),
    ]..sort();
    return encoded;
  }

  test(
    'recording reflection activity never mutates habit, check-in, shield, or '
    'badge tables',
    () async {
      final habit = await createStandardDailyHabit();
      await checkInController.checkInToday(habitId: habit.id);

      final stateBefore = await habitSideTableState();
      final outboxBefore = await nonPulseOutboxState();

      final created = await writingRepository.createWriting(
        authorId: 'anon-1',
        bodyText: 'Reflection on a normal day',
      );

      expect(await writingRepository.getReflectionActivityDates(), [
        LocalDate(2026, 12, 30),
      ]);
      expect(await habitSideTableState(), stateBefore);
      expect(await nonPulseOutboxState(), outboxBefore);

      // Extending on a later local date records only the date row.
      clock.setToday(
        LocalDate(2026, 12, 31),
        nowUtc: DateTime.utc(2026, 12, 31, 10, 0),
      );
      await writingRepository.extendWriting(
        writingId: created.metadata.id,
        bodyText: 'Reflection extended on another day',
      );

      expect(await writingRepository.getReflectionActivityDates(), [
        LocalDate(2026, 12, 30),
        LocalDate(2026, 12, 31),
      ]);
      expect(await habitSideTableState(), stateBefore);
      expect(await nonPulseOutboxState(), outboxBefore);
    },
  );

  test('a full missed reflection week leaves the habit streak, shields, and '
      'badges intact while only the reflection streak resets', () async {
    final habit = await createStandardDailyHabit();
    final today = LocalDate(2026, 12, 30);

    // Check in the standard habit every day for 30 consecutive days, while
    // recording reflection activity only in the first 3 weeks and missing the
    // entire week of 2026-12-21 plus the open current week.
    PulseDecryptedWriting? writing;
    for (var i = 0; i < 30; i++) {
      final date = today.addDays(-29 + i);
      clock.setToday(
        date,
        nowUtc: DateTime.utc(date.year, date.month, date.day, 10, 0),
      );
      await checkInController.checkInToday(habitId: habit.id);

      if (date == LocalDate(2026, 12, 2)) {
        writing = await writingRepository.createWriting(
          authorId: 'anon-1',
          bodyText: 'Week one reflection',
        );
      } else if (date == LocalDate(2026, 12, 9)) {
        await writingRepository.extendWriting(
          writingId: writing!.metadata.id,
          bodyText: 'Week two reflection',
        );
      } else if (date == LocalDate(2026, 12, 16)) {
        await writingRepository.extendWriting(
          writingId: writing!.metadata.id,
          bodyText: 'Week three reflection',
        );
      }
    }

    final activityDates = await writingRepository.getReflectionActivityDates();
    expect(activityDates, [
      LocalDate(2026, 12, 2),
      LocalDate(2026, 12, 9),
      LocalDate(2026, 12, 16),
    ]);

    final reflection = ReflectionStreakEngine.evaluate(
      activityDates: activityDates,
      todayLocalDate: today,
    );
    expect(reflection.currentStreakWeeks, 0);
    expect(reflection.longestStreakWeeks, 3);
    expect(reflection.hasActivityThisWeek, isFalse);

    final habitRow = await (db.select(
      db.habits,
    )..where((h) => h.id.equals(habit.id))).getSingle();
    final checkIns = await (db.select(
      db.checkIns,
    )..where((c) => c.habitId.equals(habit.id))).get();
    expect(checkIns, hasLength(30));
    expect(await db.select(db.shieldUsages).get(), isEmpty);

    final habitEvaluation = StreakEngine.evaluate(
      habit: Habit.fromRow(habitRow).toHabitConfig(),
      activeCheckInDates: [
        for (final row in checkIns) LocalDate.parse(row.localDate),
      ],
      existingShieldUsages: const [],
      todayLocalDate: today,
    );
    expect(habitEvaluation.snapshot.currentStreak, 30);
    expect(habitEvaluation.snapshot.longestStreak, 30);
    expect(habitEvaluation.snapshot.shieldsRemaining, 3);
    expect(habitEvaluation.snapshot.streakStatus, StreakStatus.active);
    expect(habitEvaluation.snapshot.isCompletedToday, isTrue);

    final badges = await badgeRepository.getUnlockedBadges();
    final badgeIds = badges.map((badge) => badge.badgeId).toSet();
    expect(
      badgeIds,
      containsAll(<String>[
        'first_checkin',
        'streak_3',
        'streak_7',
        'streak_14',
        'streak_30',
      ]),
    );
    expect(badgeIds.contains('shield_saver'), isFalse);
  });

  test(
    'a missed habit day never changes the reflection streak or activity dates',
    () async {
      final first = await writingRepository.createWriting(
        authorId: 'anon-1',
        bodyText: 'Week one',
      );

      clock.setToday(
        LocalDate(2026, 12, 16),
        nowUtc: DateTime.utc(2026, 12, 16, 10, 0),
      );
      await writingRepository.extendWriting(
        writingId: first.metadata.id,
        bodyText: 'Week one on 12-16',
      );

      clock.setToday(
        LocalDate(2026, 12, 23),
        nowUtc: DateTime.utc(2026, 12, 23, 10, 0),
      );
      await writingRepository.extendWriting(
        writingId: first.metadata.id,
        bodyText: 'Week two on 12-23',
      );

      clock.setToday(
        LocalDate(2026, 12, 30),
        nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
      );
      await writingRepository.extendWriting(
        writingId: first.metadata.id,
        bodyText: 'Week three on 12-30',
      );

      final datesBefore = await writingRepository.getReflectionActivityDates();
      final streakBefore = ReflectionStreakEngine.evaluate(
        activityDates: datesBefore,
        todayLocalDate: clock.todayLocalDate(),
      );
      expect(streakBefore.currentStreakWeeks, 3);
      expect(streakBefore.hasActivityToday, isTrue);

      // Standard habit checked in on 12-28 and 12-30 with 12-29 missed.
      clock.setToday(
        LocalDate(2026, 12, 28),
        nowUtc: DateTime.utc(2026, 12, 28, 10, 0),
      );
      final habit = await createStandardDailyHabit();
      await checkInController.checkInToday(habitId: habit.id);

      clock.setToday(
        LocalDate(2026, 12, 30),
        nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
      );
      await checkInController.checkInToday(habitId: habit.id);

      // The missed habit day consumed a shield but left reflection untouched.
      final shieldUsages = await db.select(db.shieldUsages).get();
      expect(
        shieldUsages.where((row) => row.habitId == habit.id),
        hasLength(1),
      );

      final datesAfter = await writingRepository.getReflectionActivityDates();
      expect(datesAfter, datesBefore);
      final streakAfter = ReflectionStreakEngine.evaluate(
        activityDates: datesAfter,
        todayLocalDate: clock.todayLocalDate(),
      );
      expect(streakAfter, streakBefore);
      expect(streakAfter.currentStreakWeeks, 3);
    },
  );
}
