import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/check_ins/application/check_in_controller.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';

void main() {
  test(
    'check-in to Today Dashboard provider stream emission stays under 16ms',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final today = LocalDate(2026, 12, 26);
      final clock = FakeLocalDateClock(today: today);
      final habitRepository = HabitRepository(database: db, clock: clock);

      Future<Habit> createHabit(String title, FrequencyType frequency, int target) {
        return habitRepository.createHabit(
          CreateHabitInput(
            title: title,
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: frequency,
            targetDaysPerWeek: target,
          ),
        );
      }

      final target = await createHabit('Morning Run', FrequencyType.daily, 7);
      final dailyTwo = await createHabit('Hydrate', FrequencyType.daily, 7);
      final weekly = await createHabit(
        'Strength',
        FrequencyType.weekly,
        4,
      );
      final warmup = await createHabit('Warmup', FrequencyType.daily, 7);

      // Seed 60 days of realistic history before today across three habits.
      final historyStart = today.addDays(-60);
      await db.batch((batch) {
        for (final habit in [target, dailyTwo]) {
          for (var i = 0; i < 60; i++) {
            if (i % 11 == 10) continue; // occasional missed day
            final date = historyStart.addDays(i);
            batch.insert(
              db.checkIns,
              CheckInsCompanion.insert(
                id: 'seed-${habit.id}-$i',
                habitId: habit.id,
                localDate: date.toIsoString(),
                createdAt: '${date.toIsoString()}T12:00:00.000Z',
                updatedAt: '${date.toIsoString()}T12:00:00.000Z',
              ),
            );
          }
        }
        for (var week = 0; week < 10; week++) {
          final monday = historyStart.isoWeekMonday().addDays(week * 7);
          for (var day = 0; day < 4; day++) {
            final date = monday.addDays(day);
            if (date >= today || date < historyStart) continue;
            batch.insert(
              db.checkIns,
              CheckInsCompanion.insert(
                id: 'seed-weekly-${weekly.id}-$week-$day',
                habitId: weekly.id,
                localDate: date.toIsoString(),
                createdAt: '${date.toIsoString()}T12:00:00.000Z',
                updatedAt: '${date.toIsoString()}T12:00:00.000Z',
              ),
            );
          }
        }
      });

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          localDateClockProvider.overrideWithValue(clock),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(checkInControllerProvider);

      // Populate persisted shields/badges and warm provider code paths.
      for (var i = 0; i < 8; i++) {
        await controller.checkInToday(habitId: warmup.id);
        await controller.undoCheckInToday(habitId: warmup.id);
      }

      final subscription = container.listen(
        activeHabitsWithStreaksProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      for (var i = 0; i < 5; i++) {
        container.invalidate(activeHabitsWithStreaksProvider);
        await container.read(activeHabitsWithStreaksProvider.future);
      }

      final latencies = <Duration>[];
      final controllerDurations = <Duration>[];

      for (var iteration = 0; iteration < 10; iteration++) {
        if (iteration > 0) clock.advanceDays(1);
        container.invalidate(activeHabitsWithStreaksProvider);
        await container.read(activeHabitsWithStreaksProvider.future);

        final emitted = Completer<Duration>();
        final stopwatch = Stopwatch()..start();
        final iterationSub = container.listen(activeHabitsWithStreaksProvider, (
          _,
          next,
        ) {
          final items = next.asData?.value;
          if (emitted.isCompleted || items == null) return;
          final item = items
              .where((entry) => entry.habit.id == target.id)
              .firstOrNull;
          if (item != null && item.snapshot.isCompletedToday) {
            emitted.complete(stopwatch.elapsed);
          }
        });

        final checkInFuture = controller.checkInToday(habitId: target.id);
        final latency = await emitted.future;
        await checkInFuture;
        final controllerDuration = stopwatch.elapsed;
        iterationSub.close();

        latencies.add(latency);
        controllerDurations.add(controllerDuration);
      }

      double avgMs(Iterable<Duration> values) =>
          values.map((d) => d.inMicroseconds).reduce((a, b) => a + b) /
          values.length /
          1000;
      final maxLatency = latencies
          .map((d) => d.inMicroseconds)
          .reduce((a, b) => a > b ? a : b) /
          1000;
      final avgLatency = avgMs(latencies);
      final avgController = avgMs(controllerDurations);
      final sortedLatencies = latencies.toList()
        ..sort((a, b) => a.inMicroseconds.compareTo(b.inMicroseconds));
      final medianLatency =
          sortedLatencies[sortedLatencies.length ~/ 2].inMicroseconds / 1000;
      stdout.writeln(
        'Check-in -> activeHabitsWithStreaksProvider emission '
        '(3 habits, 60+ days history): median '
        '${medianLatency.toStringAsFixed(2)} ms, avg '
        '${avgLatency.toStringAsFixed(2)} ms, max '
        '${maxLatency.toStringAsFixed(2)} ms '
        '(controller avg ${avgController.toStringAsFixed(2)} ms) '
        'samples=${latencies.map((d) => (d.inMicroseconds / 1000).toStringAsFixed(2)).toList()}',
      );

      // Spec 001 NFR: Today Dashboard stream updates within one 16ms frame.
      // Assert central tendency (median + average) because `flutter test` runs
      // multiple test files concurrently and wall-clock outliers from OS
      // scheduling/GC are not user-visible per-tap latency.
      expect(
        medianLatency,
        lessThan(16),
        reason: 'Median Today Dashboard stream update must stay within 16ms',
      );
      expect(
        avgLatency,
        lessThan(16),
        reason: 'Average Today Dashboard stream update must stay within 16ms',
      );
    },
  );
}
