import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show OrderingTerm, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_encryption_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/data/pulse_remote_gateway.dart';
import 'package:streak_buddy/features/pulse/data/pulse_sync_engine.dart';
import 'package:streak_buddy/features/pulse/data/pulse_writing_repository.dart';

Future<String> _emptyCatalogAsset(String _) async =>
    jsonEncode(<String, Object?>{
      'questions': <Object?>[],
      'topics': <Object?>[],
      'questions_version': 0,
      'topics_version': 0,
    });

Future<void> _waitUntil(
  Future<bool> Function() condition, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!await condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late AppDatabase db;
  late InMemoryPulseKeyStore pulseKeyStore;
  late InMemorySecureKeyStore identityKeyStore;
  late PulseEncryptionService encryption;
  late IdentityService identityService;
  late FakeLocalDateClock clock;
  late PulseWritingRepository writingRepo;
  late PulseCatalogRepository catalogRepo;
  late FakePulseRemoteGateway gateway;
  late List<PulseClassificationResult> crisisEvents;
  late bool holdPushes;

  PulseSyncEngine createEngine({
    CloudMode cloudMode = CloudMode.available,
    AppDatabase? database,
    FakePulseRemoteGateway? remoteGateway,
    PulseCatalogRepository? catalogRepository,
    PulseKeyStore? keyStore,
    IdentityService? service,
    LocalDateClock? localDateClock,
    Duration mutationDebounce = PulseSyncEngine.defaultMutationDebounce,
    bool Function()? shouldHoldPushes,
  }) {
    return PulseSyncEngine(
      database: database ?? db,
      gateway: remoteGateway ?? gateway,
      catalogRepository: catalogRepository ?? catalogRepo,
      keyStore: keyStore ?? pulseKeyStore,
      encryptionService: encryption,
      identityService: service ?? identityService,
      clock: localDateClock ?? clock,
      cloudMode: cloudMode,
      shouldHoldPushes: shouldHoldPushes ?? () => holdPushes,
      onCrisisSupport: crisisEvents.add,
      random: Random(0),
      mutationDebounce: mutationDebounce,
    );
  }

  Future<List<ReflectionActivityDayRow>> activityRows(AppDatabase database) {
    return (database.select(
      database.reflectionActivityDays,
    )..orderBy([(t) => OrderingTerm.asc(t.activityDate)])).get();
  }

  Future<List<LocalDate>> activityDates(AppDatabase database) async {
    final rows = await activityRows(database);
    return [for (final row in rows) LocalDate.parse(row.activityDate)];
  }

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    pulseKeyStore = InMemoryPulseKeyStore();
    identityKeyStore = InMemorySecureKeyStore();
    encryption = PulseEncryptionService();
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
    );
    identityService = IdentityService(
      database: db,
      keyStore: identityKeyStore,
      clock: clock,
    );
    await db
        .into(db.cloudAccount)
        .insert(
          CloudAccountCompanion.insert(
            id: const Value('local'),
            userId: const Value('user-cloud'),
            accountState: const Value('claimed'),
            createdAt: clock.nowUtc().toIso8601String(),
            updatedAt: clock.nowUtc().toIso8601String(),
          ),
        );
    writingRepo = PulseWritingRepository(
      database: db,
      keyStore: pulseKeyStore,
      encryptionService: encryption,
      clock: clock,
    );
    catalogRepo = PulseCatalogRepository(
      database: db,
      assetLoader: _emptyCatalogAsset,
    );
    gateway = FakePulseRemoteGateway();
    crisisEvents = <PulseClassificationResult>[];
    holdPushes = false;
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'pushes only unsynced dates, applies full returned union with synced_at, '
    'and preserves local dates absent from the response',
    () async {
      await db.batch((batch) {
        batch.insertAll(db.reflectionActivityDays, [
          ReflectionActivityDaysCompanion.insert(
            activityDate: '2026-12-28',
            syncedAt: const Value('2026-12-28T00:00:00.000Z'),
          ),
          ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-30'),
        ]);
      });
      gateway.activityServerDates.addAll([
        LocalDate(2026, 12, 25),
        LocalDate(2026, 12, 30),
      ]);

      final result = await createEngine().syncNow();

      expect(result.succeeded, isTrue);
      expect(result.activitySynced, 2);

      final activityCalls = gateway.calls
          .where((c) => c.method == 'pulseActivitySync')
          .toList();
      expect(activityCalls, hasLength(1));
      expect(activityCalls.single.args['p_device_public_key'], isNotEmpty);
      // Already-synced 2026-12-28 is not re-sent; only null synced_at rows go.
      expect(activityCalls.single.args['p_dates'], ['2026-12-30']);

      final nowIso = clock.nowUtc().toUtc().toIso8601String();
      final rows = await activityRows(db);
      expect(rows.map((r) => r.activityDate).toList(), [
        '2026-12-25',
        '2026-12-28',
        '2026-12-30',
      ]);
      // Remote-only date inserted with synced_at = now.
      expect(rows[0].syncedAt, nowIso);
      // Local date absent from the response is kept untouched.
      expect(rows[1].syncedAt, '2026-12-28T00:00:00.000Z');
      // Pushed date updated to synced_at = now.
      expect(rows[2].syncedAt, nowIso);

      // Activity sync must not write into habit/check-in/outbox/pulse tables.
      expect(await db.select(db.habits).get(), isEmpty);
      expect(await db.select(db.checkIns).get(), isEmpty);
      expect(await db.select(db.pulseWritings).get(), isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test('re-sync is idempotent: sends empty list when all dates are synced and '
      'refreshes synced_at from the returned union', () async {
    await db
        .into(db.reflectionActivityDays)
        .insert(
          ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-30'),
        );

    final engine = createEngine();
    final first = await engine.syncNow();
    expect(first.succeeded, isTrue);
    expect(first.activitySynced, 1);

    clock.setNowUtc(DateTime.utc(2026, 12, 30, 10, 5));
    final second = await engine.syncNow();
    expect(second.succeeded, isTrue);
    expect(second.activitySynced, 1);

    final activityCalls = gateway.calls
        .where((c) => c.method == 'pulseActivitySync')
        .toList();
    expect(activityCalls, hasLength(2));
    expect(activityCalls[0].args['p_dates'], ['2026-12-30']);
    expect(activityCalls[1].args['p_dates'], isEmpty);

    final rows = await activityRows(db);
    expect(rows, hasLength(1));
    expect(rows.single.activityDate, '2026-12-30');
    expect(
      rows.single.syncedAt,
      DateTime.utc(2026, 12, 30, 10, 5).toIso8601String(),
    );
  });

  test(
    'new device with an empty local table restores server dates and matches '
    'the reflection streak without creating habits, check-ins, or writings',
    () async {
      final startClock = FakeLocalDateClock(
        today: LocalDate(2026, 12, 23),
        nowUtc: DateTime.utc(2026, 12, 23, 10, 0),
      );
      final device1PulseKeys = InMemoryPulseKeyStore();
      final device1Repo = PulseWritingRepository(
        database: db,
        keyStore: device1PulseKeys,
        encryptionService: encryption,
        clock: startClock,
      );
      final device1Engine = createEngine(
        database: db,
        catalogRepository: PulseCatalogRepository(
          database: db,
          assetLoader: _emptyCatalogAsset,
        ),
        keyStore: device1PulseKeys,
        service: IdentityService(
          database: db,
          keyStore: InMemorySecureKeyStore(),
          clock: startClock,
        ),
        localDateClock: startClock,
      );

      final writing = await device1Repo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Week one reflection',
      );
      startClock.setToday(
        LocalDate(2026, 12, 30),
        nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
      );
      await device1Repo.extendWriting(
        writingId: writing.metadata.id,
        bodyText: 'Week two extension',
      );

      final first = await device1Engine.syncNow();
      expect(first.succeeded, isTrue);
      expect(await activityDates(db), [
        LocalDate(2026, 12, 23),
        LocalDate(2026, 12, 30),
      ]);
      final sortedServerDates = gateway.activityServerDates.toList()..sort();
      expect(sortedServerDates, [
        LocalDate(2026, 12, 23),
        LocalDate(2026, 12, 30),
      ]);

      // New device: separate empty database, fresh secure storage/identity.
      final device2Db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(device2Db.close);
      final device2Clock = FakeLocalDateClock(
        today: LocalDate(2026, 12, 30),
        nowUtc: DateTime.utc(2026, 12, 30, 11, 0),
      );
      await device2Db
          .into(device2Db.cloudAccount)
          .insert(
            CloudAccountCompanion.insert(
              id: const Value('local'),
              userId: const Value('user-cloud'),
              accountState: const Value('claimed'),
              createdAt: device2Clock.nowUtc().toIso8601String(),
              updatedAt: device2Clock.nowUtc().toIso8601String(),
            ),
          );
      final device2Engine = createEngine(
        database: device2Db,
        remoteGateway: gateway,
        catalogRepository: PulseCatalogRepository(
          database: device2Db,
          assetLoader: _emptyCatalogAsset,
        ),
        keyStore: InMemoryPulseKeyStore(),
        service: IdentityService(
          database: device2Db,
          keyStore: InMemorySecureKeyStore(),
          clock: device2Clock,
        ),
        localDateClock: device2Clock,
      );

      expect(
        await device2Db.select(device2Db.reflectionActivityDays).get(),
        isEmpty,
      );
      final second = await device2Engine.syncNow();
      expect(second.succeeded, isTrue);
      expect(second.activitySynced, 2);

      final restoredDates = await activityDates(device2Db);
      expect(restoredDates, [LocalDate(2026, 12, 23), LocalDate(2026, 12, 30)]);
      final restoredRows = await activityRows(device2Db);
      expect(
        restoredRows.every(
          (row) => row.syncedAt == device2Clock.nowUtc().toIso8601String(),
        ),
        isTrue,
      );

      // The date-only restore never creates habit/check-in/writing rows.
      expect(await device2Db.select(device2Db.habits).get(), isEmpty);
      expect(await device2Db.select(device2Db.checkIns).get(), isEmpty);
      expect(await device2Db.select(device2Db.pulseWritings).get(), isEmpty);
      expect(await device2Db.select(device2Db.pulseDrafts).get(), isEmpty);
      expect(await device2Db.select(device2Db.syncOutbox).get(), isEmpty);

      final originalStreak = ReflectionStreakEngine.evaluate(
        activityDates: await activityDates(db),
        todayLocalDate: LocalDate(2026, 12, 30),
      );
      final restoredStreak = ReflectionStreakEngine.evaluate(
        activityDates: restoredDates,
        todayLocalDate: device2Clock.todayLocalDate(),
      );
      expect(restoredStreak, originalStreak);
      expect(restoredStreak.currentStreakWeeks, 2);
    },
  );

  test('failed activity sync is non-fatal: local dates stay unsynced and pulse '
      'push/pull continue, then a later cycle recovers', () async {
    await writingRepo.createWriting(
      authorId: 'anon-1',
      bodyText: 'Keep pushing despite date sync failure',
    );
    gateway.nextActivitySyncError = const SocketException('offline');
    gateway.onPush = (deviceKey, events) => PulsePushResponse(
      results: [
        for (final event in events)
          PulsePushEventResult(
            eventId: event.eventId,
            status: 'applied',
            revision: 1,
          ),
      ],
    );

    final engine = createEngine();
    final failed = await engine.syncNow();

    expect(failed.succeeded, isFalse);
    expect(failed.errorCode, SyncErrorCode.networkUnavailable);
    expect(failed.activitySynced, 0);
    expect(failed.pushed, 1);
    expect(await db.select(db.syncOutbox).get(), isEmpty);

    final rowsAfterFailure = await activityRows(db);
    expect(rowsAfterFailure, hasLength(1));
    expect(rowsAfterFailure.single.syncedAt, isNull);

    // Next cycle retries the unsynced local date and succeeds.
    final recovered = await engine.syncNow();
    expect(recovered.succeeded, isTrue);
    expect(recovered.activitySynced, 1);
    final rowsAfterRecovery = await activityRows(db);
    expect(rowsAfterRecovery.single.syncedAt, isNotNull);
  });

  test(
    'CloudMode.unavailable performs zero activity-sync network calls and keeps '
    'local dates unsynced',
    () async {
      await db
          .into(db.reflectionActivityDays)
          .insert(
            ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-30'),
          );

      final result = await createEngine(cloudMode: CloudMode.unavailable)
          .syncNow();

      expect(result.succeeded, isTrue);
      expect(result.activitySynced, 0);
      expect(gateway.calls, isEmpty);
      final rows = await activityRows(db);
      expect(rows.single.syncedAt, isNull);
    },
  );

  test(
    'shouldHoldPushes still syncs key-independent activity dates while holding '
    'pulse_push',
    () async {
      await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Held writing during key conflict',
      );
      holdPushes = true;

      final result = await createEngine().syncNow();

      expect(result.succeeded, isTrue);
      expect(result.pushHeld, isTrue);
      expect(result.activitySynced, 1);
      expect(
        gateway.calls.where((c) => c.method == 'pulseActivitySync'),
        hasLength(1),
      );
      expect(gateway.calls.where((c) => c.method == 'pulsePush'), isEmpty);

      // Activity date synced; pulse outbox and writing remain held untouched.
      final rows = await activityRows(db);
      expect(rows.single.syncedAt, isNotNull);
      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox, hasLength(1));
      expect(outbox.single.deadAt, isNull);
      final writing = await db.select(db.pulseWritings).getSingle();
      expect(writing.syncState, PulseSyncState.pending.wireValue);
    },
  );

  test(
    'chunks more than 1000 unsynced dates into server-limit batches and marks '
    'the full union synced',
    () async {
      final allDates = <LocalDate>[
        for (var i = 0; i < 1001; i++) LocalDate(2021, 1, 1).addDays(i),
      ];
      await db.batch((batch) {
        batch.insertAll(db.reflectionActivityDays, [
          for (final date in allDates)
            ReflectionActivityDaysCompanion.insert(
              activityDate: date.toIsoString(),
            ),
        ]);
      });

      final result = await createEngine().syncNow();

      expect(result.succeeded, isTrue);
      expect(result.activitySynced, 1001);
      final activityCalls = gateway.calls
          .where((c) => c.method == 'pulseActivitySync')
          .toList();
      expect(activityCalls, hasLength(2));
      expect((activityCalls[0].args['p_dates'] as List<String>).length, 1000);
      expect((activityCalls[1].args['p_dates'] as List<String>).length, 1);

      final rows = await activityRows(db);
      expect(rows, hasLength(1001));
      final nowIso = clock.nowUtc().toUtc().toIso8601String();
      expect(rows.every((row) => row.syncedAt == nowIso), isTrue);
    },
  );

  test('local_only and absent cloud_account rows are zero-network no-ops for '
      'direct and lifecycle triggers', () async {
    await db
        .into(db.reflectionActivityDays)
        .insert(
          ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-30'),
        );
    await (db.update(db.cloudAccount)..where((t) => t.id.equals('local')))
        .write(const CloudAccountCompanion(accountState: Value('local_only')));
    final engine = createEngine(mutationDebounce: Duration.zero);
    addTearDown(engine.dispose);

    engine.onAppStarted();
    engine.onAppResumed();
    engine.scheduleMutationSync();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final direct = await engine.syncNow();
    expect(direct.succeeded, isTrue);
    expect(direct.activitySynced, 0);
    expect(gateway.calls, isEmpty);
    expect((await activityRows(db)).single.syncedAt, isNull);

    await (db.delete(db.cloudAccount)..where((t) => t.id.equals('local'))).go();
    final absent = await engine.syncNow();
    expect(absent.succeeded, isTrue);
    expect(absent.activitySynced, 0);
    expect(gateway.calls, isEmpty);
    expect((await activityRows(db)).single.syncedAt, isNull);
  });

  test('preserves the first activity error when pull also fails', () async {
    gateway.nextActivitySyncError = const SocketException('activity offline');
    gateway.nextPullError = const PulseException(
      PulseErrorCode.invalidPayload,
      'bad pull',
    );

    final result = await createEngine().syncNow();

    expect(result.errorCode, SyncErrorCode.networkUnavailable);
  });

  test(
    'preserves activity error when push early-returns with another error',
    () async {
      await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Push error precedence',
      );
      gateway.nextActivitySyncError = const SocketException('activity offline');
      gateway.nextPushError = const PulseException(
        PulseErrorCode.invalidPayload,
        'bad push',
      );

      final result = await createEngine().syncNow();

      expect(result.errorCode, SyncErrorCode.networkUnavailable);
      expect(result.pushed, 0);
      expect(result.activitySynced, 0);
      expect((await activityRows(db)).single.syncedAt, isNull);
    },
  );

  test(
    'account_merged surfaces once without push/pull/catalog calls or a retry '
    'storm',
    () async {
      await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Merged account error surface',
      );
      gateway.nextActivitySyncError = const PulseException(
        SyncErrorCode.accountMerged,
        'account_merged SENTINEL',
      );

      final result = await createEngine().syncNow();

      expect(result.succeeded, isFalse);
      expect(result.errorCode, SyncErrorCode.accountMerged);
      expect(result.activitySynced, 0);
      expect(result.pushed, 0);
      expect(
        gateway.calls.where((c) => c.method == 'pulseActivitySync'),
        hasLength(1),
      );
      expect(gateway.calls.where((c) => c.method == 'pulsePush'), isEmpty);
      expect(gateway.calls.where((c) => c.method == 'pulsePull'), isEmpty);
      // Local rows and outbox remain intact for a later account transition.
      expect(await db.select(db.syncOutbox).get(), hasLength(1));
      expect((await activityRows(db)).single.syncedAt, isNull);
    },
  );

  test(
    'dispose cancels a pending debounced mutation sync without firing',
    () async {
      final engine = createEngine(
        mutationDebounce: const Duration(milliseconds: 60),
      );
      engine.scheduleMutationSync();
      engine.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(gateway.calls, isEmpty);
      expect(engine.isSyncing, isFalse);
    },
  );

  test(
    'a trigger during an in-flight cycle runs one bounded follow-up cycle that '
    'drains new data',
    () async {
      final pullGate = Completer<PulsePullResponse>();
      var pushCalls = 0;
      var pullCalls = 0;
      final pushedEventIds = <List<String>>[];
      gateway.onPush = (deviceKey, events) {
        pushCalls++;
        pushedEventIds.add([for (final event in events) event.eventId]);
        return PulsePushResponse(
          results: [
            for (final event in events)
              PulsePushEventResult(
                eventId: event.eventId,
                status: 'applied',
                revision: 1,
              ),
          ],
        );
      };
      gateway.onPull = (deviceKey, sinceRev, limit) {
        pullCalls++;
        if (pullCalls == 1) {
          return pullGate.future;
        }
        return PulsePullResponse(
          writings: const <PulseWritingWire>[],
          cursorRev: sinceRev,
          hasMore: false,
        );
      };

      await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'First writing in initial cycle',
      );
      final firstOutbox = (await db.select(db.syncOutbox).get()).single;
      final engine = createEngine(mutationDebounce: Duration.zero);
      addTearDown(engine.dispose);

      final firstSync = engine.syncNow();
      // Push is complete and the first cycle is paused in its pull phase.
      await _waitUntil(() async => pullCalls == 1);

      // A new mutation arrives after the push phase; several triggers must
      // collapse into exactly one follow-up.
      final second = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Second writing during in-flight cycle',
      );
      final secondOutbox = (await db.select(db.syncOutbox).get()).firstWhere(
        (row) => row.entityId == second.metadata.id,
      );
      engine.onAppResumed();
      engine.onAppStarted();
      engine.scheduleMutationSync();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      pullGate.complete(
        const PulsePullResponse(
          writings: <PulseWritingWire>[],
          cursorRev: 0,
          hasMore: false,
        ),
      );
      final firstResult = await firstSync;
      expect(firstResult.pushed, 1);

      await _waitUntil(() async => pushCalls >= 2);
      await _waitUntil(() async => !engine.isSyncing);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(pushCalls, 2);
      expect(pullCalls, 2);
      expect(pushedEventIds, [
        [firstOutbox.id],
        [secondOutbox.id],
      ]);
      final secondRow = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(second.metadata.id))).getSingle();
      expect(secondRow.syncState, PulseSyncState.synced.wireValue);
      expect(secondRow.revision, 1);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'a failed first cycle still starts the queued bounded follow-up cycle',
    () async {
      var activityCalls = 0;
      gateway.onActivitySync = (deviceKey, dates) {
        activityCalls++;
        return const PulseActivitySyncResponse(dates: <LocalDate>[]);
      };
      var holdCalls = 0;
      final engine = createEngine(
        mutationDebounce: Duration.zero,
        shouldHoldPushes: () {
          holdCalls++;
          if (holdCalls == 1) {
            throw StateError('first cycle failed');
          }
          return false;
        },
      );
      addTearDown(engine.dispose);

      final first = engine.syncNow();
      final queued = engine.syncNow();
      await expectLater(first, throwsA(isA<StateError>()));
      await expectLater(queued, throwsA(isA<StateError>()));

      await _waitUntil(() async => activityCalls >= 2);
      await _waitUntil(() async => !engine.isSyncing);
      expect(holdCalls, 2);
      expect(activityCalls, 2);
    },
  );

  test(
    'dispose during an in-flight cycle discards a queued follow-up',
    () async {
      final pullGate = Completer<PulsePullResponse>();
      var activityCalls = 0;
      var pullCalls = 0;
      gateway.onActivitySync = (deviceKey, dates) {
        activityCalls++;
        return const PulseActivitySyncResponse(dates: <LocalDate>[]);
      };
      gateway.onPull = (deviceKey, sinceRev, limit) {
        pullCalls++;
        if (pullCalls == 1) {
          return pullGate.future;
        }
        return PulsePullResponse(
          writings: const <PulseWritingWire>[],
          cursorRev: sinceRev,
          hasMore: false,
        );
      };
      final engine = createEngine(mutationDebounce: Duration.zero);

      final first = engine.syncNow();
      await _waitUntil(() async => pullCalls == 1);
      final queued = engine.syncNow();
      engine.dispose();
      pullGate.complete(
        const PulsePullResponse(
          writings: <PulseWritingWire>[],
          cursorRev: 0,
          hasMore: false,
        ),
      );
      await first;
      await queued;
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(pullCalls, 1);
      expect(activityCalls, 1);
      expect(engine.isSyncing, isFalse);
    },
  );

  test(
    'a queued follow-up inherits ignoreBackoff and drains a backed-off outbox '
    'row',
    () async {
      await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Backed-off outbox row',
      );
      final outboxRow = (await db.select(db.syncOutbox).get()).single;
      final futureIso = clock
          .nowUtc()
          .toUtc()
          .add(const Duration(hours: 1))
          .toIso8601String();
      await (db.update(db.syncOutbox)..where((t) => t.id.equals(outboxRow.id)))
          .write(SyncOutboxCompanion(nextAttemptAt: Value(futureIso)));

      final pullGate = Completer<PulsePullResponse>();
      var pullCalls = 0;
      var pushCalls = 0;
      final pushedEventIds = <String>[];
      gateway.onPush = (deviceKey, events) {
        pushCalls++;
        pushedEventIds.addAll([for (final event in events) event.eventId]);
        return PulsePushResponse(
          results: [
            for (final event in events)
              PulsePushEventResult(
                eventId: event.eventId,
                status: 'applied',
                revision: 1,
              ),
          ],
        );
      };
      gateway.onPull = (deviceKey, sinceRev, limit) {
        pullCalls++;
        if (pullCalls == 1) {
          return pullGate.future;
        }
        return PulsePullResponse(
          writings: const <PulseWritingWire>[],
          cursorRev: sinceRev,
          hasMore: false,
        );
      };
      final engine = createEngine(mutationDebounce: Duration.zero);
      addTearDown(engine.dispose);

      final first = engine.syncNow();
      await _waitUntil(() async => pullCalls == 1);
      // First cycle respects the backoff window and sends nothing.
      expect(pushCalls, 0);

      final queued = engine.syncNow(ignoreBackoff: true);
      pullGate.complete(
        const PulsePullResponse(
          writings: <PulseWritingWire>[],
          cursorRev: 0,
          hasMore: false,
        ),
      );
      final firstResult = await first;
      await queued;
      expect(firstResult.pushed, 0);

      await _waitUntil(() async => pushCalls >= 1);
      await _waitUntil(() async => !engine.isSyncing);
      expect(pushCalls, 1);
      expect(pushedEventIds, [outboxRow.id]);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );
}
