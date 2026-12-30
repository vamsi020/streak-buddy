import 'package:drift/drift.dart';

import 'habit_groups_table.dart';

/// Local cache of server-derived group check-in dates (ADR 015, G1).
///
/// Mirrors `public.habit_group_checkins`: `deleted_at` is a tombstone written
/// by the check-ins projection trigger on undo. Clients never emit group
/// check-ins or outbox events.
@DataClassName('HabitGroupCheckInRow')
@TableIndex(
  name: 'idx_habit_group_checkins_group_date',
  columns: {#groupId, #localDate},
)
class HabitGroupCheckins extends Table {
  @override
  String get tableName => 'habit_group_checkins';

  TextColumn get groupId =>
      text().named('group_id').references(HabitGroups, #id,
          onDelete: KeyAction.cascade)();

  TextColumn get userId => text().named('user_id')();

  TextColumn get localDate => text().named('local_date')();

  TextColumn get updatedAt => text().named('updated_at')();

  TextColumn get deletedAt => text().named('deleted_at').nullable()();

  @override
  Set<Column> get primaryKey => {groupId, userId, localDate};
}
