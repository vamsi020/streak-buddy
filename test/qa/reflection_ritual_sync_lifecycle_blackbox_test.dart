import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/app.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/account/application/account_providers.dart';
import 'package:streak_buddy/features/account/data/account_data_providers.dart';
import 'package:streak_buddy/features/account/data/auth_gateway.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_encryption_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/data/pulse_remote_gateway.dart';
import 'package:streak_buddy/features/pulse/data/pulse_sync_engine.dart';
import 'package:streak_buddy/features/pulse/data/pulse_writing_repository.dart';
import 'package:streak_buddy/features/sync/data/sync_data_providers.dart';
import 'package:streak_buddy/features/sync/data/sync_transport.dart';

import 'reflection_ritual_qa_support.dart';

LocalDate _ld(int y, int m, int d) => LocalDate(y, m, d);

const _accountCreated = '2026-12-01T00:00:00.000Z';

Future<void> _seedAccountRow(
  AppDatabase db, {
  String state = 'anonymous_cloud',
  String? userId = 'user-1',
}) async {
  await db
      .into(db.cloudAccount)
      .insert(
        CloudAccountCompanion.insert(
          id: const Value('local'),
          userId: Value(userId),
          accountState: Value(state),
          createdAt: _accountCreated,
          updatedAt: _accountCreated,
        ),
        mode: InsertMode.insertOrIgnore,
      );
}

Future<void> _seedActivityDates(
  AppDatabase db,
  Iterable<LocalDate> dates, {
  String? syncedAt,
}) async {
  for (final date in dates) {
    await db
        .into(db.reflectionActivityDays)
        .insert(
          ReflectionActivityDaysCompanion.insert(
            activityDate: date.toIsoString(),
            syncedAt: Value(syncedAt),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }
}

Future<List<ReflectionActivityDayRow>> _activityRows(AppDatabase db) {
  return (db.select(
    db.reflectionActivityDays,
  )..orderBy([(t) => OrderingTerm.asc(t.activityDate)])).get();
}

List<FakePulseCall> _activityCalls(FakePulseRemoteGateway gateway) {
  return gateway.calls
      .where((call) => call.method == 'pulseActivitySync')
      .toList(growable: false);
}

List<List<String>> _sentDateBatches(FakePulseCall call) {
  final raw = call.args['p_dates'];
  final dates = (raw as List).cast<String>();
  return [dates];
}

Future<void> _waitUntil(
  Future<bool> Function() condition, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!await condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

class _EngineFixture {
  _EngineFixture({
    LocalDate? today,
    CloudMode cloudMode = CloudMode.available,
    this.seedAccount = true,
    this.accountState = 'anonymous_cloud',
  }) : db = AppDatabase.forTesting(NativeDatabase.memory()),
       clock = FakeLocalDateClock(
         today: today ?? LocalDate(2026, 12, 30),
       ),
       secure = InMemorySecureKeyStore(),
       pulseKeyStore = InMemoryPulseKeyStore(),
       encryption = PulseEncryptionService(),
       gateway = FakePulseRemoteGateway(),
       _cloudMode = cloudMode {
    identity = IdentityService(
      database: db,
      keyStore: secure,
      clock: clock,
    );
    catalog = qaCatalogRepository(db);
    engine = PulseSyncEngine(
      database: db,
      gateway: gateway,
      catalogRepository: catalog,
      keyStore: pulseKeyStore,
      encryptionService: encryption,
      identityService: identity,
      clock: clock,
      cloudMode: cloudMode,
      shouldHoldPushes: () => holdPushes,
    );
    writingRepo = PulseWritingRepository(
      database: db,
      keyStore: pulseKeyStore,
      encryptionService: encryption,
      clock: clock,
    );
  }

  final AppDatabase db;
  final FakeLocalDateClock clock;
  final InMemorySecureKeyStore secure;
  final InMemoryPulseKeyStore pulseKeyStore;
  final PulseEncryptionService encryption;
  final FakePulseRemoteGateway gateway;
  final CloudMode _cloudMode;
  final bool seedAccount;
  final String accountState;
  late final IdentityService identity;
  late final PulseCatalogRepository catalog;
  late final PulseSyncEngine engine;
  late final PulseWritingRepository writingRepo;
  bool holdPushes = false;

  Future<void> start() async {
    if (seedAccount) {
      await _seedAccountRow(db, state: accountState);
    }
    if (_cloudMode != CloudMode.unavailable) {
      // Identity is required only for active sync cycles; creating it makes
      // the fake device key available without any platform storage.
      await identity.ensureIdentity();
    }
  }

  Future<void> close() async {
    engine.dispose();
    await db.close();
  }
}

class _CloudHarness {
  _CloudHarness({
    LocalDate? today,
    CloudMode mode = CloudMode.available,
  }) : db = AppDatabase.forTesting(NativeDatabase.memory()),
       clock = FakeLocalDateClock(
         today: today ?? LocalDate(2026, 12, 30),
       ),
       secure = InMemorySecureKeyStore(),
       pulseKeys = InMemoryPulseKeyStore(),
       auth = FakeAuthGateway(),
       transport = FakeSyncTransport(),
       pulseGateway = FakePulseRemoteGateway() {
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        localDateClockProvider.overrideWithValue(clock),
        secureKeyStoreProvider.overrideWithValue(secure),
        pulseKeyStoreProvider.overrideWithValue(pulseKeys),
        supabaseConfigProvider.overrideWithValue(
          SupabaseConfig(
            url: mode == CloudMode.available
                ? 'https://example.supabase.co'
                : '',
            anonKey: mode == CloudMode.available ? 'qa-anon-key' : '',
          ),
        ),
        supabaseClientProvider.overrideWithValue(null),
        authGatewayProvider.overrideWithValue(auth),
        syncTransportProvider.overrideWithValue(transport),
        pulseRemoteGatewayProvider.overrideWithValue(pulseGateway),
        pulseCatalogRepositoryProvider.overrideWithValue(
          qaCatalogRepository(db),
        ),
      ],
    );
  }

  final AppDatabase db;
  final FakeLocalDateClock clock;
  final InMemorySecureKeyStore secure;
  final InMemoryPulseKeyStore pulseKeys;
  final FakeAuthGateway auth;
  final FakeSyncTransport transport;
  final FakePulseRemoteGateway pulseGateway;
  late final ProviderContainer container;

  Future<void> close() async {
    container.dispose();
    await auth.dispose();
    await db.close();
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('PulseSyncEngine reflection activity sync', () {
    test('cloud unavailable / missing account / local_only do zero gateway calls',
        () async {
      // 1. CloudMode.unavailable even with an active-looking account row.
      final unavailable = _EngineFixture(
        cloudMode: CloudMode.unavailable,
        seedAccount: true,
      );
      addTearDown(unavailable.close);
      await unavailable.start();
      final resultUnavailable = await unavailable.engine.syncNow();
      expect(resultUnavailable.succeeded, isTrue);
      expect(unavailable.gateway.calls, isEmpty);

      // 2. Cloud available but no cloud_account row.
      final noAccount = _EngineFixture(seedAccount: false);
      addTearDown(noAccount.close);
      await noAccount.start();
      await noAccount.engine.syncNow();
      expect(noAccount.gateway.calls, isEmpty);

      // 3. Cloud available but account_state = local_only.
      final localOnly = _EngineFixture(
        seedAccount: true,
        accountState: 'local_only',
      );
      addTearDown(localOnly.close);
      await localOnly.start();
      await localOnly.engine.syncNow();
      expect(localOnly.gateway.calls, isEmpty);
    });

    test(
        'fresh device restores server dates on first cycle with empty local log '
        'and reflection streak matches synced dates', () async {
      final f = _EngineFixture(today: _ld(2026, 12, 30));
      addTearDown(f.close);
      await f.start();
      f.gateway.activityServerDates.addAll([
        _ld(2026, 12, 16),
        _ld(2026, 12, 23),
        _ld(2026, 12, 30),
      ]);

      final result = await f.engine.syncNow();

      final activityCalls = _activityCalls(f.gateway);
      expect(activityCalls, hasLength(1));
      expect(_sentDateBatches(activityCalls.single), [<String>[]]);
      expect(result.activitySynced, 3);
      expect(result.errorCode, isNull);

      final rows = await _activityRows(f.db);
      expect(
        rows.map((r) => r.activityDate).toList(),
        ['2026-12-16', '2026-12-23', '2026-12-30'],
      );
      expect(rows.every((r) => r.syncedAt != null), isTrue);

      final streak = ReflectionStreakEngine.evaluate(
        activityDates: rows.map((r) => LocalDate.parse(r.activityDate)).toList(),
        todayLocalDate: _ld(2026, 12, 30),
      );
      expect(streak.currentStreakWeeks, 3);
    });

    test(
        'sends only unsynced rows, unions response, replays idempotently, and '
        'preserves local dates missing from the response', () async {
      final f = _EngineFixture(today: _ld(2026, 12, 30));
      addTearDown(f.close);
      await f.start();
      await _seedActivityDates(f.db, [_ld(2026, 12, 1)]);
      f.gateway.activityServerDates.addAll([
        _ld(2026, 12, 8),
        _ld(2026, 12, 15),
      ]);

      await f.engine.syncNow();
      final firstCalls = _activityCalls(f.gateway);
      expect(firstCalls, hasLength(1));
      expect(_sentDateBatches(firstCalls.single), [
        ['2026-12-01'],
      ]);
      var rows = await _activityRows(f.db);
      expect(
        rows.map((r) => r.activityDate).toList(),
        ['2026-12-01', '2026-12-08', '2026-12-15'],
      );
      expect(rows.every((r) => r.syncedAt != null), isTrue);
      final firstSyncedAt = rows.first.syncedAt;

      // Replay/next cycle: unsynced list is empty but one call still happens.
      f.clock.setNowUtc(DateTime.utc(2026, 12, 30, 15));
      await f.engine.syncNow();
      final allCalls = _activityCalls(f.gateway);
      expect(allCalls, hasLength(2));
      expect(_sentDateBatches(allCalls.last), [<String>[]]);
      rows = await _activityRows(f.db);
      expect(rows, hasLength(3));
      expect(rows.first.syncedAt, isNotNull);
      expect(rows.first.syncedAt, isNot(firstSyncedAt));

      // Partial/omitting response: local date absent from response is kept and
      // its synced_at is left untouched for retry; returned rows are updated.
      final g = _EngineFixture(today: _ld(2026, 12, 30));
      addTearDown(g.close);
      await g.start();
      await _seedActivityDates(g.db, [_ld(2026, 12, 1)]);
      await _seedActivityDates(
        g.db,
        [_ld(2026, 12, 8)],
        syncedAt: '2026-01-01T00:00:00.000Z',
      );
      g.gateway.onActivitySync = (_, _) {
        return PulseActivitySyncResponse(
          dates: [_ld(2026, 12, 8), _ld(2026, 12, 15)],
        );
      };
      final beforeHabits = await g.db.select(g.db.habits).get();
      final beforeCheckIns = await g.db.select(g.db.checkIns).get();
      await g.engine.syncNow();
      final rowsG = await _activityRows(g.db);
      expect(
        rowsG.map((r) => r.activityDate).toList(),
        ['2026-12-01', '2026-12-08', '2026-12-15'],
      );
      expect(
        rowsG.where((r) => r.activityDate == '2026-12-01').single.syncedAt,
        isNull,
      );
      expect(
        rowsG.where((r) => r.activityDate == '2026-12-08').single.syncedAt,
        isNot('2026-01-01T00:00:00.000Z'),
      );
      expect(
        rowsG.where((r) => r.activityDate == '2026-12-15').single.syncedAt,
        isNotNull,
      );
      expect(await g.db.select(g.db.habits).get(), beforeHabits);
      expect(await g.db.select(g.db.checkIns).get(), beforeCheckIns);
    });

    test('chunks unsynced dates to at most 1,000 per call', () async {
      final f = _EngineFixture(today: _ld(2026, 12, 30));
      addTearDown(f.close);
      await f.start();
      final start = _ld(2020, 1, 1);
      final all = [for (var i = 0; i < 1005; i++) start.addDays(i)];
      await _seedActivityDates(f.db, all);

      final result = await f.engine.syncNow();
      final calls = _activityCalls(f.gateway);
      expect(calls, hasLength(2));
      final batches = [
        for (final call in calls) (call.args['p_dates'] as List).cast<String>(),
      ];
      expect(batches.map((b) => b.length).toList(), [1000, 5]);
      expect(batches.expand((b) => b).toSet(), hasLength(1005));
      expect(result.activitySynced, 1005);
      final rows = await _activityRows(f.db);
      expect(rows, hasLength(1005));
      expect(rows.every((r) => r.syncedAt != null), isTrue);
    });

    test('sync failure is non-fatal, preserves synced_at, and retries later',
        () async {
      final f = _EngineFixture(today: _ld(2026, 12, 30));
      addTearDown(f.close);
      await f.start();
      await _seedActivityDates(f.db, [_ld(2026, 12, 2)]);
      f.gateway.nextActivitySyncError = const SocketException('offline');

      final failed = await f.engine.syncNow();
      expect(failed.errorCode, SyncErrorCode.networkUnavailable);
      var rows = await _activityRows(f.db);
      expect(rows.single.activityDate, '2026-12-02');
      expect(rows.single.syncedAt, isNull);

      final retried = await f.engine.syncNow();
      expect(retried.errorCode, isNull);
      rows = await _activityRows(f.db);
      expect(rows.single.syncedAt, isNotNull);
      expect(_activityCalls(f.gateway), hasLength(2));
    });

    test(
        'activity sync runs before pulse push and still runs while pushes are held',
        () async {
      final f = _EngineFixture(today: _ld(2026, 12, 30));
      addTearDown(f.close);
      await f.start();
      // Create a pending writing so the outbox has a pulse_push candidate.
      await f.writingRepo.createWriting(
        authorId: 'local',
        bodyText: 'Pending pulse writing',
        syncState: PulseSyncState.pending,
      );

      f.holdPushes = true;
      final held = await f.engine.syncNow();
      expect(held.pushHeld, isTrue);
      expect(held.pushed, 0);
      final heldMethods = f.gateway.calls.map((c) => c.method).toList();
      expect(heldMethods, contains('pulseActivitySync'));
      expect(heldMethods, isNot(contains('pulsePush')));
      expect((await _activityRows(f.db)).single.syncedAt, isNotNull);

      f.holdPushes = false;
      final pushed = await f.engine.syncNow();
      expect(pushed.pushHeld, isFalse);
      expect(pushed.pushed, 1);
      final methods = f.gateway.calls.map((c) => c.method).toList();
      final lastActivityIndex = methods.lastIndexOf('pulseActivitySync');
      final pushIndex = methods.indexOf('pulsePush');
      expect(lastActivityIndex, isNonNegative);
      expect(pushIndex, isNonNegative);
      expect(lastActivityIndex, lessThan(pushIndex));
    });
  });

  group('Account lifecycle triggers reflection activity sync', () {
    test('enableAnonymousCloudSync triggers a cycle and restores dates',
        () async {
      final h = _CloudHarness(today: _ld(2026, 12, 30));
      addTearDown(h.close);
      h.pulseGateway.activityServerDates.add(_ld(2026, 12, 23));

      await h.container
          .read(cloudAccountControllerProvider.notifier)
          .enableAnonymousCloudSync();

      await _waitUntil(() async {
        final rows = await _activityRows(h.db);
        return rows.length == 1 && rows.single.syncedAt != null;
      });
      expect(_activityCalls(h.pulseGateway), isNotEmpty);
      final rows = await _activityRows(h.db);
      expect(rows.map((r) => r.activityDate).toList(), ['2026-12-23']);
      expect(rows.single.syncedAt, isNotNull);
    });

    test('claimAccount triggers a cycle and restores dates', () async {
      final h = _CloudHarness(today: _ld(2026, 12, 30));
      addTearDown(h.close);
      h.pulseGateway.activityServerDates.add(_ld(2026, 12, 16));

      await h.container
          .read(cloudAccountControllerProvider.notifier)
          .claimAccount(email: 'qa@example.com', otpCode: '123456');

      await _waitUntil(() async {
        final rows = await _activityRows(h.db);
        return rows.length == 1 && rows.single.syncedAt != null;
      });
      expect(_activityCalls(h.pulseGateway), isNotEmpty);
      final rows = await _activityRows(h.db);
      expect(rows.map((r) => r.activityDate).toList(), ['2026-12-16']);
      expect(rows.single.syncedAt, isNotNull);
    });

    test('signInToExistingAccount triggers a cycle and restores dates', () async {
      final h = _CloudHarness(today: _ld(2026, 12, 30));
      addTearDown(h.close);
      h.pulseGateway.activityServerDates.add(_ld(2026, 12, 9));

      await h.container
          .read(cloudAccountControllerProvider.notifier)
          .signInToExistingAccount(email: 'qa@example.com', otpCode: '123456');

      await _waitUntil(() async {
        final rows = await _activityRows(h.db);
        return rows.length == 1 && rows.single.syncedAt != null;
      });
      expect(_activityCalls(h.pulseGateway), isNotEmpty);
      final rows = await _activityRows(h.db);
      expect(rows.map((r) => r.activityDate).toList(), ['2026-12-09']);
      expect(rows.single.syncedAt, isNotNull);
    });

    test('writing mutation schedules a coalesced activity sync via provider hook',
        () async {
      final h = _CloudHarness(today: _ld(2026, 12, 30));
      addTearDown(h.close);
      await _seedAccountRow(h.db);

      final repo = h.container.read(pulseWritingRepositoryProvider);
      await repo.createWriting(
        authorId: 'local',
        bodyText: 'Mutation triggers sync',
        syncState: PulseSyncState.pending,
      );
      expect(_activityCalls(h.pulseGateway), isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 750));
      expect(_activityCalls(h.pulseGateway), isNotEmpty);
      final rows = await _activityRows(h.db);
      expect(rows.map((r) => r.activityDate).toList(), ['2026-12-30']);
      expect(rows.single.syncedAt, isNotNull);
    });

    test('writing mutation performs zero gateway calls when cloud is unavailable',
        () async {
      final h = _CloudHarness(
        today: _ld(2026, 12, 30),
        mode: CloudMode.unavailable,
      );
      addTearDown(h.close);
      final repo = h.container.read(pulseWritingRepositoryProvider);
      await repo.createWriting(
        authorId: 'local',
        bodyText: 'Offline mutation',
        syncState: PulseSyncState.localOnly,
      );
      await Future<void>.delayed(const Duration(milliseconds: 650));
      expect(h.pulseGateway.calls, isEmpty);
    });

    for (final scenario in <(String, String)>[
      ('cloud_copy', 'anonymous_cloud'),
      ('account', 'claimed'),
    ]) {
      test(
          '${scenario.$1} deletion removes server data via Edge Function while '
          'keeping local reflection dates and synced_at', () async {
        final h = _CloudHarness(today: _ld(2026, 12, 30));
        addTearDown(h.close);
        await _seedAccountRow(
          h.db,
          state: scenario.$2,
          userId: 'user-1',
        );
        await _seedActivityDates(
          h.db,
          [_ld(2026, 12, 29)],
          syncedAt: '2026-12-29T12:00:00.000Z',
        );
        final controller = h.container.read(
          cloudAccountControllerProvider.notifier,
        );
        if (scenario.$1 == 'cloud_copy') {
          await controller.deleteCloudCopy(confirm: true);
        } else {
          await controller.deleteAccountAndCloudData(confirm: true);
        }

        final deleteCalls = h.transport.calls
            .where((c) => c.method == 'deleteCloudAccount')
            .toList();
        expect(deleteCalls, hasLength(1));
        expect(deleteCalls.single.args['scope'], scenario.$1);
        expect(deleteCalls.single.args['confirm'], isTrue);

        final rows = await _activityRows(h.db);
        expect(rows, hasLength(1));
        expect(rows.single.activityDate, '2026-12-29');
        expect(rows.single.syncedAt, '2026-12-29T12:00:00.000Z');
        final account = await (h.db.select(
          h.db.cloudAccount,
        )..where((a) => a.id.equals('local'))).getSingle();
        expect(account.accountState, 'local_only');
      });
    }

    test('cloud deletion requires explicit confirmation', () async {
      final h = _CloudHarness(today: _ld(2026, 12, 30));
      addTearDown(h.close);
      await _seedAccountRow(h.db, state: 'anonymous_cloud', userId: 'user-1');
      final controller = h.container.read(
        cloudAccountControllerProvider.notifier,
      );
      await expectLater(
        controller.deleteCloudCopy(confirm: false),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.confirmationRequired,
          ),
        ),
      );
      expect(h.transport.calls, isEmpty);
    });
  });

  group('StreakBuddyApp lifecycle wiring', () {
    testWidgets(
        'app startup and resumed lifecycle trigger reflection activity sync',
        (tester) async {
      final h = _CloudHarness(today: _ld(2026, 12, 30));
      addTearDown(h.close);
      await _seedAccountRow(h.db);
      final identityService = h.container.read(identityServiceProvider);
      await identityService.ensureIdentity();
      await identityService.acknowledgeDeviceLossDisclosure();
      h.auth.setSession(
        const CloudAuthSession(
          userId: 'user-1',
          accessToken: 'qa-token',
          isAnonymous: true,
        ),
      );
      h.pulseGateway.activityServerDates.add(_ld(2026, 12, 23));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const StreakBuddyApp(),
        ),
      );
      await tester.pumpAndSettle();

      final startupCalls = _activityCalls(h.pulseGateway).length;
      expect(startupCalls, greaterThanOrEqualTo(1));
      var rows = await _activityRows(h.db);
      expect(rows.map((r) => r.activityDate), contains('2026-12-23'));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(_activityCalls(h.pulseGateway).length, greaterThan(startupCalls));
      rows = await _activityRows(h.db);
      expect(rows.map((r) => r.activityDate), contains('2026-12-23'));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
