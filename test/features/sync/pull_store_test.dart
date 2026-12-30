import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/sync/data/outbox_store.dart';
import 'package:streak_buddy/features/sync/data/pull_store.dart';
import 'package:streak_buddy/features/sync/data/sync_transport.dart';

void main() {
  late AppDatabase db;
  late OutboxStore outboxStore;
  late PullStore pullStore;

  final baseTime = DateTime.utc(2026, 12, 20, 10, 0, 0);

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    outboxStore = OutboxStore(database: db);
    pullStore = PullStore(database: db, outboxStore: outboxStore);
  });

  tearDown(() => db.close());

  Map<String, Object?> habitJson({
    required String id,
    String title = 'Read',
    String updatedAt = '2026-12-20T10:00:00.000Z',
    String? archivedAt,
    String? deletedAt,
    String? habitKind,
  }) => <String, Object?>{
    'id': id,
    'title': title,
    'description': null,
    'icon_key': 'book',
    'color_key': 'sky',
    'frequency_type': 'daily',
    'target_days_per_week': 7,
    'rest_days_per_week': 0,
    'initial_shields': 1,
    'shields_remaining': 1,
    'created_at': '2026-12-01T10:00:00.000Z',
    'updated_at': updatedAt,
    'archived_at': archivedAt,
    'deleted_at': deletedAt,
    'habit_kind': ?habitKind,
  };

  Map<String, Object?> pauseJson({
    required String id,
    required String habitId,
    String startDate = '2026-12-10',
    String? endDate,
    String startedAt = '2026-12-10T10:00:00.000Z',
    String? endedAt,
    String? deletedAt,
  }) => <String, Object?>{
    'id': id,
    'habit_id': habitId,
    'start_date': startDate,
    'end_date': endDate,
    'started_at': startedAt,
    'ended_at': endedAt,
    'created_at': startedAt,
    'deleted_at': ?deletedAt,
  };

  Map<String, Object?> checkInJson({
    required String id,
    required String habitId,
    required String localDate,
    String? note,
    String createdAt = '2026-12-20T10:00:00.000Z',
    String updatedAt = '2026-12-20T10:00:00.000Z',
    String? deletedAt,
  }) => <String, Object?>{
    'id': id,
    'habit_id': habitId,
    'local_date': localDate,
    'note': note,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
  };

  Map<String, Object?> shieldJson({
    required String id,
    required String habitId,
    required String coveredDate,
    String reason = 'missed_day',
    String createdAt = '2026-12-15T10:00:00.000Z',
    String? deletedAt,
  }) => <String, Object?>{
    'id': id,
    'habit_id': habitId,
    'covered_date': coveredDate,
    'reason': reason,
    'created_at': createdAt,
    'deleted_at': ?deletedAt,
  };

  Map<String, Object?> badgeJson({
    required String badgeId,
    String? habitId,
    String unlockedAt = '2026-12-20T10:00:00.000Z',
  }) => <String, Object?>{
    'badge_id': badgeId,
    'habit_id': habitId,
    'unlocked_at': unlockedAt,
  };

  test('applies staged pull in dependency order regardless of server_rev order', () async {
    // Feed dependent entities BEFORE their parent habit.
    final result = await pullStore.applyStagedPull(
      rows: [
        SyncPullRow(
          entityType: 'badge_unlock',
          serverRev: 1,
          payload: badgeJson(badgeId: 'first_checkin', habitId: 'h-1'),
        ),
        SyncPullRow(
          entityType: 'shield_usage',
          serverRev: 2,
          payload: shieldJson(id: 's-1', habitId: 'h-1', coveredDate: '2026-12-15'),
        ),
        SyncPullRow(
          entityType: 'check_in',
          serverRev: 3,
          payload: checkInJson(id: 'c-1', habitId: 'h-1', localDate: '2026-12-20', note: 'Great'),
        ),
        SyncPullRow(
          entityType: 'habit_pause_period',
          serverRev: 4,
          payload: pauseJson(
            id: 'p-1',
            habitId: 'h-1',
            endDate: '2026-12-12',
            endedAt: '2026-12-12T10:00:00.000Z',
          ),
        ),
        SyncPullRow(
          entityType: 'habit',
          serverRev: 5,
          payload: habitJson(id: 'h-1'),
        ),
      ],
      profile: const <String, Object?>{
        'visibility_tier': 'public',
        'updated_at': '2026-12-25T10:00:00.000Z',
      },
      nextSinceRev: 5,
      nowUtc: baseTime,
      lastSyncedAt: baseTime,
      clearLastSyncError: true,
    );

    expect(result.appliedCount, 6);
    expect(result.compensatingIntentCount, 0);
    expect((await db.select(db.habits).get()).single.id, 'h-1');
    expect((await db.select(db.habitPausePeriods).get()).single.id, 'p-1');
    expect((await db.select(db.checkIns).get()).single.id, 'c-1');
    expect((await db.select(db.shieldUsages).get()).single.id, 's-1');
    expect((await db.select(db.badgeUnlocks).get()).single.badgeId, 'first_checkin');

    final account = await pullStore.readCloudAccount();
    expect(account!.lastPulledRev, 5);
    expect(account.visibilityTier, 'public');
    expect(account.lastSyncedAt, baseTime.toIso8601String());
    expect(account.lastSyncError, isNull);
  });

  test('protects dead-letter and pending entities from remote overwrite (including check-in different ID)', () async {
    await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            id: 'h-1',
            title: 'Local Title',
            iconKey: 'book',
            colorKey: 'sky',
            frequencyType: 'daily',
            targetDaysPerWeek: 7,
            restDaysPerWeek: 0,
            createdAt: '2026-12-01T10:00:00.000Z',
            updatedAt: '2026-12-01T10:00:00.000Z',
          ),
        );
    await db
        .into(db.checkIns)
        .insert(
          CheckInsCompanion.insert(
            id: 'c-local',
            habitId: 'h-1',
            localDate: '2026-12-20',
            note: const Value('Local protected note'),
            createdAt: '2026-12-20T09:00:00.000Z',
            updatedAt: '2026-12-20T09:00:00.000Z',
          ),
        );

    // Mark h-1 as dead-letter and c-local as pending.
    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: 'out-dead',
            entityType: 'habit',
            entityId: 'h-1',
            operation: 'upsert',
            payloadJson: jsonEncode(habitJson(id: 'h-1', title: 'Local Title')),
            createdAt: '2026-12-20T09:00:00.000Z',
            deadAt: const Value('2026-12-20T09:05:00.000Z'),
          ),
        );
    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: 'out-pending',
            entityType: 'check_in',
            entityId: 'c-local',
            operation: 'upsert',
            payloadJson: jsonEncode(
              checkInJson(id: 'c-local', habitId: 'h-1', localDate: '2026-12-20'),
            ),
            createdAt: '2026-12-20T09:01:00.000Z',
          ),
        );

    // Attempt to overwrite both with newer remote rows (and different ID for check-in).
    await pullStore.applyStagedPull(
      rows: [
        SyncPullRow(
          entityType: 'habit',
          serverRev: 10,
          payload: habitJson(
            id: 'h-1',
            title: 'Remote Overwrite',
            updatedAt: '2026-12-28T10:00:00.000Z',
          ),
        ),
        SyncPullRow(
          entityType: 'check_in',
          serverRev: 11,
          payload: checkInJson(
            id: 'a-remote-smaller-id',
            habitId: 'h-1',
            localDate: '2026-12-20',
            note: 'Remote Overwrite',
            updatedAt: '2026-12-28T10:00:00.000Z',
          ),
        ),
      ],
      profile: null,
      nextSinceRev: 11,
      nowUtc: baseTime,
    );

    final habit = (await db.select(db.habits).get()).single;
    expect(habit.title, 'Local Title');

    final checkIn = (await db.select(db.checkIns).get()).single;
    expect(checkIn.id, 'c-local');
    expect(checkIn.note, 'Local protected note');
  });

  test('replaces local check_in and shield_usage IDs cleanly when canonical ID is smaller', () async {
    await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            id: 'h-1',
            title: 'Run',
            iconKey: 'flame',
            colorKey: 'ember',
            frequencyType: 'daily',
            targetDaysPerWeek: 7,
            restDaysPerWeek: 0,
            createdAt: '2026-12-01T10:00:00.000Z',
            updatedAt: '2026-12-01T10:00:00.000Z',
          ),
        );
    await db
        .into(db.checkIns)
        .insert(
          CheckInsCompanion.insert(
            id: 'z-check-in',
            habitId: 'h-1',
            localDate: '2026-12-20',
            note: const Value('old'),
            createdAt: '2026-12-20T09:00:00.000Z',
            updatedAt: '2026-12-20T09:00:00.000Z',
          ),
        );
    await db
        .into(db.shieldUsages)
        .insert(
          ShieldUsagesCompanion.insert(
            id: 'z-shield',
            habitId: 'h-1',
            coveredDate: '2026-12-15',
            reason: 'missed_day',
            createdAt: '2026-12-15T09:00:00.000Z',
          ),
        );

    await pullStore.applyStagedPull(
      rows: [
        SyncPullRow(
          entityType: 'check_in',
          serverRev: 1,
          payload: checkInJson(
            id: 'a-check-in',
            habitId: 'h-1',
            localDate: '2026-12-20',
            note: 'new',
            updatedAt: '2026-12-20T12:00:00.000Z',
          ),
        ),
        SyncPullRow(
          entityType: 'shield_usage',
          serverRev: 2,
          payload: shieldJson(
            id: 'a-shield',
            habitId: 'h-1',
            coveredDate: '2026-12-15',
            reason: 'missed_day',
            createdAt: '2026-12-15T12:00:00.000Z',
          ),
        ),
      ],
      profile: null,
      nextSinceRev: 2,
      nowUtc: baseTime,
    );

    final checkIns = await db.select(db.checkIns).get();
    expect(checkIns.length, 1);
    expect(checkIns.single.id, 'a-check-in');
    expect(checkIns.single.note, 'new');

    final shields = await db.select(db.shieldUsages).get();
    expect(shields.length, 1);
    expect(shields.single.id, 'a-shield');
  });

  test('deletes local shield_usage when remote tombstone arrives', () async {
    await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            id: 'h-1',
            title: 'Run',
            iconKey: 'flame',
            colorKey: 'ember',
            frequencyType: 'daily',
            targetDaysPerWeek: 7,
            restDaysPerWeek: 0,
            createdAt: '2026-12-01T10:00:00.000Z',
            updatedAt: '2026-12-01T10:00:00.000Z',
          ),
        );
    await db
        .into(db.shieldUsages)
        .insert(
          ShieldUsagesCompanion.insert(
            id: 's-1',
            habitId: 'h-1',
            coveredDate: '2026-12-15',
            reason: 'missed_day',
            createdAt: '2026-12-15T09:00:00.000Z',
          ),
        );

    await pullStore.applyStagedPull(
      rows: [
        SyncPullRow(
          entityType: 'shield_usage',
          serverRev: 1,
          payload: shieldJson(
            id: 's-1',
            habitId: 'h-1',
            coveredDate: '2026-12-15',
            createdAt: '2026-12-15T09:00:00.000Z',
            deletedAt: '2026-12-16T09:00:00.000Z',
          ),
        ),
      ],
      profile: null,
      nextSinceRev: 1,
      nowUtc: baseTime,
    );

    expect(await db.select(db.shieldUsages).get(), isEmpty);
  });

  test('normalizes stale open pause for active habit and enqueues compensating outbox intent', () async {
    await pullStore.applyStagedPull(
      rows: [
        SyncPullRow(
          entityType: 'habit',
          serverRev: 1,
          payload: habitJson(
            id: 'h-active',
            updatedAt: '2026-12-20T10:00:00.000Z',
            archivedAt: null,
          ),
        ),
        SyncPullRow(
          entityType: 'habit_pause_period',
          serverRev: 2,
          payload: pauseJson(
            id: 'p-stale',
            habitId: 'h-active',
            startDate: '2026-12-10',
            endDate: null,
            endedAt: null,
          ),
        ),
      ],
      profile: null,
      nextSinceRev: 2,
      nowUtc: baseTime,
    );

    final pause = (await db.select(db.habitPausePeriods).get()).single;
    expect(pause.endDate, '2026-12-10');
    expect(pause.endedAt, '2026-12-20T10:00:00.000Z');

    final outbox = await db.select(db.syncOutbox).get();
    expect(outbox.length, 1);
    expect(outbox.single.entityType, SyncEntityType.habitPausePeriod.wireValue);
    expect(outbox.single.entityId, 'p-stale');
    expect(outbox.single.operation, 'upsert');
  });

  test('no-op pull does not modify data or enqueue outbox events', () async {
    await pullStore.applyStagedPull(
      rows: [
        SyncPullRow(
          entityType: 'habit',
          serverRev: 1,
          payload: habitJson(id: 'h-1'),
        ),
      ],
      profile: null,
      nextSinceRev: 1,
      nowUtc: baseTime,
    );
    expect(await db.select(db.syncOutbox).get(), isEmpty);

    // Replay the exact same habit snapshot.
    final second = await pullStore.applyStagedPull(
      rows: [
        SyncPullRow(
          entityType: 'habit',
          serverRev: 2,
          payload: habitJson(id: 'h-1'),
        ),
      ],
      profile: null,
      nextSinceRev: 2,
      nowUtc: baseTime.add(const Duration(minutes: 1)),
    );

    expect(second.appliedCount, 0);
    expect(second.compensatingIntentCount, 0);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    expect((await pullStore.readCloudAccount())!.lastPulledRev, 2);
  });

  test('applies reflection habit_kind on insert and preserves it on later updates', () async {
    await pullStore.applyStagedPull(
      rows: [
        SyncPullRow(
          entityType: 'habit',
          serverRev: 1,
          payload: habitJson(
            id: 'h-reflect',
            habitKind: 'reflection',
            updatedAt: '2026-12-20T10:00:00.000Z',
          ),
        ),
      ],
      profile: null,
      nextSinceRev: 1,
      nowUtc: baseTime,
    );
    var row = (await db.select(db.habits).get()).single;
    expect(row.habitKind, 'reflection');

    // Older-client update omitting habit_kind must not reset reflection.
    await pullStore.applyStagedPull(
      rows: [
        SyncPullRow(
          entityType: 'habit',
          serverRev: 2,
          payload: habitJson(
            id: 'h-reflect',
            title: 'Updated',
            updatedAt: '2026-12-21T10:00:00.000Z',
          ),
        ),
      ],
      profile: null,
      nextSinceRev: 2,
      nowUtc: baseTime,
    );
    row = (await db.select(db.habits).get()).single;
    expect(row.title, 'Updated');
    expect(row.habitKind, 'reflection');

    // Update explicitly sending standard also preserves reflection.
    final explicit = await pullStore.applyStagedPull(
      rows: [
        SyncPullRow(
          entityType: 'habit',
          serverRev: 3,
          payload: habitJson(
            id: 'h-reflect',
            title: 'Updated Again',
            habitKind: 'standard',
            updatedAt: '2026-12-22T10:00:00.000Z',
          ),
        ),
      ],
      profile: null,
      nextSinceRev: 3,
      nowUtc: baseTime,
    );
    expect(explicit.appliedCount, 1);
    row = (await db.select(db.habits).get()).single;
    expect(row.title, 'Updated Again');
    expect(row.habitKind, 'reflection');

    // Replaying the same snapshot is a no-op.
    final replay = await pullStore.applyStagedPull(
      rows: [
        SyncPullRow(
          entityType: 'habit',
          serverRev: 4,
          payload: habitJson(
            id: 'h-reflect',
            title: 'Updated Again',
            habitKind: 'standard',
            updatedAt: '2026-12-22T10:00:00.000Z',
          ),
        ),
      ],
      profile: null,
      nextSinceRev: 4,
      nowUtc: baseTime,
    );
    expect(replay.appliedCount, 0);
  });

  test('merges canonical push snapshots with reflection habit_kind immutability', () async {
    final inserted = await pullStore.applyCanonicalSnapshots(
      [
        CanonicalPushSnapshot(
          entityType: SyncEntityType.habit,
          entityId: 'h-canon',
          operation: SyncOperation.upsert,
          eventCreatedAt: baseTime,
          payload: habitJson(
            id: 'h-canon',
            habitKind: 'reflection',
            updatedAt: '2026-12-20T10:00:00.000Z',
          ),
        ),
      ],
      nowUtc: baseTime,
    );
    expect(inserted, 1);
    var row = (await db.select(db.habits).get()).single;
    expect(row.habitKind, 'reflection');

    // A canonical snapshot from an older client omitting habit_kind cannot
    // reset the local reflection row.
    await pullStore.applyCanonicalSnapshots(
      [
        CanonicalPushSnapshot(
          entityType: SyncEntityType.habit,
          entityId: 'h-canon',
          operation: SyncOperation.upsert,
          eventCreatedAt: baseTime.add(const Duration(days: 1)),
          payload: habitJson(
            id: 'h-canon',
            title: 'Canonical Update',
            updatedAt: '2026-12-21T10:00:00.000Z',
          ),
        ),
      ],
      nowUtc: baseTime.add(const Duration(days: 1)),
    );
    row = (await db.select(db.habits).get()).single;
    expect(row.title, 'Canonical Update');
    expect(row.habitKind, 'reflection');
  });

  test('applies remote profile visibility_tier even after routine updateSyncMetadata bumped updated_at', () async {
    await pullStore.ensureCloudAccount(DateTime.utc(2026, 12, 20, 10, 0, 0));
    // Simulate a routine sync metadata update after the remote tier change.
    await pullStore.updateSyncMetadata(
      nowUtc: DateTime.utc(2026, 12, 28, 12, 0, 0),
      lastSyncedAt: DateTime.utc(2026, 12, 28, 12, 0, 0),
      clearLastSyncError: true,
    );

    final result = await pullStore.applyStagedPull(
      rows: const [],
      profile: const <String, Object?>{
        'visibility_tier': 'public',
        'updated_at': '2026-12-25T10:00:00.000Z',
      },
      nextSinceRev: 3,
      nowUtc: DateTime.utc(2026, 12, 28, 12, 5, 0),
    );

    expect(result.appliedCount, 1);
    final account = await pullStore.readCloudAccount();
    expect(account!.visibilityTier, 'public');
    expect(account.lastPulledRev, 3);
  });

  test('applies remote profile visibility_tier when sync_pull.profile omits updated_at', () async {
    await pullStore.ensureCloudAccount(DateTime.utc(2026, 12, 28, 12, 0, 0));

    final result = await pullStore.applyStagedPull(
      rows: const [],
      profile: const <String, Object?>{
        'visibility_tier': 'public',
      },
      nextSinceRev: 4,
      nowUtc: DateTime.utc(2026, 12, 28, 12, 5, 0),
    );

    expect(result.appliedCount, 1);
    expect((await pullStore.readCloudAccount())!.visibilityTier, 'public');
  });

  test('protects local profile visibility_tier when a pending profile outbox event exists', () async {
    await pullStore.ensureCloudAccount(DateTime.utc(2026, 12, 28, 12, 0, 0));
    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: 'out-profile-pending',
            entityType: 'profile',
            entityId: 'user-1',
            operation: 'upsert',
            payloadJson: jsonEncode(<String, Object?>{
              'visibility_tier': 'anonymous',
              'updated_at': '2026-12-28T12:00:00.000Z',
            }),
            createdAt: '2026-12-28T12:00:00.000Z',
          ),
        );

    final result = await pullStore.applyStagedPull(
      rows: const [],
      profile: const <String, Object?>{
        'visibility_tier': 'public',
        'updated_at': '2026-12-28T13:00:00.000Z',
      },
      nextSinceRev: 5,
      nowUtc: DateTime.utc(2026, 12, 28, 13, 5, 0),
    );

    expect(result.appliedCount, 0);
    expect((await pullStore.readCloudAccount())!.visibilityTier, 'anonymous');
  });
}
