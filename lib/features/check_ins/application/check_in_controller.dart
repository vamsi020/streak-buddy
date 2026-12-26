import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/clock/local_date_clock.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../domain/badges/badge_evaluator.dart';
import '../../../domain/models/habit_models.dart';
import '../../../domain/models/local_date.dart';
import '../../../domain/streak_engine/streak_engine.dart';
import '../../badges/application/badge_providers.dart';
import '../../badges/data/badge_repository.dart';
import '../../habits/data/habit_repository.dart';
import '../data/check_in_repository.dart';

/// Result of reconciling streak snapshots, shield usages, and milestone badges
/// across all non-deleted habits.
final class ReconcileResult {
  /// Latest [StreakEvaluationResult] keyed by `habit_id`.
  final Map<String, StreakEvaluationResult> evaluationsByHabitId;

  /// Shield usages newly persisted during this reconciliation pass, keyed by
  /// `habit_id`.
  final Map<String, List<ShieldUsageRecord>> newlyPersistedShieldsByHabitId;

  /// Milestone badges newly unlocked and persisted during this pass.
  final List<BadgeUnlock> newlyUnlockedBadges;

  const ReconcileResult({
    required this.evaluationsByHabitId,
    required this.newlyPersistedShieldsByHabitId,
    required this.newlyUnlockedBadges,
  });
}

/// Combined outcome of a [CheckInController.checkInToday] call.
final class CheckInOutcome {
  /// The created, updated, or resurrected today check-in.
  final CheckIn checkIn;

  /// Latest [StreakEvaluationResult] for the checked-in habit.
  final StreakEvaluationResult evaluation;

  /// Any milestone badges newly unlocked by this check-in.
  final List<BadgeUnlock> newlyUnlockedBadges;

  const CheckInOutcome({
    required this.checkIn,
    required this.evaluation,
    required this.newlyUnlockedBadges,
  });
}

/// Orchestrates check-ins, same-day undo, note updates, automatic shield
/// persistence, and monotonic milestone badge unlocking inside atomic Drift
/// transactions.
class CheckInController {
  final AppDatabase _db;
  final LocalDateClock _clock;
  final CheckInRepository _checkInRepository;
  final BadgeRepository _badgeRepository;
  final Uuid _uuid;

  CheckInController({
    required AppDatabase database,
    required this._clock,
    required this._checkInRepository,
    required this._badgeRepository,
    Uuid? uuid,
  }) : _db = database,
       _uuid = uuid ?? const Uuid();

  /// Checks in [habitId] for today, reconciles shields and `shields_remaining`,
  /// and unlocks any newly earned milestone badges atomically.
  Future<CheckInOutcome> checkInToday({required String habitId, String? note}) {
    return _db.transaction(() async {
      final checkIn = await _checkInRepository.checkInToday(
        habitId: habitId,
        note: note,
      );
      final reconciled = await reconcileAllHabits();
      return CheckInOutcome(
        checkIn: checkIn,
        evaluation: reconciled.evaluationsByHabitId[habitId]!,
        newlyUnlockedBadges: reconciled.newlyUnlockedBadges,
      );
    });
  }

  /// Soft-deletes today's check-in for [habitId] and reconciles cached shield
  /// balances atomically.
  ///
  /// Strictly preserves monotonic badge unlocks (never deletes from
  /// `badge_unlocks`).
  Future<void> undoCheckInToday({required String habitId}) {
    return _db.transaction(() async {
      await _checkInRepository.undoCheckInToday(habitId: habitId);
      await reconcileAllHabits();
    });
  }

  /// Updates (or clears) the optional note on today's active check-in for
  /// [habitId].
  Future<CheckIn> updateTodayNote({required String habitId, String? note}) {
    return _checkInRepository.updateTodayNote(habitId: habitId, note: note);
  }

  /// Evaluates [StreakEngine.evaluate] across all non-deleted habits as of
  /// `clock.todayLocalDate()`, persists any `newlyAppliedShieldUsages` into
  /// `shield_usages` + `sync_outbox`, updates `habits.shields_remaining` +
  /// `sync_outbox` when changed, and unlocks any newly earned milestone badges
  /// via [BadgeEvaluator.evaluateNewUnlocks] into `badge_unlocks` +
  /// `sync_outbox` atomically.
  ///
  /// Safe to call repeatedly (idempotent when no new shields or badges apply).
  Future<ReconcileResult> reconcileAllHabits() {
    return _db.transaction(() async {
      final today = _clock.todayLocalDate();
      final nowIso = _clock.nowUtc().toUtc().toIso8601String();

      final habitRows = await (_db.select(
        _db.habits,
      )..where((h) => h.deletedAt.isNull() & h.archivedAt.isNull())).get();

      if (habitRows.isEmpty) {
        return const ReconcileResult(
          evaluationsByHabitId: {},
          newlyPersistedShieldsByHabitId: {},
          newlyUnlockedBadges: [],
        );
      }

      final activeCheckInRows = await (_db.select(
        _db.checkIns,
      )..where((c) => c.deletedAt.isNull())).get();
      final checkInDatesByHabitId = <String, List<LocalDate>>{};
      for (final row in activeCheckInRows) {
        checkInDatesByHabitId
            .putIfAbsent(row.habitId, () => <LocalDate>[])
            .add(LocalDate.parse(row.localDate));
      }

      final shieldRows = await _db.select(_db.shieldUsages).get();
      final existingShieldsByHabitId = <String, List<ShieldUsageRecord>>{};
      final existingCoveredKeys = <String>{};
      for (final row in shieldRows) {
        existingCoveredKeys.add('${row.habitId}|${row.coveredDate}');
        existingShieldsByHabitId
            .putIfAbsent(row.habitId, () => <ShieldUsageRecord>[])
            .add(
              ShieldUsageRecord(
                coveredDate: LocalDate.parse(row.coveredDate),
                reason: ShieldUsageReason.fromWireValue(row.reason),
              ),
            );
      }

      final evaluationsByHabitId = <String, StreakEvaluationResult>{};
      final newlyPersistedShieldsByHabitId =
          <String, List<ShieldUsageRecord>>{};

      for (final row in habitRows) {
        final habit = Habit.fromRow(row);
        final pauseRows = await (_db.select(
          _db.habitPausePeriods,
        )..where((p) => p.habitId.equals(habit.id))).get();
        final pauseRanges = pauseRows
            .map(
              (row) => PauseRange(
                startDate: LocalDate.parse(row.startDate),
                endDate: row.endDate == null
                    ? null
                    : LocalDate.parse(row.endDate!),
              ),
            )
            .toList(growable: false);
        final evaluation = StreakEngine.evaluate(
          habit: habit.toHabitConfig(),
          activeCheckInDates: checkInDatesByHabitId[habit.id] ?? const [],
          existingShieldUsages: existingShieldsByHabitId[habit.id] ?? const [],
          todayLocalDate: today,
          pauseRanges: pauseRanges,
        );
        evaluationsByHabitId[habit.id] = evaluation;

        final expectedShieldKeys = evaluation.appliedShieldUsages
            .map(
              (usage) =>
                  '${usage.coveredDate.toIsoString()}|${usage.reason.wireValue}',
            )
            .toSet();
        final staleRows = await (_db.select(
          _db.shieldUsages,
        )..where((s) => s.habitId.equals(habit.id))).get();
        for (final stale in staleRows) {
          final key = '${stale.coveredDate}|${stale.reason}';
          if (expectedShieldKeys.contains(key)) continue;
          await (_db.delete(
            _db.shieldUsages,
          )..where((s) => s.id.equals(stale.id))).go();
          await _db
              .into(_db.syncOutbox)
              .insert(
                SyncOutboxCompanion.insert(
                  id: _uuid.v4(),
                  entityType: 'shield_usage',
                  entityId: stale.id,
                  operation: 'delete',
                  payloadJson: jsonEncode(<String, Object?>{
                    'id': stale.id,
                    'habit_id': stale.habitId,
                    'covered_date': stale.coveredDate,
                    'reason': stale.reason,
                    'created_at': stale.createdAt,
                  }),
                  createdAt: nowIso,
                ),
              );
          existingCoveredKeys.remove('${habit.id}|${stale.coveredDate}');
        }

        if (evaluation.newlyAppliedShieldUsages.isNotEmpty) {
          final persistedForHabit = <ShieldUsageRecord>[];
          for (final usage in evaluation.newlyAppliedShieldUsages) {
            final coveredIso = usage.coveredDate.toIsoString();
            final key = '${habit.id}|$coveredIso';
            final matchingExisting =
                await (_db.select(_db.shieldUsages)..where(
                      (s) =>
                          s.habitId.equals(habit.id) &
                          s.coveredDate.equals(coveredIso),
                    ))
                    .getSingleOrNull();
            if (matchingExisting != null) {
              continue;
            }
            existingCoveredKeys.add(key);

            final shieldId = _uuid.v4();
            await _db
                .into(_db.shieldUsages)
                .insert(
                  ShieldUsagesCompanion.insert(
                    id: shieldId,
                    habitId: habit.id,
                    coveredDate: coveredIso,
                    reason: usage.reason.wireValue,
                    createdAt: nowIso,
                  ),
                );

            await _db
                .into(_db.syncOutbox)
                .insert(
                  SyncOutboxCompanion.insert(
                    id: _uuid.v4(),
                    entityType: 'shield_usage',
                    entityId: shieldId,
                    operation: 'upsert',
                    payloadJson: jsonEncode(<String, Object?>{
                      'id': shieldId,
                      'habit_id': habit.id,
                      'covered_date': coveredIso,
                      'reason': usage.reason.wireValue,
                      'created_at': nowIso,
                    }),
                    createdAt: nowIso,
                  ),
                );

            persistedForHabit.add(usage);
          }

          if (persistedForHabit.isNotEmpty) {
            newlyPersistedShieldsByHabitId[habit.id] =
                List<ShieldUsageRecord>.unmodifiable(persistedForHabit);
          }
        }

        if (habit.shieldsRemaining != evaluation.snapshot.shieldsRemaining) {
          await (_db.update(
            _db.habits,
          )..where((h) => h.id.equals(habit.id))).write(
            HabitsCompanion(
              shieldsRemaining: Value(evaluation.snapshot.shieldsRemaining),
              updatedAt: Value(nowIso),
            ),
          );

          final updatedRow = await (_db.select(
            _db.habits,
          )..where((h) => h.id.equals(habit.id))).getSingle();
          final updatedHabit = Habit.fromRow(updatedRow);

          await _db
              .into(_db.syncOutbox)
              .insert(
                SyncOutboxCompanion.insert(
                  id: _uuid.v4(),
                  entityType: 'habit',
                  entityId: updatedHabit.id,
                  operation: 'upsert',
                  payloadJson: jsonEncode(updatedHabit.toOutboxPayload()),
                  createdAt: nowIso,
                ),
              );
        }
      }

      final existingBadgeRows = await _db.select(_db.badgeUnlocks).get();
      final alreadyUnlockedIds = <String>{
        for (final badge in existingBadgeRows) badge.badgeId,
      };

      final candidates = BadgeEvaluator.evaluateNewUnlocks(
        evaluationsByHabitId: evaluationsByHabitId,
        alreadyUnlockedBadgeIds: alreadyUnlockedIds,
      );

      final newlyUnlockedBadges = await _badgeRepository.persistNewUnlocks(
        candidates,
      );

      return ReconcileResult(
        evaluationsByHabitId: Map<String, StreakEvaluationResult>.unmodifiable(
          evaluationsByHabitId,
        ),
        newlyPersistedShieldsByHabitId:
            Map<String, List<ShieldUsageRecord>>.unmodifiable(
              newlyPersistedShieldsByHabitId,
            ),
        newlyUnlockedBadges: newlyUnlockedBadges,
      );
    });
  }
}

/// Provides [CheckInRepository] wired to [appDatabaseProvider] and
/// [localDateClockProvider].
final checkInRepositoryProvider = Provider<CheckInRepository>((ref) {
  return CheckInRepository(
    database: ref.watch(appDatabaseProvider),
    clock: ref.watch(localDateClockProvider),
  );
});

/// Streams active check-ins for a specific habit ordered by `local_date DESC`.
final checkInsForHabitProvider = StreamProvider.family<List<CheckIn>, String>((
  ref,
  habitId,
) {
  return ref.watch(checkInRepositoryProvider).watchCheckInsForHabit(habitId);
});

/// Streams all active check-ins across all habits ordered by `local_date DESC`.
final allActiveCheckInsProvider = StreamProvider<List<CheckIn>>((ref) {
  return ref.watch(checkInRepositoryProvider).watchAllActiveCheckIns();
});

/// Streams persisted shield usages for a specific habit ordered by
/// `covered_date DESC`.
final shieldUsagesForHabitProvider =
    StreamProvider.family<List<ShieldUsageRecord>, String>((ref, habitId) {
      return ref
          .watch(checkInRepositoryProvider)
          .watchShieldUsagesForHabit(habitId);
    });

/// Streams all persisted shield usages grouped by `habit_id`.
final allShieldUsagesProvider =
    StreamProvider<Map<String, List<ShieldUsageRecord>>>((ref) {
      return ref.watch(checkInRepositoryProvider).watchAllShieldUsagesByHabit();
    });

/// Provides [CheckInController] wired to [appDatabaseProvider],
/// [localDateClockProvider], [checkInRepositoryProvider], and
/// [badgeRepositoryProvider].
final checkInControllerProvider = Provider<CheckInController>((ref) {
  return CheckInController(
    database: ref.watch(appDatabaseProvider),
    clock: ref.watch(localDateClockProvider),
    checkInRepository: ref.watch(checkInRepositoryProvider),
    badgeRepository: ref.watch(badgeRepositoryProvider),
  );
});
