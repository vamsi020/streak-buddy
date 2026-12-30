import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../domain/models/habit_models.dart';
import '../../../domain/models/local_date.dart';
import '../../../domain/sync/sync_contracts.dart';
import 'outbox_store.dart';
import 'sync_transport.dart';

/// A canonical entity snapshot returned by `sync_push` (`applied` or
/// `duplicate`) ready to be merged into local SQLite state.
final class CanonicalPushSnapshot {
  final SyncEntityType entityType;
  final String entityId;
  final SyncOperation operation;
  final DateTime eventCreatedAt;
  final Map<String, Object?> payload;

  const CanonicalPushSnapshot({
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.eventCreatedAt,
    required this.payload,
  });
}

/// Summary returned by [PullStore.applyStagedPull].
final class PullApplyResult {
  /// Number of staged rows (including profile) that modified local SQLite.
  final int appliedCount;

  /// Number of compensating outbox intents enqueued (e.g. stale open pause
  /// normalization).
  final int compensatingIntentCount;

  const PullApplyResult({
    required this.appliedCount,
    required this.compensatingIntentCount,
  });
}

/// Transactionally applies staged `sync_pull` pages and `sync_push` canonical
/// snapshots into local Drift tables using [SyncMergeRules].
///
/// Enforces:
/// - Dependency order: `profile` / `habit` → `habit_pause_period` →
///   `check_in` → `shield_usage` / `badge_unlock`.
/// - Protection of local rows that have dead-lettered or pending unpushed
///   outbox events.
/// - Clean canonical `id` replacement for `check_in` (`habit_id`, `local_date`)
///   and `shield_usage` (`habit_id`, `covered_date`).
/// - Atomic `cloud_account` metadata updates and optional in-transaction
///   reconciliation hook.
class PullStore {
  final AppDatabase _db;
  final OutboxStore _outboxStore;

  const PullStore({
    required AppDatabase database,
    required this._outboxStore,
  }) : _db = database;

  /// Reads the singleton `cloud_account` row (`id = 'local'`), returning `null`
  /// if it has not been initialized yet.
  Future<CloudAccountRow?> readCloudAccount() {
    return (_db.select(
      _db.cloudAccount,
    )..where((t) => t.id.equals('local'))).getSingleOrNull();
  }

  /// Ensures the singleton `cloud_account` row (`id = 'local'`) exists and
  /// returns it.
  Future<CloudAccountRow> ensureCloudAccount(DateTime nowUtc) async {
    final existing = await readCloudAccount();
    if (existing != null) return existing;

    final nowIso = nowUtc.toUtc().toIso8601String();
    await _db
        .into(_db.cloudAccount)
        .insert(
          CloudAccountCompanion.insert(
            id: const Value('local'),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    return (await readCloudAccount())!;
  }

  /// Updates sync cursor / status metadata on the singleton `cloud_account`
  /// row without touching unrelated account fields.
  Future<void> updateSyncMetadata({
    required DateTime nowUtc,
    int? lastPulledRev,
    DateTime? lastSyncedAt,
    String? lastSyncError,
    bool clearLastSyncError = false,
  }) async {
    await ensureCloudAccount(nowUtc);
    final nowIso = nowUtc.toUtc().toIso8601String();
    final sanitizedError =
        lastSyncError == null ? null : sanitizeSyncMessage(lastSyncError);

    await (_db.update(
      _db.cloudAccount,
    )..where((t) => t.id.equals('local'))).write(
      CloudAccountCompanion(
        lastPulledRev:
            lastPulledRev != null ? Value(lastPulledRev) : const Value.absent(),
        lastSyncedAt: lastSyncedAt != null
            ? Value(lastSyncedAt.toUtc().toIso8601String())
            : const Value.absent(),
        lastSyncError: clearLastSyncError
            ? const Value(null)
            : (sanitizedError != null
                  ? Value(sanitizedError)
                  : const Value.absent()),
        updatedAt: Value(nowIso),
      ),
    );
  }

  /// Applies canonical snapshots returned by `sync_push` (`applied` /
  /// `duplicate`) inside a single Drift transaction, respecting dependency
  /// order and protecting entities that still have pending or dead-letter
  /// outbox events.
  Future<int> applyCanonicalSnapshots(
    List<CanonicalPushSnapshot> snapshots, {
    required DateTime nowUtc,
  }) async {
    if (snapshots.isEmpty) return 0;

    return _db.transaction(() async {
      final deadKeys = await _outboxStore.deadLetterEntityKeys();
      final pendingKeys = await _outboxStore.pendingEntityKeys();
      final protectedKeys = <(String, String)>{...deadKeys, ...pendingKeys};

      final profiles = <CanonicalPushSnapshot>[];
      final habits = <CanonicalPushSnapshot>[];
      final pauses = <CanonicalPushSnapshot>[];
      final checkIns = <CanonicalPushSnapshot>[];
      final shields = <CanonicalPushSnapshot>[];
      final badges = <CanonicalPushSnapshot>[];

      for (final snap in snapshots) {
        switch (snap.entityType) {
          case SyncEntityType.profile:
            profiles.add(snap);
          case SyncEntityType.habit:
            habits.add(snap);
          case SyncEntityType.habitPausePeriod:
            pauses.add(snap);
          case SyncEntityType.checkIn:
            checkIns.add(snap);
          case SyncEntityType.shieldUsage:
            shields.add(snap);
          case SyncEntityType.badgeUnlock:
            badges.add(snap);
        }
      }

      var applied = 0;
      var compensatingCount = 0;
      final touchedHabitIds = <String>{};

      for (final snap in profiles) {
        if (_isProfileProtected(protectedKeys)) continue;
        final decoded = _tryDecodeProfile(snap.payload);
        if (decoded == null) continue;
        if (await _applyProfile(decoded, nowUtc)) {
          applied++;
        }
      }

      for (final snap in habits) {
        if (protectedKeys.contains((
          SyncEntityType.habit.wireValue,
          snap.entityId,
        ))) {
          continue;
        }
        final decoded = _tryDecodeHabit(snap.payload);
        if (decoded == null) continue;
        touchedHabitIds.add(decoded.id);
        if (await _applyHabit(decoded, snap.operation, snap.eventCreatedAt)) {
          applied++;
        }
      }

      for (final snap in pauses) {
        if (protectedKeys.contains((
          SyncEntityType.habitPausePeriod.wireValue,
          snap.entityId,
        ))) {
          continue;
        }
        final decoded = _tryDecodePause(snap.payload);
        if (decoded == null) continue;
        touchedHabitIds.add(decoded.habitId);
        final outcome = await _applyPause(decoded, nowUtc);
        if (outcome.changed) applied++;
        compensatingCount += outcome.compensatingCount;
      }

      for (final habitId in touchedHabitIds) {
        final norm = await _normalizeOpenPauses(
          habitId,
          protectedKeys,
          nowUtc,
        );
        applied += norm.changedCount;
        compensatingCount += norm.compensatingCount;
      }

      for (final snap in checkIns) {
        if (protectedKeys.contains((
          SyncEntityType.checkIn.wireValue,
          snap.entityId,
        ))) {
          continue;
        }
        final decoded = _tryDecodeCheckIn(snap.payload);
        if (decoded == null) continue;
        if (await _applyCheckIn(
          decoded,
          snap.operation,
          snap.eventCreatedAt,
          protectedKeys,
        )) {
          applied++;
        }
      }

      for (final snap in shields) {
        if (protectedKeys.contains((
          SyncEntityType.shieldUsage.wireValue,
          snap.entityId,
        ))) {
          continue;
        }
        final decoded = _tryDecodeShield(snap.payload);
        if (decoded == null) continue;
        if (await _applyShield(
          decoded,
          snap.operation,
          snap.eventCreatedAt,
          protectedKeys,
        )) {
          applied++;
        }
      }

      for (final snap in badges) {
        if (protectedKeys.contains((
          SyncEntityType.badgeUnlock.wireValue,
          snap.entityId,
        ))) {
          continue;
        }
        final decoded = _tryDecodeBadge(snap.payload);
        if (decoded == null) continue;
        if (await _applyBadge(decoded)) {
          applied++;
        }
      }

      return applied + compensatingCount;
    });
  }

  /// Applies all staged rows from `sync_pull` inside a single Drift
  /// transaction in dependency order, runs [onBeforeCommit] (used for
  /// `CheckInController.reconcileAllHabits()`), and persists `last_pulled_rev`,
  /// `last_synced_at`, and clears `last_sync_error` atomically.
  Future<PullApplyResult> applyStagedPull({
    required List<SyncPullRow> rows,
    required Map<String, Object?>? profile,
    required int nextSinceRev,
    required DateTime nowUtc,
    DateTime? lastSyncedAt,
    String? lastSyncError,
    bool clearLastSyncError = false,
    Future<void> Function()? onBeforeCommit,
  }) async {
    return _db.transaction(() async {
      final deadKeys = await _outboxStore.deadLetterEntityKeys();
      final pendingKeys = await _outboxStore.pendingEntityKeys();
      final protectedKeys = <(String, String)>{...deadKeys, ...pendingKeys};

      final habits = <SyncPullRow>[];
      final pauses = <SyncPullRow>[];
      final checkIns = <SyncPullRow>[];
      final shields = <SyncPullRow>[];
      final badges = <SyncPullRow>[];
      final inlineProfiles = <SyncPullRow>[];

      for (final row in rows) {
        switch (row.entityType) {
          case 'profile':
            inlineProfiles.add(row);
          case 'habit':
            habits.add(row);
          case 'habit_pause_period':
            pauses.add(row);
          case 'check_in':
            checkIns.add(row);
          case 'shield_usage':
            shields.add(row);
          case 'badge_unlock':
            badges.add(row);
          default:
            // Forward-compatibility: ignore unknown entity types on pull.
            break;
        }
      }

      var appliedCount = 0;
      var compensatingIntentCount = 0;
      final touchedHabitIds = <String>{};

      // 1. Profiles first.
      if (!_isProfileProtected(protectedKeys)) {
        for (final row in inlineProfiles) {
          final decoded = _tryDecodeProfile(row.payload);
          if (decoded == null) continue;
          if (await _applyProfile(decoded, nowUtc)) {
            appliedCount++;
          }
        }
        if (profile != null) {
          final decoded = _tryDecodeProfile(profile);
          if (decoded != null && await _applyProfile(decoded, nowUtc)) {
            appliedCount++;
          }
        }
      }

      // 2. Habits.
      for (final row in habits) {
        final decoded = _tryDecodeHabit(row.payload);
        if (decoded == null) continue;
        if (protectedKeys.contains((
          SyncEntityType.habit.wireValue,
          decoded.id,
        ))) {
          continue;
        }
        touchedHabitIds.add(decoded.id);
        final operation = decoded.deletedAt != null
            ? SyncOperation.delete
            : SyncOperation.upsert;
        if (await _applyHabit(decoded, operation, decoded.updatedAt)) {
          appliedCount++;
        }
      }

      // 3. Habit pause periods + stale open pause normalization.
      for (final row in pauses) {
        final decoded = _tryDecodePause(row.payload);
        if (decoded == null) continue;
        if (protectedKeys.contains((
          SyncEntityType.habitPausePeriod.wireValue,
          decoded.id,
        ))) {
          continue;
        }
        touchedHabitIds.add(decoded.habitId);
        final outcome = await _applyPause(decoded, nowUtc);
        if (outcome.changed) appliedCount++;
        compensatingIntentCount += outcome.compensatingCount;
      }

      for (final habitId in touchedHabitIds) {
        final norm = await _normalizeOpenPauses(
          habitId,
          protectedKeys,
          nowUtc,
        );
        appliedCount += norm.changedCount;
        compensatingIntentCount += norm.compensatingCount;
      }

      // 4. Check-ins.
      for (final row in checkIns) {
        final decoded = _tryDecodeCheckIn(row.payload);
        if (decoded == null) continue;
        if (protectedKeys.contains((
          SyncEntityType.checkIn.wireValue,
          decoded.id,
        ))) {
          continue;
        }
        final operation = decoded.deletedAt != null
            ? SyncOperation.delete
            : SyncOperation.upsert;
        if (await _applyCheckIn(
          decoded,
          operation,
          decoded.updatedAt,
          protectedKeys,
        )) {
          appliedCount++;
        }
      }

      // 5. Shield usages.
      for (final row in shields) {
        final decoded = _tryDecodeShield(row.payload);
        if (decoded == null) continue;
        if (protectedKeys.contains((
          SyncEntityType.shieldUsage.wireValue,
          decoded.id,
        ))) {
          continue;
        }
        final operation = decoded.deletedAt != null
            ? SyncOperation.delete
            : SyncOperation.upsert;
        final eventTime = decoded.deletedAt ?? decoded.createdAt;
        if (await _applyShield(decoded, operation, eventTime, protectedKeys)) {
          appliedCount++;
        }
      }

      // 6. Badge unlocks.
      for (final row in badges) {
        final decoded = _tryDecodeBadge(row.payload);
        if (decoded == null) continue;
        if (protectedKeys.contains((
          SyncEntityType.badgeUnlock.wireValue,
          decoded.badgeId,
        ))) {
          continue;
        }
        if (await _applyBadge(decoded)) {
          appliedCount++;
        }
      }

      // 7. Reconcile inside the same transaction so derived shields/badges and
      // compensating outbox events commit atomically with the pulled rows.
      if (onBeforeCommit != null) {
        await onBeforeCommit();
      }

      // 8. Persist pull cursor and sync status metadata.
      await updateSyncMetadata(
        nowUtc: nowUtc,
        lastPulledRev: nextSinceRev,
        lastSyncedAt: lastSyncedAt,
        lastSyncError: lastSyncError,
        clearLastSyncError: clearLastSyncError,
      );

      return PullApplyResult(
        appliedCount: appliedCount,
        compensatingIntentCount: compensatingIntentCount,
      );
    });
  }

  bool _isProfileProtected(Set<(String, String)> protectedKeys) {
    for (final key in protectedKeys) {
      if (key.$1 == SyncEntityType.profile.wireValue) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _habitExists(String habitId) async {
    final row = await (_db.select(
      _db.habits,
    )..where((t) => t.id.equals(habitId))).getSingleOrNull();
    return row != null;
  }

  Future<bool> _applyProfile(
    ProfileWirePayload incoming,
    DateTime nowUtc,
  ) async {
    final account = await ensureCloudAccount(nowUtc);
    // Callers already enforce `_isProfileProtected(protectedKeys)` so any
    // pending or dead-lettered local `profile` outbox event blocks remote
    // overwrites. When unprotected, the server snapshot is authoritative even
    // if `cloud_account.updated_at` was bumped by routine `updateSyncMetadata`
    // calls or if `sync_pull.profile` omitted `updated_at`.
    if (account.visibilityTier == incoming.visibilityTier.wireValue) {
      return false;
    }

    final effectiveUpdatedAt =
        incoming.updatedAt.millisecondsSinceEpoch > 0
            ? incoming.updatedAt.toUtc()
            : nowUtc.toUtc();
    await (_db.update(
      _db.cloudAccount,
    )..where((t) => t.id.equals('local'))).write(
      CloudAccountCompanion(
        visibilityTier: Value(incoming.visibilityTier.wireValue),
        updatedAt: Value(effectiveUpdatedAt.toIso8601String()),
      ),
    );
    return true;
  }

  Future<bool> _applyHabit(
    HabitWirePayload incoming,
    SyncOperation operation,
    DateTime eventCreatedAt,
  ) async {
    final existing = await (_db.select(
      _db.habits,
    )..where((t) => t.id.equals(incoming.id))).getSingleOrNull();
    final local = existing == null ? null : _habitRowToWire(existing);

    final merged = SyncMergeRules.mergeHabit(
      local: local,
      incoming: incoming,
      operation: operation,
      eventCreatedAt: eventCreatedAt,
    );
    if (!merged.didChangeLocal) return false;

    final c = merged.canonical;
    await _db
        .into(_db.habits)
        .insertOnConflictUpdate(
          HabitsCompanion(
            id: Value(c.id),
            title: Value(c.title),
            description: Value(c.description),
            iconKey: Value(c.iconKey),
            colorKey: Value(c.colorKey),
            // `mergeHabit` preserves an existing row's kind; for a new row
            // `c.habitKind` is the incoming (or default standard) kind.
            habitKind: Value(c.habitKind.wireValue),
            frequencyType: Value(c.frequencyType),
            targetDaysPerWeek: Value(c.targetDaysPerWeek),
            restDaysPerWeek: Value(c.restDaysPerWeek),
            initialShields: Value(c.initialShields),
            shieldsRemaining: Value(c.shieldsRemaining),
            createdAt: Value(c.createdAt.toUtc().toIso8601String()),
            updatedAt: Value(c.updatedAt.toUtc().toIso8601String()),
            archivedAt: Value(c.archivedAt?.toUtc().toIso8601String()),
            deletedAt: Value(c.deletedAt?.toUtc().toIso8601String()),
          ),
        );
    return true;
  }

  Future<({bool changed, int compensatingCount})> _applyPause(
    HabitPausePeriodWirePayload incoming,
    DateTime nowUtc,
  ) async {
    if (!await _habitExists(incoming.habitId)) {
      return (changed: false, compensatingCount: 0);
    }
    final habitRow = await (_db.select(
      _db.habits,
    )..where((t) => t.id.equals(incoming.habitId))).getSingle();
    final mergedHabit = _habitRowToWire(habitRow);

    final existing = await (_db.select(
      _db.habitPausePeriods,
    )..where((t) => t.id.equals(incoming.id))).getSingleOrNull();
    final local = existing == null ? null : _pauseRowToWire(existing);

    final MergeResult<HabitPausePeriodWirePayload> merged;
    try {
      merged = SyncMergeRules.mergePausePeriod(
        local: local,
        incoming: incoming,
        mergedHabit: mergedHabit,
      );
    } on SyncException {
      return (changed: false, compensatingCount: 0);
    }

    final c = merged.canonical;
    if (c.deletedAt != null) {
      if (existing != null) {
        await (_db.delete(
          _db.habitPausePeriods,
        )..where((t) => t.id.equals(existing.id))).go();
        return (changed: true, compensatingCount: 0);
      }
      return (changed: false, compensatingCount: 0);
    }

    if (!merged.didChangeLocal) {
      return (changed: false, compensatingCount: 0);
    }

    await _db
        .into(_db.habitPausePeriods)
        .insertOnConflictUpdate(
          HabitPausePeriodsCompanion(
            id: Value(c.id),
            habitId: Value(c.habitId),
            startDate: Value(c.startDate.toIsoString()),
            endDate: Value(c.endDate?.toIsoString()),
            startedAt: Value(c.startedAt.toUtc().toIso8601String()),
            endedAt: Value(c.endedAt?.toUtc().toIso8601String()),
            createdAt: Value(c.createdAt.toUtc().toIso8601String()),
          ),
        );

    for (final intent in merged.compensatingIntents) {
      await _outboxStore.enqueueCompensating(intent, nowUtc);
    }
    return (
      changed: true,
      compensatingCount: merged.compensatingIntents.length,
    );
  }

  Future<({int changedCount, int compensatingCount})> _normalizeOpenPauses(
    String habitId,
    Set<(String, String)> protectedKeys,
    DateTime nowUtc,
  ) async {
    final habitRow = await (_db.select(
      _db.habits,
    )..where((t) => t.id.equals(habitId))).getSingleOrNull();
    if (habitRow == null) {
      return (changedCount: 0, compensatingCount: 0);
    }
    final habit = _habitRowToWire(habitRow);
    if (habit.archivedAt != null) {
      return (changedCount: 0, compensatingCount: 0);
    }

    final pauseRows = await (_db.select(
      _db.habitPausePeriods,
    )..where((t) => t.habitId.equals(habitId))).get();
    if (pauseRows.isEmpty) {
      return (changedCount: 0, compensatingCount: 0);
    }

    final unprotectedWires = <HabitPausePeriodWirePayload>[
      for (final row in pauseRows)
        if (!protectedKeys.contains((
          SyncEntityType.habitPausePeriod.wireValue,
          row.id,
        )))
          _pauseRowToWire(row),
    ];
    if (unprotectedWires.isEmpty) {
      return (changedCount: 0, compensatingCount: 0);
    }

    final normalized = SyncMergeRules.normalizeOpenPausesForHabit(
      habit,
      unprotectedWires,
    );
    if (normalized.compensatingIntents.isEmpty) {
      return (changedCount: 0, compensatingCount: 0);
    }

    for (final intent in normalized.compensatingIntents) {
      final closed = intent.payload as HabitPausePeriodWirePayload;
      await (_db.update(
        _db.habitPausePeriods,
      )..where((t) => t.id.equals(closed.id))).write(
        HabitPausePeriodsCompanion(
          endDate: Value(closed.endDate?.toIsoString()),
          endedAt: Value(closed.endedAt?.toUtc().toIso8601String()),
        ),
      );
      await _outboxStore.enqueueCompensating(intent, nowUtc);
    }

    return (
      changedCount: normalized.compensatingIntents.length,
      compensatingCount: normalized.compensatingIntents.length,
    );
  }

  Future<bool> _applyCheckIn(
    CheckInWirePayload incoming,
    SyncOperation operation,
    DateTime eventCreatedAt,
    Set<(String, String)> protectedKeys,
  ) async {
    if (!await _habitExists(incoming.habitId)) return false;

    final existing =
        await (_db.select(_db.checkIns)..where(
              (t) =>
                  t.habitId.equals(incoming.habitId) &
                  t.localDate.equals(incoming.localDate.toIsoString()),
            ))
            .getSingleOrNull();

    // Protect existing local row if its ID has a pending or dead-letter event,
    // even when the incoming remote row carries a different ID for the same
    // (habit_id, local_date).
    if (existing != null &&
        protectedKeys.contains((
          SyncEntityType.checkIn.wireValue,
          existing.id,
        ))) {
      return false;
    }

    final local = existing == null ? null : _checkInRowToWire(existing);
    final merged = SyncMergeRules.mergeCheckIn(
      local: local,
      incoming: incoming,
      operation: operation,
      eventCreatedAt: eventCreatedAt,
    );
    if (!merged.didChangeLocal) return false;

    final c = merged.canonical;
    if (existing != null && existing.id != c.id) {
      await (_db.delete(
        _db.checkIns,
      )..where((t) => t.id.equals(existing.id))).go();
    }

    await _db
        .into(_db.checkIns)
        .insert(
          CheckInsCompanion(
            id: Value(c.id),
            habitId: Value(c.habitId),
            localDate: Value(c.localDate.toIsoString()),
            note: Value(c.note),
            createdAt: Value(c.createdAt.toUtc().toIso8601String()),
            updatedAt: Value(c.updatedAt.toUtc().toIso8601String()),
            deletedAt: Value(c.deletedAt?.toUtc().toIso8601String()),
          ),
          mode: InsertMode.insertOrReplace,
        );
    return true;
  }

  Future<bool> _applyShield(
    ShieldUsageWirePayload incoming,
    SyncOperation operation,
    DateTime eventCreatedAt,
    Set<(String, String)> protectedKeys,
  ) async {
    if (!await _habitExists(incoming.habitId)) return false;

    final existing =
        await (_db.select(_db.shieldUsages)..where(
              (t) =>
                  t.habitId.equals(incoming.habitId) &
                  t.coveredDate.equals(incoming.coveredDate.toIsoString()),
            ))
            .getSingleOrNull();

    if (existing != null &&
        protectedKeys.contains((
          SyncEntityType.shieldUsage.wireValue,
          existing.id,
        ))) {
      return false;
    }

    final local = existing == null ? null : _shieldRowToWire(existing);
    final merged = SyncMergeRules.mergeShieldUsage(
      local: local,
      incoming: incoming,
      operation: operation,
      eventCreatedAt: eventCreatedAt,
    );

    final c = merged.canonical;
    // Local shield_usages table does not store tombstone rows.
    if (c.deletedAt != null) {
      if (existing != null) {
        await (_db.delete(
          _db.shieldUsages,
        )..where((t) => t.id.equals(existing.id))).go();
        return true;
      }
      return false;
    }

    if (!merged.didChangeLocal) return false;

    if (existing != null && existing.id != c.id) {
      await (_db.delete(
        _db.shieldUsages,
      )..where((t) => t.id.equals(existing.id))).go();
    }

    await _db
        .into(_db.shieldUsages)
        .insert(
          ShieldUsagesCompanion(
            id: Value(c.id),
            habitId: Value(c.habitId),
            coveredDate: Value(c.coveredDate.toIsoString()),
            reason: Value(c.reason),
            createdAt: Value(c.createdAt.toUtc().toIso8601String()),
          ),
          mode: InsertMode.insertOrReplace,
        );
    return true;
  }

  Future<bool> _applyBadge(BadgeUnlockWirePayload incoming) async {
    if (incoming.habitId != null && !await _habitExists(incoming.habitId!)) {
      return false;
    }

    final existing = await (_db.select(
      _db.badgeUnlocks,
    )..where((t) => t.badgeId.equals(incoming.badgeId))).getSingleOrNull();
    final local = existing == null ? null : _badgeRowToWire(existing);

    final merged = SyncMergeRules.mergeBadgeUnlock(
      local: local,
      incoming: incoming,
    );
    if (!merged.didChangeLocal) return false;

    final c = merged.canonical;
    await _db
        .into(_db.badgeUnlocks)
        .insertOnConflictUpdate(
          BadgeUnlocksCompanion(
            badgeId: Value(c.badgeId),
            habitId: Value(c.habitId),
            unlockedAt: Value(c.unlockedAt.toUtc().toIso8601String()),
          ),
        );
    return true;
  }

  HabitWirePayload _habitRowToWire(HabitRow row) => HabitWirePayload(
    id: row.id,
    title: row.title,
    description: row.description,
    iconKey: row.iconKey,
    colorKey: row.colorKey,
    habitKind: HabitKind.parseOrDefault(row.habitKind),
    frequencyType: row.frequencyType,
    targetDaysPerWeek: row.targetDaysPerWeek,
    restDaysPerWeek: row.restDaysPerWeek,
    initialShields: row.initialShields,
    shieldsRemaining: row.shieldsRemaining,
    createdAt: DateTime.parse(row.createdAt).toUtc(),
    updatedAt: DateTime.parse(row.updatedAt).toUtc(),
    archivedAt: row.archivedAt == null
        ? null
        : DateTime.parse(row.archivedAt!).toUtc(),
    deletedAt: row.deletedAt == null
        ? null
        : DateTime.parse(row.deletedAt!).toUtc(),
  );

  HabitPausePeriodWirePayload _pauseRowToWire(HabitPausePeriod row) =>
      HabitPausePeriodWirePayload(
        id: row.id,
        habitId: row.habitId,
        startDate: LocalDate.parse(row.startDate),
        endDate: row.endDate == null ? null : LocalDate.parse(row.endDate!),
        startedAt: DateTime.parse(row.startedAt).toUtc(),
        endedAt: row.endedAt == null
            ? null
            : DateTime.parse(row.endedAt!).toUtc(),
        createdAt: DateTime.parse(row.createdAt).toUtc(),
      );

  CheckInWirePayload _checkInRowToWire(CheckInRow row) => CheckInWirePayload(
    id: row.id,
    habitId: row.habitId,
    localDate: LocalDate.parse(row.localDate),
    note: row.note,
    createdAt: DateTime.parse(row.createdAt).toUtc(),
    updatedAt: DateTime.parse(row.updatedAt).toUtc(),
    deletedAt: row.deletedAt == null
        ? null
        : DateTime.parse(row.deletedAt!).toUtc(),
  );

  ShieldUsageWirePayload _shieldRowToWire(ShieldUsageRow row) =>
      ShieldUsageWirePayload(
        id: row.id,
        habitId: row.habitId,
        coveredDate: LocalDate.parse(row.coveredDate),
        reason: row.reason,
        createdAt: DateTime.parse(row.createdAt).toUtc(),
      );

  BadgeUnlockWirePayload _badgeRowToWire(BadgeUnlockRow row) =>
      BadgeUnlockWirePayload(
        badgeId: row.badgeId,
        habitId: row.habitId,
        unlockedAt: DateTime.parse(row.unlockedAt).toUtc(),
      );

  HabitWirePayload? _tryDecodeHabit(Map<String, Object?> payload) {
    try {
      return HabitWirePayload.fromJson(payload);
    } on SyncException {
      return null;
    }
  }

  HabitPausePeriodWirePayload? _tryDecodePause(Map<String, Object?> payload) {
    try {
      return HabitPausePeriodWirePayload.fromJson(payload);
    } on SyncException {
      return null;
    }
  }

  CheckInWirePayload? _tryDecodeCheckIn(Map<String, Object?> payload) {
    try {
      return CheckInWirePayload.fromJson(payload);
    } on SyncException {
      return null;
    }
  }

  ShieldUsageWirePayload? _tryDecodeShield(Map<String, Object?> payload) {
    try {
      return ShieldUsageWirePayload.fromJson(payload);
    } on SyncException {
      return null;
    }
  }

  BadgeUnlockWirePayload? _tryDecodeBadge(Map<String, Object?> payload) {
    try {
      return BadgeUnlockWirePayload.fromJson(payload);
    } on SyncException {
      return null;
    }
  }

  ProfileWirePayload? _tryDecodeProfile(Map<String, Object?> payload) {
    // Server pull `profile` may omit `updated_at`; fall back only when present
    // or decode strictly when provided.
    if (!payload.containsKey('visibility_tier')) return null;
    try {
      return ProfileWirePayload.fromJson(payload);
    } on SyncException {
      final rawTier = payload['visibility_tier'];
      if (rawTier is! String) return null;
      try {
        // Server profile payloads returned alongside `sync_pull` may not
        // include `updated_at`; treat missing timestamp as epoch so newer
        // local offline changes are not clobbered.
        return ProfileWirePayload(
          visibilityTier: VisibilityTier.parse(rawTier),
          updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        );
      } on SyncException {
        return null;
      }
    }
  }
}
