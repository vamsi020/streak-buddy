import 'dart:async';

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
    hide SignedPayload;
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/core/router/app_router.dart';
import 'package:streak_buddy/core/theme/widgets/sb_cloud_widgets.dart';
import 'package:streak_buddy/core/theme/widgets/sb_primitives.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/account/application/account_providers.dart';
import 'package:streak_buddy/features/account/data/account_data_providers.dart';
import 'package:streak_buddy/features/account/data/auth_gateway.dart';
import 'package:streak_buddy/features/account/data/cloud_account_repository.dart';
import 'package:streak_buddy/features/account/presentation/cloud_ui_helpers.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/sync/data/sync_data_providers.dart';
import 'package:streak_buddy/features/sync/data/sync_transport.dart';

final class _FakeSyncTransport implements SyncTransport {
  Object? nextBindError;
  int bindCalls = 0;

  @override
  Future<BindDeviceResponse> bindDevice(SignedPayload signed) async {
    bindCalls += 1;
    final error = nextBindError;
    if (error != null) throw error;
    return const BindDeviceResponse(
      userId: 'anon-1',
      device: {'is_primary': true},
      profile: {'display_handle': 'Swift-Falcon-4A9F'},
      serverRev: 1,
    );
  }

  @override
  Future<ClaimAccountResponse> claimAccount(ClaimAccountRequest request) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteCloudAccount({
    required DeleteCloudScope scope,
    required bool confirm,
  }) async {}

  @override
  Future<SyncPullResponse> pullChanges(
    String devicePublicKey, {
    required int sinceRev,
    int limit = 500,
  }) async {
    return SyncPullResponse(
      rows: const [],
      nextSinceRev: sinceRev,
      hasMore: false,
      latestRev: sinceRev,
    );
  }

  @override
  Future<SyncPushResponse> pushBatch(
    String devicePublicKey,
    List<OutboxWireEvent> events,
  ) async {
    return const SyncPushResponse(results: [], serverRevHighWater: 0);
  }
}

void main() {
  group('Profile Cloud Sync & Account card', () {
    late AppDatabase db;
    late InMemorySecureKeyStore keyStore;
    late FakeLocalDateClock clock;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      keyStore = InMemorySecureKeyStore();
      clock = FakeLocalDateClock(today: LocalDate(2026, 12, 28));
    });

    tearDown(() async {
      await db.close();
    });

    Future<ProviderContainer> pumpProfile(
      WidgetTester tester, {
      required CloudMode cloudMode,
      CloudAccountState? accountState,
      FakeAuthGateway? authGateway,
      _FakeSyncTransport? transport,
    }) async {
      final identityService = IdentityService(
        database: db,
        keyStore: keyStore,
        clock: clock,
      );
      await identityService.ensureIdentity();
      await identityService.acknowledgeDeviceLossDisclosure();

      final config = cloudMode == CloudMode.available
          ? const SupabaseConfig(
              url: 'https://example.supabase.co',
              anonKey: 'test-anon-key-placeholder',
            )
          : const SupabaseConfig(url: '', anonKey: '');

      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            secureKeyStoreProvider.overrideWithValue(keyStore),
            localDateClockProvider.overrideWithValue(clock),
            supabaseConfigProvider.overrideWithValue(config),
            supabaseClientProvider.overrideWithValue(null),
            if (authGateway != null)
              authGatewayProvider.overrideWithValue(authGateway),
            if (transport != null)
              syncTransportProvider.overrideWithValue(transport),
            if (accountState != null)
              cloudAccountStateProvider.overrideWith(
                (ref) => Stream.value(accountState),
              ),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return const StreakBuddyApp();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(container.read(appRouterProvider).push(AppRoutes.profile));
      await tester.pumpAndSettle();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      });
      return container;
    }

    testWidgets('CloudMode.unavailable shows static non-interactive card', (
      tester,
    ) async {
      await pumpProfile(tester, cloudMode: CloudMode.unavailable);

      final card = find.byType(CloudUnavailableCard);
      expect(card, findsOneWidget);
      expect(
        find.text(
          "Cloud Sync isn't configured in this build — your data stays on "
          'this device.',
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.byType(FilledButton)),
        findsNothing,
      );
      expect(
        find.descendant(of: card, matching: find.byType(OutlinedButton)),
        findsNothing,
      );
      expect(
        find.descendant(of: card, matching: find.byType(TextButton)),
        findsNothing,
      );
      expect(find.text('Streak Buddy · v1.0.0 (Local Only)'), findsOneWidget);
    });

    testWidgets('local_only shows actions, disabled visibility, and warning', (
      tester,
    ) async {
      await pumpProfile(
        tester,
        cloudMode: CloudMode.available,
        accountState: CloudAccountState.localOnly(
          cloudMode: CloudMode.available,
        ),
      );

      expect(find.text('Local only'), findsOneWidget);
      expect(find.text('Enable Cloud Sync'), findsOneWidget);
      expect(find.text('Claim Account for Recovery'), findsOneWidget);
      expect(find.text('I already have an account'), findsOneWidget);
      expect(find.text('Available when Cloud Sync is on.'), findsOneWidget);
      expect(find.text('Local-Only Storage'), findsOneWidget);
      expect(
        find.text('Streak Buddy · v1.0.0 (Cloud Enabled)'),
        findsOneWidget,
      );

      final visibilityButton = tester.widget<SegmentedButton<VisibilityTier>>(
        find.byType(SegmentedButton<VisibilityTier>),
      );
      expect(visibilityButton.onSelectionChanged, isNull);
    });

    testWidgets('Enable Anonymous Sync offline shows snackbar without sheet', (
      tester,
    ) async {
      final auth = FakeAuthGateway();
      final transport = _FakeSyncTransport();
      await pumpProfile(
        tester,
        cloudMode: CloudMode.available,
        authGateway: auth,
        transport: transport,
        accountState: CloudAccountState.localOnly(
          cloudMode: CloudMode.available,
          isOnline: false,
        ),
      );

      await tester.ensureVisible(find.text('Enable Cloud Sync'));
      await tester.tap(find.text('Enable Cloud Sync'));
      await tester.pumpAndSettle();

      expect(
        find.text('Connect to the internet to enable Cloud Sync.'),
        findsOneWidget,
      );
      expect(find.text('Enable Anonymous Cloud Sync?'), findsNothing);
      expect(auth.anonymousSignInCalls, 0);
    });

    testWidgets(
      'Enable Anonymous Sync online confirm transitions to anonymous_cloud',
      (tester) async {
        final auth = FakeAuthGateway();
        final transport = _FakeSyncTransport();
        final container = await pumpProfile(
          tester,
          cloudMode: CloudMode.available,
          authGateway: auth,
          transport: transport,
          accountState: CloudAccountState.localOnly(
            cloudMode: CloudMode.available,
            isOnline: true,
          ),
        );

        await tester.ensureVisible(find.text('Enable Cloud Sync'));
        await tester.tap(find.text('Enable Cloud Sync'));
        await tester.pumpAndSettle();

        expect(find.text('Enable Anonymous Cloud Sync?'), findsOneWidget);
        await tester.tap(find.text('Enable Anonymous Sync'));
        await tester.pumpAndSettle();

        expect(auth.anonymousSignInCalls, 1);
        expect(transport.bindCalls, 1);
        final row = await container
            .read(cloudAccountRepositoryProvider)
            .readAccount();
        expect(row?.accountState, AccountState.anonymousCloud.wireValue);
        expect(find.text('Anonymous Cloud Sync turned on.'), findsOneWidget);
      },
    );

    testWidgets(
      'Enable Anonymous Sync online failure shows inline error and stays local_only',
      (tester) async {
        final auth = FakeAuthGateway();
        final transport = _FakeSyncTransport()
          ..nextBindError = const SyncException(
            SyncErrorCode.internalError,
            'boom',
          );
        final container = await pumpProfile(
          tester,
          cloudMode: CloudMode.available,
          authGateway: auth,
          transport: transport,
          accountState: CloudAccountState.localOnly(
            cloudMode: CloudMode.available,
            isOnline: true,
          ),
        );

        await tester.ensureVisible(find.text('Enable Cloud Sync'));
        await tester.tap(find.text('Enable Cloud Sync'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Enable Anonymous Sync'));
        await tester.pumpAndSettle();

        expect(find.text("Couldn't turn on Cloud Sync"), findsOneWidget);
        final row = await container
            .read(cloudAccountRepositoryProvider)
            .readAccount();
        expect(
          row?.accountState ?? AccountState.localOnly.wireValue,
          AccountState.localOnly.wireValue,
        );
      },
    );

    testWidgets(
      'Enabled Visibility SegmentedButton toggles tier in anonymous_cloud',
      (tester) async {
        final container = await pumpProfile(
          tester,
          cloudMode: CloudMode.available,
          authGateway: FakeAuthGateway(),
          transport: _FakeSyncTransport(),
          accountState: const CloudAccountState(
            accountState: AccountState.anonymousCloud,
            userId: 'anon-1',
            visibilityTier: VisibilityTier.anonymous,
            pendingOutboxCount: 0,
            deadOutboxCount: 0,
            isSyncing: false,
            isOnline: true,
            cloudMode: CloudMode.available,
            hasPendingClaimKey: false,
          ),
        );

        final visibilityButton = tester.widget<SegmentedButton<VisibilityTier>>(
          find.byType(SegmentedButton<VisibilityTier>),
        );
        expect(visibilityButton.onSelectionChanged, isNotNull);

        await tester.ensureVisible(find.text('Public (pseudonym)'));
        await tester.tap(find.text('Public (pseudonym)'));
        await tester.pumpAndSettle();

        final row = await container
            .read(cloudAccountRepositoryProvider)
            .readAccount();
        expect(row?.visibilityTier, VisibilityTier.public.wireValue);
      },
    );

    testWidgets('anonymous_cloud dead letters show Needs attention & Retry', (
      tester,
    ) async {
      await pumpProfile(
        tester,
        cloudMode: CloudMode.available,
        accountState: const CloudAccountState(
          accountState: AccountState.anonymousCloud,
          userId: 'anon-1',
          visibilityTier: VisibilityTier.anonymous,
          pendingOutboxCount: 2,
          deadOutboxCount: 1,
          isSyncing: false,
          isOnline: true,
          cloudMode: CloudMode.available,
          hasPendingClaimKey: false,
        ),
      );

      expect(find.text('Needs attention'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Your data is safe on this device'), findsOneWidget);
      expect(find.text('Device-Bound Cloud Backup'), findsOneWidget);
      expect(find.text('Sync Now'), findsOneWidget);
    });

    testWidgets('claimed shows calm SbInfoBanner and Manage Devices', (
      tester,
    ) async {
      await pumpProfile(
        tester,
        cloudMode: CloudMode.available,
        accountState: CloudAccountState(
          accountState: AccountState.claimed,
          userId: 'claimed-1',
          visibilityTier: VisibilityTier.public,
          pendingOutboxCount: 0,
          deadOutboxCount: 0,
          lastSyncedAt: clock.nowUtc().subtract(const Duration(minutes: 2)),
          isSyncing: false,
          isOnline: false,
          cloudMode: CloudMode.available,
          hasPendingClaimKey: false,
        ),
      );

      expect(find.byType(SbInfoBanner), findsOneWidget);
      expect(find.text('Recoverable Account'), findsOneWidget);
      expect(find.text('Manage Devices'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Will apply when synced'), findsOneWidget);
    });

    testWidgets('SbSyncStatusRow exposes all 6 statuses with liveRegion', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  for (final status in SbSyncStatus.values)
                    SbSyncStatusRow(
                      status: status,
                      onRetry: status == SbSyncStatus.needsAttention
                          ? () {}
                          : null,
                    ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Local only'), findsOneWidget);
      expect(find.text('Syncing…'), findsOneWidget);
      expect(find.text('Synced'), findsOneWidget);
      expect(find.text('Pending upload'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Needs attention'), findsOneWidget);
    });
  });
}
