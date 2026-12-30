import 'package:drift/drift.dart';

/// Pull-only offline cache for the server-managed Social Pulse question pool.
@DataClassName('PulseQuestionRow')
class PulseQuestions extends Table {
  @override
  String get tableName => 'pulse_questions';

  TextColumn get id => text()();

  TextColumn get prompt => text()();

  TextColumn get family => text()();

  TextColumn get defaultTopicId => text().named('default_topic_id').nullable()();

  TextColumn get locale => text().withDefault(const Constant('en'))();

  /// Stored as SQLite INTEGER (0/1) matching the Drift v6 contract.
  IntColumn get active => integer()();

  IntColumn get sortOrder => integer().named('sort_order')();

  IntColumn get version => integer()();

  TextColumn get syncedAt => text().named('synced_at')();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const <String>[
    "CHECK (family IN ('self_reflection', 'societal'))",
    'CHECK (active IN (0, 1))',
  ];
}
