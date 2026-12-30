import 'sync_enums.dart';
import 'sync_errors.dart';
import 'sync_wire_models.dart';

/// Follow-up local outbox mutation emitted by [SyncMergeRules] when merging
/// requires a compensating write in the same Drift transaction (for example,
/// closing a stale open pause when a habit is active).
final class CompensatingOutboxIntent {
  final SyncEntityType entityType;
  final String entityId;
  final SyncOperation operation;
  final SyncEntityPayload payload;
  final String? reason;

  const CompensatingOutboxIntent({
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.payload,
    this.reason,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CompensatingOutboxIntent &&
          other.entityType == entityType &&
          other.entityId == entityId &&
          other.operation == operation &&
          other.payload == payload &&
          other.reason == reason);

  @override
  int get hashCode =>
      Object.hash(entityType, entityId, operation, payload, reason);
}

/// Output of a deterministic merge rule evaluation.
final class MergeResult<T extends SyncEntityPayload> {
  /// Canonical snapshot that both client and server converge on.
  final T canonical;

  /// Whether local persistence differs from [canonical] and should be updated.
  final bool didChangeLocal;

  /// Optional follow-up outbox mutations to enqueue atomically with the local
  /// merge update.
  final List<CompensatingOutboxIntent> compensatingIntents;

  const MergeResult({
    required this.canonical,
    required this.didChangeLocal,
    this.compensatingIntents = const <CompensatingOutboxIntent>[],
  });
}

/// Output of normalizing open pause periods against a habit's active/archived
/// state.
final class PauseNormalizationResult {
  /// Normalized pause snapshots in the same order as the input list.
  final List<HabitPausePeriodWirePayload> pauses;

  /// Compensating `upsert` outbox intents for pauses closed by normalization.
  final List<CompensatingOutboxIntent> compensatingIntents;

  const PauseNormalizationResult({
    required this.pauses,
    this.compensatingIntents = const <CompensatingOutboxIntent>[],
  });
}

DateTime _minUtc(DateTime a, DateTime b) {
  final au = a.toUtc();
  final bu = b.toUtc();
  return au.compareTo(bu) <= 0 ? au : bu;
}

DateTime _maxUtc(DateTime a, DateTime b) {
  final au = a.toUtc();
  final bu = b.toUtc();
  return au.compareTo(bu) >= 0 ? au : bu;
}

DateTime? _earliestNullableUtc(DateTime? a, DateTime? b) {
  if (a == null) return b?.toUtc();
  if (b == null) return a.toUtc();
  return _minUtc(a, b);
}

String _minLex(String a, String b) => a.compareTo(b) <= 0 ? a : b;

HabitWirePayload _habitToUtc(HabitWirePayload h) => HabitWirePayload(
  id: h.id,
  title: h.title,
  description: h.description,
  iconKey: h.iconKey,
  colorKey: h.colorKey,
  frequencyType: h.frequencyType,
  targetDaysPerWeek: h.targetDaysPerWeek,
  restDaysPerWeek: h.restDaysPerWeek,
  initialShields: h.initialShields,
  shieldsRemaining: h.shieldsRemaining,
  createdAt: h.createdAt.toUtc(),
  updatedAt: h.updatedAt.toUtc(),
  archivedAt: h.archivedAt?.toUtc(),
  deletedAt: h.deletedAt?.toUtc(),
  habitKind: h.habitKind,
);

HabitPausePeriodWirePayload _pauseToUtc(HabitPausePeriodWirePayload p) =>
    HabitPausePeriodWirePayload(
      id: p.id,
      habitId: p.habitId,
      startDate: p.startDate,
      endDate: p.endDate,
      startedAt: p.startedAt.toUtc(),
      endedAt: p.endedAt?.toUtc(),
      createdAt: p.createdAt.toUtc(),
      deletedAt: p.deletedAt?.toUtc(),
    );

CheckInWirePayload _checkInToUtc(CheckInWirePayload c) => CheckInWirePayload(
  id: c.id,
  habitId: c.habitId,
  localDate: c.localDate,
  note: c.note,
  createdAt: c.createdAt.toUtc(),
  updatedAt: c.updatedAt.toUtc(),
  deletedAt: c.deletedAt?.toUtc(),
);

ShieldUsageWirePayload _shieldToUtc(ShieldUsageWirePayload s) =>
    ShieldUsageWirePayload(
      id: s.id,
      habitId: s.habitId,
      coveredDate: s.coveredDate,
      reason: s.reason,
      createdAt: s.createdAt.toUtc(),
      deletedAt: s.deletedAt?.toUtc(),
    );

BadgeUnlockWirePayload _badgeToUtc(BadgeUnlockWirePayload b) =>
    BadgeUnlockWirePayload(
      badgeId: b.badgeId,
      habitId: b.habitId,
      unlockedAt: b.unlockedAt.toUtc(),
    );

ProfileWirePayload _profileToUtc(ProfileWirePayload p) => ProfileWirePayload(
  visibilityTier: p.visibilityTier,
  updatedAt: p.updatedAt.toUtc(),
);

bool _isPauseOpen(HabitPausePeriodWirePayload pause) =>
    pause.endDate == null || pause.endedAt == null;

/// Pure-Dart deterministic merge rules shared between client pull-apply and
/// server SQL parity tests (`sync_push` / `claim_account_merge`).
///
/// All timestamp comparisons use UTC instants. When timestamps tie exactly,
/// stated tie-breaks apply deterministically and order-independently where
/// required by the sync contract.
abstract final class SyncMergeRules {
  /// Merges a `habit` row by immutable `id`.
  ///
  /// - Field values come from the row with newer `updated_at` (tie keeps
  ///   [local] / existing row).
  /// - `habit_kind` is immutable after creation (Spec 006): on a brand-new row
  ///   (`local == null`) the incoming kind becomes canonical (an absent wire
  ///   field decodes to [HabitKind.standard]); when [local] exists its kind is
  ///   preserved on every branch (LWW winner, tie, archive/restore, tombstone),
  ///   even if the newer payload omits `habit_kind` or explicitly sends
  ///   `standard`, so older clients cannot reset a reflection habit.
  /// - `archived_at` follows the winning `updated_at` row.
  /// - `deleted_at` is monotonic: if either side is deleted, the earliest
  ///   non-null `deleted_at` wins and deleted state never clears.
  /// - An explicit [SyncOperation.delete] sets `deleted_at` to
  ///   `incoming.deletedAt ?? eventCreatedAt`.
  static MergeResult<HabitWirePayload> mergeHabit({
    required HabitWirePayload? local,
    required HabitWirePayload incoming,
    required SyncOperation operation,
    required DateTime eventCreatedAt,
  }) {
    final incomingUtc = _habitToUtc(incoming);
    final effectiveIncoming = operation == SyncOperation.delete
        ? HabitWirePayload(
            id: incomingUtc.id,
            title: incomingUtc.title,
            description: incomingUtc.description,
            iconKey: incomingUtc.iconKey,
            colorKey: incomingUtc.colorKey,
            frequencyType: incomingUtc.frequencyType,
            targetDaysPerWeek: incomingUtc.targetDaysPerWeek,
            restDaysPerWeek: incomingUtc.restDaysPerWeek,
            initialShields: incomingUtc.initialShields,
            shieldsRemaining: incomingUtc.shieldsRemaining,
            createdAt: incomingUtc.createdAt,
            updatedAt: incomingUtc.updatedAt,
            archivedAt: incomingUtc.archivedAt,
            deletedAt: incomingUtc.deletedAt ?? eventCreatedAt.toUtc(),
            habitKind: incomingUtc.habitKind,
          )
        : incomingUtc;

    if (local == null) {
      return MergeResult<HabitWirePayload>(
        canonical: effectiveIncoming,
        didChangeLocal: true,
      );
    }

    final localUtc = _habitToUtc(local);
    if (localUtc.id != effectiveIncoming.id) {
      throw SyncException(
        SyncErrorCode.invalidPayload,
        'Habit id mismatch.',
      );
    }

    final winner =
        effectiveIncoming.updatedAt.compareTo(localUtc.updatedAt) > 0
        ? effectiveIncoming
        : localUtc;
    final mergedDeletedAt = _earliestNullableUtc(
      localUtc.deletedAt,
      effectiveIncoming.deletedAt,
    );

    final canonical = HabitWirePayload(
      id: winner.id,
      title: winner.title,
      description: winner.description,
      iconKey: winner.iconKey,
      colorKey: winner.colorKey,
      frequencyType: winner.frequencyType,
      targetDaysPerWeek: winner.targetDaysPerWeek,
      restDaysPerWeek: winner.restDaysPerWeek,
      initialShields: winner.initialShields,
      shieldsRemaining: winner.shieldsRemaining,
      createdAt: winner.createdAt,
      updatedAt: winner.updatedAt,
      archivedAt: winner.archivedAt,
      deletedAt: mergedDeletedAt,
      // Immutable after creation: the existing row's kind always wins, never
      // the incoming/winner payload's kind (SQL parity: `sync_push` only sets
      // `habit_kind` on INSERT and omits it from every UPDATE).
      habitKind: localUtc.habitKind,
    );

    return MergeResult<HabitWirePayload>(
      canonical: canonical,
      didChangeLocal: canonical != localUtc,
    );
  }

  /// Merges a `habit_pause_period` row by immutable `id`.
  ///
  /// - `habit_id`, `start_date`, `started_at`, and `created_at` are immutable;
  ///   any mismatch throws [SyncException] with [SyncErrorCode.invalidPayload].
  /// - `end_date` / `ended_at` are monotonic close: once closed, a pause never
  ///   reopens; when both sides are closed, the earlier `ended_at` (tie:
  ///   earlier `end_date`) wins.
  /// - `deleted_at` is monotonic earliest non-null if present.
  /// - If [mergedHabit] is provided for this pause's habit and is active
  ///   (`archivedAt == null`), a still-open non-deleted pause is normalized
  ///   closed at `start_date` / `mergedHabit.updatedAt` with a compensating
  ///   `upsert` intent.
  static MergeResult<HabitPausePeriodWirePayload> mergePausePeriod({
    required HabitPausePeriodWirePayload? local,
    required HabitPausePeriodWirePayload incoming,
    HabitWirePayload? mergedHabit,
  }) {
    final incomingUtc = _pauseToUtc(incoming);
    if (incomingUtc.endDate != null &&
        incomingUtc.endDate! < incomingUtc.startDate) {
      throw SyncException(
        SyncErrorCode.invalidPayload,
        'Pause period end_date cannot be before start_date.',
      );
    }

    final HabitPausePeriodWirePayload? localUtc =
        local == null ? null : _pauseToUtc(local);
    HabitPausePeriodWirePayload merged;

    if (localUtc == null) {
      merged = incomingUtc;
    } else {
      if (localUtc.id != incomingUtc.id) {
        throw SyncException(
          SyncErrorCode.invalidPayload,
          'Pause period id mismatch.',
        );
      }
      if (localUtc.habitId != incomingUtc.habitId ||
          localUtc.startDate != incomingUtc.startDate ||
          !localUtc.startedAt.isAtSameMomentAs(incomingUtc.startedAt) ||
          !localUtc.createdAt.isAtSameMomentAs(incomingUtc.createdAt)) {
        throw SyncException(
          SyncErrorCode.invalidPayload,
          'Pause period immutable fields cannot change.',
        );
      }

      final localClosed = !_isPauseOpen(localUtc);
      final incomingClosed = !_isPauseOpen(incomingUtc);
      final HabitPausePeriodWirePayload closeWinner;
      if (localClosed && !incomingClosed) {
        closeWinner = localUtc;
      } else if (!localClosed && incomingClosed) {
        closeWinner = incomingUtc;
      } else if (localClosed && incomingClosed) {
        final endedCmp = incomingUtc.endedAt!.compareTo(localUtc.endedAt!);
        if (endedCmp < 0) {
          closeWinner = incomingUtc;
        } else if (endedCmp > 0) {
          closeWinner = localUtc;
        } else {
          final endDateCmp =
              incomingUtc.endDate!.compareTo(localUtc.endDate!);
          closeWinner = endDateCmp < 0 ? incomingUtc : localUtc;
        }
      } else {
        closeWinner = localUtc;
      }

      merged = HabitPausePeriodWirePayload(
        id: localUtc.id,
        habitId: localUtc.habitId,
        startDate: localUtc.startDate,
        endDate: closeWinner.endDate,
        startedAt: localUtc.startedAt,
        endedAt: closeWinner.endedAt,
        createdAt: localUtc.createdAt,
        deletedAt: _earliestNullableUtc(
          localUtc.deletedAt,
          incomingUtc.deletedAt,
        ),
      );
    }

    final compensatingIntents = <CompensatingOutboxIntent>[];
    var canonical = merged;
    if (mergedHabit != null &&
        mergedHabit.id == merged.habitId &&
        mergedHabit.archivedAt == null &&
        merged.deletedAt == null &&
        _isPauseOpen(merged)) {
      canonical = HabitPausePeriodWirePayload(
        id: merged.id,
        habitId: merged.habitId,
        startDate: merged.startDate,
        endDate: merged.startDate,
        startedAt: merged.startedAt,
        endedAt: mergedHabit.updatedAt.toUtc(),
        createdAt: merged.createdAt,
        deletedAt: merged.deletedAt,
      );
      compensatingIntents.add(
        CompensatingOutboxIntent(
          entityType: SyncEntityType.habitPausePeriod,
          entityId: canonical.id,
          operation: SyncOperation.upsert,
          payload: canonical,
          reason: 'stale_open_pause_normalized',
        ),
      );
    }

    return MergeResult<HabitPausePeriodWirePayload>(
      canonical: canonical,
      didChangeLocal: localUtc == null || canonical != localUtc,
      compensatingIntents: compensatingIntents,
    );
  }

  /// Normalizes any still-open pauses belonging to [habit].
  ///
  /// When [habit.archivedAt] is `null`, every non-deleted open pause for
  /// [habit.id] is closed with `end_date = start_date` and
  /// `ended_at = habit.updatedAt`, emitting a compensating `upsert` intent for
  /// each changed row. When [habit] is archived, open pauses are preserved.
  static PauseNormalizationResult normalizeOpenPausesForHabit(
    HabitWirePayload habit,
    List<HabitPausePeriodWirePayload> pauses,
  ) {
    final normalized = <HabitPausePeriodWirePayload>[];
    final intents = <CompensatingOutboxIntent>[];
    final habitUpdatedUtc = habit.updatedAt.toUtc();

    for (final pause in pauses) {
      final pauseUtc = _pauseToUtc(pause);
      if (habit.archivedAt == null &&
          pauseUtc.habitId == habit.id &&
          pauseUtc.deletedAt == null &&
          _isPauseOpen(pauseUtc)) {
        final closed = HabitPausePeriodWirePayload(
          id: pauseUtc.id,
          habitId: pauseUtc.habitId,
          startDate: pauseUtc.startDate,
          endDate: pauseUtc.startDate,
          startedAt: pauseUtc.startedAt,
          endedAt: habitUpdatedUtc,
          createdAt: pauseUtc.createdAt,
          deletedAt: pauseUtc.deletedAt,
        );
        normalized.add(closed);
        intents.add(
          CompensatingOutboxIntent(
            entityType: SyncEntityType.habitPausePeriod,
            entityId: closed.id,
            operation: SyncOperation.upsert,
            payload: closed,
            reason: 'stale_open_pause_normalized',
          ),
        );
      } else {
        normalized.add(pauseUtc);
      }
    }

    return PauseNormalizationResult(
      pauses: normalized,
      compensatingIntents: intents,
    );
  }

  /// Merges a `check_in` row by sync identity `(habit_id, local_date)`.
  ///
  /// - Distinct `(habit_id, local_date)` keys reject with
  ///   [SyncException] ([SyncErrorCode.invalidPayload]).
  /// - Newer `updated_at` UTC instant supplies `note` and active/tombstone
  ///   state (including explicit resurrection when `deleted_at == null` with a
  ///   newer `updated_at`).
  /// - Exact `updated_at` tie resolves to tombstone if either side is deleted;
  ///   otherwise keeps [local] / existing row state.
  /// - `created_at = min`, `updated_at = max`, canonical `id = min`
  ///   lexicographic string among contributing rows.
  static MergeResult<CheckInWirePayload> mergeCheckIn({
    required CheckInWirePayload? local,
    required CheckInWirePayload incoming,
    required SyncOperation operation,
    required DateTime eventCreatedAt,
  }) {
    final incomingUtc = _checkInToUtc(incoming);
    final effectiveIncoming = operation == SyncOperation.delete
        ? CheckInWirePayload(
            id: incomingUtc.id,
            habitId: incomingUtc.habitId,
            localDate: incomingUtc.localDate,
            note: incomingUtc.note,
            createdAt: incomingUtc.createdAt,
            updatedAt: _maxUtc(incomingUtc.updatedAt, eventCreatedAt),
            deletedAt: incomingUtc.deletedAt ?? eventCreatedAt.toUtc(),
          )
        : incomingUtc;

    if (local == null) {
      return MergeResult<CheckInWirePayload>(
        canonical: effectiveIncoming,
        didChangeLocal: true,
      );
    }

    final localUtc = _checkInToUtc(local);
    if (localUtc.habitId != effectiveIncoming.habitId ||
        localUtc.localDate != effectiveIncoming.localDate) {
      throw SyncException(
        SyncErrorCode.invalidPayload,
        'Check-in sync identity mismatch.',
      );
    }

    final updatedCmp =
        effectiveIncoming.updatedAt.compareTo(localUtc.updatedAt);
    final CheckInWirePayload winner;
    if (updatedCmp > 0) {
      winner = effectiveIncoming;
    } else if (updatedCmp < 0) {
      winner = localUtc;
    } else if (localUtc.deletedAt != null) {
      // Exact tie: tombstone wins; if both are tombstones keep local/server row.
      winner = localUtc;
    } else if (effectiveIncoming.deletedAt != null) {
      winner = effectiveIncoming;
    } else {
      winner = localUtc;
    }

    final canonical = CheckInWirePayload(
      id: _minLex(localUtc.id, effectiveIncoming.id),
      habitId: localUtc.habitId,
      localDate: localUtc.localDate,
      note: winner.note,
      createdAt: _minUtc(localUtc.createdAt, effectiveIncoming.createdAt),
      updatedAt: _maxUtc(localUtc.updatedAt, effectiveIncoming.updatedAt),
      deletedAt: winner.deletedAt,
    );

    return MergeResult<CheckInWirePayload>(
      canonical: canonical,
      didChangeLocal: canonical != localUtc,
    );
  }

  /// Merges a `shield_usage` row by sync identity `(habit_id, covered_date)`.
  ///
  /// - Mismatched `(habit_id, covered_date)` throws [SyncException]
  ///   ([SyncErrorCode.invalidPayload]).
  /// - Mutation timestamp is `deleted_at` if deleted, otherwise `created_at`.
  /// - Newer mutation wins (`reason`, active/tombstone state); exact tie
  ///   resolves to tombstone if either side is deleted, otherwise keeps
  ///   [local] / existing row.
  /// - Canonical `id = min` lexicographic string among contributing rows.
  static MergeResult<ShieldUsageWirePayload> mergeShieldUsage({
    required ShieldUsageWirePayload? local,
    required ShieldUsageWirePayload incoming,
    required SyncOperation operation,
    required DateTime eventCreatedAt,
  }) {
    final incomingUtc = _shieldToUtc(incoming);
    final effectiveIncoming = operation == SyncOperation.delete
        ? ShieldUsageWirePayload(
            id: incomingUtc.id,
            habitId: incomingUtc.habitId,
            coveredDate: incomingUtc.coveredDate,
            reason: incomingUtc.reason,
            createdAt: incomingUtc.createdAt,
            deletedAt: incomingUtc.deletedAt ?? eventCreatedAt.toUtc(),
          )
        : incomingUtc;

    if (local == null) {
      return MergeResult<ShieldUsageWirePayload>(
        canonical: effectiveIncoming,
        didChangeLocal: true,
      );
    }

    final localUtc = _shieldToUtc(local);
    if (localUtc.habitId != effectiveIncoming.habitId ||
        localUtc.coveredDate != effectiveIncoming.coveredDate) {
      throw SyncException(
        SyncErrorCode.invalidPayload,
        'Shield usage sync identity mismatch.',
      );
    }

    final localMutationAt = localUtc.deletedAt ?? localUtc.createdAt;
    final incomingMutationAt =
        effectiveIncoming.deletedAt ?? effectiveIncoming.createdAt;
    final cmp = incomingMutationAt.compareTo(localMutationAt);

    final ShieldUsageWirePayload winner;
    if (cmp > 0) {
      winner = effectiveIncoming;
    } else if (cmp < 0) {
      winner = localUtc;
    } else if (localUtc.deletedAt != null) {
      winner = localUtc;
    } else if (effectiveIncoming.deletedAt != null) {
      winner = effectiveIncoming;
    } else {
      winner = localUtc;
    }

    final canonical = ShieldUsageWirePayload(
      id: _minLex(localUtc.id, effectiveIncoming.id),
      habitId: localUtc.habitId,
      coveredDate: localUtc.coveredDate,
      reason: winner.reason,
      createdAt: winner.createdAt,
      deletedAt: winner.deletedAt,
    );

    return MergeResult<ShieldUsageWirePayload>(
      canonical: canonical,
      didChangeLocal: canonical != localUtc,
    );
  }

  /// Merges a `badge_unlock` row by `badge_id`.
  ///
  /// - Mismatched `badge_id` throws [SyncException]
  ///   ([SyncErrorCode.invalidPayload]).
  /// - Monotonic union (never deleted): earliest `unlocked_at` wins; exact tie
  ///   picks lexicographically smallest non-null `habit_id` (`null` last).
  static MergeResult<BadgeUnlockWirePayload> mergeBadgeUnlock({
    required BadgeUnlockWirePayload? local,
    required BadgeUnlockWirePayload incoming,
  }) {
    final incomingUtc = _badgeToUtc(incoming);
    if (local == null) {
      return MergeResult<BadgeUnlockWirePayload>(
        canonical: incomingUtc,
        didChangeLocal: true,
      );
    }

    final localUtc = _badgeToUtc(local);
    if (localUtc.badgeId != incomingUtc.badgeId) {
      throw SyncException(
        SyncErrorCode.invalidPayload,
        'Badge unlock badge_id mismatch.',
      );
    }

    final cmp = incomingUtc.unlockedAt.compareTo(localUtc.unlockedAt);
    final BadgeUnlockWirePayload canonical;
    if (cmp < 0) {
      canonical = incomingUtc;
    } else if (cmp > 0) {
      canonical = localUtc;
    } else {
      final String? chosenHabitId;
      if (localUtc.habitId == null) {
        chosenHabitId = incomingUtc.habitId;
      } else if (incomingUtc.habitId == null) {
        chosenHabitId = localUtc.habitId;
      } else {
        chosenHabitId = _minLex(localUtc.habitId!, incomingUtc.habitId!);
      }
      canonical = BadgeUnlockWirePayload(
        badgeId: localUtc.badgeId,
        habitId: chosenHabitId,
        unlockedAt: localUtc.unlockedAt,
      );
    }

    return MergeResult<BadgeUnlockWirePayload>(
      canonical: canonical,
      didChangeLocal: canonical != localUtc,
    );
  }

  /// Applies a `profile` visibility tier update using `updated_at` LWW.
  ///
  /// Exact `updated_at` ties keep [local] / existing row.
  static MergeResult<ProfileWirePayload> applyProfileTier({
    required ProfileWirePayload? local,
    required ProfileWirePayload incoming,
  }) {
    final incomingUtc = _profileToUtc(incoming);
    if (local == null) {
      return MergeResult<ProfileWirePayload>(
        canonical: incomingUtc,
        didChangeLocal: true,
      );
    }

    final localUtc = _profileToUtc(local);
    final canonical = incomingUtc.updatedAt.compareTo(localUtc.updatedAt) > 0
        ? incomingUtc
        : localUtc;

    return MergeResult<ProfileWirePayload>(
      canonical: canonical,
      didChangeLocal: canonical != localUtc,
    );
  }
}
