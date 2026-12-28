import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/account/data/cloud_account_repository.dart';
import 'package:streak_buddy/features/sync/data/outbox_store.dart';

void main() {
  late AppDatabase db;
  late OutboxStore outboxStore;
  late CloudAccountRepository repo;
  final now = DateTime.utc(2026, 12, 28, 12, 0, 0);

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    outboxStore = OutboxStore(database: db);
    repo = CloudAccountRepository(
      database: db,
      outboxStore: outboxStore,
      cloudMode: CloudMode.available,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('ensureAccountRow creates singleton default local_only row', () async {
    expect(await repo.readAccount(), isNull);

    final created = await repo.ensureAccountRow(now);
    expect(created.id, 'local');
    expect(created.accountState, 'local_only');
    expect(created.userId, isNull);
    expect(created.visibilityTier, 'anonymous');
    expect(created.lastPulledRev, 0);
    expect(created.lastSyncedAt, isNull);
    expect(created.lastSyncError, isNull);
    expect(created.claimIdempotencyKey, isNull);

    // Calling again is idempotent.
    final second = await repo.ensureAccountRow(now.add(const Duration(minutes: 5)));
    expect(second.createdAt, created.createdAt);
  });

  test('getOrCreateClaimIdempotencyKey persists, reuses, and clears key', () async {
    final key1 = await repo.getOrCreateClaimIdempotencyKey(now);
    expect(key1, isNotEmpty);

    final key2 = await repo.getOrCreateClaimIdempotencyKey(
      now.add(const Duration(seconds: 10)),
    );
    expect(key2, key1);

    await repo.clearClaimIdempotencyKey(now.add(const Duration(seconds: 20)));
    final row = await repo.readAccount();
    expect(row!.claimIdempotencyKey, isNull);

    final key3 = await repo.getOrCreateClaimIdempotencyKey(
      now.add(const Duration(seconds: 30)),
    );
    expect(key3, isNot(equals(key1)));
  });

  test('setVisibilityTier in local_only updates preference without enqueuing profile outbox event', () async {
    await repo.setVisibilityTier(VisibilityTier.public, nowUtc: now);

    final row = await repo.readAccount();
    expect(row!.visibilityTier, 'public');
    expect(await outboxStore.countPending(), 0);
  });

  test('setVisibilityTier in cloud mode updates preference and enqueues profile event atomically', () async {
    await repo.commitAccountTransition(
      accountState: AccountState.anonymousCloud,
      userId: 'user-anon-1',
      nowUtc: now,
    );

    final changeTime = now.add(const Duration(minutes: 2));
    await repo.setVisibilityTier(VisibilityTier.public, nowUtc: changeTime);

    final row = await repo.readAccount();
    expect(row!.visibilityTier, 'public');

    final outboxRows = await db.select(db.syncOutbox).get();
    expect(outboxRows, hasLength(1));
    final event = outboxRows.single;
    expect(event.entityType, 'profile');
    expect(event.entityId, 'user-anon-1');
    expect(event.operation, 'upsert');
    final payload = jsonDecode(event.payloadJson) as Map<String, Object?>;
    expect(payload['visibility_tier'], 'public');
    expect(payload['updated_at'], changeTime.toIso8601String());
  });

  test('recordSyncError sanitizes tokens and emails before persisting', () async {
    await repo.recordSyncError(
      'failed for user@example.com with eyJhbGciOiJIUzI1NiJ9.aaa.bbb',
      now,
    );

    final row = await repo.readAccount();
    expect(row!.lastSyncError, isNot(contains('user@example.com')));
    expect(row.lastSyncError, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
    expect(row.lastSyncError, contains('[redacted-email]'));
    expect(row.lastSyncError, contains('[redacted-token]'));
  });

  test('watchAccountState combines account row, outbox counts, isSyncing, and isOnline', () async {
    final syncingController = StreamController<bool>.broadcast();
    final onlineController = StreamController<bool?>.broadcast();
    addTearDown(() async {
      await syncingController.close();
      await onlineController.close();
    });

    final emitted = <CloudAccountState>[];
    final sub = repo
        .watchAccountState(
          isSyncing: syncingController.stream,
          isOnline: onlineController.stream,
        )
        .listen(emitted.add);
    addTearDown(sub.cancel);

    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(emitted, isNotEmpty);
    expect(emitted.last.accountState, AccountState.localOnly);
    expect(emitted.last.pendingOutboxCount, 0);
    expect(emitted.last.deadOutboxCount, 0);
    expect(emitted.last.isSyncing, isFalse);
    expect(emitted.last.cloudMode, CloudMode.available);
    expect(emitted.last.hasPendingClaimKey, isFalse);

    await repo.commitAccountTransition(
      accountState: AccountState.claimed,
      userId: 'user-claimed-1',
      primaryHandle: 'Swift-Falcon-4A9F',
      nowUtc: now,
    );
    await repo.getOrCreateClaimIdempotencyKey(now);
    await repo.setVisibilityTier(VisibilityTier.public, nowUtc: now);
    syncingController.add(true);
    onlineController.add(true);

    await Future<void>.delayed(const Duration(milliseconds: 30));
    final latest = emitted.last;
    expect(latest.accountState, AccountState.claimed);
    expect(latest.userId, 'user-claimed-1');
    expect(latest.primaryHandle, 'Swift-Falcon-4A9F');
    expect(latest.visibilityTier, VisibilityTier.public);
    expect(latest.pendingOutboxCount, 1);
    expect(latest.isSyncing, isTrue);
    expect(latest.isOnline, isTrue);
    expect(latest.hasPendingClaimKey, isTrue);
    expect(latest.toString(), isNot(contains('user-claimed-1')));
  });

  test(
    'commitAccountTransition persists primaryHandle across reload and clears it on disconnect',
    () async {
      await repo.commitAccountTransition(
        accountState: AccountState.claimed,
        userId: 'user-claimed-1',
        primaryHandle: 'Swift-Falcon-4A9F',
        nowUtc: now,
      );
      var row = await repo.readAccount();
      expect(row!.primaryHandle, 'Swift-Falcon-4A9F');

      // Omitting primaryHandle preserves the persisted account handle.
      await repo.commitAccountTransition(
        accountState: AccountState.claimed,
        userId: 'user-claimed-1',
        nowUtc: now.add(const Duration(minutes: 1)),
      );
      row = await repo.readAccount();
      expect(row!.primaryHandle, 'Swift-Falcon-4A9F');

      await repo.commitAccountTransition(
        accountState: AccountState.localOnly,
        userId: null,
        primaryHandle: null,
        nowUtc: now.add(const Duration(minutes: 2)),
      );
      row = await repo.readAccount();
      expect(row!.primaryHandle, isNull);
    },
  );
}
