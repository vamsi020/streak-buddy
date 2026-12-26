import 'package:drift/drift.dart';

import 'habits_table.dart';

/// Monotonic record of unlocked milestone badges (never deleted on undo or
/// habit removal).
@DataClassName('BadgeUnlockRow')
class BadgeUnlocks extends Table {
  @override
  String get tableName => 'badge_unlocks';

  TextColumn get badgeId => text().named('badge_id')();

  TextColumn get habitId =>
      text().named('habit_id').nullable().references(Habits, #id)();

  TextColumn get unlockedAt => text().named('unlocked_at')();

  @override
  Set<Column> get primaryKey => {badgeId};
}
