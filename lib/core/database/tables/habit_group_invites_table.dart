import 'package:drift/drift.dart';

import 'habit_groups_table.dart';

/// Owner-only local cache of revocable group invite codes (spec 005, G1).
@DataClassName('HabitGroupInviteRow')
class HabitGroupInvites extends Table {
  @override
  String get tableName => 'habit_group_invites';

  TextColumn get code => text()();

  TextColumn get groupId =>
      text().named('group_id').references(HabitGroups, #id,
          onDelete: KeyAction.cascade)();

  TextColumn get createdBy => text().named('created_by')();

  TextColumn get expiresAt => text().named('expires_at')();

  TextColumn get revokedAt => text().named('revoked_at').nullable()();

  TextColumn get createdAt => text().named('created_at')();

  @override
  Set<Column> get primaryKey => {code};
}
