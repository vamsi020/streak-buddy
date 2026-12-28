import 'sync_enums.dart';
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

/// Pure-Dart deterministic merge contract shared between client pull-apply and
/// server SQL parity tests.
///
/// Method bodies are intentionally deferred to S2-2.
abstract final class SyncMergeRules {
  static MergeResult<HabitWirePayload> mergeHabit({
    required HabitWirePayload? local,
    required HabitWirePayload incoming,
    required SyncOperation operation,
    required DateTime eventCreatedAt,
  }) {
    throw UnimplementedError('Implemented in S2-2');
  }

  static MergeResult<HabitPausePeriodWirePayload> mergePausePeriod({
    required HabitPausePeriodWirePayload? local,
    required HabitPausePeriodWirePayload incoming,
    HabitWirePayload? mergedHabit,
  }) {
    throw UnimplementedError('Implemented in S2-2');
  }

  static MergeResult<CheckInWirePayload> mergeCheckIn({
    required CheckInWirePayload? local,
    required CheckInWirePayload incoming,
    required SyncOperation operation,
    required DateTime eventCreatedAt,
  }) {
    throw UnimplementedError('Implemented in S2-2');
  }

  static MergeResult<ShieldUsageWirePayload> mergeShieldUsage({
    required ShieldUsageWirePayload? local,
    required ShieldUsageWirePayload incoming,
    required SyncOperation operation,
    required DateTime eventCreatedAt,
  }) {
    throw UnimplementedError('Implemented in S2-2');
  }

  static MergeResult<BadgeUnlockWirePayload> mergeBadgeUnlock({
    required BadgeUnlockWirePayload? local,
    required BadgeUnlockWirePayload incoming,
  }) {
    throw UnimplementedError('Implemented in S2-2');
  }

  static MergeResult<ProfileWirePayload> applyProfileTier({
    required ProfileWirePayload? local,
    required ProfileWirePayload incoming,
  }) {
    throw UnimplementedError('Implemented in S2-2');
  }
}
