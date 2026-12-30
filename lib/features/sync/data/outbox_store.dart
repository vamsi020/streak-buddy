import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../domain/pulse/pulse_models.dart';
import '../../../domain/sync/sync_contracts.dart';

/// A single eligible `sync_outbox` row paired with its parsed wire event.
///
/// When a persisted row has malformed JSON or an unrecognized `entity_type` /
/// `operation`, [wireEvent] is `null` and [parseErrorCode] carries the frozen
/// [SyncErrorCode] so the engine can dead-letter the row without aborting the
/// rest of the batch.
final class OutboxDrainItem {
  final SyncOutboxRow row;
  final OutboxWireEvent? wireEvent;
  final String? parseErrorCode;
  final int serializedBytes;

  const OutboxDrainItem({
    required this.row,
    this.wireEvent,
    this.parseErrorCode,
    required this.serializedBytes,
  });

  bool get isValid => wireEvent != null && parseErrorCode == null;
}

/// Persistent queue adapter over the Drift `sync_outbox` table supporting FIFO
/// batch draining, byte-budget sizing, backoff scheduling, and dead-letter
/// management.
class OutboxStore {
  /// Maximum number of events per `sync_push` RPC batch.
  static const int maxBatchSize = 100;

  /// Maximum serialized UTF-8 JSON size (1 MiB) per `sync_push` RPC batch.
  static const int maxBatchBytes = 1048576;

  final AppDatabase _db;
  final Uuid _uuid;

  OutboxStore({required AppDatabase database, Uuid? uuid})
    : _db = database,
      _uuid = uuid ?? const Uuid();

  /// Selects the next FIFO batch of eligible Slice 2 (`sync_push`) outbox
  /// events.
  ///
  /// Eligibility matches the `idx_sync_outbox_drain` contract:
  /// `dead_at IS NULL AND (next_attempt_at IS NULL OR next_attempt_at <= nowUtc)`
  /// ordered by `created_at ASC, id ASC`, excluding Social Pulse entity types
  /// ([PulseOutboxEntityType.all]) which drain exclusively via `pulse_push`
  /// (ADR 013).
  ///
  /// Enforces both [maxEvents] and [maxBytes] (serialized JSON array size). If
  /// the very first event alone exceeds [maxBytes], it is still returned as a
  /// single-element batch so the server can reject it cleanly with
  /// `invalid_payload` / `batch_too_large` instead of stalling the queue.
  Future<List<OutboxDrainItem>> selectEligibleBatch(
    DateTime nowUtc, {
    int maxEvents = maxBatchSize,
    int maxBytes = maxBatchBytes,
    bool ignoreBackoff = false,
  }) async {
    final nowIso = nowUtc.toUtc().toIso8601String();
    final query = _db.select(_db.syncOutbox);
    if (ignoreBackoff) {
      query.where(
        (t) =>
            t.deadAt.isNull() & t.entityType.isNotIn(PulseOutboxEntityType.all),
      );
    } else {
      query.where(
        (t) =>
            t.deadAt.isNull() &
            t.entityType.isNotIn(PulseOutboxEntityType.all) &
            (t.nextAttemptAt.isNull() |
                t.nextAttemptAt.isSmallerOrEqualValue(nowIso)),
      );
    }
    final rows =
        await (query
              ..orderBy([
                (t) => OrderingTerm.asc(t.createdAt),
                (t) => OrderingTerm.asc(t.id),
              ])
              ..limit(maxEvents))
            .get();

    if (rows.isEmpty) {
      return const <OutboxDrainItem>[];
    }

    final batch = <OutboxDrainItem>[];
    // Account for outer JSON array brackets `[]` (2 bytes) plus `,` separators.
    var totalBytes = 2;

    for (final row in rows) {
      final item = _parseRow(row);
      final separatorBytes = batch.isEmpty ? 0 : 1;
      final candidateBytes = totalBytes + separatorBytes + item.serializedBytes;

      if (batch.isNotEmpty && candidateBytes > maxBytes) {
        break;
      }

      batch.add(item);
      totalBytes = candidateBytes;

      if (batch.length >= maxEvents) {
        break;
      }
    }

    return batch;
  }

  /// Deletes outbox rows with IDs in [ids]. No-op when [ids] is empty.
  Future<void> deleteByIds(Iterable<String> ids) async {
    final idList = ids.toList(growable: false);
    if (idList.isEmpty) return;
    await (_db.delete(_db.syncOutbox)..where((t) => t.id.isIn(idList))).go();
  }

  /// Permanently marks a single outbox row as dead-lettered.
  ///
  /// Increments `attempts`, records the sanitized [errorCode], sets `dead_at`,
  /// and clears `next_attempt_at`.
  Future<void> markDeadLetter(
    String id,
    String errorCode,
    DateTime nowUtc,
  ) async {
    final nowIso = nowUtc.toUtc().toIso8601String();
    final sanitizedError = sanitizeSyncMessage(errorCode);
    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.syncOutbox,
      )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (existing == null) return;

      await (_db.update(
        _db.syncOutbox,
      )..where((t) => t.id.equals(id))).write(
        SyncOutboxCompanion(
          attempts: Value(existing.attempts + 1),
          lastError: Value(sanitizedError),
          deadAt: Value(nowIso),
          nextAttemptAt: const Value(null),
        ),
      );
    });
  }

  /// Records a transient failure for every row in [ids] and schedules the next
  /// retry using [backoff] (computed from the incremented `attempts` count).
  ///
  /// Transient failures never set `dead_at`.
  Future<void> markTransientFailure(
    Iterable<String> ids,
    String errorCode,
    DateTime nowUtc, {
    required Duration Function(int attempts) backoff,
  }) async {
    final idList = ids.toList(growable: false);
    if (idList.isEmpty) return;

    final utcNow = nowUtc.toUtc();
    final sanitizedError = sanitizeSyncMessage(errorCode);

    await _db.transaction(() async {
      final rows = await (_db.select(
        _db.syncOutbox,
      )..where((t) => t.id.isIn(idList))).get();

      for (final row in rows) {
        final nextAttempts = row.attempts + 1;
        final nextAttemptAt = utcNow.add(backoff(nextAttempts));
        await (_db.update(
          _db.syncOutbox,
        )..where((t) => t.id.equals(row.id))).write(
          SyncOutboxCompanion(
            attempts: Value(nextAttempts),
            lastError: Value(sanitizedError),
            nextAttemptAt: Value(nextAttemptAt.toIso8601String()),
          ),
        );
      }
    });
  }

  /// Resets all dead-lettered Slice 2 outbox rows so they become eligible for
  /// draining again. Returns the number of rows reset.
  ///
  /// Leaves Social Pulse outbox rows ([PulseOutboxEntityType.all]) untouched.
  Future<int> retryDeadLetters() {
    return (_db.update(_db.syncOutbox)..where(
          (t) =>
              t.deadAt.isNotNull() &
              t.entityType.isNotIn(PulseOutboxEntityType.all),
        ))
        .write(
          const SyncOutboxCompanion(
            deadAt: Value(null),
            nextAttemptAt: Value(null),
            attempts: Value(0),
            lastError: Value(null),
          ),
        );
  }

  /// Counts active pending Slice 2 outbox events (`dead_at IS NULL`, excluding
  /// [PulseOutboxEntityType.all]).
  Future<int> countPending() async {
    final countExp = _db.syncOutbox.id.count();
    final query = _db.selectOnly(_db.syncOutbox)
      ..addColumns([countExp])
      ..where(
        _db.syncOutbox.deadAt.isNull() &
            _db.syncOutbox.entityType.isNotIn(PulseOutboxEntityType.all),
      );
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  /// Counts dead-lettered Slice 2 outbox events (`dead_at IS NOT NULL`,
  /// excluding [PulseOutboxEntityType.all]).
  Future<int> countDeadLetter() async {
    final countExp = _db.syncOutbox.id.count();
    final query = _db.selectOnly(_db.syncOutbox)
      ..addColumns([countExp])
      ..where(
        _db.syncOutbox.deadAt.isNotNull() &
            _db.syncOutbox.entityType.isNotIn(PulseOutboxEntityType.all),
      );
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  /// Reactively watches the number of pending Slice 2 outbox events
  /// (`dead_at IS NULL`, excluding [PulseOutboxEntityType.all]).
  Stream<int> watchPendingCount() {
    final countExp = _db.syncOutbox.id.count();
    final query = _db.selectOnly(_db.syncOutbox)
      ..addColumns([countExp])
      ..where(
        _db.syncOutbox.deadAt.isNull() &
            _db.syncOutbox.entityType.isNotIn(PulseOutboxEntityType.all),
      );
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  /// Reactively watches the number of dead-lettered Slice 2 outbox events
  /// (`dead_at IS NOT NULL`, excluding [PulseOutboxEntityType.all]).
  Stream<int> watchDeadLetterCount() {
    final countExp = _db.syncOutbox.id.count();
    final query = _db.selectOnly(_db.syncOutbox)
      ..addColumns([countExp])
      ..where(
        _db.syncOutbox.deadAt.isNotNull() &
            _db.syncOutbox.entityType.isNotIn(PulseOutboxEntityType.all),
      );
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  /// Returns the set of `(entityType, entityId)` pairs with at least one
  /// dead-lettered Slice 2 outbox row.
  Future<Set<(String, String)>> deadLetterEntityKeys() async {
    final rows =
        await (_db.selectOnly(_db.syncOutbox, distinct: true)
              ..addColumns([_db.syncOutbox.entityType, _db.syncOutbox.entityId])
              ..where(
                _db.syncOutbox.deadAt.isNotNull() &
                    _db.syncOutbox.entityType.isNotIn(
                      PulseOutboxEntityType.all,
                    ),
              ))
            .get();
    return <(String, String)>{
      for (final row in rows)
        (
          row.read(_db.syncOutbox.entityType)!,
          row.read(_db.syncOutbox.entityId)!,
        ),
    };
  }

  /// Returns the set of `(entityType, entityId)` pairs with at least one
  /// pending (non-dead-lettered) Slice 2 outbox row.
  Future<Set<(String, String)>> pendingEntityKeys() async {
    final rows =
        await (_db.selectOnly(_db.syncOutbox, distinct: true)
              ..addColumns([_db.syncOutbox.entityType, _db.syncOutbox.entityId])
              ..where(
                _db.syncOutbox.deadAt.isNull() &
                    _db.syncOutbox.entityType.isNotIn(
                      PulseOutboxEntityType.all,
                    ),
              ))
            .get();
    return <(String, String)>{
      for (final row in rows)
        (
          row.read(_db.syncOutbox.entityType)!,
          row.read(_db.syncOutbox.entityId)!,
        ),
    };
  }

  /// Appends a compensating outbox mutation inside the caller's Drift
  /// transaction.
  Future<void> enqueueCompensating(
    CompensatingOutboxIntent intent,
    DateTime nowUtc,
  ) {
    return _db
        .into(_db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: _uuid.v4(),
            entityType: intent.entityType.wireValue,
            entityId: intent.entityId,
            operation: intent.operation.wireValue,
            payloadJson: jsonEncode(encodeOutboxPayload(intent.payload)),
            createdAt: nowUtc.toUtc().toIso8601String(),
          ),
        );
  }

  OutboxDrainItem _parseRow(SyncOutboxRow row) {
    try {
      final decoded = jsonDecode(row.payloadJson);
      if (decoded is! Map) {
        return OutboxDrainItem(
          row: row,
          parseErrorCode: SyncErrorCode.invalidPayload,
          serializedBytes: utf8.encode(row.payloadJson).length,
        );
      }
      final payloadMap = <String, Object?>{
        for (final entry in decoded.entries)
          if (entry.key is String) entry.key as String: entry.value,
      };
      final wireEvent = parseOutboxEvent(<String, Object?>{
        'event_id': row.id,
        'entity_type': row.entityType,
        'entity_id': row.entityId,
        'operation': row.operation,
        'payload': payloadMap,
        'created_at': row.createdAt,
      });
      final encoded = jsonEncode(wireEvent.toJson());
      return OutboxDrainItem(
        row: row,
        wireEvent: wireEvent,
        serializedBytes: utf8.encode(encoded).length,
      );
    } on SyncException catch (e) {
      return OutboxDrainItem(
        row: row,
        parseErrorCode: e.code,
        serializedBytes: utf8.encode(row.payloadJson).length,
      );
    } on FormatException {
      return OutboxDrainItem(
        row: row,
        parseErrorCode: SyncErrorCode.invalidPayload,
        serializedBytes: utf8.encode(row.payloadJson).length,
      );
    }
  }
}
