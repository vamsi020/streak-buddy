import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart' as crypto;
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/account/application/account_providers.dart';
import 'package:streak_buddy/features/account/application/cloud_account_controller.dart';
import 'package:streak_buddy/features/account/data/account_data_providers.dart';
import 'package:streak_buddy/features/account/data/auth_gateway.dart';
import 'package:streak_buddy/features/account/data/cloud_account_repository.dart';
import 'package:streak_buddy/features/account/data/secure_session_store.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/sync/data/sync_data_providers.dart';
import 'package:streak_buddy/features/sync/data/sync_transport.dart';

void main() {
  const availableConfig = SupabaseConfig(
    url: 'https://example.supabase.co',
    anonKey: 'public-anon-key-placeholder',
  );
  const unavailableConfig = SupabaseConfig(url: '', anonKey: '');

  late AppDatabase db;
  late crypto.InMemorySecureKeyStore keyStore;
  late InMemoryCloudSessionStore sessionStore;
  late FakeLocalDateClock clock;
  late FakeAuthGateway authGateway;
  late FakeSyncTransport syncTransport;
  late ProviderContainer container;

  ProviderContainer createContainer({
    SupabaseConfig config = availableConfig,
  }) {
    return ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        secureKeyStoreProvider.overrideWithValue(keyStore),
        cloudSessionStoreProvider.overrideWithValue(sessionStore),
        localDateClockProvider.overrideWithValue(clock),
        supabaseConfigProvider.overrideWithValue(config),
        // Keep existing account tests isolated from Pulse networking: the
        // default pulse sync hook no-ops when no Supabase client/gateway exists.
        supabaseClientProvider.overrideWithValue(null),
        authGatewayProvider.overrideWithValue(authGateway),
        syncTransportProvider.overrideWithValue(syncTransport),
      ],
    );
  }

  Future<void> seedLocalHabitAndOutbox({
    String habitId = 'habit-1',
    String eventId = 'evt-habit-1',
  }) async {
    final nowIso = clock.nowUtc().toIso8601String();
    final payload = <String, Object?>{
      'id': habitId,
      'title': 'Morning Run',
      'description': null,
      'icon_key': 'run',
      'color_key': 'cyan',
      'frequency_type': 'daily',
      'target_days_per_week': 7,
      'rest_days_per_week': 0,
      'initial_shields': 2,
      'shields_remaining': 2,
      'created_at': nowIso,
      'updated_at': nowIso,
      'archived_at': null,
      'deleted_at': null,
    };
    await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            id: habitId,
            title: 'Morning Run',
            iconKey: 'run',
            colorKey: 'cyan',
            frequencyType: 'daily',
            targetDaysPerWeek: 7,
            restDaysPerWeek: 0,
            initialShields: const Value(2),
            shieldsRemaining: const Value(2),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: eventId,
            entityType: 'habit',
            entityId: habitId,
            operation: 'upsert',
            payloadJson: jsonEncode(payload),
            createdAt: nowIso,
          ),
        );
  }

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    keyStore = crypto.InMemorySecureKeyStore();
    sessionStore = InMemoryCloudSessionStore();
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 28),
      nowUtc: DateTime.utc(2026, 12, 28, 12, 0, 0),
    );
    authGateway = FakeAuthGateway(sessionStore: sessionStore);
    syncTransport = FakeSyncTransport();
    container = createContainer();
  });

  tearDown(() async {
    container.dispose();
    await authGateway.dispose();
    await db.close();
  });

  CloudAccountController controller() =>
      container.read(cloudAccountControllerProvider.notifier);

  CloudAccountRepository repository() =>
      container.read(cloudAccountRepositoryProvider);

  test('CloudMode.unavailable rejects cloud mutations with CloudUnavailableException', () async {
    final offlineContainer = createContainer(config: unavailableConfig);
    addTearDown(offlineContainer.dispose);
    final ctrl = offlineContainer.read(cloudAccountControllerProvider.notifier);

    await expectLater(
      ctrl.enableAnonymousCloudSync(),
      throwsA(isA<CloudUnavailableException>()),
    );
    await expectLater(
      ctrl.requestEmailOtp('person@example.com'),
      throwsA(isA<CloudUnavailableException>()),
    );
    await expectLater(
      ctrl.claimAccount(email: 'person@example.com', otpCode: '123456'),
      throwsA(isA<CloudUnavailableException>()),
    );
    await expectLater(
      ctrl.signInToExistingAccount(
        email: 'person@example.com',
        otpCode: '123456',
      ),
      throwsA(isA<CloudUnavailableException>()),
    );
    expect(await ctrl.restoreSessionOnStartup(), isNull);
    expect(authGateway.anonymousSignInCalls, 0);
    expect(syncTransport.calls, isEmpty);
  });

  test('enableAnonymousCloudSync binds device key, commits anonymous_cloud, and drains outbox on sync', () async {
    await seedLocalHabitAndOutbox();

    await controller().enableAnonymousCloudSync();

    final account = await repository().readAccount();
    expect(account, isNotNull);
    expect(account!.accountState, 'anonymous_cloud');
    expect(account.userId, 'anon-user-1');
    expect(account.lastSyncError, isNull);
    expect(authGateway.anonymousSignInCalls, 1);
    expect(syncTransport.calls.map((c) => c.method), ['bindDevice']);

    // Verify signed payload is genuine Ed25519 over canonical JSON.
    final bindArgs = syncTransport.calls.single.args['signed'] as Map<String, Object?>;
    final identityService = container.read(identityServiceProvider);
    final verified = await identityService.verifyCanonicalPayload(
      crypto.SignedPayload(
        publicKeyB64: bindArgs['public_key_b64'] as String,
        signatureB64: bindArgs['signature_b64'] as String,
        payloadUtf8: bindArgs['payload_utf8'] as String,
      ),
    );
    expect(verified, isTrue);

    final run = await controller().syncNow();
    expect(run.succeeded, isTrue);
    expect(run.pushed, 1);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });

  test('enableAnonymousCloudSync rolls back cleanly on bind failure and leaves local data untouched', () async {
    await seedLocalHabitAndOutbox();
    syncTransport.nextBindError = const SyncException(
      SyncErrorCode.deviceKeyAlreadyBound,
      'Already bound.',
    );

    await expectLater(
      controller().enableAnonymousCloudSync(),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          SyncErrorCode.deviceKeyAlreadyBound,
        ),
      ),
    );

    final account = await repository().readAccount();
    expect(account, isNull);
    expect(authGateway.signOutCalls, 1);
    expect(authGateway.currentSession(), isNull);
    expect(await db.select(db.habits).get(), hasLength(1));
    expect(await db.select(db.syncOutbox).get(), hasLength(1));
  });

  test('claimAccount from anonymous_cloud sends source proof, clears idempotency key, and syncs', () async {
    await seedLocalHabitAndOutbox();
    await controller().enableAnonymousCloudSync();

    final anonSession = authGateway.currentSession()!;
    authGateway.nextVerifiedSession = CloudAuthSession(
      userId: 'claimed-target-1',
      accessToken: 'target-jwt-secret-value',
      isAnonymous: false,
      expiresAt: DateTime.utc(2027, 1, 1),
    );

    final identity = await container.read(identityServiceProvider).ensureIdentity();
    syncTransport.onClaim = (request) => ClaimAccountResponse(
      status: 'claimed',
      targetUserId: 'claimed-target-1',
      primaryHandle: identity.displayHandle,
      mergedCounts: const <String, int>{
        'habits': 1,
        'habit_pause_periods': 0,
        'check_ins': 0,
        'shield_usages': 0,
        'badge_unlocks': 0,
      },
      serverRev: 4,
    );

    final response = await controller().claimAccount(
      email: 'alice@example.com',
      otpCode: '654321',
    );

    expect(response.status, 'claimed');
    expect(response.primaryHandle, identity.displayHandle);

    final claimCall = syncTransport.calls.firstWhere((c) => c.method == 'claimAccount');
    expect(claimCall.args['source_user_id'], anonSession.userId);
    expect(claimCall.args['source_token'], anonSession.accessToken);
    expect(claimCall.args['idempotency_key'], isA<String>());

    final account = await repository().readAccount();
    expect(account!.accountState, 'claimed');
    expect(account.userId, 'claimed-target-1');
    expect(account.claimIdempotencyKey, isNull);
    expect(account.lastSyncError, isNull);
    expect(
      container.read(cloudAccountControllerProvider).primaryHandle,
      identity.displayHandle,
    );

    // Ensure no email or token leaked into SQLite tables.
    final serializedAccount = account.toString();
    expect(serializedAccount, isNot(contains('alice@example.com')));
    expect(serializedAccount, isNot(contains('target-jwt-secret-value')));
    expect(serializedAccount, isNot(contains(anonSession.accessToken)));
  });

  test('claimAccount directly from local_only uses null source and drains outbox', () async {
    await seedLocalHabitAndOutbox();

    final response = await controller().claimAccount(
      email: 'bob@example.com',
      otpCode: '112233',
    );

    expect(response.status, 'claimed');
    final claimCall = syncTransport.calls.firstWhere((c) => c.method == 'claimAccount');
    expect(claimCall.args['source_user_id'], isNull);
    expect(claimCall.args['source_token'], isNull);

    final account = await repository().readAccount();
    expect(account!.accountState, 'claimed');
    expect(account.claimIdempotencyKey, isNull);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });

  test('claimAccount failure retains idempotency key for idempotent retry and preserves local state', () async {
    await seedLocalHabitAndOutbox();
    syncTransport.nextClaimError = const SyncException(
      SyncErrorCode.networkUnavailable,
      'Offline.',
    );

    await expectLater(
      controller().claimAccount(email: 'retry@example.com', otpCode: '999999'),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          SyncErrorCode.networkUnavailable,
        ),
      ),
    );

    final afterFail = await repository().readAccount();
    expect(afterFail!.accountState, 'local_only');
    expect(afterFail.claimIdempotencyKey, isNotNull);
    final firstKey = afterFail.claimIdempotencyKey!;

    // Retry succeeds and reuses the exact same idempotency key.
    await controller().claimAccount(
      email: 'retry@example.com',
      otpCode: '999999',
    );

    final claimCalls = syncTransport.calls
        .where((c) => c.method == 'claimAccount')
        .toList();
    expect(claimCalls, hasLength(2));
    expect(claimCalls[0].args['idempotency_key'], firstKey);
    expect(claimCalls[1].args['idempotency_key'], firstKey);

    final afterSuccess = await repository().readAccount();
    expect(afterSuccess!.accountState, 'claimed');
    expect(afterSuccess.claimIdempotencyKey, isNull);
  });

  test('claimAccount handles account_merged as recoverable state and keeps idempotency key', () async {
    await seedLocalHabitAndOutbox();
    await controller().enableAnonymousCloudSync();

    syncTransport.nextClaimError = const SyncException(
      SyncErrorCode.accountMerged,
      'Account merged.',
    );

    await expectLater(
      controller().claimAccount(email: 'merged@example.com', otpCode: '000000'),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          SyncErrorCode.accountMerged,
        ),
      ),
    );

    final account = await repository().readAccount();
    expect(account!.accountState, 'anonymous_cloud');
    expect(account.lastSyncError, SyncErrorCode.accountMerged);
    expect(account.claimIdempotencyKey, isNotNull);
    expect(await db.select(db.habits).get(), hasLength(1));
  });

  test('signInToExistingAccount binds secondary device, preserves account primary handle, drains outbox and pulls history', () async {
    await seedLocalHabitAndOutbox();

    authGateway.nextVerifiedSession = CloudAuthSession(
      userId: 'existing-account-1',
      accessToken: 'existing-jwt',
      isAnonymous: false,
      expiresAt: DateTime.utc(2027, 1, 1),
    );
    syncTransport.onBind = (_) => const BindDeviceResponse(
      userId: 'existing-account-1',
      device: <String, Object?>{'is_primary': false},
      profile: <String, Object?>{
        'visibility_tier': 'public',
        'display_handle': 'Existing-Primary-ABCD',
      },
      serverRev: 12,
    );
    final remoteIso = clock.nowUtc().toIso8601String();
    syncTransport.onPull = (_, _, _) => SyncPullResponse(
      rows: <SyncPullRow>[
        SyncPullRow(
          entityType: 'habit',
          serverRev: 10,
          payload: <String, Object?>{
            'id': 'remote-habit-2',
            'title': 'Evening Read',
            'description': null,
            'icon_key': 'book',
            'color_key': 'indigo',
            'frequency_type': 'daily',
            'target_days_per_week': 7,
            'rest_days_per_week': 0,
            'initial_shields': 2,
            'shields_remaining': 2,
            'created_at': remoteIso,
            'updated_at': remoteIso,
            'archived_at': null,
            'deleted_at': null,
          },
        ),
      ],
      nextSinceRev: 10,
      hasMore: false,
      profile: const <String, Object?>{'visibility_tier': 'public'},
      latestRev: 12,
    );

    final bind = await controller().signInToExistingAccount(
      email: 'recover@example.com',
      otpCode: '123456',
    );

    expect(bind.profile['display_handle'], 'Existing-Primary-ABCD');
    expect(
      container.read(cloudAccountControllerProvider).primaryHandle,
      'Existing-Primary-ABCD',
    );

    final account = await repository().readAccount();
    expect(account!.accountState, 'claimed');
    expect(account.userId, 'existing-account-1');
    expect(account.visibilityTier, 'public');

    final habits = await db.select(db.habits).get();
    expect(habits.map((h) => h.id).toSet(), {'habit-1', 'remote-habit-2'});
    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });

  test('setVisibilityTier works offline, online, and in local_only without losing local preference', () async {
    // 1. local_only: stored locally, no outbox event.
    await controller().setVisibilityTier(VisibilityTier.public);
    expect((await repository().readAccount())!.visibilityTier, 'public');
    expect(await db.select(db.syncOutbox).get(), isEmpty);

    // 2. Active cloud account offline: optimistic update + profile outbox event.
    await controller().enableAnonymousCloudSync();
    syncTransport.nextPushError = const SyncException(
      SyncErrorCode.networkUnavailable,
      'Offline.',
    );
    await controller().setVisibilityTier(VisibilityTier.anonymous);
    expect((await repository().readAccount())!.visibilityTier, 'anonymous');
    final outbox = await db.select(db.syncOutbox).get();
    expect(outbox.any((row) => row.entityType == 'profile'), isTrue);
  });

  test('disableCloudSync and signOut retain all local SQLite data and outbox', () async {
    await seedLocalHabitAndOutbox();
    await controller().enableAnonymousCloudSync();

    // disableCloudSync(deleteRemote: false) keeps remote & local intact.
    await controller().disableCloudSync(deleteRemote: false);
    expect((await repository().readAccount())!.accountState, 'local_only');
    expect((await repository().readAccount())!.userId, isNull);
    expect(syncTransport.calls.any((c) => c.method == 'deleteCloudAccount'), isFalse);
    expect(await db.select(db.habits).get(), hasLength(1));
    expect(await db.select(db.syncOutbox).get(), hasLength(1));

    // Re-claim and then signOut keeps local data & outbox.
    await controller().claimAccount(email: 'keep@example.com', otpCode: '111111');
    await seedLocalHabitAndOutbox(habitId: 'habit-2', eventId: 'evt-habit-2');
    await controller().signOut();
    expect((await repository().readAccount())!.accountState, 'local_only');
    expect((await repository().readAccount())!.userId, isNull);
    expect(await db.select(db.habits).get(), hasLength(2));
    expect(await db.select(db.syncOutbox).get(), hasLength(1));
  });

  test('deleteCloudCopy and deleteAccountAndCloudData enforce confirmation, use exact scope, handle 401, and never delete local data', () async {
    await seedLocalHabitAndOutbox();
    await controller().enableAnonymousCloudSync();

    await expectLater(
      controller().deleteCloudCopy(confirm: false),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          SyncErrorCode.confirmationRequired,
        ),
      ),
    );
    await expectLater(
      controller().deleteAccountAndCloudData(confirm: false),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          SyncErrorCode.confirmationRequired,
        ),
      ),
    );

    // disableCloudSync(deleteRemote: true) in anonymous_cloud uses cloud_copy scope.
    await controller().disableCloudSync(deleteRemote: true);
    final firstDelete = syncTransport.calls.lastWhere(
      (c) => c.method == 'deleteCloudAccount',
    );
    expect(firstDelete.args['scope'], 'cloud_copy');
    expect(firstDelete.args['confirm'], isTrue);
    expect((await repository().readAccount())!.accountState, 'local_only');
    expect(await db.select(db.habits).get(), hasLength(1));
    expect(await db.select(db.syncOutbox).get(), hasLength(1));

    // Claimed account disableCloudSync(deleteRemote: true) uses account scope.
    await controller().claimAccount(email: 'del@example.com', otpCode: '222222');
    await controller().disableCloudSync(deleteRemote: true);
    final secondDelete = syncTransport.calls.lastWhere(
      (c) => c.method == 'deleteCloudAccount',
    );
    expect(secondDelete.args['scope'], 'account');
    expect(secondDelete.args['confirm'], isTrue);
    expect((await repository().readAccount())!.accountState, 'local_only');
    expect(await db.select(db.habits).get(), hasLength(1));

    // 401 invalid_token treated as already deleted on retry.
    await controller().enableAnonymousCloudSync();
    syncTransport.nextDeleteError = const SyncException(
      SyncErrorCode.invalidToken,
      'User already deleted.',
    );
    await controller().deleteCloudCopy(confirm: true);
    expect((await repository().readAccount())!.accountState, 'local_only');
    expect(await db.select(db.habits).get(), hasLength(1));
  });

  test('cloud deletion keeps local reflection_activity_days untouched for both scopes', () async {
    await controller().enableAnonymousCloudSync();
    final syncedAt = clock.nowUtc().toIso8601String();
    await db
        .into(db.reflectionActivityDays)
        .insert(
          ReflectionActivityDaysCompanion.insert(
            activityDate: '2026-12-28',
            syncedAt: Value(syncedAt),
          ),
        );
    await db
        .into(db.reflectionActivityDays)
        .insert(
          ReflectionActivityDaysCompanion.insert(activityDate: '2026-12-29'),
        );

    Future<List<String>> rows() async {
      final result = await (db.select(
        db.reflectionActivityDays,
      )..orderBy([(t) => OrderingTerm.asc(t.activityDate)])).get();
      return [for (final row in result) '${row.activityDate}:${row.syncedAt}'];
    }

    final expected = ['2026-12-28:$syncedAt', '2026-12-29:null'];

    await controller().deleteCloudCopy(confirm: true);
    expect(await rows(), expected);

    await controller().enableAnonymousCloudSync();
    await controller().deleteAccountAndCloudData(confirm: true);
    expect(await rows(), expected);
  });

  test('restoreSessionOnStartup is silent offline and surfaces session_expired online', () async {
    await controller().enableAnonymousCloudSync();

    // Offline network error: silent, no last_sync_error written.
    authGateway.nextRestoreError = const AuthException(
      SyncErrorCode.networkUnavailable,
      'No network.',
    );
    expect(await controller().restoreSessionOnStartup(), isNull);
    expect((await repository().readAccount())!.lastSyncError, isNull);

    // Expired token online: records session_expired without deleting local data.
    authGateway.nextRestoreError = const AuthException(
      SyncErrorCode.sessionExpired,
      'Session expired.',
    );
    expect(await controller().restoreSessionOnStartup(), isNull);
    expect(
      (await repository().readAccount())!.lastSyncError,
      SyncErrorCode.sessionExpired,
    );
    expect(
      container.read(cloudAccountControllerProvider).lastErrorCode,
      SyncErrorCode.sessionExpired,
    );
  });

  test('device_key_not_bound during sync surfaces sanitized error without deleting local data', () async {
    await seedLocalHabitAndOutbox();
    await controller().enableAnonymousCloudSync();
    syncTransport.nextPushError = const SyncException(
      SyncErrorCode.deviceKeyNotBound,
      'Device revoked.',
    );

    final result = await controller().syncNow();
    expect(result.succeeded, isFalse);
    expect(result.errorCode, SyncErrorCode.deviceKeyNotBound);
    expect(
      (await repository().readAccount())!.lastSyncError,
      SyncErrorCode.deviceKeyNotBound,
    );
    expect(await db.select(db.habits).get(), hasLength(1));
    expect(await db.select(db.syncOutbox).get(), hasLength(1));
  });

  test('claimAccount failure from anonymous_cloud restores anon session and retry preserves source proof and idempotency key', () async {
    await seedLocalHabitAndOutbox();
    await controller().enableAnonymousCloudSync();

    final anonSession = authGateway.currentSession()!;
    final anonStoredBefore = sessionStore.storedSession;
    expect(anonStoredBefore, isNotNull);
    expect(anonSession.isAnonymous, isTrue);

    syncTransport.nextClaimError = const SyncException(
      SyncErrorCode.networkUnavailable,
      'Offline.',
    );

    await expectLater(
      controller().claimAccount(email: 'alice@example.com', otpCode: '654321'),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          SyncErrorCode.networkUnavailable,
        ),
      ),
    );

    // Both in-memory session AND secure-store snapshot are restored to anon.
    expect(authGateway.currentSession()?.userId, anonSession.userId);
    expect(authGateway.currentSession()?.isAnonymous, isTrue);
    expect(sessionStore.storedSession, anonStoredBefore);

    final afterFail = await repository().readAccount();
    expect(afterFail!.accountState, 'anonymous_cloud');
    expect(afterFail.userId, anonSession.userId);
    final retainedKey = afterFail.claimIdempotencyKey!;
    expect(retainedKey, isNotEmpty);

    // Retry succeeds and still sends non-null source_user_id/source_token and
    // reuses the exact same idempotency key.
    await controller().claimAccount(
      email: 'alice@example.com',
      otpCode: '654321',
    );
    final claimCalls = syncTransport.calls
        .where((c) => c.method == 'claimAccount')
        .toList();
    expect(claimCalls, hasLength(2));
    expect(claimCalls[1].args['source_user_id'], anonSession.userId);
    expect(claimCalls[1].args['source_token'], anonSession.accessToken);
    expect(claimCalls[1].args['idempotency_key'], retainedKey);
  });

  test('lastPulledRev and lastSyncedAt reset on signOut, delete, disable, and account switch', () async {
    await seedLocalHabitAndOutbox();
    await controller().enableAnonymousCloudSync();

    // Simulate a previous sync cursor and timestamp.
    await repository().commitAccountTransition(
      accountState: AccountState.anonymousCloud,
      userId: 'anon-user-1',
      nowUtc: clock.nowUtc(),
      lastPulledRev: 42,
      lastSyncedAt: clock.nowUtc(),
    );

    // 1. signOut resets both.
    await controller().signOut();
    var account = await repository().readAccount();
    expect(account!.lastPulledRev, 0);
    expect(account.lastSyncedAt, isNull);

    // 2. deleteCloudCopy resets both.
    await controller().enableAnonymousCloudSync();
    await repository().commitAccountTransition(
      accountState: AccountState.anonymousCloud,
      userId: authGateway.currentSession()!.userId,
      nowUtc: clock.nowUtc(),
      lastPulledRev: 99,
      lastSyncedAt: clock.nowUtc(),
    );
    await controller().deleteCloudCopy(confirm: true);
    account = await repository().readAccount();
    expect(account!.lastPulledRev, 0);
    expect(account.lastSyncedAt, isNull);

    // 3. disableCloudSync(deleteRemote: false) resets both.
    await controller().enableAnonymousCloudSync();
    await repository().commitAccountTransition(
      accountState: AccountState.anonymousCloud,
      userId: authGateway.currentSession()!.userId,
      nowUtc: clock.nowUtc(),
      lastPulledRev: 77,
      lastSyncedAt: clock.nowUtc(),
    );
    await controller().disableCloudSync(deleteRemote: false);
    account = await repository().readAccount();
    expect(account!.lastPulledRev, 0);
    expect(account.lastSyncedAt, isNull);

    // 4. Switching user in claimAccount resets cursor and lastSyncedAt before sync.
    await controller().enableAnonymousCloudSync();
    await repository().commitAccountTransition(
      accountState: AccountState.anonymousCloud,
      userId: authGateway.currentSession()!.userId,
      nowUtc: clock.nowUtc(),
      lastPulledRev: 123,
      lastSyncedAt: clock.nowUtc(),
    );
    int? pulledSinceRev;
    syncTransport.onPull = (_, sinceRev, _) {
      pulledSinceRev = sinceRev;
      return const SyncPullResponse(
        rows: <SyncPullRow>[],
        nextSinceRev: 0,
        hasMore: false,
        latestRev: 0,
      );
    };
    await controller().claimAccount(email: 'switch@example.com', otpCode: '123456');
    expect(pulledSinceRev, 0);
  });

  test('signInToExistingAccount rolls back unbound target session when bindDevice fails', () async {
    await seedLocalHabitAndOutbox();

    // Case A: From local_only -> signs out unbound session on bind failure.
    syncTransport.nextBindError = const SyncException(
      SyncErrorCode.deviceKeyAlreadyBound,
      'Already bound.',
    );
    await expectLater(
      controller().signInToExistingAccount(
        email: 'recover@example.com',
        otpCode: '123456',
      ),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          SyncErrorCode.deviceKeyAlreadyBound,
        ),
      ),
    );
    expect(authGateway.currentSession(), isNull);
    expect(sessionStore.storedSession, isNull);

    // Case B: From anonymous_cloud -> restores prior anon session on bind failure.
    await controller().enableAnonymousCloudSync();
    final anonSession = authGateway.currentSession()!;
    final anonStored = sessionStore.storedSession;
    syncTransport.nextBindError = const SyncException(
      SyncErrorCode.networkUnavailable,
      'Offline.',
    );
    await expectLater(
      controller().signInToExistingAccount(
        email: 'recover@example.com',
        otpCode: '123456',
      ),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          SyncErrorCode.networkUnavailable,
        ),
      ),
    );
    expect(authGateway.currentSession()?.userId, anonSession.userId);
    expect(sessionStore.storedSession, anonStored);
    expect((await repository().readAccount())!.accountState, 'anonymous_cloud');
  });

  test('enableAnonymousCloudSync records lastErrorCode when signInAnonymously fails', () async {
    authGateway.nextAnonymousSignInError = const AuthException(
      SyncErrorCode.networkUnavailable,
      'Offline.',
    );

    await expectLater(
      controller().enableAnonymousCloudSync(),
      throwsA(
        isA<AuthException>().having(
          (e) => e.code,
          'code',
          SyncErrorCode.networkUnavailable,
        ),
      ),
    );

    expect(
      container.read(cloudAccountControllerProvider).lastErrorCode,
      SyncErrorCode.networkUnavailable,
    );
    expect(await repository().readAccount(), isNull);
  });
}
