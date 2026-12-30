import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/database/app_database.dart';

class _RawSchemaDatabase extends GeneratedDatabase {
  _RawSchemaDatabase(super.executor);

  @override
  List<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];

  @override
  int get schemaVersion => 1;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('migrates populated v7 database to v9 preserving all rows and creating group cache tables', () async {
    final dir = await Directory.systemTemp.createTemp('streak-v7-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/streak.sqlite';

    final seedDb = AppDatabase.forTesting(NativeDatabase(File(path)));
    await seedDb
        .into(seedDb.habits)
        .insert(
          HabitsCompanion.insert(
            id: 'habit-v7',
            title: 'Morning Run',
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: 'daily',
            targetDaysPerWeek: 7,
            restDaysPerWeek: 0,
            habitKind: const Value('reflection'),
            createdAt: '2026-12-01T00:00:00.000Z',
            updatedAt: '2026-12-02T00:00:00.000Z',
          ),
        );
    await seedDb
        .into(seedDb.checkIns)
        .insert(
          CheckInsCompanion.insert(
            id: 'ci-v7',
            habitId: 'habit-v7',
            localDate: '2026-12-02',
            note: const Value('private note'),
            createdAt: '2026-12-02T08:00:00.000Z',
            updatedAt: '2026-12-02T08:00:00.000Z',
          ),
        );
    await seedDb
        .into(seedDb.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: 'outbox-v7',
            entityType: 'check_in',
            entityId: 'ci-v7',
            operation: 'upsert',
            payloadJson: '{"id":"ci-v7"}',
            createdAt: '2026-12-02T08:01:00.000Z',
          ),
        );
    await seedDb
        .into(seedDb.reflectionActivityDays)
        .insert(
          ReflectionActivityDaysCompanion.insert(
            activityDate: '2026-12-30',
            syncedAt: const Value('2026-12-30T09:00:00.000Z'),
          ),
        );
    await seedDb.close();

    // Recreate the exact v7 shape: drop only the five v8 cache tables and
    // revert user_version so reopening exercises the v7 -> v9 onUpgrade path.
    final legacy = NativeDatabase(File(path), enableMigrations: false);
    await legacy.ensureOpen(_RawSchemaDatabase(legacy));
    await legacy.runCustom('''
        DROP TABLE habit_group_invites;
        DROP TABLE habit_group_checkins;
        DROP TABLE habit_group_links;
        DROP TABLE habit_group_members;
        DROP TABLE habit_groups;
      ''');
    await legacy.runCustom('PRAGMA user_version = 7');
    await legacy.close();

    final db = AppDatabase.forTesting(NativeDatabase(File(path)));
    addTearDown(db.close);

    expect(
      (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
        'user_version',
      ),
      9,
    );

    final habit = await db.select(db.habits).getSingle();
    expect(habit.id, 'habit-v7');
    expect(habit.habitKind, 'reflection');
    final checkIn = await db.select(db.checkIns).getSingle();
    expect(checkIn.note, 'private note');
    final outbox = await db.select(db.syncOutbox).getSingle();
    expect(outbox.id, 'outbox-v7');
    expect(outbox.entityType, 'check_in');
    final activity = await db.select(db.reflectionActivityDays).getSingle();
    expect(activity.activityDate, '2026-12-30');
    expect(activity.syncedAt, '2026-12-30T09:00:00.000Z');

    // Group cache tables start empty, enforce constraints, and have indexes.
    expect(await db.select(db.habitGroups).get(), isEmpty);
    expect(await db.select(db.habitGroupMembers).get(), isEmpty);
    expect(await db.select(db.habitGroupLinks).get(), isEmpty);
    expect(await db.select(db.habitGroupCheckins).get(), isEmpty);
    expect(await db.select(db.habitGroupInvites).get(), isEmpty);

    final indexes = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name IN ('idx_habit_group_members_one_active', "
          "'idx_habit_group_members_one_active_owner', "
          "'idx_habit_group_members_active_user', "
          "'idx_habit_group_checkins_active')",
        )
        .get();
    expect(indexes, hasLength(4));

    await expectLater(
      () => db
          .into(db.habitGroups)
          .insert(
            HabitGroupsCompanion.insert(
              id: 'group-1',
              name: 'Crew',
              sharedHabitTitle: 'Morning Run',
              frequency: 'weekly',
              weeklyTarget: 7,
              createdAt: '2026-12-30T00:00:00.000Z',
              updatedAt: '2026-12-30T00:00:00.000Z',
            ),
          ),
      throwsA(isA<SqliteException>()),
    );

    await db
        .into(db.habitGroups)
        .insert(
          HabitGroupsCompanion.insert(
            id: 'group-1',
            name: 'Crew',
            sharedHabitTitle: 'Morning Run',
            frequency: 'daily',
            weeklyTarget: 7,
            createdAt: '2026-12-30T00:00:00.000Z',
            updatedAt: '2026-12-30T00:00:00.000Z',
          ),
        );
    await db
        .into(db.habitGroupMembers)
        .insert(
          HabitGroupMembersCompanion.insert(
            id: 'member-1',
            groupId: 'group-1',
            userId: 'user-alice',
            displayHandle: 'Swift-Fox-A1B2',
            role: 'owner',
            joinedAt: '2026-12-30T00:00:00.000Z',
            joinedDate: '2026-12-30',
          ),
        );
    await expectLater(
      () => db
          .into(db.habitGroupMembers)
          .insert(
            HabitGroupMembersCompanion.insert(
              id: 'member-2',
              groupId: 'group-1',
              userId: 'user-alice',
              displayHandle: 'Swift-Fox-A1B2',
              role: 'member',
              joinedAt: '2026-12-30T01:00:00.000Z',
              joinedDate: '2026-12-30',
            ),
          ),
      throwsA(isA<SqliteException>()),
    );

    // Repeat-open safety at v9.
    await db.close();
    final reopened = AppDatabase.forTesting(NativeDatabase(File(path)));
    addTearDown(reopened.close);
    expect(
      (await reopened.customSelect('PRAGMA user_version').getSingle())
          .read<int>('user_version'),
      9,
    );
  });

  test(
    'migrates populated v8 schema to v9 with isolated group freshness',
    () async {
      final dir = await Directory.systemTemp.createTemp('streak-v8-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/streak.sqlite';
      const now = '2026-12-30T12:00:00.000Z';
      const sliceTwoFreshness = '2026-12-29T23:45:12.345678Z';

      final seedDb = AppDatabase.forTesting(NativeDatabase(File(path)));
      await seedDb
          .into(seedDb.cloudAccount)
          .insert(
            CloudAccountCompanion.insert(
              id: const Value('local'),
              accountState: const Value('anonymous_cloud'),
              userId: const Value('user-v8'),
              lastSyncedAt: const Value(sliceTwoFreshness),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await seedDb
          .into(seedDb.habitGroups)
          .insert(
            HabitGroupsCompanion.insert(
              id: 'group-v8',
              name: 'Existing Crew',
              sharedHabitTitle: 'Walk',
              frequency: 'daily',
              weeklyTarget: 7,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await seedDb
          .into(seedDb.habitGroupMembers)
          .insert(
            HabitGroupMembersCompanion.insert(
              id: 'member-v8',
              groupId: 'group-v8',
              userId: 'user-v8',
              displayHandle: 'Quiet-Fox-A1B2',
              role: 'owner',
              joinedAt: now,
              joinedDate: '2026-12-20',
            ),
          );
      await seedDb
          .into(seedDb.habitGroupCheckins)
          .insert(
            HabitGroupCheckinsCompanion.insert(
              groupId: 'group-v8',
              userId: 'user-v8',
              localDate: '2026-12-29',
              updatedAt: now,
            ),
          );
      await seedDb
          .into(seedDb.habitGroupLinks)
          .insert(
            HabitGroupLinksCompanion.insert(
              groupId: 'group-v8',
              userId: 'user-v8',
              habitId: 'habit-v8',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await seedDb
          .into(seedDb.habitGroupInvites)
          .insert(
            HabitGroupInvitesCompanion.insert(
              code: 'ABCD2345',
              groupId: 'group-v8',
              createdBy: 'user-v8',
              expiresAt: '2027-01-06T12:00:00.000Z',
              createdAt: now,
            ),
          );
      await seedDb.close();

      final legacy = NativeDatabase(File(path), enableMigrations: false);
      await legacy.ensureOpen(_RawSchemaDatabase(legacy));
      await legacy.runCustom(
        'ALTER TABLE cloud_account DROP COLUMN last_groups_pulled_at',
      );
      await legacy.runCustom('PRAGMA user_version = 8');
      final v8Columns = await legacy.runSelect(
        'PRAGMA table_info(cloud_account)',
        const [],
      );
      expect(
        v8Columns.map((row) => row['name']),
        isNot(contains('last_groups_pulled_at')),
      );
      await legacy.close();

      final db = AppDatabase.forTesting(NativeDatabase(File(path)));
      addTearDown(db.close);
      expect(
        (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
          'user_version',
        ),
        9,
      );
      final account = await db.select(db.cloudAccount).getSingle();
      expect(account.lastGroupsPulledAt, isNull);
      expect(account.lastSyncedAt, sliceTwoFreshness);
      expect(await db.select(db.habitGroups).get(), hasLength(1));
      expect(await db.select(db.habitGroupMembers).get(), hasLength(1));
      expect(await db.select(db.habitGroupCheckins).get(), hasLength(1));
      expect(await db.select(db.habitGroupLinks).get(), hasLength(1));
      expect(await db.select(db.habitGroupInvites).get(), hasLength(1));
      final v9Columns = await db
          .customSelect('PRAGMA table_info(cloud_account)')
          .get();
      expect(
        v9Columns.map((row) => row.read<String>('name')),
        contains('last_groups_pulled_at'),
      );
    },
  );
}
