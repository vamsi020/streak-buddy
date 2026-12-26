import 'package:drift/drift.dart';

/// Transactional outbox populated atomically alongside local entity mutations,
/// ready for FIFO consumption by Slice 2's background Supabase sync worker.
@DataClassName('SyncOutboxRow')
class SyncOutbox extends Table {
  @override
  String get tableName => 'sync_outbox';

  TextColumn get id => text()();

  TextColumn get entityType => text().named('entity_type')();

  TextColumn get entityId => text().named('entity_id')();

  TextColumn get operation => text()();

  TextColumn get payloadJson => text().named('payload_json')();

  TextColumn get createdAt => text().named('created_at')();

  IntColumn get attempts =>
      integer().withDefault(const Constant(0))();

  TextColumn get lastError => text().named('last_error').nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
