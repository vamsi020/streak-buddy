import 'package:drift/drift.dart';

/// Owner-only AES-256-GCM encrypted Social Pulse writings stored locally.
///
/// Plaintext writing bodies and raw DEK material are never persisted in SQLite.
@DataClassName('PulseWritingRow')
@TableIndex(
  name: 'idx_pulse_writings_week_active',
  columns: {#weekKey, #deletedAt},
)
class PulseWritings extends Table {
  @override
  String get tableName => 'pulse_writings';

  TextColumn get id => text()();

  TextColumn get authorId => text().named('author_id')();

  TextColumn get questionId => text().named('question_id').nullable()();

  TextColumn get bodyCiphertext => text().named('body_ciphertext')();

  TextColumn get bodyNonce => text().named('body_nonce')();

  IntColumn get cipherVersion =>
      integer().named('cipher_version').withDefault(const Constant(1))();

  TextColumn get topicIdsJson => text().named('topic_ids_json').nullable()();

  /// Immutable local calendar Monday `YYYY-MM-DD` computed once at creation.
  TextColumn get weekKey => text().named('week_key')();

  TextColumn get createdAt => text().named('created_at')();

  TextColumn get updatedAt => text().named('updated_at')();

  TextColumn get deletedAt => text().named('deleted_at').nullable()();

  TextColumn get syncState => text().named('sync_state')();

  /// Server-assigned revision from `pulse_push` (`0` = never pushed).
  IntColumn get revision => integer().withDefault(const Constant(0))();

  /// Last revision with a terminal classification outcome.
  IntColumn get classifiedRevision =>
      integer().named('classified_revision').nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const <String>[
    "CHECK (sync_state IN ('local_only', 'pending', 'synced', 'error'))",
  ];
}
