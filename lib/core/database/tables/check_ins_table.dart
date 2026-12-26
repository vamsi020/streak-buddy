import 'package:drift/drift.dart';

import 'habits_table.dart';

/// Daily check-in records keyed by `(habit_id, local_date)` for idempotent
/// check-ins and Slice 2 union-of-dates cloud merge parity.
@DataClassName('CheckInRow')
@TableIndex(
  name: 'idx_check_ins_habit_date',
  columns: {#habitId, #localDate},
)
class CheckIns extends Table {
  @override
  String get tableName => 'check_ins';

  TextColumn get id => text()();

  TextColumn get habitId => text().named('habit_id').references(Habits, #id)();

  TextColumn get localDate => text().named('local_date')();

  TextColumn get note => text().nullable()();

  TextColumn get createdAt => text().named('created_at')();

  TextColumn get updatedAt => text().named('updated_at')();

  TextColumn get deletedAt => text().named('deleted_at').nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {habitId, localDate},
  ];
}
