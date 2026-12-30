import 'dart:async';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/app.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart'
    show InMemorySecureKeyStore;
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/account/application/account_providers.dart';
import 'package:streak_buddy/features/account/data/account_data_providers.dart';
import 'package:streak_buddy/features/account/data/auth_gateway.dart';
import 'package:streak_buddy/features/account/data/secure_session_store.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/data/pulse_remote_gateway.dart';
import 'package:streak_buddy/features/sync/data/sync_data_providers.dart';
import 'package:streak_buddy/features/sync/data/sync_transport.dart';

const SupabaseConfig _availableConfig = SupabaseConfig(
  url: 'https://example.supabase.co',
  anonKey: 'public-anon-key-placeholder',
);
const SupabaseConfig _unavailableConfig = SupabaseConfig(url: '', anonKey: '');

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

final class _DelayedRestoreAuthGateway implements AuthGateway {
  final FakeAuthGateway _delegate;
  final Completer<void> restoreStarted = Completer<void>();
  final Completer<void> releaseRestore = Completer<void>();

  _DelayedRestoreAuthGateway(this._delegate);

  @override
  Future<CloudAuthSession?> restoreSession() async {
    if (!restoreStarted.isCompleted) {
      restoreStarted.complete();
    }
    await releaseRestore.future;
    return _delegate.restoreSession();
  }

  @override
  Future<CloudAuthSession> signInAnonymously() => _delegate.signInAnonymously();

  @override
  CloudAuthSession? currentSession() => _delegate.currentSession();

  @override
  Stream<CloudAuthSession?> get sessionChanges => _delegate.sessionChanges;

  @override
  Future<void> requestEmailOtp(String email) =>
      _delegate.requestEmailOtp(email);

  @override
  Future<CloudAuthSession> verifyEmailOtp({
    required String email,
    required String code,
  }) => _delegate.verifyEmailOtp(email: email, code: code);

  @override
  Future<String?> captureSessionSnapshot() =>
      _delegate.captureSessionSnapshot();

  @override
  Future<void> restoreSessionSnapshot(String? snapshot) =>
      _delegate.restoreSessionSnapshot(snapshot);

  @override
  Future<void> signOut() => _delegate.signOut();

  @override
  bool get isAnonymousSession => _delegate.isAnonymousSession;
}

void main() {
  late AppDatabase db;
  late InMemorySecureKeyStore identityKeyStore;
  late InMemoryPulseKeyStore pulseKeyStore;
  late InMemoryCloudSessionStore sessionStore;
  late FakeLocalDateClock clock;
  late FakeAuthGateway authGateway;
  late FakeSyncTransport syncTransport;
  late FakePulseRemoteGateway pulseGateway;
  late ProviderContainer container;

  overridesFor({
    SupabaseConfig? config,
    AuthGateway? authGatewayOverride,
    Future<void> Function()? pulseSyncHook,
  }) {
    return [
      appDatabaseProvider.overrideWithValue(db),
      secureKeyStoreProvider.overrideWithValue(identityKeyStore),
      pulseKeyStoreProvider.overrideWithValue(pulseKeyStore),
      cloudSessionStoreProvider.overrideWithValue(sessionStore),
      localDateClockProvider.overrideWithValue(clock),
      supabaseConfigProvider.overrideWithValue(config ?? _availableConfig),
      supabaseClientProvider.overrideWithValue(null),
      authGatewayProvider.overrideWithValue(authGatewayOverride ?? authGateway),
      syncTransportProvider.overrideWithValue(syncTransport),
      pulseRemoteGatewayProvider.overrideWithValue(pulseGateway),
      if (pulseSyncHook != null)
        pulseSyncRequestHookProvider.overrideWithValue(pulseSyncHook),
    ];
  }

  ProviderContainer createContainer({
    SupabaseConfig? config,
    AuthGateway? authGatewayOverride,
    Future<void> Function()? pulseSyncHook,
  }) {
    return ProviderContainer(
      overrides: overridesFor(
        config: config,
        authGatewayOverride: authGatewayOverride,
        pulseSyncHook: pulseSyncHook,
      ),
    );
  }

  Future<void> seedAccount({
    required String accountState,
    String? userId = 'user-cloud',
  }) {
    final nowIso = clock.nowUtc().toIso8601String();
    return db
        .into(db.cloudAccount)
        .insertOnConflictUpdate(
          CloudAccountCompanion.insert(
            id: const Value('local'),
            userId: Value(userId),
            accountState: Value(accountState),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
  }

  Future<List<ReflectionActivityDayRow>> activityRows() {
    return (db.select(
      db.reflectionActivityDays,
    )..orderBy([(t) => OrderingTerm.asc(t.activityDate)])).get();
  }

  Future<List<LocalDate>> activityDates() async {
    final rows = await activityRows();
    return [for (final row in rows) LocalDate.parse(row.activityDate)];
  }

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    identityKeyStore = InMemorySecureKeyStore();
    pulseKeyStore = InMemoryPulseKeyStore();
    sessionStore = InMemoryCloudSessionStore();
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
    );
    authGateway = FakeAuthGateway(sessionStore: sessionStore);
    syncTransport = FakeSyncTransport();
    pulseGateway = FakePulseRemoteGateway();
  });

  tearDown(() async {
    container.dispose();
    await authGateway.dispose();
    await db.close();
  });

  test('production sign-in path restores server activity dates and reflection '
      'streak via pulseActivitySync', () async {
    pulseGateway.activityServerDates.addAll([
      LocalDate(2026, 12, 23),
      LocalDate(2026, 12, 30),
    ]);
    authGateway.nextVerifiedSession = CloudAuthSession(
      userId: 'existing-account-1',
      accessToken: 'existing-jwt',
      isAnonymous: false,
      expiresAt: DateTime.utc(2027, 1, 1),
    );
    syncTransport.onBind = (_) => const BindDeviceResponse(
      userId: 'existing-account-1',
      device: <String, Object?>{'is_primary': false},
      profile: <String, Object?>{'visibility_tier': 'anonymous'},
      serverRev: 1,
    );
    container = createContainer();

    final response = await container
        .read(cloudAccountControllerProvider.notifier)
        .signInToExistingAccount(
          email: 'recover@example.com',
          otpCode: '123456',
        );

    expect(response.userId, 'existing-account-1');
    // Post-commit Pulse sync is fire-and-forget; wait for it to settle.
    await _waitUntil(() async {
      final rows = await activityRows();
      return rows.length == 2 && rows.every((row) => row.syncedAt != null);
    });
    final activityCalls = pulseGateway.calls
        .where((c) => c.method == 'pulseActivitySync')
        .toList();
    expect(activityCalls, hasLength(1));
    expect(activityCalls.single.args['p_dates'], isEmpty);

    final rows = await activityRows();
    expect(rows.map((r) => r.activityDate).toList(), [
      '2026-12-23',
      '2026-12-30',
    ]);
    final nowIso = clock.nowUtc().toUtc().toIso8601String();
    expect(rows.every((row) => row.syncedAt == nowIso), isTrue);

    final dates = await activityDates();
    final streak = ReflectionStreakEngine.evaluate(
      activityDates: dates,
      todayLocalDate: clock.todayLocalDate(),
    );
    expect(streak.currentStreakWeeks, 2);
    expect(streak.activeWeekKeys, [
      LocalDate(2026, 12, 21),
      LocalDate(2026, 12, 28),
    ]);
  });

  test(
    'production claim path pushes local unsynced date and merges the returned '
    'server union',
    () async {
      await db
          .into(db.reflectionActivityDays)
          .insert(
            ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-30'),
          );
      pulseGateway.activityServerDates.add(LocalDate(2026, 12, 23));
      container = createContainer();

      final response = await container
          .read(cloudAccountControllerProvider.notifier)
          .claimAccount(email: 'claim@example.com', otpCode: '654321');

      expect(response.status, 'claimed');
      await _waitUntil(() async {
        final rows = await activityRows();
        return rows.length == 2 && rows.every((row) => row.syncedAt != null);
      });
      final activityCall = pulseGateway.calls
          .where((c) => c.method == 'pulseActivitySync')
          .single;
      expect(activityCall.args['p_dates'], ['2026-12-30']);

      final rows = await activityRows();
      expect(rows.map((r) => r.activityDate).toList(), [
        '2026-12-23',
        '2026-12-30',
      ]);
      expect(rows.every((row) => row.syncedAt != null), isTrue);
      expect(
        ReflectionStreakEngine.evaluate(
          activityDates: await activityDates(),
          todayLocalDate: clock.todayLocalDate(),
        ).currentStreakWeeks,
        2,
      );
    },
  );

  test(
    'production anonymous cloud enable triggers pulseActivitySync',
    () async {
      await db
          .into(db.reflectionActivityDays)
          .insert(
            ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-30'),
          );
      container = createContainer();

      await container
          .read(cloudAccountControllerProvider.notifier)
          .enableAnonymousCloudSync();

      await _waitUntil(() async {
        final rows = await activityRows();
        return rows.length == 1 && rows.single.syncedAt != null;
      });
      final activityCalls = pulseGateway.calls
          .where((c) => c.method == 'pulseActivitySync')
          .toList();
      expect(activityCalls, hasLength(1));
      expect(activityCalls.single.args['p_dates'], ['2026-12-30']);
      final row = (await activityRows()).single;
      expect(row.syncedAt, isNotNull);
    },
  );

  test(
    'local_only account makes zero pulse gateway calls for lifecycle triggers '
    'and a writing save',
    () async {
      await seedAccount(accountState: AccountState.localOnly.wireValue);
      container = createContainer();
      final engine = container.read(pulseSyncEngineProvider);

      engine.onAppStarted();
      engine.onAppResumed();
      engine.scheduleMutationSync();
      await Future<void>.delayed(const Duration(milliseconds: 600));

      // Writing save through the provider also schedules sync, but local_only
      // stays zero-network and leaves the local date unsynced.
      await container
          .read(pulseWritingRepositoryProvider)
          .createWriting(
            authorId: 'local-user',
            bodyText: 'Local only reflection',
          );
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(pulseGateway.calls, isEmpty);
      final rows = await activityRows();
      expect(rows, hasLength(1));
      expect(rows.single.syncedAt, isNull);
    },
  );

  test(
    'pulse writing save schedules pulse sync when account is active',
    () async {
      await seedAccount(accountState: AccountState.claimed.wireValue);
      container = createContainer();

      final created = await container
          .read(pulseWritingRepositoryProvider)
          .createWriting(authorId: 'user-cloud', bodyText: 'Synced reflection');

      await _waitUntil(
        () async =>
            pulseGateway.calls.any((c) => c.method == 'pulseActivitySync'),
      );
      expect(created.metadata.id, isNotEmpty);
      final activityCall = pulseGateway.calls
          .where((c) => c.method == 'pulseActivitySync')
          .single;
      expect(activityCall.args['p_dates'], ['2026-12-30']);
      final syncedRow = (await activityRows()).single;
      expect(syncedRow.syncedAt, isNotNull);
    },
  );

  testWidgets(
    'app startup and resume trigger pulse sync through pulseSyncEngineProvider',
    (tester) async {
      await seedAccount(accountState: AccountState.claimed.wireValue);
      authGateway.setSession(
        CloudAuthSession(
          userId: 'user-cloud',
          accessToken: 'fake-jwt',
          isAnonymous: false,
          expiresAt: DateTime.utc(2027, 1, 1),
        ),
      );
      pulseGateway.activityServerDates.add(LocalDate(2026, 12, 23));
      container = createContainer();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const StreakBuddyApp(),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        await _waitUntil(
          () async =>
              pulseGateway.calls.any((c) => c.method == 'pulseActivitySync'),
        );
      });
      await tester.pump();

      expect(
        pulseGateway.calls.where((c) => c.method == 'pulseActivitySync'),
        hasLength(1),
      );
      final restored = await tester.runAsync(activityRows);
      expect(restored?.single.activityDate, '2026-12-23');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.runAsync(() async {
        await _waitUntil(
          () async =>
              pulseGateway.calls
                  .where((c) => c.method == 'pulseActivitySync')
                  .length >=
              2,
        );
      });

      expect(
        pulseGateway.calls.where((c) => c.method == 'pulseActivitySync'),
        hasLength(2),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets(
    'resume before startup restore completes does not trigger sync until ready',
    (tester) async {
      await seedAccount(accountState: AccountState.claimed.wireValue);
      authGateway.setSession(
        CloudAuthSession(
          userId: 'user-cloud',
          accessToken: 'fake-jwt',
          isAnonymous: false,
          expiresAt: DateTime.utc(2027, 1, 1),
        ),
      );
      pulseGateway.activityServerDates.add(LocalDate(2026, 12, 23));
      final delayedAuthGateway = _DelayedRestoreAuthGateway(authGateway);
      container = createContainer(authGatewayOverride: delayedAuthGateway);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const StreakBuddyApp(),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        await delayedAuthGateway.restoreStarted.future;
      });

      // Resume fires while startup restore is still pending: both sync
      // engines must stay idle until bootstrap becomes ready.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      expect(pulseGateway.calls, isEmpty);
      expect(syncTransport.calls, isEmpty);

      delayedAuthGateway.releaseRestore.complete();
      await tester.pump();
      await tester.runAsync(() async {
        await _waitUntil(
          () async =>
              pulseGateway.calls.any((c) => c.method == 'pulseActivitySync'),
        );
      });
      await tester.pump();

      // Startup trigger runs once after restore; the early resume did not
      // queue a duplicate cycle.
      expect(
        pulseGateway.calls.where((c) => c.method == 'pulseActivitySync'),
        hasLength(1),
      );
      expect(syncTransport.calls.any((c) => c.method == 'pullChanges'), isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  test('throwing pulse sync request hook is swallowed for enable, claim, and '
      'sign-in', () async {
    var hookCalls = 0;
    container = createContainer(
      pulseSyncHook: () async {
        hookCalls++;
        throw StateError('pulse sync hook failure');
      },
    );
    final controller = container.read(cloudAccountControllerProvider.notifier);

    await controller.enableAnonymousCloudSync();
    var account = await (db.select(
      db.cloudAccount,
    )..where((t) => t.id.equals('local'))).getSingle();
    expect(account.accountState, 'anonymous_cloud');

    authGateway.nextVerifiedSession = CloudAuthSession(
      userId: 'claimed-1',
      accessToken: 'claimed-jwt',
      isAnonymous: false,
      expiresAt: DateTime.utc(2027, 1, 1),
    );
    await controller.claimAccount(
      email: 'claim@example.com',
      otpCode: '123456',
    );
    account = await (db.select(
      db.cloudAccount,
    )..where((t) => t.id.equals('local'))).getSingle();
    expect(account.accountState, 'claimed');

    authGateway.nextVerifiedSession = CloudAuthSession(
      userId: 'existing-1',
      accessToken: 'existing-jwt',
      isAnonymous: false,
      expiresAt: DateTime.utc(2027, 1, 1),
    );
    syncTransport.onBind = (_) => const BindDeviceResponse(
      userId: 'existing-1',
      device: <String, Object?>{'is_primary': false},
      profile: <String, Object?>{'visibility_tier': 'anonymous'},
      serverRev: 1,
    );
    await controller.signInToExistingAccount(
      email: 'existing@example.com',
      otpCode: '123456',
    );
    account = await (db.select(
      db.cloudAccount,
    )..where((t) => t.id.equals('local'))).getSingle();
    expect(account.accountState, 'claimed');
    expect(account.userId, 'existing-1');
    // Fire-and-forget hook invocations settle asynchronously; errors are
    // swallowed and never escape to the zone.
    await _waitUntil(() async => hookCalls >= 3);
    expect(hookCalls, 3);
  });

  test('pulse writing save works offline with zero network calls', () async {
    container = createContainer(config: _unavailableConfig);

    final created = await container
        .read(pulseWritingRepositoryProvider)
        .createWriting(
          authorId: 'offline-user',
          bodyText: 'Offline reflection',
        );
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(created.metadata.id, isNotEmpty);
    expect(pulseGateway.calls, isEmpty);
    final offlineRows = await activityRows();
    expect(offlineRows, hasLength(1));
    expect(offlineRows.single.syncedAt, isNull);
    expect(await db.select(db.pulseWritings).get(), hasLength(1));
  });
}
