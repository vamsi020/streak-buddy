import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/database/database_provider.dart';
import '../../../domain/models/habit_models.dart';
import '../../../domain/models/local_date.dart';
import '../../../domain/streak_engine/streak_engine.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../../check_ins/data/check_in_repository.dart';
import '../data/habit_repository.dart';

/// Combined view model pairing a [Habit] with its live [StreakSnapshot],
/// deterministic [appliedShieldUsages], and optional [todayCheckIn].
final class HabitWithStreak {
  /// The persisted habit configuration and metadata.
  final Habit habit;

  /// Deterministic streak metrics evaluated as of `clock.todayLocalDate()`.
  final StreakSnapshot snapshot;

  /// Complete deterministic list of shields consumed across history.
  final List<ShieldUsageRecord> appliedShieldUsages;

  /// Active check-in record for `clock.todayLocalDate()`, or `null` if not yet
  /// completed today.
  final CheckIn? todayCheckIn;

  const HabitWithStreak({
    required this.habit,
    required this.snapshot,
    required this.appliedShieldUsages,
    required this.todayCheckIn,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is HabitWithStreak &&
            other.habit == habit &&
            other.snapshot == snapshot &&
            _listEquals(other.appliedShieldUsages, appliedShieldUsages) &&
            other.todayCheckIn == todayCheckIn);
  }

  @override
  int get hashCode => Object.hash(
    habit,
    snapshot,
    Object.hashAll(appliedShieldUsages),
    todayCheckIn,
  );

  @override
  String toString() =>
      'HabitWithStreak(habit: ${habit.id}, snapshot: $snapshot, '
      'todayCheckIn: ${todayCheckIn?.id})';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Provides [HabitRepository] wired to [appDatabaseProvider] and
/// [localDateClockProvider].
final habitRepositoryProvider = Provider<HabitRepository>((ref) {
  return HabitRepository(
    database: ref.watch(appDatabaseProvider),
    clock: ref.watch(localDateClockProvider),
  );
});

/// Streams all active (non-deleted, non-archived) habits ordered by
/// `created_at ASC`.
final activeHabitsProvider = StreamProvider<List<Habit>>((ref) {
  return ref.watch(habitRepositoryProvider).watchActiveHabits();
});

/// Streams all archived (non-deleted) habits ordered by `archived_at DESC`.
final archivedHabitsProvider = StreamProvider<List<Habit>>((ref) {
  return ref.watch(habitRepositoryProvider).watchArchivedHabits();
});

/// Persisted archive intervals for a habit, mapped to local calendar dates.
final pauseRangesForHabitProvider =
    FutureProvider.family<List<PauseRange>, String>((ref, habitId) {
      return ref.watch(habitRepositoryProvider).getPauseRanges(habitId);
    });

/// Streams a single non-deleted habit by `habitId`, or `null` if absent or
/// soft-deleted.
final habitByIdProvider = StreamProvider.family<Habit?, String>((ref, habitId) {
  return ref.watch(habitRepositoryProvider).watchHabitById(habitId);
});

/// Reactive provider for the Today Dashboard combining active habits, active
/// check-ins, and persisted shield usages with [StreakEngine.evaluate].
final activeHabitsWithStreaksProvider = FutureProvider<List<HabitWithStreak>>((
  ref,
) async {
  final habitsFuture = ref.watch(activeHabitsProvider.future);
  final checkInsFuture = ref.watch(allActiveCheckInsProvider.future);
  final shieldsFuture = ref.watch(allShieldUsagesProvider.future);
  final today = ref.watch(localDateClockProvider).todayLocalDate();

  final habits = await habitsFuture;
  final checkIns = await checkInsFuture;
  final shieldsByHabit = await shieldsFuture;
  final pausesByHabit = <String, List<PauseRange>>{};
  for (final habit in habits) {
    pausesByHabit[habit.id] = await ref.watch(
      pauseRangesForHabitProvider(habit.id).future,
    );
  }

  final checkInsByHabit = <String, List<CheckIn>>{};
  for (final checkIn in checkIns) {
    checkInsByHabit
        .putIfAbsent(checkIn.habitId, () => <CheckIn>[])
        .add(checkIn);
  }

  return List<HabitWithStreak>.unmodifiable([
    for (final habit in habits)
      _buildHabitWithStreak(
        habit: habit,
        checkIns: checkInsByHabit[habit.id] ?? const [],
        existingShieldUsages: shieldsByHabit[habit.id] ?? const [],
        today: today,
        pauseRanges: pausesByHabit[habit.id] ?? const [],
      ),
  ]);
});

/// Reactive provider for the Habit Detail screen combining a single habit, its
/// active check-ins, and persisted shield usages with [StreakEngine.evaluate].
final habitWithStreakProvider = FutureProvider.family<HabitWithStreak?, String>(
  (ref, habitId) async {
    final habitFuture = ref.watch(habitByIdProvider(habitId).future);
    final checkInsFuture = ref.watch(checkInsForHabitProvider(habitId).future);
    final shieldsFuture = ref.watch(
      shieldUsagesForHabitProvider(habitId).future,
    );
    final pausesFuture = ref.watch(pauseRangesForHabitProvider(habitId).future);
    final today = ref.watch(localDateClockProvider).todayLocalDate();

    final habit = await habitFuture;
    if (habit == null) {
      return null;
    }

    final checkIns = await checkInsFuture;
    final existingShieldUsages = await shieldsFuture;
    final pauseRanges = await pausesFuture;
    final LocalDate effectiveToday;
    if (habit.archivedAt == null) {
      effectiveToday = today;
    } else {
      final latestOpenPause = pauseRanges
          .where((range) => range.endDate == null)
          .lastOrNull;
      if (latestOpenPause == null) {
        throw StateError('Archived habit ${habit.id} has no open pause period.');
      }
      effectiveToday = latestOpenPause.startDate;
    }

    return _buildHabitWithStreak(
      habit: habit,
      checkIns: checkIns,
      existingShieldUsages: existingShieldUsages,
      today: effectiveToday,
      pauseRanges: pauseRanges,
    );
  },
);

HabitWithStreak _buildHabitWithStreak({
  required Habit habit,
  required List<CheckIn> checkIns,
  required List<ShieldUsageRecord> existingShieldUsages,
  required LocalDate today,
  List<PauseRange> pauseRanges = const [],
}) {
  CheckIn? todayCheckIn;
  final dates = <LocalDate>[];
  for (final checkIn in checkIns) {
    dates.add(checkIn.localDate);
    if (checkIn.localDate == today) {
      todayCheckIn = checkIn;
    }
  }

  final evaluation = StreakEngine.evaluate(
    habit: habit.toHabitConfig(),
    activeCheckInDates: dates,
    existingShieldUsages: existingShieldUsages,
    todayLocalDate: today,
    pauseRanges: pauseRanges,
  );

  return HabitWithStreak(
    habit: habit,
    snapshot: evaluation.snapshot,
    appliedShieldUsages: evaluation.appliedShieldUsages,
    todayCheckIn: todayCheckIn,
  );
}
