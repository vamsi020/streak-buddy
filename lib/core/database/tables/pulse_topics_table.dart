import 'package:drift/drift.dart';

/// Pull-only offline cache for the versioned Social Pulse topic taxonomy
/// (ADR 010).
@DataClassName('PulseTopicRow')
class PulseTopics extends Table {
  @override
  String get tableName => 'pulse_topics';

  TextColumn get id => text()();

  TextColumn get label => text()();

  TextColumn get description => text().nullable()();

  /// Stored as SQLite INTEGER (0/1) matching the Drift v6 contract.
  IntColumn get active => integer()();

  /// Retired topics point to their canonical replacement topic ID.
  TextColumn get aliasOf => text().named('alias_of').nullable()();

  IntColumn get version => integer()();

  TextColumn get syncedAt => text().named('synced_at')();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const <String>[
    'CHECK (active IN (0, 1))',
  ];
}
