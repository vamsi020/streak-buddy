import 'package:drift/drift.dart';

import 'habit_groups_table.dart';

/// Owner-only local cache of which personal habit counts for a group (G1).
///
/// Only the caller's own `(group_id, user_id)` links are ever pulled or shown.
/// `habit_id` is stored as an opaque client UUID with no FK to `habits` so an
/// archived or deleted linked habit leaves the relink prompt intact.
@DataClassName('HabitGroupLinkRow')
class HabitGroupLinks extends Table {
  @override
  String get tableName => 'habit_group_links';

  TextColumn get groupId =>
      text().named('group_id').references(HabitGroups, #id,
          onDelete: KeyAction.cascade)();

  TextColumn get userId => text().named('user_id')();

  TextColumn get habitId => text().named('habit_id')();

  TextColumn get createdAt => text().named('created_at')();

  TextColumn get updatedAt => text().named('updated_at')();

  @override
  Set<Column> get primaryKey => {groupId, userId};
}
