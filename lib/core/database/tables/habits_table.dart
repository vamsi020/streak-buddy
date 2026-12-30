import 'package:drift/drift.dart';

/// Sync-ready habits table with client-generated UUID v4 primary keys,
/// weekly rest-day configuration, shield balances, and soft-delete tombstones.
@DataClassName('HabitRow')
class Habits extends Table {
  @override
  String get tableName => 'habits';

  TextColumn get id => text()();

  TextColumn get title => text()();

  TextColumn get description => text().nullable()();

  TextColumn get iconKey => text().named('icon_key')();

  TextColumn get colorKey => text().named('color_key')();

  /// Semantic kind (`standard` or `reflection`), fixed at creation; existing
  /// rows default to `standard` (v7).
  TextColumn get habitKind =>
      text().named('habit_kind').withDefault(const Constant('standard'))();

  TextColumn get frequencyType => text().named('frequency_type')();

  IntColumn get targetDaysPerWeek => integer().named('target_days_per_week')();

  IntColumn get restDaysPerWeek => integer().named('rest_days_per_week')();

  IntColumn get initialShields =>
      integer().named('initial_shields').withDefault(const Constant(1))();

  IntColumn get shieldsRemaining =>
      integer().named('shields_remaining').withDefault(const Constant(1))();

  TextColumn get createdAt => text().named('created_at')();

  TextColumn get updatedAt => text().named('updated_at')();

  TextColumn get archivedAt => text().named('archived_at').nullable()();

  TextColumn get deletedAt => text().named('deleted_at').nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const <String>[
    "CHECK (habit_kind IN ('standard', 'reflection'))",
  ];
}
