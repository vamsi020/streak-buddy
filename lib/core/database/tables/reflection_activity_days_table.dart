import 'package:drift/drift.dart';

/// Local reflection activity date log (Spec 006 / ADR 014).
///
/// Stores only the local calendar date (`YYYY-MM-DD`) on which a reflection
/// writing was created or extended, plus an optional UTC sync timestamp.
/// Never stores writing text, writing IDs, or topics.
@DataClassName('ReflectionActivityDayRow')
class ReflectionActivityDays extends Table {
  @override
  String get tableName => 'reflection_activity_days';

  /// Local calendar date `YYYY-MM-DD` with at least one create/extend.
  TextColumn get activityDate => text().named('activity_date')();

  /// UTC ISO-8601 timestamp when this date was last synced, or `null`.
  TextColumn get syncedAt => text().named('synced_at').nullable()();

  @override
  Set<Column> get primaryKey => {activityDate};
}
