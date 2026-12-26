import 'package:drift/drift.dart';

import 'habits_table.dart';

/// Deterministic record of streak shields automatically consumed to cover a
/// missed calendar day (`daily` habit) or missed ISO week (`weekly` habit).
@DataClassName('ShieldUsageRow')
class ShieldUsages extends Table {
  @override
  String get tableName => 'shield_usages';

  TextColumn get id => text()();

  TextColumn get habitId => text().named('habit_id').references(Habits, #id)();

  TextColumn get coveredDate => text().named('covered_date')();

  TextColumn get reason => text()();

  TextColumn get createdAt => text().named('created_at')();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {habitId, coveredDate},
  ];
}
