import 'package:drift/drift.dart';

import 'habit_groups_table.dart';

/// Local cache of a group's membership history (spec 005, G1).
///
/// Includes left rows so required-member history can be evaluated locally;
/// `user_id` is an opaque server UUID and only `display_handle` is displayed.
@DataClassName('HabitGroupMemberRow')
@TableIndex(name: 'idx_habit_group_members_group_joined', columns: {#groupId, #joinedAt, #id})
class HabitGroupMembers extends Table {
  @override
  String get tableName => 'habit_group_members';

  TextColumn get id => text()();

  TextColumn get groupId =>
      text().named('group_id').references(HabitGroups, #id,
          onDelete: KeyAction.cascade)();

  TextColumn get userId => text().named('user_id')();

  TextColumn get displayHandle => text().named('display_handle')();

  TextColumn get role => text()();

  TextColumn get joinedAt => text().named('joined_at')();

  TextColumn get joinedDate => text().named('joined_date')();

  TextColumn get leftAt => text().named('left_at').nullable()();

  TextColumn get leftDate => text().named('left_date').nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const <String>[
    "CHECK (role IN ('owner', 'member'))",
    '''CHECK ((left_at IS NULL) = (left_date IS NULL)
      AND (left_date IS NULL OR left_date >= joined_date))''',
  ];
}
