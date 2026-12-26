import 'package:drift/drift.dart';

import 'habits_table.dart';

/// Persistent archive intervals used to freeze streak progression while a habit
/// is inactive. Calendar dates are inclusive and remain stable across timezone
/// changes; the UTC timestamps are retained only for audit.
class HabitPausePeriods extends Table {
  TextColumn get id => text()();
  TextColumn get habitId => text().named('habit_id').references(Habits, #id)();
  TextColumn get startDate => text().named('start_date')();
  TextColumn get endDate => text().named('end_date').nullable()();
  TextColumn get startedAt => text().named('started_at')();
  TextColumn get endedAt => text().named('ended_at').nullable()();
  TextColumn get createdAt => text().named('created_at')();

  @override
  String get tableName => 'habit_pause_periods';

  @override
  Set<Column<Object>> get primaryKey => {id};
}
