import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/badge_unlocks_table.dart';
import 'tables/check_ins_table.dart';
import 'tables/cloud_account_table.dart';
import 'tables/habits_table.dart';
import 'tables/habit_pause_periods_table.dart';
import 'tables/habit_group_checkins_table.dart';
import 'tables/habit_group_invites_table.dart';
import 'tables/habit_group_links_table.dart';
import 'tables/habit_group_members_table.dart';
import 'tables/habit_groups_table.dart';
import 'tables/identity_profile_table.dart';
import 'tables/pulse_drafts_table.dart';
import 'tables/pulse_key_envelope_meta_table.dart';
import 'tables/pulse_questions_table.dart';
import 'tables/pulse_topics_table.dart';
import 'tables/pulse_writings_table.dart';
import 'tables/reflection_activity_days_table.dart';
import 'tables/shield_usages_table.dart';
import 'tables/sync_outbox_table.dart';
import 'database_backup_policy.dart';

export 'tables/badge_unlocks_table.dart';
export 'tables/check_ins_table.dart';
export 'tables/cloud_account_table.dart';
export 'tables/habits_table.dart';
export 'tables/habit_pause_periods_table.dart';
export 'tables/habit_group_checkins_table.dart';
export 'tables/habit_group_invites_table.dart';
export 'tables/habit_group_links_table.dart';
export 'tables/habit_group_members_table.dart';
export 'tables/habit_groups_table.dart';
export 'tables/identity_profile_table.dart';
export 'tables/pulse_drafts_table.dart';
export 'tables/pulse_key_envelope_meta_table.dart';
export 'tables/pulse_questions_table.dart';
export 'tables/pulse_topics_table.dart';
export 'tables/pulse_writings_table.dart';
export 'tables/reflection_activity_days_table.dart';
export 'tables/shield_usages_table.dart';
export 'tables/sync_outbox_table.dart';

part 'app_database.g.dart';

final RegExp _migrationIsoUtcPattern = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z$',
);

void _validateMigrationUtcTimestamp(
  String value, {
  required String column,
  required String rowId,
}) {
  final parsed = DateTime.tryParse(value);
  if (!_migrationIsoUtcPattern.hasMatch(value) ||
      parsed == null ||
      !parsed.isUtc) {
    throw StateError(
      'Migration failed: invalid ISO UTC timestamp in $column for row "$rowId": '
      '"$value". Expected YYYY-MM-DDTHH:mm:ss[.fraction]Z.',
    );
  }
}

/// Single local SQLite database for Streak Buddy managed by Drift.
///
/// Enforces `PRAGMA foreign_keys = ON` on every connection open and persists
/// archive intervals so restoring a habit cannot penalize elapsed pause time.
@DriftDatabase(
  tables: [
    IdentityProfiles,
    CloudAccount,
    Habits,
    HabitPausePeriods,
    CheckIns,
    ShieldUsages,
    BadgeUnlocks,
    SyncOutbox,
    PulseQuestions,
    PulseTopics,
    PulseWritings,
    PulseDrafts,
    PulseKeyEnvelopeMeta,
    ReflectionActivityDays,
    HabitGroups,
    HabitGroupMembers,
    HabitGroupLinks,
    HabitGroupCheckins,
    HabitGroupInvites,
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
  int get schemaVersion => 9;

  Future<void> _validateHabitAuditTimestamps() async {
    final rows = await customSelect(
      'SELECT id, created_at, updated_at, archived_at, deleted_at FROM habits',
    ).get();
    for (final row in rows) {
      final rowId = row.read<String>('id');
      _validateMigrationUtcTimestamp(
        row.read<String>('created_at'),
        column: 'habits.created_at',
        rowId: rowId,
      );
      _validateMigrationUtcTimestamp(
        row.read<String>('updated_at'),
        column: 'habits.updated_at',
        rowId: rowId,
      );
      final archivedAt = row.readNullable<String>('archived_at');
      if (archivedAt != null) {
        _validateMigrationUtcTimestamp(
          archivedAt,
          column: 'habits.archived_at',
          rowId: rowId,
        );
      }
      final deletedAt = row.readNullable<String>('deleted_at');
      if (deletedAt != null) {
        _validateMigrationUtcTimestamp(
          deletedAt,
          column: 'habits.deleted_at',
          rowId: rowId,
        );
      }
    }
  }

  /// Creates the partial unique index mirroring the server's one-active-row
  /// invariant for `(group_id, user_id)`. Declared here rather than via
  /// `@TableIndex` because SQLite partial indexes need a `WHERE` clause.
  Future<void> _createHabitGroupIndexes() async {
    await customStatement('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_habit_group_members_one_active
      ON habit_group_members(group_id, user_id) WHERE left_at IS NULL
    ''');
    await customStatement('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_habit_group_members_one_active_owner
      ON habit_group_members(group_id) WHERE left_at IS NULL AND role = 'owner'
    ''');
    await customStatement('''
      CREATE INDEX IF NOT EXISTS idx_habit_group_members_active_user
      ON habit_group_members(user_id, joined_at) WHERE left_at IS NULL
    ''');
    await customStatement('''
      CREATE INDEX IF NOT EXISTS idx_habit_group_checkins_active
      ON habit_group_checkins(group_id, local_date) WHERE deleted_at IS NULL
    ''');
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await _createHabitGroupIndexes();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      await transaction(() async {
        // Validate every audit timestamp in pre-v3 rows before any DDL or
        // derived date substrings are written so malformed data rolls back
        // cleanly without partially migrating the schema.
        if (from < 3) {
          await _validateHabitAuditTimestamps();
        }

        if (from < 2) {
          final archivedRows = await customSelect(
            'SELECT id, archived_at FROM habits WHERE archived_at IS NOT NULL',
          ).get();

          await m.createTable(habitPausePeriods);
          for (final row in archivedRows) {
            final archivedAt = row.read<String>('archived_at');
            await into(habitPausePeriods).insert(
              HabitPausePeriodsCompanion.insert(
                id: 'migration-archive-${row.read<String>('id')}',
                habitId: row.read<String>('id'),
                startDate: archivedAt.substring(0, 10),
                startedAt: archivedAt,
                createdAt: archivedAt,
              ),
            );
          }
        } else if (from == 2) {
          final pauseRows = await customSelect(
            'SELECT id, started_at, ended_at, created_at FROM habit_pause_periods',
          ).get();
          for (final row in pauseRows) {
            final rowId = row.read<String>('id');
            _validateMigrationUtcTimestamp(
              row.read<String>('started_at'),
              column: 'habit_pause_periods.started_at',
              rowId: rowId,
            );
            final endedAt = row.readNullable<String>('ended_at');
            if (endedAt != null) {
              _validateMigrationUtcTimestamp(
                endedAt,
                column: 'habit_pause_periods.ended_at',
                rowId: rowId,
              );
            }
            _validateMigrationUtcTimestamp(
              row.read<String>('created_at'),
              column: 'habit_pause_periods.created_at',
              rowId: rowId,
            );
          }

          // Rebuild the populated table because SQLite cannot add a NOT NULL
          // column without a default. All timestamps are validated above before
          // any DDL or derived date substrings are written.
          await customStatement('''
            CREATE TABLE habit_pause_periods_v3 (
              id TEXT NOT NULL PRIMARY KEY,
              habit_id TEXT NOT NULL REFERENCES habits(id),
              start_date TEXT NOT NULL,
              end_date TEXT NULL,
              started_at TEXT NOT NULL,
              ended_at TEXT NULL,
              created_at TEXT NOT NULL
            )
          ''');
          await customStatement('''
            INSERT INTO habit_pause_periods_v3
              (id, habit_id, start_date, end_date, started_at, ended_at, created_at)
            SELECT id, habit_id, substr(started_at, 1, 10),
                   CASE WHEN ended_at IS NULL THEN NULL
                        ELSE substr(ended_at, 1, 10) END,
                   started_at, ended_at, created_at
            FROM habit_pause_periods
          ''');
          await customStatement('DROP TABLE habit_pause_periods');
          await customStatement(
            'ALTER TABLE habit_pause_periods_v3 RENAME TO habit_pause_periods',
          );
        }

        if (from < 4) {
          await m.createTable(cloudAccount);
          await m.addColumn(syncOutbox, syncOutbox.nextAttemptAt);
          await m.addColumn(syncOutbox, syncOutbox.deadAt);
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_sync_outbox_drain '
            'ON sync_outbox(dead_at, next_attempt_at, created_at, id)',
          );
        } else if (from < 5) {
          await m.addColumn(cloudAccount, cloudAccount.primaryHandle);
        }

        if (from < 6) {
          // For pre-v4 upgrades, m.createTable(cloudAccount) above already
          // includes primary_handle and last_pulse_rev from the v6 definition.
          if (from >= 4) {
            await m.addColumn(cloudAccount, cloudAccount.lastPulseRev);
          }
          await m.createTable(pulseQuestions);
          await m.createTable(pulseTopics);
          await m.createTable(pulseWritings);
          await m.createTable(pulseDrafts);
          await m.createTable(pulseKeyEnvelopeMeta);
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_pulse_writings_week_active '
            'ON pulse_writings(week_key, deleted_at)',
          );
        }

        if (from < 7) {
          // Additive defaulted column: existing habits become `standard` with
          // no changes to other columns or rows. The inline CHECK matches the
          // v7 table-level check created by `m.createAll()`.
          await customStatement('''
            ALTER TABLE habits ADD COLUMN habit_kind TEXT NOT NULL
            DEFAULT 'standard'
            CHECK (habit_kind IN ('standard', 'reflection'))
          ''');
          await m.createTable(reflectionActivityDays);
        }

        if (from < 8) {
          // Additive cached Habit Groups tables (spec 005, G1). Existing habits,
          // check-ins, shields, badges, outbox, and Pulse rows are untouched.
          // No `sync_outbox` entity types are added (ADR 015).
          await m.createTable(habitGroups);
          await m.createTable(habitGroupMembers);
          await m.createTable(habitGroupLinks);
          await m.createTable(habitGroupCheckins);
          await m.createTable(habitGroupInvites);
          await _createHabitGroupIndexes();
        }

        if (from < 9) {
          // Group freshness is deliberately independent from Slice 2
          // `last_synced_at`; existing installations start with no group pull.
          // Pre-v4 upgrades create the current cloud_account definition above,
          // so only add the column when it is not already present.
          final tables = await customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name = 'cloud_account'",
          ).get();
          if (tables.isNotEmpty) {
            final columns = await customSelect(
              'PRAGMA table_info(cloud_account)',
            ).get();
            final hasGroupFreshness = columns.any(
              (row) => row.read<String>('name') == 'last_groups_pulled_at',
            );
            if (!hasGroupFreshness) {
              await m.addColumn(cloudAccount, cloudAccount.lastGroupsPulledAt);
            }
          }
        }
      });
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      if (details.hadUpgrade) {
        await customStatement('PRAGMA optimize');
      }
      await excludeApplicationDataFromBackup();
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'streak_buddy',
      native: DriftNativeOptions(
        databasePath: () async => (await nativeDatabasePath())!,
      ),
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
