import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/badge_unlocks_table.dart';
import 'tables/check_ins_table.dart';
import 'tables/habits_table.dart';
import 'tables/identity_profile_table.dart';
import 'tables/shield_usages_table.dart';
import 'tables/sync_outbox_table.dart';

export 'tables/badge_unlocks_table.dart';
export 'tables/check_ins_table.dart';
export 'tables/habits_table.dart';
export 'tables/identity_profile_table.dart';
export 'tables/shield_usages_table.dart';
export 'tables/sync_outbox_table.dart';

part 'app_database.g.dart';

/// Single local SQLite database for Streak Buddy managed by Drift.
///
/// Enforces `PRAGMA foreign_keys = ON` on every connection open and pins
/// [schemaVersion] to `1` for Slice 1.
@DriftDatabase(
  tables: [
    IdentityProfiles,
    Habits,
    CheckIns,
    ShieldUsages,
    BadgeUnlocks,
    SyncOutbox,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Opens the default file-backed SQLite database on device storage, or uses
  /// an explicit [executor] when supplied.
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  /// Opens an isolated database backed by [executor] (for example
  /// `NativeDatabase.memory()`) for unit, repository, and widget tests.
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'streak_buddy',
      // Used exclusively when running on Flutter Web (ignored on iOS/Android).
      // Assets live in web/sqlite3.wasm (sqlite3 3.9.4) and
      // web/drift_worker.js (drift 2.36.0).
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }
}
