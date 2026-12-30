import 'package:drift/drift.dart';

/// Local read-only cache of a habit group (spec 005, G1).
///
/// Populated by `groups_pull` in G4/G6; never written by client outbox events.
/// Personal habit titles, IDs, and notes are never stored in group tables.
@DataClassName('HabitGroupRow')
class HabitGroups extends Table {
  @override
  String get tableName => 'habit_groups';

  TextColumn get id => text()();

  TextColumn get name => text()();

  TextColumn get sharedHabitTitle =>
      text().named('shared_habit_title')();

  TextColumn get frequency => text()();

  IntColumn get weeklyTarget => integer().named('weekly_target')();

  IntColumn get maxMembers =>
      integer().named('max_members').withDefault(const Constant(8))();

  TextColumn get createdAt => text().named('created_at')();

  TextColumn get updatedAt => text().named('updated_at')();

  TextColumn get deletedAt => text().named('deleted_at').nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const <String>[
    "CHECK (frequency IN ('daily', 'weekly'))",
    'CHECK (max_members = 8)',
    '''CHECK ((frequency = 'daily' AND weekly_target = 7)
      OR (frequency = 'weekly' AND weekly_target BETWEEN 1 AND 6))''',
  ];
}
