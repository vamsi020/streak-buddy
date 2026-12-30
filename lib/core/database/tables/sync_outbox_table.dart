import 'package:drift/drift.dart';

/// Transactional outbox populated atomically alongside local entity mutations,
/// ready for FIFO consumption by Slice 2's background Supabase sync worker.
@DataClassName('SyncOutboxRow')
@TableIndex(
  name: 'idx_sync_outbox_drain',
  columns: {#deadAt, #nextAttemptAt, #createdAt, #id},
)
class SyncOutbox extends Table {
  @override
  String get tableName => 'sync_outbox';

  TextColumn get id => text()();

  /// Local entity family: `habit`, `habit_pause_period`, `check_in`,
  /// `shield_usage`, `badge_unlock`, or `profile` for Slice 2 `sync_push`;
  /// `pulse_writing_upsert` and `pulse_writing_delete` are reserved for the
  /// dedicated `pulse_push` RPC pipeline (ADR 013) and skipped by Slice 2
  /// `OutboxStore`. Intentionally text so future entity contracts do not
  /// require a SQL enum.
  TextColumn get entityType => text().named('entity_type')();

  TextColumn get entityId => text().named('entity_id')();

  TextColumn get operation => text()();

  TextColumn get payloadJson => text().named('payload_json')();

  TextColumn get createdAt => text().named('created_at')();

  IntColumn get attempts => integer().withDefault(const Constant(0))();

  TextColumn get lastError => text().named('last_error').nullable()();

  /// Earliest UTC ISO-8601 instant at which transient backoff permits retry;
  /// `null` means eligible immediately.
  TextColumn get nextAttemptAt => text().named('next_attempt_at').nullable()();

  /// UTC ISO-8601 timestamp set when an event is permanently rejected and
  /// excluded from active draining unless manually retried.
  TextColumn get deadAt => text().named('dead_at').nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
