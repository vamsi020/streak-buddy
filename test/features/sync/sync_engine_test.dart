import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/badges/data/badge_repository.dart';
import 'package:streak_buddy/features/check_ins/application/check_in_controller.dart';
import 'package:streak_buddy/features/check_ins/data/check_in_repository.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/sync/application/sync_engine.dart';
import 'package:streak_buddy/features/sync/data/outbox_store.dart';
import 'package:streak_buddy/features/sync/data/pull_store.dart';
import 'package:streak_buddy/features/sync/data/sync_transport.dart';

class _FixedRandom implements Random {
  final int nextIntValue;
  _FixedRandom(this.nextIntValue);

  @override
  int nextInt(int max) => nextIntValue % max;

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0.0;
}

void main() {
  late AppDatabase db;
  late FakeLocalDateClock clock;
  late OutboxStore outboxStore;
  late PullStore pullStore;
  late CheckInController checkInController;
  late FakeSyncTransport transport;
  late SyncEngine engine;

  final startTime = DateTime.utc(2026, 12, 28, 12, 0, 0);

  SyncEngine buildEngine({
    CloudMode cloudMode = CloudMode.available,
    Random? random,
    Duration mutationDebounce = const Duration(milliseconds: 20),
  }) {
    return SyncEngine(
      cloudMode: cloudMode,
      transport: transport,
      outboxStore: outboxStore,
      pullStore: pullStore,
      checkInController: checkInController,
      clock: clock,
      getDevicePublicKey: () async => 'device-pub-key-123',
      random: random ?? _FixedRandom(0),
      mutationDebounce: mutationDebounce,
    );
  }

  Future<void> setAccountState(
    String state, {
    int lastPulledRev = 0,
    String? lastSyncedAt,
    String? lastSyncError,
  }) async {
    final nowIso = clock.nowUtc().toIso8601String();
    await db
        .into(db.cloudAccount)
        .insertOnConflictUpdate(
          CloudAccountCompanion(
            id: const Value('local'),
            userId: Value(state == 'local_only' ? null : 'user-1'),
            accountState: Value(state),
            visibilityTier: const Value('anonymous'),
            lastPulledRev: Value(lastPulledRev),
            lastSyncedAt: Value(lastSyncedAt),
            lastSyncError: Value(lastSyncError),
            createdAt: Value(nowIso),
            updatedAt: Value(nowIso),
          ),
        );
  }

  Map<String, Object?> habitPayload(
    String id, {
    String title = 'Habit',
    String updatedAt = '2026-12-28T10:00:00.000Z',
    String? description,
  }) => <String, Object?>{
    'id': id,
    'title': title,
    'description': description,
    'icon_key': 'flame',
    'color_key': 'ember',
    'frequency_type': 'daily',
    'target_days_per_week': 7,
    'rest_days_per_week': 0,
    'initial_shields': 1,
    'shields_remaining': 1,
    'created_at': '2026-12-28T10:00:00.000Z',
    'updated_at': updatedAt,
    'archived_at': null,
    'deleted_at': null,
  };

  Future<void> insertOutboxHabit({
    required String eventId,
    required String habitId,
    required String createdAt,
    String title = 'Habit',
  }) {
    return db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: eventId,
            entityType: 'habit',
            entityId: habitId,
            operation: 'upsert',
            payloadJson: jsonEncode(habitPayload(habitId, title: title)),
            createdAt: createdAt,
          ),
        );
  }

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 28),
      nowUtc: startTime,
    );
    outboxStore = OutboxStore(database: db);
    pullStore = PullStore(database: db, outboxStore: outboxStore);
    checkInController = CheckInController(
      database: db,
      clock: clock,
      checkInRepository: CheckInRepository(database: db, clock: clock),
      badgeRepository: BadgeRepository(database: db, clock: clock),
      habitRepository: HabitRepository(database: db, clock: clock),
    );
    transport = FakeSyncTransport();
    engine = buildEngine();
  });

  tearDown(() async {
    engine.dispose();
    await db.close();
  });

  test('CloudMode.unavailable is an immediate no-op with zero transport calls', () async {
    final unavailableEngine = buildEngine(cloudMode: CloudMode.unavailable);
    await setAccountState('anonymous_cloud');
    await insertOutboxHabit(
      eventId: 'e-1',
      habitId: 'h-1',
      createdAt: '2026-12-28T10:00:00.000Z',
    );

    final result = await unavailableEngine.syncNow();
    expect(result.succeeded, isTrue);
    expect(result.pushed, 0);
    expect(result.pulled, 0);
    expect(transport.calls, isEmpty);
    unavailableEngine.dispose();
  });

  test('local_only account state is an immediate no-op with zero transport calls', () async {
    await setAccountState('local_only');
    await insertOutboxHabit(
      eventId: 'e-1',
      habitId: 'h-1',
      createdAt: '2026-12-28T10:00:00.000Z',
    );

    final result = await engine.syncNow();
    expect(result.succeeded, isTrue);
    expect(result.pushed, 0);
    expect(result.pulled, 0);
    expect(transport.calls, isEmpty);
  });

  test('pushes FIFO across >100 events before pulling and clears last_sync_error', () async {
    await setAccountState(
      'anonymous_cloud',
      lastSyncError: SyncErrorCode.networkUnavailable,
    );
    for (var i = 0; i < 105; i++) {
      final padded = i.toString().padLeft(3, '0');
      await insertOutboxHabit(
        eventId: 'e-$padded',
        habitId: 'h-$padded',
        createdAt: '2026-12-28T10:00:00.000Z',
      );
    }

    final result = await engine.syncNow();
    expect(result.succeeded, isTrue);
    expect(result.pushed, 105);
    expect(result.pulled, 0);
    expect(await outboxStore.countPending(), 0);

    // Order must be pushBatch, pushBatch, pullChanges.
    expect(transport.calls.map((c) => c.method).toList(), [
      'pushBatch',
      'pushBatch',
      'pullChanges',
    ]);
    final firstBatch =
        transport.calls[0].args['p_events'] as List<Map<String, Object?>>;
    final secondBatch =
        transport.calls[1].args['p_events'] as List<Map<String, Object?>>;
    expect(firstBatch.length, 100);
    expect(secondBatch.length, 5);
    expect(firstBatch.first['event_id'], 'e-000');
    expect(secondBatch.last['event_id'], 'e-104');

    final account = await pullStore.readCloudAccount();
    expect(account!.lastSyncedAt, startTime.toIso8601String());
    expect(account.lastSyncError, isNull);
  });

  test('backoff formula matches 5m * 2^(n-1) capped at 60m plus 0..30s jitter', () {
    final jitteredEngine = buildEngine(random: _FixedRandom(17));
    expect(
      jitteredEngine.computeBackoff(1),
      const Duration(minutes: 5, seconds: 17),
    );
    expect(
      jitteredEngine.computeBackoff(2),
      const Duration(minutes: 10, seconds: 17),
    );
    expect(
      jitteredEngine.computeBackoff(3),
      const Duration(minutes: 20, seconds: 17),
    );
    expect(
      jitteredEngine.computeBackoff(4),
      const Duration(minutes: 40, seconds: 17),
    );
    expect(
      jitteredEngine.computeBackoff(5),
      const Duration(minutes: 60, seconds: 17),
    );
    expect(
      jitteredEngine.computeBackoff(25),
      const Duration(minutes: 60, seconds: 17),
    );
    jitteredEngine.dispose();
  });

  test('syncingChanges emits true while a cycle is active and false when settled', () async {
    await setAccountState('anonymous_cloud');
    await insertOutboxHabit(
      eventId: 'e-sync-state',
      habitId: 'h-sync-state',
      createdAt: '2026-12-28T10:00:00.000Z',
    );
    final events = <bool>[];
    final sub = engine.syncingChanges.listen(events.add);
    addTearDown(sub.cancel);

    final future = engine.syncNow();
    expect(engine.isSyncing, isTrue);
    await future;
    await Future<void>.delayed(Duration.zero);
    expect(events.first, isTrue);
    expect(events.last, isFalse);
    expect(engine.isSyncing, isFalse);
  });

  test('manual syncNow(ignoreBackoff: true) retries backed-off events immediately', () async {
    await setAccountState('anonymous_cloud');
    await insertOutboxHabit(
      eventId: 'e-1',
      habitId: 'h-1',
      createdAt: '2026-12-28T10:00:00.000Z',
    );

    transport.nextPushError = const SyncException(
      SyncErrorCode.networkUnavailable,
      'Offline',
    );
    final failed = await engine.syncNow();
    expect(failed.errorCode, SyncErrorCode.networkUnavailable);
    final row = (await db.select(db.syncOutbox).get()).single;
    expect(row.nextAttemptAt, isNotNull);

    // Background/normal trigger still respects backoff.
    transport.nextPushError = null;
    final blocked = await engine.syncNow();
    expect(blocked.pushed, 0);
    expect((await db.select(db.syncOutbox).get()).length, 1);

    // Manual trigger bypasses transient backoff so connectivity recovery works.
    final manual = await engine.syncNow(ignoreBackoff: true);
    expect(manual.succeeded, isTrue);
    expect(manual.pushed, 1);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });

  test('transient push failure skips pull, records last_sync_error, and never auto-dead-letters', () async {
    await setAccountState('anonymous_cloud');
    await insertOutboxHabit(
      eventId: 'e-1',
      habitId: 'h-1',
      createdAt: '2026-12-28T10:00:00.000Z',
    );

    transport.nextPushError = const SyncException(
      SyncErrorCode.networkUnavailable,
      'Offline',
    );

    final result = await engine.syncNow();
    expect(result.succeeded, isFalse);
    expect(result.errorCode, SyncErrorCode.networkUnavailable);
    expect(transport.calls.map((c) => c.method).toList(), ['pushBatch']);

    final account = await pullStore.readCloudAccount();
    expect(account!.lastSyncedAt, isNull);
    expect(account.lastSyncError, SyncErrorCode.networkUnavailable);

    final row = (await db.select(db.syncOutbox).get()).single;
    expect(row.deadAt, isNull);
    expect(row.attempts, 1);
    expect(
      row.nextAttemptAt,
      startTime.add(const Duration(minutes: 5)).toIso8601String(),
    );
  });

  test('permanent rejected event is dead-lettered without aborting batch; retryDeadLetters resets it', () async {
    await setAccountState('anonymous_cloud');
    await insertOutboxHabit(
      eventId: 'e-bad',
      habitId: 'h-bad',
      createdAt: '2026-12-28T10:00:00.000Z',
    );
    await insertOutboxHabit(
      eventId: 'e-good',
      habitId: 'h-good',
      createdAt: '2026-12-28T10:00:01.000Z',
    );

    transport.onPush = (_, events) => SyncPushResponse(
      results: [
        const PushEventResult(
          eventId: 'e-bad',
          status: 'rejected',
          errorCode: SyncErrorCode.invalidPayload,
        ),
        PushEventResult(
          eventId: 'e-good',
          status: 'applied',
          canonical: habitPayload('h-good', title: 'Saved'),
        ),
      ],
      serverRevHighWater: 1,
    );

    final result = await engine.syncNow();
    expect(result.succeeded, isTrue);
    expect(result.pushed, 1);
    expect(result.deadLettered, 1);
    expect(await outboxStore.countDeadLetter(), 1);
    expect(await outboxStore.countPending(), 0);

    // Retry resets dead-letter row so next sync drains it.
    expect(await engine.retryDeadLetters(), 1);
    expect(await outboxStore.countDeadLetter(), 0);
    expect(await outboxStore.countPending(), 1);

    transport.onPush = null;
    final retryResult = await engine.syncNow();
    expect(retryResult.succeeded, isTrue);
    expect(retryResult.pushed, 1);
    expect(await outboxStore.countPending(), 0);
  });

  test('duplicate push response deletes outbox row and applies canonical snapshot', () async {
    await setAccountState('anonymous_cloud');
    await insertOutboxHabit(
      eventId: 'e-dup',
      habitId: 'h-dup',
      createdAt: '2026-12-28T10:00:00.000Z',
      title: 'Local',
    );

    transport.onPush = (_, _) => SyncPushResponse(
      results: [
        PushEventResult(
          eventId: 'e-dup',
          status: 'duplicate',
          canonical: habitPayload(
            'h-dup',
            title: 'Server Canonical',
            updatedAt: '2026-12-28T11:00:00.000Z',
          ),
        ),
      ],
      serverRevHighWater: 2,
    );

    final result = await engine.syncNow();
    expect(result.succeeded, isTrue);
    expect(result.duplicates, 1);
    expect(await outboxStore.countPending(), 0);
    expect((await db.select(db.habits).get()).single.title, 'Server Canonical');
  });

  test('account_merged on push stops without pulling and preserves local data', () async {
    await setAccountState('anonymous_cloud');
    await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            id: 'h-1',
            title: 'Keep Me',
            iconKey: 'flame',
            colorKey: 'ember',
            frequencyType: 'daily',
            targetDaysPerWeek: 7,
            restDaysPerWeek: 0,
            createdAt: '2026-12-28T10:00:00.000Z',
            updatedAt: '2026-12-28T10:00:00.000Z',
          ),
        );
    await insertOutboxHabit(
      eventId: 'e-1',
      habitId: 'h-1',
      createdAt: '2026-12-28T10:00:00.000Z',
    );

    transport.nextPushError = const SyncException(
      SyncErrorCode.accountMerged,
      'Account was merged.',
    );

    final result = await engine.syncNow();
    expect(result.succeeded, isFalse);
    expect(result.accountMerged, isTrue);
    expect(result.errorCode, SyncErrorCode.accountMerged);
    expect(transport.calls.map((c) => c.method).toList(), ['pushBatch']);
    expect((await pullStore.readCloudAccount())!.lastSyncError, 'account_merged');
    expect((await db.select(db.habits).get()).single.title, 'Keep Me');
  });

  test('device_key_not_bound is recoverable and preserves local data', () async {
    await setAccountState('anonymous_cloud');
    await insertOutboxHabit(
      eventId: 'e-1',
      habitId: 'h-1',
      createdAt: '2026-12-28T10:00:00.000Z',
    );

    transport.nextPushError = const SyncException(
      SyncErrorCode.deviceKeyNotBound,
      'Device key not bound.',
    );

    final result = await engine.syncNow();
    expect(result.succeeded, isFalse);
    expect(result.accountMerged, isFalse);
    expect(result.errorCode, SyncErrorCode.deviceKeyNotBound);
    expect(
      (await pullStore.readCloudAccount())!.lastSyncError,
      SyncErrorCode.deviceKeyNotBound,
    );
    expect(await outboxStore.countPending(), 1);
  });

  test('stages multi-page pull with split dependency order and applies atomically', () async {
    await setAccountState('anonymous_cloud');

    transport.onPull = (_, sinceRev, limit) {
      if (sinceRev == 0) {
        return SyncPullResponse(
          rows: const [
            SyncPullRow(
              entityType: 'check_in',
              serverRev: 1,
              payload: <String, Object?>{
                'id': 'c-1',
                'habit_id': 'h-1',
                'local_date': '2026-12-28',
                'note': 'First!',
                'created_at': '2026-12-28T09:00:00.000Z',
                'updated_at': '2026-12-28T09:00:00.000Z',
                'deleted_at': null,
              },
            ),
          ],
          nextSinceRev: 1,
          hasMore: true,
          latestRev: 2,
        );
      }
      if (sinceRev == 1) {
        return SyncPullResponse(
          rows: [
            SyncPullRow(
              entityType: 'habit',
              serverRev: 2,
              payload: habitPayload('h-1', title: 'Exercise'),
            ),
          ],
          nextSinceRev: 2,
          hasMore: false,
          latestRev: 2,
        );
      }
      return SyncPullResponse(
        rows: const [],
        nextSinceRev: sinceRev,
        hasMore: false,
        latestRev: 2,
      );
    };

    final result = await engine.syncNow();
    expect(result.succeeded, isTrue);
    expect(result.pulled, 2);
    expect((await db.select(db.habits).get()).single.id, 'h-1');
    expect((await db.select(db.checkIns).get()).single.id, 'c-1');
    // Reconcile unlocked first_checkin badge and pushed it in one follow-up cycle.
    expect(
      (await db.select(db.badgeUnlocks).get()).map((b) => b.badgeId).toList(),
      ['first_checkin'],
    );
    expect(result.reconciled, 1);
    expect(result.pushed, 1);
    expect(await outboxStore.countPending(), 0);
    expect((await pullStore.readCloudAccount())!.lastPulledRev, 2);
  });

  test('20 MB staging guard aborts with sync_paused without advancing cursor or applying rows', () async {
    await setAccountState('anonymous_cloud', lastPulledRev: 5);
    final hugeDescription = 'z' * (11 * 1024 * 1024);

    transport.onPull = (_, sinceRev, _) {
      if (sinceRev == 5) {
        return SyncPullResponse(
          rows: [
            SyncPullRow(
              entityType: 'habit',
              serverRev: 6,
              payload: habitPayload('h-big-1', description: hugeDescription),
            ),
          ],
          nextSinceRev: 6,
          hasMore: true,
          latestRev: 7,
        );
      }
      return SyncPullResponse(
        rows: [
          SyncPullRow(
            entityType: 'habit',
            serverRev: 7,
            payload: habitPayload('h-big-2', description: hugeDescription),
          ),
        ],
        nextSinceRev: 7,
        hasMore: false,
        latestRev: 7,
      );
    };

    final result = await engine.syncNow();
    expect(result.succeeded, isFalse);
    expect(result.errorCode, SyncErrorCode.syncPaused);
    expect(await db.select(db.habits).get(), isEmpty);

    final account = await pullStore.readCloudAccount();
    expect(account!.lastPulledRev, 5);
    expect(account.lastSyncError, SyncErrorCode.syncPaused);
    expect(account.lastSyncedAt, isNull);
  });

  test('single-flight coalesces concurrent syncNow calls onto one cycle', () async {
    await setAccountState('anonymous_cloud');
    final pullCompleter = Completer<SyncPullResponse>();
    var pullCount = 0;

    final asyncTransport = _AsyncPullTransport(() {
      pullCount++;
      return pullCompleter.future;
    });
    final coalescingEngine = SyncEngine(
      cloudMode: CloudMode.available,
      transport: asyncTransport,
      outboxStore: outboxStore,
      pullStore: pullStore,
      checkInController: checkInController,
      clock: clock,
      getDevicePublicKey: () async => 'device-pub-key-123',
      random: _FixedRandom(0),
    );

    final f1 = coalescingEngine.syncNow();
    final f2 = coalescingEngine.syncNow();
    expect(identical(f1, f2), isTrue);
    expect(coalescingEngine.isSyncing, isTrue);

    pullCompleter.complete(
      const SyncPullResponse(
        rows: [],
        nextSinceRev: 0,
        hasMore: false,
        latestRev: 0,
      ),
    );

    final r1 = await f1;
    final r2 = await f2;
    expect(pullCount, 1);
    expect(identical(r1, r2), isTrue);
    expect(coalescingEngine.isSyncing, isFalse);
    coalescingEngine.dispose();
  });

  test('dead-letter entity is protected from remote overwrite during pull', () async {
    await setAccountState('anonymous_cloud');
    await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            id: 'h-dead',
            title: 'Local Safe',
            iconKey: 'flame',
            colorKey: 'ember',
            frequencyType: 'daily',
            targetDaysPerWeek: 7,
            restDaysPerWeek: 0,
            createdAt: '2026-12-28T09:00:00.000Z',
            updatedAt: '2026-12-28T09:00:00.000Z',
          ),
        );
    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: 'out-dead',
            entityType: 'habit',
            entityId: 'h-dead',
            operation: 'upsert',
            payloadJson: jsonEncode(habitPayload('h-dead', title: 'Local Safe')),
            createdAt: '2026-12-28T09:00:00.000Z',
            deadAt: const Value('2026-12-28T09:01:00.000Z'),
          ),
        );

    transport.onPull = (_, _, _) => SyncPullResponse(
      rows: [
        SyncPullRow(
          entityType: 'habit',
          serverRev: 1,
          payload: habitPayload(
            'h-dead',
            title: 'Remote Clobber',
            updatedAt: '2026-12-28T11:59:00.000Z',
          ),
        ),
      ],
      nextSinceRev: 1,
      hasMore: false,
      latestRev: 1,
    );

    final result = await engine.syncNow();
    expect(result.succeeded, isTrue);
    expect((await db.select(db.habits).get()).single.title, 'Local Safe');
    expect(await outboxStore.countDeadLetter(), 1);
  });

  test('scheduleMutationSync is non-blocking and debounced', () async {
    await setAccountState('anonymous_cloud');
    final debouncedEngine = buildEngine(
      mutationDebounce: const Duration(milliseconds: 30),
    );

    debouncedEngine.scheduleMutationSync();
    debouncedEngine.scheduleMutationSync();
    debouncedEngine.scheduleMutationSync();
    expect(transport.calls, isEmpty);

    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(transport.calls.length, 1);
    expect(transport.calls.single.method, 'pullChanges');
    debouncedEngine.dispose();
  });

  test('omitted event_id in sync_push response backs off, stops push loop, and skips pull', () async {
    await setAccountState('anonymous_cloud');
    await insertOutboxHabit(
      eventId: 'e-1',
      habitId: 'h-1',
      createdAt: '2026-12-28T10:00:00.000Z',
    );
    await insertOutboxHabit(
      eventId: 'e-2',
      habitId: 'h-2',
      createdAt: '2026-12-28T10:00:01.000Z',
    );

    // Server acknowledges e-1 but omits e-2 entirely.
    transport.onPush = (_, _) => SyncPushResponse(
      results: [
        PushEventResult(
          eventId: 'e-1',
          status: 'applied',
          canonical: habitPayload('h-1'),
        ),
      ],
      serverRevHighWater: 1,
    );

    final result = await engine.syncNow();
    expect(result.succeeded, isFalse);
    expect(result.errorCode, SyncErrorCode.internalError);
    expect(result.pushed, 1);
    expect(transport.calls.map((c) => c.method).toList(), ['pushBatch']);

    final remaining = await db.select(db.syncOutbox).get();
    expect(remaining.length, 1);
    expect(remaining.single.id, 'e-2');
    expect(remaining.single.deadAt, isNull);
    expect(remaining.single.attempts, 1);
    expect(remaining.single.lastError, SyncErrorCode.internalError);
    expect(
      remaining.single.nextAttemptAt,
      startTime.add(const Duration(minutes: 5)).toIso8601String(),
    );
    final account = await pullStore.readCloudAccount();
    expect(account!.lastSyncedAt, isNull);
    expect(account.lastSyncError, SyncErrorCode.internalError);
  });

  test('non-advancing pull cursor with non-empty rows returns internal_error without advancing cursor', () async {
    await setAccountState('anonymous_cloud', lastPulledRev: 5);
    var pullCalls = 0;

    transport.onPull = (_, _, _) {
      pullCalls++;
      return SyncPullResponse(
        rows: [
          SyncPullRow(
            entityType: 'habit',
            serverRev: 5,
            payload: habitPayload('h-stuck'),
          ),
        ],
        nextSinceRev: 5,
        hasMore: true,
        latestRev: 10,
      );
    };

    final result = await engine.syncNow();
    expect(pullCalls, 1);
    expect(result.succeeded, isFalse);
    expect(result.errorCode, SyncErrorCode.internalError);
    expect(await db.select(db.habits).get(), isEmpty);

    final account = await pullStore.readCloudAccount();
    expect(account!.lastPulledRev, 5);
    expect(account.lastSyncedAt, isNull);
    expect(account.lastSyncError, SyncErrorCode.internalError);
  });
}

class _AsyncPullTransport implements SyncTransport {
  final Future<SyncPullResponse> Function() _onPull;
  _AsyncPullTransport(this._onPull);

  @override
  Future<SyncPullResponse> pullChanges(
    String devicePublicKey, {
    required int sinceRev,
    int limit = 500,
  }) => _onPull();

  @override
  Future<SyncPushResponse> pushBatch(
    String devicePublicKey,
    List<OutboxWireEvent> events,
  ) => throw UnimplementedError();

  @override
  Future<BindDeviceResponse> bindDevice(SignedPayload signed) =>
      throw UnimplementedError();

  @override
  Future<ClaimAccountResponse> claimAccount(ClaimAccountRequest request) =>
      throw UnimplementedError();

  @override
  Future<void> deleteCloudAccount({
    required DeleteCloudScope scope,
    required bool confirm,
  }) => throw UnimplementedError();
}
