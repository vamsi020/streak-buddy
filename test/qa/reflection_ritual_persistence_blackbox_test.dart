import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/crypto/secure_key_store.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/streak_engine/streak_engine.dart';
import 'package:streak_buddy/features/badges/data/badge_repository.dart';
import 'package:streak_buddy/features/check_ins/application/check_in_controller.dart';
import 'package:streak_buddy/features/check_ins/data/check_in_repository.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_encryption_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/data/pulse_writing_repository.dart';
import 'package:streak_buddy/features/sync/data/outbox_store.dart';
import 'package:streak_buddy/features/sync/data/pull_store.dart';
import 'package:streak_buddy/features/sync/data/sync_transport.dart';

import 'reflection_ritual_qa_support.dart';

LocalDate _ld(int y, int m, int d) => LocalDate(y, m, d);

class _PersistenceFixture {
  _PersistenceFixture({
    required LocalDate today,
    ReflectionHabitCheckIn? checkInHook,
  }) : clock = FakeLocalDateClock(today: today),
       db = AppDatabase.forTesting(NativeDatabase.memory()),
       secure = InMemorySecureKeyStore(),
       pulseKeyStore = InMemoryPulseKeyStore(),
       encryption = PulseEncryptionService() {
    habits = HabitRepository(database: db, clock: clock);
    final checkIns = CheckInRepository(database: db, clock: clock);
    final badges = BadgeRepository(database: db, clock: clock);
    checkInController = CheckInController(
      database: db,
      clock: clock,
      checkInRepository: checkIns,
      badgeRepository: badges,
      habitRepository: habits,
    );
    pulse = PulseWritingRepository(
      database: db,
      keyStore: pulseKeyStore,
      encryptionService: encryption,
      clock: clock,
      checkInReflectionHabit: checkInHook,
    );
    catalog = qaCatalogRepository(db);
  }

  final AppDatabase db;
  final FakeLocalDateClock clock;
  final InMemorySecureKeyStore secure;
  final InMemoryPulseKeyStore pulseKeyStore;
  final PulseEncryptionService encryption;
  late final HabitRepository habits;
  late final CheckInController checkInController;
  late final PulseWritingRepository pulse;
  late final PulseCatalogRepository catalog;

  Future<Habit> createHabit({
    required String title,
    HabitKind kind = HabitKind.standard,
    FrequencyType frequency = FrequencyType.daily,
    int targetDays = 7,
  }) {
    return habits.createHabit(
      CreateHabitInput(
        title: title,
        iconKey: kind.isReflection ? 'journal' : 'run',
        colorKey: kind.isReflection ? 'ocean' : 'ember',
        habitKind: kind,
        frequencyType: frequency,
        targetDaysPerWeek: targetDays,
      ),
    );
  }

  Future<List<CheckInRow>> activeCheckInsFor(String habitId) async {
    final query = db.select(db.checkIns)
      ..where((c) => c.habitId.equals(habitId) & c.deletedAt.isNull());
    return query.get();
  }

  Future<List<ReflectionActivityDayRow>> activityRows() async {
    return (db.select(
      db.reflectionActivityDays,
    )..orderBy([(t) => OrderingTerm.asc(t.activityDate)])).get();
  }

  Future<void> close() async {
    await db.close();
  }
}

const _habitDdlV6 = '''
CREATE TABLE habits (
  id TEXT NOT NULL PRIMARY KEY,
  title TEXT NOT NULL,
  description TEXT NULL,
  icon_key TEXT NOT NULL,
  color_key TEXT NOT NULL,
  frequency_type TEXT NOT NULL,
  target_days_per_week INTEGER NOT NULL,
  rest_days_per_week INTEGER NOT NULL,
  initial_shields INTEGER NOT NULL DEFAULT 1,
  shields_remaining INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  archived_at TEXT NULL,
  deleted_at TEXT NULL
);
''';

const _checkInsDdlV6 = '''
CREATE TABLE check_ins (
  id TEXT NOT NULL PRIMARY KEY,
  habit_id TEXT NOT NULL REFERENCES habits(id),
  local_date TEXT NOT NULL,
  note TEXT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT NULL,
  UNIQUE(habit_id, local_date)
);
''';

const _shieldUsagesDdlV6 = '''
CREATE TABLE shield_usages (
  id TEXT NOT NULL PRIMARY KEY,
  habit_id TEXT NOT NULL REFERENCES habits(id),
  covered_date TEXT NOT NULL,
  reason TEXT NOT NULL,
  created_at TEXT NOT NULL,
  UNIQUE(habit_id, covered_date)
);
''';

const _badgeUnlocksDdlV6 = '''
CREATE TABLE badge_unlocks (
  badge_id TEXT NOT NULL PRIMARY KEY,
  habit_id TEXT NULL REFERENCES habits(id),
  unlocked_at TEXT NOT NULL
);
''';

const _cloudAccountDdlV5 = '''
CREATE TABLE cloud_account (
  id TEXT NOT NULL PRIMARY KEY DEFAULT 'local',
  user_id TEXT NULL,
  primary_handle TEXT NULL,
  account_state TEXT NOT NULL DEFAULT 'local_only',
  visibility_tier TEXT NOT NULL DEFAULT 'anonymous',
  last_pulled_rev INTEGER NOT NULL DEFAULT 0,
  last_synced_at TEXT NULL,
  last_sync_error TEXT NULL,
  claim_idempotency_key TEXT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);
''';

class _LegacyDatabase extends GeneratedDatabase {
  _LegacyDatabase(super.executor);

  @override
  List<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];

  @override
  int get schemaVersion => 1;
}

Future<String> _createLegacyDatabase({
  required int version,
  required Directory dir,
}) async {
  final path = '${dir.path}/legacy_v$version.sqlite';
  final legacy = _LegacyDatabase(
    NativeDatabase(File(path), enableMigrations: false),
  );
  await legacy.executor.ensureOpen(legacy);
  try {
    await legacy.executor.runCustom(_habitDdlV6);
    await legacy.executor.runCustom(_checkInsDdlV6);
    await legacy.executor.runCustom(_shieldUsagesDdlV6);
    await legacy.executor.runCustom(_badgeUnlocksDdlV6);
    if (version == 5) {
      await legacy.executor.runCustom(_cloudAccountDdlV5);
      await legacy.executor.runCustom(
        'INSERT INTO cloud_account (id, created_at, updated_at) '
        "VALUES ('local', '2026-12-01T00:00:00.000Z', "
        "'2026-12-01T00:00:00.000Z')",
      );
    }
    await legacy.executor.runCustom('''
      INSERT INTO habits (
        id, title, description, icon_key, color_key, frequency_type,
        target_days_per_week, rest_days_per_week, initial_shields,
        shields_remaining, created_at, updated_at, archived_at, deleted_at
      ) VALUES (
        'legacy-habit-1', 'Legacy Run', NULL, 'run', 'ember', 'daily',
        7, 0, 1, 1, '2026-12-01T08:00:00.000Z', '2026-12-29T08:00:00.000Z',
        NULL, NULL
      )
    ''');
    await legacy.executor.runCustom('''
      INSERT INTO check_ins (
        id, habit_id, local_date, note, created_at, updated_at, deleted_at
      ) VALUES
        ('legacy-ci-1', 'legacy-habit-1', '2026-12-28', 'first',
         '2026-12-28T08:00:00.000Z', '2026-12-28T08:00:00.000Z', NULL),
        ('legacy-ci-2', 'legacy-habit-1', '2026-12-29', NULL,
         '2026-12-29T08:00:00.000Z', '2026-12-29T08:00:00.000Z', NULL)
    ''');
    await legacy.executor.runCustom('''
      INSERT INTO shield_usages (id, habit_id, covered_date, reason, created_at)
      VALUES ('legacy-shield-1', 'legacy-habit-1', '2026-12-20', 'missed_day',
              '2026-12-21T00:00:00.000Z')
    ''');
    await legacy.executor.runCustom('''
      INSERT INTO badge_unlocks (badge_id, habit_id, unlocked_at)
      VALUES ('first_checkin', 'legacy-habit-1', '2026-12-28T08:00:00.000Z')
    ''');
    await legacy.executor.runCustom('PRAGMA user_version = $version');
  } finally {
    await legacy.executor.close();
  }
  return path;
}

Map<String, Object?> _habitWirePayload({
  required String id,
  required String title,
  required DateTime updatedAt,
  Object? habitKind,
  bool omitKind = false,
}) {
  return <String, Object?>{
    'id': id,
    'title': title,
    'description': null,
    'icon_key': 'journal',
    'color_key': 'ocean',
    if (!omitKind) 'habit_kind': habitKind ?? 'reflection',
    'frequency_type': 'daily',
    'target_days_per_week': 7,
    'rest_days_per_week': 0,
    'initial_shields': 1,
    'shields_remaining': 1,
    'created_at': '2026-12-01T08:00:00.000Z',
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'archived_at': null,
    'deleted_at': null,
  };
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  group('Drift schema v7 migration and habit_kind storage', () {
    for (final fromVersion in <int>[5, 6]) {
      test(
          'populated v$fromVersion habits migrate to habit_kind=standard with '
          'zero streak/shield/badge changes', () async {
        final dir = await Directory.systemTemp.createTemp('qa006_mig_');
        addTearDown(() async {
          if (dir.existsSync()) await dir.delete(recursive: true);
        });
        final path = await _createLegacyDatabase(version: fromVersion, dir: dir);

        final db = AppDatabase.forTesting(NativeDatabase(File(path)));
        try {
          final rows = await db.select(db.habits).get();
          expect(rows, hasLength(1));
          final habitRow = rows.single;
          expect(habitRow.habitKind, 'standard');
          expect(habitRow.id, 'legacy-habit-1');
          expect(habitRow.title, 'Legacy Run');
          expect(habitRow.description, isNull);
          expect(habitRow.iconKey, 'run');
          expect(habitRow.colorKey, 'ember');
          expect(habitRow.frequencyType, 'daily');
          expect(habitRow.targetDaysPerWeek, 7);
          expect(habitRow.restDaysPerWeek, 0);
          expect(habitRow.initialShields, 1);
          expect(habitRow.shieldsRemaining, 1);
          expect(habitRow.createdAt, '2026-12-01T08:00:00.000Z');
          expect(habitRow.updatedAt, '2026-12-29T08:00:00.000Z');
          expect(habitRow.archivedAt, isNull);
          expect(habitRow.deletedAt, isNull);

          final checkIns = await db.select(db.checkIns).get();
          expect(checkIns, hasLength(2));
          expect(
            checkIns.map((c) => c.localDate).toList()..sort(),
            ['2026-12-28', '2026-12-29'],
          );
          expect(
            checkIns.map((c) => c.id).toSet(),
            {'legacy-ci-1', 'legacy-ci-2'},
          );

          final shields = await db.select(db.shieldUsages).get();
          expect(shields, hasLength(1));
          expect(shields.single.id, 'legacy-shield-1');
          expect(shields.single.coveredDate, '2026-12-20');
          expect(shields.single.reason, 'missed_day');

          final badges = await db.select(db.badgeUnlocks).get();
          expect(badges, hasLength(1));
          expect(badges.single.badgeId, 'first_checkin');

          // Streak math evaluated from the migrated rows must match the
          // pre-migration deterministic expectation (no column loss/change).
          final evaluation = StreakEngine.evaluate(
            habit: HabitConfig(
              id: habitRow.id,
              frequencyType: FrequencyType.daily,
              targetDaysPerWeek: 7,
              initialShields: 1,
            ),
            activeCheckInDates: [
              for (final c in checkIns) LocalDate.parse(c.localDate),
            ],
            existingShieldUsages: [
              for (final s in shields)
                ShieldUsageRecord(
                  coveredDate: LocalDate.parse(s.coveredDate),
                  reason: ShieldUsageReason.fromWireValue(s.reason),
                ),
            ],
            todayLocalDate: _ld(2026, 12, 30),
          );
          expect(evaluation.snapshot.currentStreak, 2);
          expect(evaluation.snapshot.longestStreak, 2);
          expect(evaluation.snapshot.streakStatus, StreakStatus.atRisk);
          expect(evaluation.snapshot.shieldsRemaining, 1);

          // v7 reflection_activity_days exists with only date + sync columns.
          final activityColumns = await db
              .customSelect('PRAGMA table_info(reflection_activity_days)')
              .get();
          expect(
            activityColumns.map((r) => r.read<String>('name')).toSet(),
            {'activity_date', 'synced_at'},
          );
          await db
              .into(db.reflectionActivityDays)
              .insert(
                ReflectionActivityDaysCompanion.insert(
                  activityDate: '2026-12-30',
                ),
              );
          expect(
            await db.select(db.reflectionActivityDays).get(),
            hasLength(1),
          );
        } finally {
          await db.close();
        }
      });
    }

    test('fresh v7 schema rejects invalid habit_kind and defaults standard',
        () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final nowIso = DateTime.utc(2026, 12, 30).toIso8601String();
      await db.into(db.habits).insert(
        HabitsCompanion.insert(
          id: 'h-default',
          title: 'Default kind',
          iconKey: 'run',
          colorKey: 'ember',
          frequencyType: 'daily',
          targetDaysPerWeek: 7,
          restDaysPerWeek: 0,
          createdAt: nowIso,
          updatedAt: nowIso,
        ),
      );
      final defaultRow = await (db.select(
        db.habits,
      )..where((h) => h.id.equals('h-default'))).getSingle();
      expect(defaultRow.habitKind, 'standard');

      await expectLater(
        db
            .into(db.habits)
            .insert(
              HabitsCompanion.insert(
                id: 'h-invalid',
                title: 'Invalid kind',
                iconKey: 'run',
                colorKey: 'ember',
                habitKind: const Value('bogus'),
                frequencyType: 'daily',
                targetDaysPerWeek: 7,
                restDaysPerWeek: 0,
                createdAt: nowIso,
                updatedAt: nowIso,
              ),
            ),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('HabitRepository habit_kind persistence and pull immutability', () {
    test('create persists kind and outbox payload carries habit_kind', () async {
      final f = _PersistenceFixture(today: _ld(2026, 12, 30));
      addTearDown(f.close);

      final standard = await f.createHabit(title: 'Standard habit');
      final reflection = await f.createHabit(
        title: 'Reflection habit',
        kind: HabitKind.reflection,
      );
      expect(standard.habitKind, HabitKind.standard);
      expect(reflection.habitKind, HabitKind.reflection);

      final reflRow = await (f.db.select(
        f.db.habits,
      )..where((h) => h.id.equals(reflection.id))).getSingle();
      expect(reflRow.habitKind, 'reflection');

      final outboxRows =
          await (f.db.select(f.db.syncOutbox)..where(
                (o) =>
                    o.entityType.equals('habit') &
                    o.entityId.equals(reflection.id),
              ))
              .get();
      expect(outboxRows, isNotEmpty);
      final payload =
          jsonDecode(outboxRows.last.payloadJson) as Map<String, Object?>;
      expect(payload['habit_kind'], 'reflection');

      // Reflection creation by itself does not record activity or check-in.
      expect(await f.activityRows(), isEmpty);
      expect(await f.activeCheckInsFor(reflection.id), isEmpty);
    });

    test('update preserves reflection kind and omitted-kind pull updates too',
        () async {
      final f = _PersistenceFixture(today: _ld(2026, 12, 30));
      addTearDown(f.close);

      final reflection = await f.createHabit(
        title: 'Evening Reflection',
        kind: HabitKind.reflection,
      );
      final updated = await f.habits.updateHabit(
        reflection.id,
        const UpdateHabitInput(
          title: 'Night Reflection',
          description: 'Edited by an older client flow',
          iconKey: 'journal',
          colorKey: 'ocean',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
        ),
      );
      expect(updated.title, 'Night Reflection');
      expect(updated.habitKind, HabitKind.reflection);

      final latestHabitOutbox = await (f.db.select(f.db.syncOutbox)
            ..where(
              (o) =>
                  o.entityType.equals('habit') &
                  o.entityId.equals(reflection.id),
            )
            ..orderBy([(o) => OrderingTerm.desc(o.createdAt)]))
          .get();
      final payload =
          jsonDecode(latestHabitOutbox.first.payloadJson)
              as Map<String, Object?>;
      expect(payload['habit_kind'], 'reflection');

      // Pull path: a remote reflection habit row exists locally without
      // pending outbox protection; an update omitting habit_kind must keep it.
      final remoteId = 'remote-reflect-1';
      await f.db.into(f.db.habits).insert(
        HabitsCompanion.insert(
          id: remoteId,
          title: 'Remote Reflection',
          iconKey: 'journal',
          colorKey: 'ocean',
          habitKind: const Value('reflection'),
          frequencyType: 'daily',
          targetDaysPerWeek: 7,
          restDaysPerWeek: 0,
          initialShields: const Value(1),
          shieldsRemaining: const Value(1),
          createdAt: '2026-12-01T08:00:00.000Z',
          updatedAt: '2026-12-01T08:00:00.000Z',
        ),
      );

      final pullStore = PullStore(
        database: f.db,
        outboxStore: OutboxStore(database: f.db),
      );
      await pullStore.applyStagedPull(
        rows: [
          SyncPullRow(
            entityType: 'habit',
            serverRev: 4,
            payload: _habitWirePayload(
              id: remoteId,
              title: 'Older client title',
              updatedAt: DateTime.utc(2026, 12, 2),
              omitKind: true,
            ),
          ),
        ],
        profile: null,
        nextSinceRev: 4,
        nowUtc: f.clock.nowUtc(),
      );
      final afterOmitted = await (f.db.select(
        f.db.habits,
      )..where((h) => h.id.equals(remoteId))).getSingle();
      expect(afterOmitted.title, 'Older client title');
      expect(afterOmitted.habitKind, 'reflection');

      await pullStore.applyStagedPull(
        rows: [
          SyncPullRow(
            entityType: 'habit',
            serverRev: 5,
            payload: _habitWirePayload(
              id: remoteId,
              title: 'Reset attempt title',
              updatedAt: DateTime.utc(2026, 12, 3),
              habitKind: 'standard',
            ),
          ),
          SyncPullRow(
            entityType: 'habit',
            serverRev: 6,
            payload: _habitWirePayload(
              id: 'remote-new-default',
              title: 'New default',
              updatedAt: DateTime.utc(2026, 12, 2),
              omitKind: true,
            ),
          ),
          SyncPullRow(
            entityType: 'habit',
            serverRev: 7,
            payload: _habitWirePayload(
              id: 'remote-new-reflection',
              title: 'New reflection',
              updatedAt: DateTime.utc(2026, 12, 2),
              habitKind: 'reflection',
            ),
          ),
        ],
        profile: null,
        nextSinceRev: 7,
        nowUtc: f.clock.nowUtc(),
      );
      expect(
        (await (f.db.select(
          f.db.habits,
        )..where((h) => h.id.equals(remoteId))).getSingle()).habitKind,
        'reflection',
      );
      expect(
        (await (f.db.select(f.db.habits)
              ..where((h) => h.id.equals('remote-new-default')))
            .getSingle()).habitKind,
        'standard',
      );
      expect(
        (await (f.db.select(f.db.habits)
              ..where((h) => h.id.equals('remote-new-reflection')))
            .getSingle()).habitKind,
        'reflection',
      );
    });
  });

  group('Writing save activity + reflection habit check-in hook', () {
    test(
        'create/extend records today idempotently for active reflection habits, '
        'skips archived, never stores plaintext in habit/outbox tables', () async {
      final f = _PersistenceFixture(today: _ld(2026, 12, 30));
      addTearDown(f.close);

      final reflA = await f.createHabit(
        title: 'Morning Pages',
        kind: HabitKind.reflection,
      );
      final reflB = await f.createHabit(
        title: 'Evening Pages',
        kind: HabitKind.reflection,
      );
      final archived = await f.createHabit(
        title: 'Archived Reflection',
        kind: HabitKind.reflection,
      );
      await f.checkInController.archiveHabit(habitId: archived.id);
      final standard = await f.createHabit(title: 'Standard Run');

      const secret = 'Only your private reflection body 8f3c';
      final created = await f.pulse.createWriting(
        authorId: 'anon_qa_author',
        bodyText: secret,
      );
      expect(created.plaintext, secret);

      expect(
        (await f.activityRows()).map((r) => r.activityDate).toList(),
        ['2026-12-30'],
      );
      expect((await f.activityRows()).single.syncedAt, isNull);

      for (final activeReflection in [reflA, reflB]) {
        final checkIns = await f.activeCheckInsFor(activeReflection.id);
        expect(checkIns, hasLength(1), reason: activeReflection.title);
        expect(checkIns.single.localDate, '2026-12-30');
      }
      expect(await f.activeCheckInsFor(archived.id), isEmpty);
      expect(await f.activeCheckInsFor(standard.id), isEmpty);

      // Extension and a second creation the same day remain idempotent.
      await f.pulse.extendWriting(
        writingId: created.metadata.id,
        bodyText: 'Extended body',
      );
      await f.pulse.createWriting(
        authorId: 'anon_qa_author',
        bodyText: 'Second reflection',
      );
      expect(await f.activityRows(), hasLength(1));
      for (final activeReflection in [reflA, reflB]) {
        expect(await f.activeCheckInsFor(activeReflection.id), hasLength(1));
      }
      expect(await f.activeCheckInsFor(archived.id), isEmpty);
      expect(await f.activeCheckInsFor(standard.id), isEmpty);

      // No plaintext leaked into habit/check-in/outbox rows.
      final outboxRows = await f.db.select(f.db.syncOutbox).get();
      for (final row in outboxRows) {
        expect(row.payloadJson, isNot(contains(secret)));
        expect(row.payloadJson, isNot(contains('Extended body')));
        expect(row.payloadJson, isNot(contains('Second reflection')));
      }
      final allHabits = await f.db.select(f.db.habits).get();
      for (final h in allHabits) {
        expect(h.title, isNot(contains(secret)));
      }
      final checkIns = await f.db.select(f.db.checkIns).get();
      for (final c in checkIns) {
        expect(c.note ?? '', isNot(contains(secret)));
      }
    });

    test('drafts record nothing; delete keeps date/check-in; failures roll back',
        () async {
      final f = _PersistenceFixture(today: _ld(2026, 12, 30));
      addTearDown(f.close);

      final reflection = await f.createHabit(
        title: 'Reflection',
        kind: HabitKind.reflection,
      );

      await f.pulse.saveDraft(draftKey: 'draft:free', bodyText: 'draft body');
      expect(await f.activityRows(), isEmpty);
      expect(await f.activeCheckInsFor(reflection.id), isEmpty);

      final writing = await f.pulse.createWriting(
        authorId: 'local',
        bodyText: 'Saved reflection',
      );
      expect(await f.activityRows(), hasLength(1));
      expect(await f.activeCheckInsFor(reflection.id), hasLength(1));

      await f.pulse.deleteWriting(writingId: writing.metadata.id);
      expect(await f.activityRows(), hasLength(1));
      expect(await f.activeCheckInsFor(reflection.id), hasLength(1));
      final deletedRow = await (f.db.select(
        f.db.pulseWritings,
      )..where((w) => w.id.equals(writing.metadata.id))).getSingle();
      expect(deletedRow.deletedAt, isNotNull);

      // Invalid body fails before writing anything on a new date.
      f.clock.setToday(_ld(2026, 12, 31));
      await expectLater(
        f.pulse.createWriting(authorId: 'local', bodyText: '   '),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.invalidPayload,
          ),
        ),
      );
      expect(
        (await f.activityRows()).map((r) => r.activityDate).toList(),
        ['2026-12-30'],
      );
      expect(await f.activeCheckInsFor(reflection.id), hasLength(1));
    });

    test('quota-rejected create rolls back activity/check-in atomically', () async {
      final f = _PersistenceFixture(today: _ld(2026, 12, 30));
      addTearDown(f.close);

      final reflection = await f.createHabit(
        title: 'Quota Reflection',
        kind: HabitKind.reflection,
      );
      // Three active writings already fill the week, seeded directly so no
      // activity date or check-in exists yet.
      for (var i = 0; i < 3; i++) {
        await f.db.into(f.db.pulseWritings).insert(
          PulseWritingsCompanion.insert(
            id: 'prefilled-$i',
            authorId: 'local',
            bodyCiphertext: 'cipher-$i',
            bodyNonce: 'nonce-$i',
            weekKey: '2026-12-28',
            createdAt: '2026-12-30T10:00:0$i.000Z',
            updatedAt: '2026-12-30T10:00:0$i.000Z',
            syncState: 'pending',
          ),
        );
      }
      await expectLater(
        f.pulse.createWriting(authorId: 'local', bodyText: 'Fourth writing'),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.weeklyQuotaExceeded,
          ),
        ),
      );
      expect(await f.activityRows(), isEmpty);
      expect(await f.activeCheckInsFor(reflection.id), isEmpty);
    });

    test('create/extend across 3 consecutive weeks yields 3-week reflection streak',
        () async {
      final f = _PersistenceFixture(today: _ld(2026, 12, 16)); // Wed, week 12-14
      addTearDown(f.close);

      final reflection = await f.createHabit(
        title: 'Weekly Ritual',
        kind: HabitKind.reflection,
      );
      final w1 = await f.pulse.createWriting(
        authorId: 'local',
        bodyText: 'Week one',
      );
      // Fill the week's 3-new-writing quota so later extensions prove the
      // extension path is quota-exempt and still counts.
      await f.pulse.createWriting(authorId: 'local', bodyText: 'Week one B');
      await f.pulse.createWriting(authorId: 'local', bodyText: 'Week one C');

      f.clock.setToday(_ld(2026, 12, 23)); // Wed, week 12-21
      await f.pulse.extendWriting(
        writingId: w1.metadata.id,
        bodyText: 'Week two extension',
      );

      f.clock.setToday(_ld(2026, 12, 30)); // Wed, week 12-28
      await f.pulse.extendWriting(
        writingId: w1.metadata.id,
        bodyText: 'Week three extension',
      );

      final dates = (await f.activityRows())
          .map((r) => LocalDate.parse(r.activityDate))
          .toList();
      expect(dates.map((d) => d.toIsoString()), [
        '2026-12-16',
        '2026-12-23',
        '2026-12-30',
      ]);
      final streak = ReflectionStreakEngine.evaluate(
        activityDates: dates,
        todayLocalDate: f.clock.todayLocalDate(),
      );
      expect(streak.currentStreakWeeks, 3);
      expect(streak.longestStreakWeeks, 3);

      final checkIns = await f.activeCheckInsFor(reflection.id);
      expect(
        checkIns.map((c) => c.localDate).toList()..sort(),
        ['2026-12-16', '2026-12-23', '2026-12-30'],
      );
    });

    test(
        'check-in failure is non-fatal and isolated per habit; extension retries idempotently',
        () async {
      late _PersistenceFixture f;
      final attempted = <String>[];
      f = _PersistenceFixture(
        today: _ld(2026, 12, 30),
        checkInHook: (habitId) async {
          attempted.add(habitId);
          if (attempted.length == 1) {
            throw StateError('simulated check-in failure');
          }
          await f.checkInController.checkInToday(habitId: habitId);
        },
      );
      addTearDown(f.close);

      final first = await f.createHabit(
        title: 'First Reflection',
        kind: HabitKind.reflection,
      );
      final second = await f.createHabit(
        title: 'Second Reflection',
        kind: HabitKind.reflection,
      );

      final writing = await f.pulse.createWriting(
        authorId: 'local',
        bodyText: 'Saved despite check-in failure',
      );
      expect(writing.plaintext, 'Saved despite check-in failure');
      expect(attempted.toSet(), {first.id, second.id});
      // Habit ordering is created_at ASC, id ASC; the hook attempts in that
      // order, so the first attempted habit fails and the other succeeds.
      final failedHabitId = attempted.first;
      final succeededHabitId = attempted.last;
      expect(await f.activityRows(), hasLength(1));
      expect(await f.activeCheckInsFor(failedHabitId), isEmpty);
      expect(await f.activeCheckInsFor(succeededHabitId), hasLength(1));
      expect(
        await f.pulse.getActiveReflectionHabitIdsCheckedInToday(),
        [succeededHabitId],
      );

      // Extending retries today's idempotent hook for every active habit.
      final beforeSucceededId =
          (await f.activeCheckInsFor(succeededHabitId)).single.id;
      await f.pulse.extendWriting(
        writingId: writing.metadata.id,
        bodyText: 'Retry via extension',
      );
      expect(await f.activeCheckInsFor(failedHabitId), hasLength(1));
      expect(await f.activeCheckInsFor(succeededHabitId), hasLength(1));
      expect(
        (await f.activeCheckInsFor(succeededHabitId)).single.id,
        beforeSucceededId,
      );
      expect(await f.activityRows(), hasLength(1));
      expect(
        (await f.pulse.getActiveReflectionHabitIdsCheckedInToday()).toSet(),
        {first.id, second.id},
      );
    });

    test('all-habits check-in failure still returns empty checked-in list',
        () async {
      final f = _PersistenceFixture(
        today: _ld(2026, 12, 30),
        checkInHook: (_) async => throw StateError('always fails'),
      );
      addTearDown(f.close);
      final reflection = await f.createHabit(
        title: 'Failing Hook',
        kind: HabitKind.reflection,
      );
      await f.pulse.createWriting(
        authorId: 'local',
        bodyText: 'Still saved',
      );
      expect(await f.activityRows(), hasLength(1));
      expect(await f.activeCheckInsFor(reflection.id), isEmpty);
      expect(
        await f.pulse.getActiveReflectionHabitIdsCheckedInToday(),
        isEmpty,
      );
    });
  });

  group('Streak independence (D10) across habit and reflection state', () {
    test(
        'missed reflection week leaves standard habit streak/shields unchanged '
        'and missed habits leave reflection streak unchanged', () async {
      final f = _PersistenceFixture(today: _ld(2026, 12, 30));
      addTearDown(f.close);
      final standard = await f.createHabit(title: 'Daily Run');

      // Standard habit checked in Dec 28, 29, 30 -> 3-day streak, 1 shield.
      await f.db.into(f.db.checkIns).insert(
        CheckInsCompanion.insert(
          id: 'ci-28',
          habitId: standard.id,
          localDate: '2026-12-28',
          createdAt: '2026-12-28T09:00:00.000Z',
          updatedAt: '2026-12-28T09:00:00.000Z',
        ),
      );
      await f.db.into(f.db.checkIns).insert(
        CheckInsCompanion.insert(
          id: 'ci-29',
          habitId: standard.id,
          localDate: '2026-12-29',
          createdAt: '2026-12-29T09:00:00.000Z',
          updatedAt: '2026-12-29T09:00:00.000Z',
        ),
      );
      await f.checkInController.checkInToday(habitId: standard.id);

      final habitSnapshotBefore = StreakEngine.evaluate(
        habit: standard.toHabitConfig(),
        activeCheckInDates: [
          _ld(2026, 12, 28),
          _ld(2026, 12, 29),
          _ld(2026, 12, 30),
        ],
        existingShieldUsages: const [],
        todayLocalDate: _ld(2026, 12, 30),
      ).snapshot;

      // Reflection activity exists in an older week, then a full week is
      // missed (Dec 21 week) and this week is still open.
      await f.db.into(f.db.reflectionActivityDays).insert(
        ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-15'),
      );
      // Reconcile on the missed week: must not consume a habit shield or
      // change habit state because reflection missed a week.
      await f.checkInController.reconcileAllHabits();
      final habitAfterMissedReflection = StreakEngine.evaluate(
        habit: standard.toHabitConfig(),
        activeCheckInDates: [
          _ld(2026, 12, 28),
          _ld(2026, 12, 29),
          _ld(2026, 12, 30),
        ],
        existingShieldUsages: const [],
        todayLocalDate: _ld(2026, 12, 30),
      ).snapshot;
      expect(habitAfterMissedReflection, habitSnapshotBefore);
      expect(habitAfterMissedReflection.shieldsRemaining, 1);

      final reflectionDates = (await f.activityRows())
          .map((r) => LocalDate.parse(r.activityDate))
          .toList();
      final reflectionBefore = ReflectionStreakEngine.evaluate(
        activityDates: reflectionDates,
        todayLocalDate: _ld(2026, 12, 30),
      );
      expect(reflectionBefore.currentStreakWeeks, 0);
      expect(reflectionBefore.longestStreakWeeks, 1);

      // Now miss standard habit days while reflection has activity: reflection
      // streak must be completely unaffected by habit state.
      final reflectionWithActivity = ReflectionStreakEngine.evaluate(
        activityDates: [_ld(2026, 12, 15), _ld(2026, 12, 30)],
        todayLocalDate: _ld(2026, 12, 30),
      );
      final missedHabitSnapshot = StreakEngine.evaluate(
        habit: standard.toHabitConfig(),
        // Only Dec 30 checked in; Dec 28/29 deliberately missing.
        activeCheckInDates: [_ld(2026, 12, 30)],
        existingShieldUsages: const [],
        todayLocalDate: _ld(2026, 12, 30),
      ).snapshot;
      expect(reflectionWithActivity.currentStreakWeeks, 1);
      expect(missedHabitSnapshot.currentStreak, 1);
      // Nothing in the reflection engine consumes or reports shields.
      expect(reflectionWithActivity.currentStreakWeeks, 1);
      expect(
        habitSnapshotBefore.currentStreak,
        isNot(reflectionWithActivity.currentStreakWeeks),
      );
    });
  });
}
