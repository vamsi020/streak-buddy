import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/database/app_database.dart';

Future<void> _createLegacyHabitSchema(
  String path, {
  required int version,
}) async {
  final legacy = _LegacyDatabase(
    NativeDatabase(File(path), enableMigrations: false),
  );
  await legacy.executor.ensureOpen(legacy);
  final executor = legacy.executor;
  try {
    await executor.runCustom('''CREATE TABLE habits (
      id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, description TEXT NULL,
      icon_key TEXT NOT NULL, color_key TEXT NOT NULL, frequency_type TEXT NOT NULL,
      target_days_per_week INTEGER NOT NULL, rest_days_per_week INTEGER NOT NULL,
      initial_shields INTEGER NOT NULL DEFAULT 1,
      shields_remaining INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL, archived_at TEXT NULL, deleted_at TEXT NULL
    )''');
    if (version >= 2) {
      await executor.runCustom('''CREATE TABLE habit_pause_periods (
        id TEXT NOT NULL PRIMARY KEY, habit_id TEXT NOT NULL REFERENCES habits(id),
        started_at TEXT NOT NULL, ended_at TEXT NULL, created_at TEXT NOT NULL
      )''');
    }
    if (version >= 3) {
      await executor.runCustom('DROP TABLE habit_pause_periods');
      await executor.runCustom('''CREATE TABLE habit_pause_periods (
        id TEXT NOT NULL PRIMARY KEY, habit_id TEXT NOT NULL REFERENCES habits(id),
        start_date TEXT NOT NULL, end_date TEXT NULL,
        started_at TEXT NOT NULL, ended_at TEXT NULL, created_at TEXT NOT NULL
      )''');
    }
    await executor.runCustom('''CREATE TABLE sync_outbox (
      id TEXT NOT NULL PRIMARY KEY, entity_type TEXT NOT NULL,
      entity_id TEXT NOT NULL, operation TEXT NOT NULL,
      payload_json TEXT NOT NULL, created_at TEXT NOT NULL,
      attempts INTEGER NOT NULL DEFAULT 0, last_error TEXT NULL
    )''');
    await executor.runCustom('PRAGMA user_version = $version');
  } finally {
    await executor.close();
  }
}

/// Reverts the v7 additions (habit_kind column and reflection_activity_days)
/// on an already-open file so upgrade tests can seed rows through the current
/// schema and then reopen the exact v6 shape.
Future<void> _removeV7SchemaAdditions(QueryExecutor executor) async {
  await executor.runCustom('''
    CREATE TABLE habits_v6 (
      id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, description TEXT NULL,
      icon_key TEXT NOT NULL, color_key TEXT NOT NULL, frequency_type TEXT NOT NULL,
      target_days_per_week INTEGER NOT NULL, rest_days_per_week INTEGER NOT NULL,
      initial_shields INTEGER NOT NULL DEFAULT 1,
      shields_remaining INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL, archived_at TEXT NULL, deleted_at TEXT NULL
    )
  ''');
  await executor.runCustom('''
    INSERT INTO habits_v6 (
      id, title, description, icon_key, color_key, frequency_type,
      target_days_per_week, rest_days_per_week, initial_shields,
      shields_remaining, created_at, updated_at, archived_at, deleted_at
    )
    SELECT id, title, description, icon_key, color_key, frequency_type,
           target_days_per_week, rest_days_per_week, initial_shields,
           shields_remaining, created_at, updated_at, archived_at, deleted_at
    FROM habits
  ''');
  await executor.runCustom('DROP TABLE habits');
  await executor.runCustom('ALTER TABLE habits_v6 RENAME TO habits');
  await executor.runCustom('DROP TABLE reflection_activity_days');
}

class _LegacyDatabase extends GeneratedDatabase {
  _LegacyDatabase(super.executor);

  @override
  List<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];

  @override
  int get schemaVersion => 1;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> insertHabit({
    String id = 'habit-1',
    String title = 'Morning Run',
  }) async {
    await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            id: id,
            title: title,
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: 'daily',
            targetDaysPerWeek: 7,
            restDaysPerWeek: 0,
            createdAt: '2026-01-01T08:00:00Z',
            updatedAt: '2026-01-01T08:00:00Z',
          ),
        );
  }

  group('AppDatabase schema v4', () {
    test('migrates v1 archived habits and outbox to v4 and is repeat-open safe', () async {
      await db.close();
      final dir = await Directory.systemTemp.createTemp('streak-v1-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/streak.sqlite';
      await _createLegacyHabitSchema(path, version: 1);
      final fixture = NativeDatabase(File(path), enableMigrations: false);
      await fixture.ensureOpen(_LegacyDatabase(fixture));
      await fixture.runCustom('''INSERT INTO habits VALUES
        ('archived','Archived',NULL,'run','ember','daily',7,0,1,1,
         '2026-01-01T00:00:00.000Z','2026-01-02T00:00:00.000Z',
         '2026-01-10T23:30:00.000Z',NULL),
        ('active','Active',NULL,'run','ember','daily',7,0,1,1,
         '2026-01-01T00:00:00.000Z','2026-01-02T00:00:00.000Z',NULL,NULL)''');
      await fixture.runCustom('''INSERT INTO sync_outbox VALUES
        ('outbox-v1','habit','active','upsert','{"id":"active"}',
         '2026-01-01T00:00:00.000Z',0,NULL)''');
      await fixture.close();

      db = AppDatabase.forTesting(NativeDatabase(File(path)));
      expect(
        await db.customSelect('PRAGMA user_version').getSingle(),
        isNotNull,
      );
      expect(
        (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
          'user_version',
        ),
        9,
      );
      final columns = await db
          .customSelect("PRAGMA table_info('habit_pause_periods')")
          .get();
      expect(
        columns.map((c) => c.read<String>('name')),
        containsAll(['start_date', 'end_date']),
      );
      final pauses = await db.select(db.habitPausePeriods).get();
      expect(pauses, hasLength(1));
      expect(pauses.single.habitId, 'archived');
      expect(pauses.single.startDate, '2026-01-10');
      expect(pauses.single.endDate, isNull);
      expect((await db.select(db.habits).get()).length, 2);
      final outboxRows = await db.select(db.syncOutbox).get();
      expect(outboxRows, hasLength(1));
      expect(outboxRows.single.id, 'outbox-v1');
      expect(outboxRows.single.nextAttemptAt, isNull);
      expect(outboxRows.single.deadAt, isNull);
      await db.close();

      db = AppDatabase.forTesting(NativeDatabase(File(path)));
      expect(await db.select(db.habitPausePeriods).get(), hasLength(1));
    });

    test(
      'migrates v2 pause audit timestamps and outbox to v4 deterministically',
      () async {
        await db.close();
        final dir = await Directory.systemTemp.createTemp('streak-v2-');
        addTearDown(() => dir.delete(recursive: true));
        final path = '${dir.path}/streak.sqlite';
        await _createLegacyHabitSchema(path, version: 2);
        final fixture = NativeDatabase(File(path), enableMigrations: false);
        await fixture.ensureOpen(_LegacyDatabase(fixture));
        await fixture.runCustom('''INSERT INTO habits VALUES
        ('archived','Archived',NULL,'run','ember','daily',7,0,1,1,
         '2026-01-01T00:00:00.000Z','2026-01-02T00:00:00.000Z',NULL,NULL)''');
        await fixture.runCustom('''INSERT INTO habit_pause_periods VALUES
        ('pause','archived','2026-02-03T23:30:00.000Z',
         '2026-02-05T01:00:00.000Z','2026-02-03T23:30:00.000Z')''');
        await fixture.runCustom('''INSERT INTO sync_outbox VALUES
        ('outbox-v2','habit_pause_period','pause','upsert','{"id":"pause"}',
         '2026-02-03T23:30:00.000Z',1,'network_unavailable')''');
        await fixture.close();

        db = AppDatabase.forTesting(NativeDatabase(File(path)));
        final pause = await db.select(db.habitPausePeriods).getSingle();
        expect(pause.startDate, '2026-02-03');
        expect(pause.endDate, '2026-02-05');
        expect(
          (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
            'user_version',
          ),
          9,
        );
        final outbox = await db.select(db.syncOutbox).getSingle();
        expect(outbox.id, 'outbox-v2');
        expect(outbox.attempts, 1);
        expect(outbox.lastError, 'network_unavailable');
        expect(outbox.nextAttemptAt, isNull);
        expect(outbox.deadAt, isNull);
      },
    );

    test(
      'migrates populated v3 database to v4 preserving rows and adding cloud_account and drain index',
      () async {
        await db.close();
        final dir = await Directory.systemTemp.createTemp('streak-v3-');
        addTearDown(() => dir.delete(recursive: true));
        final path = '${dir.path}/streak.sqlite';
        await _createLegacyHabitSchema(path, version: 3);
        final fixture = NativeDatabase(File(path), enableMigrations: false);
        await fixture.ensureOpen(_LegacyDatabase(fixture));
        await fixture.runCustom('''INSERT INTO habits VALUES
          ('h1','Run',NULL,'run','ember','daily',7,0,1,1,
           '2026-01-01T00:00:00.000Z','2026-01-02T00:00:00.000Z',NULL,NULL)''');
        await fixture.runCustom('''INSERT INTO habit_pause_periods VALUES
          ('p1','h1','2026-02-01','2026-02-02',
           '2026-02-01T00:00:00.000Z','2026-02-02T00:00:00.000Z',
           '2026-02-01T00:00:00.000Z')''');
        await fixture.runCustom('''INSERT INTO sync_outbox VALUES
          ('o1','habit','h1','upsert','{"id":"h1"}','2026-01-01T00:00:00.000Z',0,NULL),
          ('o2','habit_pause_period','p1','upsert','{"id":"p1"}','2026-02-01T00:00:00.000Z',2,'timeout')''');
        await fixture.close();

        db = AppDatabase.forTesting(NativeDatabase(File(path)));
        expect(
          (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
            'user_version',
          ),
          9,
        );
        expect(await db.select(db.habits).get(), hasLength(1));
        expect(await db.select(db.habitPausePeriods).get(), hasLength(1));
        final outbox = await (db.select(db.syncOutbox)
              ..orderBy([(t) => OrderingTerm.asc(t.id)]))
            .get();
        expect(outbox, hasLength(2));
        expect(outbox[0].id, 'o1');
        expect(outbox[0].nextAttemptAt, isNull);
        expect(outbox[0].deadAt, isNull);
        expect(outbox[1].id, 'o2');
        expect(outbox[1].attempts, 2);
        expect(outbox[1].lastError, 'timeout');

        final indexRows = await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'index' "
              "AND name = 'idx_sync_outbox_drain'",
            )
            .get();
        expect(indexRows, hasLength(1));

        await db.into(db.cloudAccount).insert(
          CloudAccountCompanion.insert(
            createdAt: '2026-12-27T00:00:00.000Z',
            updatedAt: '2026-12-27T00:00:00.000Z',
          ),
        );
        final account = await db.select(db.cloudAccount).getSingle();
        expect(account.id, 'local');
        expect(account.userId, isNull);
        expect(account.accountState, 'local_only');
        expect(account.visibilityTier, 'anonymous');
        expect(account.lastPulledRev, 0);
        expect(account.lastSyncedAt, isNull);
        expect(account.lastSyncError, isNull);
        expect(account.claimIdempotencyKey, isNull);
        expect(account.primaryHandle, isNull);
      },
    );

    test(
      'migrates v4 database to v5 adding cloud_account.primary_handle while preserving values',
      () async {
        await db.close();
        final dir = await Directory.systemTemp.createTemp('streak-v4-');
        addTearDown(() => dir.delete(recursive: true));
        final path = '${dir.path}/streak.sqlite';

        // Create a v5 schema via the app, seed a cloud_account row, then
        // downgrade the file to a v4 shape by dropping primary_handle.
        final seedDb = AppDatabase.forTesting(NativeDatabase(File(path)));
        await seedDb
            .into(seedDb.cloudAccount)
            .insert(
              CloudAccountCompanion.insert(
                accountState: const Value('anonymous_cloud'),
                userId: const Value('11111111-1111-1111-1111-111111111111'),
                visibilityTier: const Value('public'),
                lastPulledRev: const Value(42),
                createdAt: '2026-12-27T00:00:00.000Z',
                updatedAt: '2026-12-27T00:00:00.000Z',
              ),
            );
        await seedDb.close();

        final legacy = NativeDatabase(File(path), enableMigrations: false);
        await legacy.ensureOpen(_LegacyDatabase(legacy));
        await legacy.runCustom('DROP TABLE pulse_questions');
        await legacy.runCustom('DROP TABLE pulse_topics');
        await legacy.runCustom('DROP TABLE pulse_writings');
        await legacy.runCustom('DROP TABLE pulse_drafts');
        await legacy.runCustom('DROP TABLE pulse_key_envelope_meta');
        await _removeV7SchemaAdditions(legacy);
        await legacy.runCustom(
          'ALTER TABLE cloud_account DROP COLUMN primary_handle',
        );
        await legacy.runCustom(
          'ALTER TABLE cloud_account DROP COLUMN last_pulse_rev',
        );
        await legacy.runCustom('PRAGMA user_version = 4');
        await legacy.close();

        db = AppDatabase.forTesting(NativeDatabase(File(path)));
        expect(
          (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
            'user_version',
          ),
          9,
        );
        final account = await db.select(db.cloudAccount).getSingle();
        expect(account.accountState, 'anonymous_cloud');
        expect(account.userId, '11111111-1111-1111-1111-111111111111');
        expect(account.visibilityTier, 'public');
        expect(account.lastPulledRev, 42);
        expect(account.lastPulseRev, 0);
        expect(account.primaryHandle, isNull);
      },
    );

    test(
      'migrates populated v5 database to v6 preserving Slice 2 data and creating Pulse tables & index',
      () async {
        await db.close();
        final dir = await Directory.systemTemp.createTemp('streak-v5-');
        addTearDown(() => dir.delete(recursive: true));
        final path = '${dir.path}/streak.sqlite';

        final seedDb = AppDatabase.forTesting(NativeDatabase(File(path)));
        await seedDb
            .into(seedDb.cloudAccount)
            .insert(
              CloudAccountCompanion.insert(
                accountState: const Value('claimed'),
                userId: const Value('22222222-2222-4222-8222-222222222222'),
                primaryHandle: const Value('Steady-Fox-ABCD'),
                visibilityTier: const Value('public'),
                lastPulledRev: const Value(99),
                createdAt: '2026-12-27T00:00:00.000Z',
                updatedAt: '2026-12-28T00:00:00.000Z',
              ),
            );
        await seedDb
            .into(seedDb.habits)
            .insert(
              HabitsCompanion.insert(
                id: 'habit-v5',
                title: 'Read',
                iconKey: 'book',
                colorKey: 'moss',
                frequencyType: 'daily',
                targetDaysPerWeek: 7,
                restDaysPerWeek: 0,
                createdAt: '2026-12-27T00:00:00.000Z',
                updatedAt: '2026-12-27T00:00:00.000Z',
              ),
            );
        await seedDb
            .into(seedDb.syncOutbox)
            .insert(
              SyncOutboxCompanion.insert(
                id: 'outbox-v5',
                entityType: 'habit',
                entityId: 'habit-v5',
                operation: 'upsert',
                payloadJson: '{"id":"habit-v5"}',
                createdAt: '2026-12-27T00:00:00.000Z',
              ),
            );
        await seedDb.close();

        // Downgrade file back to exact v5 shape before reopening at v6.
        final legacy = NativeDatabase(File(path), enableMigrations: false);
        await legacy.ensureOpen(_LegacyDatabase(legacy));
        await legacy.runCustom('DROP TABLE pulse_questions');
        await legacy.runCustom('DROP TABLE pulse_topics');
        await legacy.runCustom('DROP TABLE pulse_writings');
        await legacy.runCustom('DROP TABLE pulse_drafts');
        await legacy.runCustom('DROP TABLE pulse_key_envelope_meta');
        await _removeV7SchemaAdditions(legacy);
        await legacy.runCustom(
          'ALTER TABLE cloud_account DROP COLUMN last_pulse_rev',
        );
        await legacy.runCustom('PRAGMA user_version = 5');
        await legacy.close();

        db = AppDatabase.forTesting(NativeDatabase(File(path)));
        expect(
          (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
            'user_version',
          ),
          9,
        );
        final account = await db.select(db.cloudAccount).getSingle();
        expect(account.accountState, 'claimed');
        expect(account.primaryHandle, 'Steady-Fox-ABCD');
        expect(account.lastPulledRev, 99);
        expect(account.lastPulseRev, 0);
        final migratedHabit = await db.select(db.habits).getSingle();
        expect(migratedHabit.id, 'habit-v5');
        expect(migratedHabit.habitKind, 'standard');
        expect(await db.select(db.syncOutbox).get(), hasLength(1));

        final tables = (await db
                .customSelect(
                  "SELECT name FROM sqlite_master WHERE type = 'table' "
                  "AND name NOT LIKE 'sqlite_%'",
                )
                .get())
            .map((r) => r.read<String>('name'))
            .toSet();
        expect(
          tables,
          containsAll(<String>{
            'pulse_questions',
            'pulse_topics',
            'pulse_writings',
            'pulse_drafts',
            'pulse_key_envelope_meta',
            'reflection_activity_days',
          }),
        );

        final indexRows = await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'index' "
              "AND name = 'idx_pulse_writings_week_active'",
            )
            .get();
        expect(indexRows, hasLength(1));

        // Repeat-open safety check.
        await db.close();
        db = AppDatabase.forTesting(NativeDatabase(File(path)));
        expect(
          (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
            'user_version',
          ),
          9,
        );
      },
    );
    test('migrates populated v6 database to v7 defaulting habit_kind to standard and preserving all rows', () async {
      await db.close();
      final dir = await Directory.systemTemp.createTemp('streak-v6-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/streak.sqlite';

      final seedDb = AppDatabase.forTesting(NativeDatabase(File(path)));
      await seedDb
          .into(seedDb.habits)
          .insert(
            HabitsCompanion.insert(
              id: 'habit-v6',
              title: 'Run',
              iconKey: 'run',
              colorKey: 'ember',
              frequencyType: 'daily',
              targetDaysPerWeek: 7,
              restDaysPerWeek: 0,
              createdAt: '2026-12-01T00:00:00.000Z',
              updatedAt: '2026-12-02T00:00:00.000Z',
            ),
          );
      await seedDb
          .into(seedDb.habitPausePeriods)
          .insert(
            HabitPausePeriodsCompanion.insert(
              id: 'pause-v6',
              habitId: 'habit-v6',
              startDate: '2026-12-03',
              endDate: const Value('2026-12-04'),
              startedAt: '2026-12-03T00:00:00.000Z',
              endedAt: const Value('2026-12-04T00:00:00.000Z'),
              createdAt: '2026-12-03T00:00:00.000Z',
            ),
          );
      await seedDb
          .into(seedDb.checkIns)
          .insert(
            CheckInsCompanion.insert(
              id: 'ci-v6',
              habitId: 'habit-v6',
              localDate: '2026-12-02',
              note: const Value('kept note'),
              createdAt: '2026-12-02T08:00:00.000Z',
              updatedAt: '2026-12-02T08:00:00.000Z',
            ),
          );
      await seedDb
          .into(seedDb.shieldUsages)
          .insert(
            ShieldUsagesCompanion.insert(
              id: 'su-v6',
              habitId: 'habit-v6',
              coveredDate: '2026-12-05',
              reason: 'missed_day',
              createdAt: '2026-12-06T00:00:00.000Z',
            ),
          );
      await seedDb
          .into(seedDb.badgeUnlocks)
          .insert(
            BadgeUnlocksCompanion.insert(
              badgeId: 'first_checkin',
              habitId: const Value('habit-v6'),
              unlockedAt: '2026-12-02T08:05:00.000Z',
            ),
          );
      await seedDb
          .into(seedDb.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              id: 'outbox-v6',
              entityType: 'habit',
              entityId: 'habit-v6',
              operation: 'upsert',
              payloadJson: '{"id":"habit-v6"}',
              createdAt: '2026-12-02T08:01:00.000Z',
              attempts: const Value(2),
              lastError: const Value('timeout'),
            ),
          );
      await seedDb
          .into(seedDb.pulseQuestions)
          .insert(
            PulseQuestionsCompanion.insert(
              id: 'q-v6',
              prompt: 'What stayed with you?',
              family: 'self_reflection',
              active: 1,
              sortOrder: 1,
              version: 1,
              syncedAt: '2026-12-28T00:00:00.000Z',
            ),
          );
      await seedDb
          .into(seedDb.pulseTopics)
          .insert(
            PulseTopicsCompanion.insert(
              id: 't-v6',
              label: 'Topic v6',
              active: 1,
              version: 1,
              syncedAt: '2026-12-28T00:00:00.000Z',
            ),
          );
      await seedDb
          .into(seedDb.pulseWritings)
          .insert(
            PulseWritingsCompanion.insert(
              id: 'w-v6',
              authorId: 'anon_aaaaaaaaaaaaaaaa',
              questionId: const Value('q-v6'),
              bodyCiphertext: 'Y2lwaGVydGV4dA',
              bodyNonce: 'bm9uY2U',
              topicIdsJson: const Value('["t-v6"]'),
              weekKey: '2026-12-28',
              createdAt: '2026-12-29T00:00:00.000Z',
              updatedAt: '2026-12-29T01:00:00.000Z',
              syncState: 'synced',
              revision: const Value(2),
              classifiedRevision: const Value(2),
            ),
          );
      await seedDb
          .into(seedDb.pulseDrafts)
          .insert(
            PulseDraftsCompanion.insert(
              id: 'draft-v6',
              bodyCiphertext: 'ZHJhZnRjaXBoZXI',
              bodyNonce: 'ZHJhZnRub25jZQ',
              updatedAt: '2026-12-29T02:00:00.000Z',
            ),
          );
      await seedDb
          .into(seedDb.pulseKeyEnvelopeMeta)
          .insert(
            PulseKeyEnvelopeMetaCompanion.insert(
              envelopeVersion: 2,
              hasRecoveryEnvelope: 1,
              syncedAt: const Value('2026-12-29T03:00:00.000Z'),
            ),
          );
      await seedDb.close();

      // Revert only the v7 additions to recreate the exact v6 shape.
      final legacy = NativeDatabase(File(path), enableMigrations: false);
      await legacy.ensureOpen(_LegacyDatabase(legacy));
      await _removeV7SchemaAdditions(legacy);
      await legacy.runCustom('PRAGMA user_version = 6');
      await legacy.close();

      db = AppDatabase.forTesting(NativeDatabase(File(path)));
      expect(
        (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
          'user_version',
        ),
        9,
      );

      final habit = await db.select(db.habits).getSingle();
      expect(habit.id, 'habit-v6');
      expect(habit.title, 'Run');
      expect(habit.habitKind, 'standard');

      final pause = await db.select(db.habitPausePeriods).getSingle();
      expect(pause.id, 'pause-v6');
      expect(pause.startDate, '2026-12-03');
      expect(pause.endDate, '2026-12-04');

      final checkIn = await db.select(db.checkIns).getSingle();
      expect(checkIn.id, 'ci-v6');
      expect(checkIn.note, 'kept note');

      final shield = await db.select(db.shieldUsages).getSingle();
      expect(shield.id, 'su-v6');
      expect(shield.coveredDate, '2026-12-05');

      final badge = await db.select(db.badgeUnlocks).getSingle();
      expect(badge.badgeId, 'first_checkin');
      expect(badge.habitId, 'habit-v6');

      final outbox = await db.select(db.syncOutbox).getSingle();
      expect(outbox.id, 'outbox-v6');
      expect(outbox.attempts, 2);
      expect(outbox.lastError, 'timeout');

      final question = await db.select(db.pulseQuestions).getSingle();
      expect(question.id, 'q-v6');
      final topic = await db.select(db.pulseTopics).getSingle();
      expect(topic.id, 't-v6');
      final writing = await db.select(db.pulseWritings).getSingle();
      expect(writing.id, 'w-v6');
      expect(writing.bodyCiphertext, 'Y2lwaGVydGV4dA');
      expect(writing.bodyNonce, 'bm9uY2U');
      expect(writing.weekKey, '2026-12-28');
      expect(writing.syncState, 'synced');
      expect(writing.revision, 2);
      expect(writing.classifiedRevision, 2);
      final draft = await db.select(db.pulseDrafts).getSingle();
      expect(draft.id, 'draft-v6');
      expect(draft.bodyCiphertext, 'ZHJhZnRjaXBoZXI');
      final envelope = await db.select(db.pulseKeyEnvelopeMeta).getSingle();
      expect(envelope.envelopeVersion, 2);
      expect(envelope.hasRecoveryEnvelope, 1);

      // New v7 table starts empty and enforces its date primary key.
      expect(await db.select(db.reflectionActivityDays).get(), isEmpty);
      await db
          .into(db.reflectionActivityDays)
          .insert(
            ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-30'),
          );
      final activityDay = await db
          .select(db.reflectionActivityDays)
          .getSingle();
      expect(activityDay.activityDate, '2026-12-30');
      expect(activityDay.syncedAt, isNull);
      await expectLater(
        () => db
            .into(db.reflectionActivityDays)
            .insert(
              ReflectionActivityDaysCompanion.insert(
                activityDate: '2026-12-30',
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // habit_kind CHECK rejects invalid values and accepts reflection.
      await expectLater(
        () => db
            .into(db.habits)
            .insert(
              HabitsCompanion.insert(
                id: 'habit-invalid-kind',
                title: 'Invalid',
                iconKey: 'run',
                colorKey: 'ember',
                frequencyType: 'daily',
                targetDaysPerWeek: 7,
                restDaysPerWeek: 0,
                createdAt: '2026-12-30T00:00:00.000Z',
                updatedAt: '2026-12-30T00:00:00.000Z',
                habitKind: const Value('mindfulness'),
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
      await db
          .into(db.habits)
          .insert(
            HabitsCompanion.insert(
              id: 'habit-reflection',
              title: 'Reflect',
              iconKey: 'journal',
              colorKey: 'violet',
              frequencyType: 'daily',
              targetDaysPerWeek: 7,
              restDaysPerWeek: 0,
              createdAt: '2026-12-30T00:00:00.000Z',
              updatedAt: '2026-12-30T00:00:00.000Z',
              habitKind: const Value('reflection'),
            ),
          );
      final reflectionHabit = await (db.select(
        db.habits,
      )..where((h) => h.id.equals('habit-reflection'))).getSingle();
      expect(reflectionHabit.habitKind, 'reflection');

      // Repeat-open safety check at v7.
      await db.close();
      db = AppDatabase.forTesting(NativeDatabase(File(path)));
      expect(
        (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
          'user_version',
        ),
        9,
      );
    });

    for (final version in [1, 2]) {
      test(
        'rejects malformed v$version timestamps without migrating schema',
        () async {
          await db.close();
          final dir = await Directory.systemTemp.createTemp(
            'streak-malformed-v$version-',
          );
          addTearDown(() => dir.delete(recursive: true));
          final path = '${dir.path}/streak.sqlite';
          await _createLegacyHabitSchema(path, version: version);
          final fixture = NativeDatabase(File(path), enableMigrations: false);
          await fixture.ensureOpen(_LegacyDatabase(fixture));
          final archivedAt = version == 1 ? 'not-a-timestamp' : null;
          await fixture.runCustom(
            '''INSERT INTO habits VALUES
          ('bad','Bad',NULL,'run','ember','daily',7,0,1,1,
           '2026-01-01T00:00:00.000Z','2026-01-02T00:00:00.000Z',?,NULL)''',
            [archivedAt],
          );
          if (version == 2) {
            await fixture.runCustom('''INSERT INTO habit_pause_periods VALUES
            ('bad-pause','bad','2026-02-03 23:30:00',NULL,
             '2026-02-03T23:30:00.000Z')''');
          }
          await fixture.close();

          db = AppDatabase.forTesting(NativeDatabase(File(path)));
          await expectLater(
            db.customSelect('SELECT 1').get(),
            throwsA(
              isA<StateError>().having(
                (e) => e.message,
                'message',
                allOf(
                  contains('Migration failed'),
                  contains('invalid ISO UTC timestamp'),
                ),
              ),
            ),
          );
          await db.close();

          final untouched = NativeDatabase(File(path), enableMigrations: false);
          await untouched.ensureOpen(_LegacyDatabase(untouched));
          final userVersion = await untouched.runSelect(
            'PRAGMA user_version',
            [],
          );
          expect(userVersion.single.values.single, version);
          final pauses = await untouched.runSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'habit_pause_periods'",
            [],
          );
          expect(pauses.length, version == 2 ? 1 : 0);
          if (version == 2) {
            final columns = await untouched.runSelect(
              "PRAGMA table_info('habit_pause_periods')",
              [],
            );
            expect(
              columns.map((row) => row['name']),
              isNot(contains('start_date')),
            );
          }
          await untouched.close();
          db = AppDatabase.forTesting(NativeDatabase.memory());
        },
      );
    }

    test(
      'rejects malformed v2 pause created_at without migrating schema',
      () async {
        await db.close();
        final dir = await Directory.systemTemp.createTemp('streak-malformed-v2-created-');
        addTearDown(() => dir.delete(recursive: true));
        final path = '${dir.path}/streak.sqlite';
        await _createLegacyHabitSchema(path, version: 2);
        final fixture = NativeDatabase(File(path), enableMigrations: false);
        await fixture.ensureOpen(_LegacyDatabase(fixture));
        await fixture.runCustom('''INSERT INTO habits VALUES
          ('habit','Habit',NULL,'run','ember','daily',7,0,1,1,
           '2026-01-01T00:00:00.000Z','2026-01-02T00:00:00.000Z',NULL,NULL)''');
        await fixture.runCustom('''INSERT INTO habit_pause_periods VALUES
          ('pause','habit','2026-02-03T23:30:00.000Z',NULL,'bad-created-at')''');
        await fixture.close();

        db = AppDatabase.forTesting(NativeDatabase(File(path)));
        await expectLater(
          db.customSelect('SELECT 1').get(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('Migration failed'),
                contains('habit_pause_periods.created_at'),
                contains('bad-created-at'),
              ),
            ),
          ),
        );
        await db.close();

        final untouched = NativeDatabase(File(path), enableMigrations: false);
        await untouched.ensureOpen(_LegacyDatabase(untouched));
        final userVersion = await untouched.runSelect(
          'PRAGMA user_version',
          [],
        );
        expect(userVersion.single.values.single, 2);
        final columns = await untouched.runSelect(
          "PRAGMA table_info('habit_pause_periods')",
          [],
        );
        expect(
          columns.map((row) => row['name']),
          isNot(contains('start_date')),
        );
        await untouched.close();
        db = AppDatabase.forTesting(NativeDatabase.memory());
      },
    );

    test(
      'rejects malformed v1 habit created_at without creating pause table',
      () async {
        await db.close();
        final dir = await Directory.systemTemp.createTemp('streak-malformed-v1-created-');
        addTearDown(() => dir.delete(recursive: true));
        final path = '${dir.path}/streak.sqlite';
        await _createLegacyHabitSchema(path, version: 1);
        final fixture = NativeDatabase(File(path), enableMigrations: false);
        await fixture.ensureOpen(_LegacyDatabase(fixture));
        await fixture.runCustom('''INSERT INTO habits VALUES
          ('bad','Bad',NULL,'run','ember','daily',7,0,1,1,
           'not-a-created-timestamp','2026-01-02T00:00:00.000Z',NULL,NULL)''');
        await fixture.close();

        db = AppDatabase.forTesting(NativeDatabase(File(path)));
        await expectLater(
          db.customSelect('SELECT 1').get(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('Migration failed'),
                contains('habits.created_at'),
              ),
            ),
          ),
        );
        await db.close();

        final untouched = NativeDatabase(File(path), enableMigrations: false);
        await untouched.ensureOpen(_LegacyDatabase(untouched));
        final userVersion = await untouched.runSelect(
          'PRAGMA user_version',
          [],
        );
        expect(userVersion.single.values.single, 1);
        final pauseTable = await untouched.runSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'habit_pause_periods'",
          [],
        );
        expect(pauseTable, isEmpty);
        await untouched.close();
        db = AppDatabase.forTesting(NativeDatabase.memory());
      },
    );

    test('creates all 19 tables and core / group indexes', () async {
      final tableRows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name NOT LIKE 'sqlite_%'",
          )
          .get();

      final tableNames = tableRows
          .map((row) => row.read<String>('name'))
          .toSet();

      expect(
        tableNames,
        containsAll(<String>{
          'identity_profile',
          'cloud_account',
          'habits',
          'habit_pause_periods',
          'check_ins',
          'shield_usages',
          'badge_unlocks',
          'sync_outbox',
          'reflection_activity_days',
          'habit_groups',
          'habit_group_members',
          'habit_group_links',
          'habit_group_checkins',
          'habit_group_invites',
        }),
      );

      final indexRows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' "
            "AND name IN ('idx_check_ins_habit_date', 'idx_sync_outbox_drain', "
            "'idx_habit_group_members_one_active', "
            "'idx_habit_group_members_one_active_owner', "
            "'idx_habit_group_checkins_active')",
          )
          .get();

      expect(
        indexRows.map((r) => r.read<String>('name')).toSet(),
        containsAll(<String>{
          'idx_check_ins_habit_date',
          'idx_sync_outbox_drain',
          'idx_habit_group_members_one_active',
          'idx_habit_group_members_one_active_owner',
          'idx_habit_group_checkins_active',
        }),
      );
    });

    test('enforces cloud_account singleton defaults and CHECK constraints', () async {
      await db.into(db.cloudAccount).insert(
        CloudAccountCompanion.insert(
          createdAt: '2026-12-27T00:00:00.000Z',
          updatedAt: '2026-12-27T00:00:00.000Z',
        ),
      );
      final account = await db.select(db.cloudAccount).getSingle();
      expect(account.id, 'local');
      expect(account.userId, isNull);
      expect(account.accountState, 'local_only');
      expect(account.visibilityTier, 'anonymous');
      expect(account.lastPulledRev, 0);
      expect(account.lastSyncedAt, isNull);
      expect(account.lastSyncError, isNull);
      expect(account.claimIdempotencyKey, isNull);

      await expectLater(
        () => db.customStatement(
          "UPDATE cloud_account SET account_state = 'invalid' WHERE id = 'local'",
        ),
        throwsA(isA<SqliteException>()),
      );
      await expectLater(
        () => db.customStatement(
          "UPDATE cloud_account SET visibility_tier = 'friends' WHERE id = 'local'",
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('enforces PRAGMA foreign_keys = ON', () async {
      final pragmaRow = await db
          .customSelect('PRAGMA foreign_keys')
          .getSingle();
      expect(pragmaRow.read<int>('foreign_keys'), 1);

      // Inserting a check-in referencing a non-existent habit must fail.
      await expectLater(
        () => db
            .into(db.checkIns)
            .insert(
              CheckInsCompanion.insert(
                id: 'ci-orphan',
                habitId: 'missing-habit',
                localDate: '2026-01-01',
                createdAt: '2026-01-01T08:00:00Z',
                updatedAt: '2026-01-01T08:00:00Z',
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Inserting a shield usage referencing a non-existent habit must fail.
      await expectLater(
        () => db
            .into(db.shieldUsages)
            .insert(
              ShieldUsagesCompanion.insert(
                id: 'su-orphan',
                habitId: 'missing-habit',
                coveredDate: '2026-01-02',
                reason: 'missed_day',
                createdAt: '2026-01-03T08:00:00Z',
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Inserting a badge unlock referencing a non-existent habit must fail.
      await expectLater(
        () => db
            .into(db.badgeUnlocks)
            .insert(
              BadgeUnlocksCompanion.insert(
                badgeId: 'streak_3',
                habitId: const Value('missing-habit'),
                unlockedAt: '2026-01-03T08:00:00Z',
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('applies default values on habits and sync_outbox', () async {
      await insertHabit();
      final habit = await (db.select(
        db.habits,
      )..where((h) => h.id.equals('habit-1'))).getSingle();

      expect(habit.initialShields, 1);
      expect(habit.shieldsRemaining, 1);
      expect(habit.description, isNull);
      expect(habit.habitKind, 'standard');
      expect(habit.archivedAt, isNull);
      expect(habit.deletedAt, isNull);

      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              id: 'outbox-1',
              entityType: 'habit',
              entityId: 'habit-1',
              operation: 'upsert',
              payloadJson: '{"id":"habit-1"}',
              createdAt: '2026-01-01T08:00:00Z',
            ),
          );

      final outbox = await (db.select(
        db.syncOutbox,
      )..where((o) => o.id.equals('outbox-1'))).getSingle();

      expect(outbox.attempts, 0);
      expect(outbox.lastError, isNull);
    });

    test('enforces UNIQUE(habit_id, local_date) on check_ins', () async {
      await insertHabit(id: 'habit-1');
      await insertHabit(id: 'habit-2', title: 'Read 20 Pages');

      await db
          .into(db.checkIns)
          .insert(
            CheckInsCompanion.insert(
              id: 'ci-1',
              habitId: 'habit-1',
              localDate: '2026-01-05',
              createdAt: '2026-01-05T08:00:00Z',
              updatedAt: '2026-01-05T08:00:00Z',
            ),
          );

      // Duplicate (habit_id, local_date) must be rejected.
      await expectLater(
        () => db
            .into(db.checkIns)
            .insert(
              CheckInsCompanion.insert(
                id: 'ci-2',
                habitId: 'habit-1',
                localDate: '2026-01-05',
                createdAt: '2026-01-05T09:00:00Z',
                updatedAt: '2026-01-05T09:00:00Z',
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Same local_date for a different habit succeeds.
      await db
          .into(db.checkIns)
          .insert(
            CheckInsCompanion.insert(
              id: 'ci-3',
              habitId: 'habit-2',
              localDate: '2026-01-05',
              createdAt: '2026-01-05T09:00:00Z',
              updatedAt: '2026-01-05T09:00:00Z',
            ),
          );

      final allCheckIns = await db.select(db.checkIns).get();
      expect(allCheckIns, hasLength(2));
    });

    test('enforces UNIQUE(habit_id, covered_date) on shield_usages', () async {
      await insertHabit(id: 'habit-1');
      await insertHabit(id: 'habit-2', title: 'Meditate');

      await db
          .into(db.shieldUsages)
          .insert(
            ShieldUsagesCompanion.insert(
              id: 'su-1',
              habitId: 'habit-1',
              coveredDate: '2026-01-06',
              reason: 'missed_day',
              createdAt: '2026-01-07T08:00:00Z',
            ),
          );

      // Duplicate (habit_id, covered_date) must be rejected.
      await expectLater(
        () => db
            .into(db.shieldUsages)
            .insert(
              ShieldUsagesCompanion.insert(
                id: 'su-2',
                habitId: 'habit-1',
                coveredDate: '2026-01-06',
                reason: 'missed_day',
                createdAt: '2026-01-07T09:00:00Z',
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Same covered_date for a different habit succeeds.
      await db
          .into(db.shieldUsages)
          .insert(
            ShieldUsagesCompanion.insert(
              id: 'su-3',
              habitId: 'habit-2',
              coveredDate: '2026-01-06',
              reason: 'missed_day',
              createdAt: '2026-01-07T09:00:00Z',
            ),
          );

      final allUsages = await db.select(db.shieldUsages).get();
      expect(allUsages, hasLength(2));
    });

    test(
      'supports identity_profile singleton and nullable badge_unlocks.habit_id',
      () async {
        await db
            .into(db.identityProfiles)
            .insert(
              IdentityProfilesCompanion.insert(
                id: 'local',
                anonymousId: 'anon_9f86d081884c7d65',
                publicKeyB64: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
                publicKeyFingerprint: '9F86-D081-884C-7D65',
                displayHandle: 'Swift-Falcon-4A9F',
                createdAt: '2026-01-01T08:00:00Z',
                updatedAt: '2026-01-01T08:00:00Z',
              ),
            );

        final profile = await (db.select(
          db.identityProfiles,
        )..where((p) => p.id.equals('local'))).getSingle();

        expect(profile.anonymousId, 'anon_9f86d081884c7d65');
        expect(profile.disclosureAcknowledgedAt, isNull);

        // Global badge unlock without a specific habit_id succeeds.
        await db
            .into(db.badgeUnlocks)
            .insert(
              BadgeUnlocksCompanion.insert(
                badgeId: 'first_checkin',
                unlockedAt: '2026-01-01T08:05:00Z',
              ),
            );

        final badge = await (db.select(
          db.badgeUnlocks,
        )..where((b) => b.badgeId.equals('first_checkin'))).getSingle();

        expect(badge.habitId, isNull);
      },
    );
  });
}
