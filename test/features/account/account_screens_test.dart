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
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/account/application/account_providers.dart';
import 'package:streak_buddy/features/account/data/account_data_providers.dart';
import 'package:streak_buddy/features/account/data/auth_gateway.dart';
import 'package:streak_buddy/features/account/data/cloud_account_repository.dart';
import 'package:streak_buddy/features/account/presentation/account_devices_screen.dart';
import 'package:streak_buddy/features/account/presentation/widgets/sb_device_row.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/sync/data/sync_data_providers.dart';
import 'package:streak_buddy/features/sync/data/sync_transport.dart';

final class _FakeSyncTransport implements SyncTransport {
  Object? nextClaimError;
  Object? nextBindError;
  ClaimAccountResponse? nextClaimResponse;
  BindDeviceResponse? nextBindResponse;
  int deleteCalls = 0;

  @override
  Future<BindDeviceResponse> bindDevice(SignedPayload signed) async {
    final error = nextBindError;
    if (error != null) throw error;
    return nextBindResponse ??
        const BindDeviceResponse(
          userId: 'claimed-1',
          device: {'is_primary': false},
          profile: {'display_handle': 'Steady-Oak-99AA'},
          serverRev: 5,
        );
  }

  @override
  Future<ClaimAccountResponse> claimAccount(ClaimAccountRequest request) async {
    final error = nextClaimError;
    if (error != null) throw error;
    return nextClaimResponse ??
        const ClaimAccountResponse(
          status: 'claimed',
          targetUserId: 'claimed-1',
          primaryHandle: 'Swift-Falcon-4A9F',
          mergedCounts: {
            'habits': 2,
            'check_ins': 7,
            'badge_unlocks': 1,
            'habit_pause_periods': 0,
            'shield_usages': 1,
          },
          serverRev: 10,
        );
  }

  @override
  Future<void> deleteCloudAccount({
    required DeleteCloudScope scope,
    required bool confirm,
  }) async {
    deleteCalls += 1;
  }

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
  group('Account routes & screens', () {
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

    Future<ProviderContainer> pumpApp(
      WidgetTester tester, {
      bool acknowledge = true,
      CloudMode cloudMode = CloudMode.available,
      CloudAccountState? accountState,
      FakeAuthGateway? authGateway,
      _FakeSyncTransport? transport,
    }) async {
      if (acknowledge) {
        final identityService = IdentityService(
          database: db,
          keyStore: keyStore,
          clock: clock,
        );
        await identityService.ensureIdentity();
        await identityService.acknowledgeDeviceLossDisclosure();
      }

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
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      });
      return container;
    }

    Future<void> advanceToOtp(
      WidgetTester tester, {
      required String route,
      required String email,
    }) async {
      await tester.ensureVisible(find.text('Continue with Email'));
      await tester.tap(find.text('Continue with Email'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), email);
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      expect(find.text('Enter 6-digit code'), findsOneWidget);
    }

    testWidgets(
      'disclosure guard redirects all 4 /account* routes to /onboarding',
      (tester) async {
        final container = await pumpApp(tester, acknowledge: false);
        final router = container.read(appRouterProvider);

        for (final route in [
          AppRoutes.account,
          AppRoutes.accountClaim,
          AppRoutes.accountSignIn,
          AppRoutes.accountDevices,
        ]) {
          router.go(route);
          await tester.pumpAndSettle();
          expect(
            router.routerDelegate.currentConfiguration.uri.path,
            AppRoutes.onboarding,
            reason: '$route must not bypass disclosure gate',
          );
        }
      },
    );

    testWidgets(
      'AccountHubScreen sign out, delete cloud copy, and delete account keep local rows',
      (tester) async {
        final transport = _FakeSyncTransport();
        final auth = FakeAuthGateway();
        final container = await pumpApp(
          tester,
          authGateway: auth,
          transport: transport,
          accountState: const CloudAccountState(
            accountState: AccountState.claimed,
            userId: 'claimed-1',
            visibilityTier: VisibilityTier.anonymous,
            pendingOutboxCount: 1,
            deadOutboxCount: 0,
            isSyncing: false,
            isOnline: true,
            cloudMode: CloudMode.available,
            hasPendingClaimKey: false,
          ),
        );

        await container.read(habitRepositoryProvider).createHabit(
          const CreateHabitInput(
            title: 'Keep Me Safe',
            iconKey: 'flame',
            colorKey: 'ember',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        final beforeHabits = await db.select(db.habits).get();
        final beforeOutbox = await db.select(db.syncOutbox).get();
        expect(beforeHabits, hasLength(1));
        expect(beforeOutbox, isNotEmpty);

        unawaited(container.read(appRouterProvider).push(AppRoutes.account));
        await tester.pumpAndSettle();

        // Sign Out
        await tester.scrollUntilVisible(
          find.text('Sign Out on This Device'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Sign Out on This Device'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        expect(await db.select(db.habits).get(), hasLength(beforeHabits.length));
        expect(
          await db.select(db.syncOutbox).get(),
          hasLength(beforeOutbox.length),
        );

        // Delete Cloud Copy
        await tester.ensureVisible(find.text('Delete Cloud Copy'));
        await tester.tap(find.text('Delete Cloud Copy'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete Cloud Copy'));
        await tester.pumpAndSettle();
        expect(transport.deleteCalls, 1);
        expect(await db.select(db.habits).get(), hasLength(beforeHabits.length));

        // Dismiss the floating snackbar so it doesn't obscure the next button.
        ScaffoldMessenger.of(
          tester.element(find.text('Delete Account & Cloud Data')),
        ).hideCurrentSnackBar();
        await tester.pumpAndSettle();

        // Delete Account & Cloud Data
        await tester.ensureVisible(find.text('Delete Account & Cloud Data'));
        await tester.tap(find.text('Delete Account & Cloud Data'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete Account'));
        await tester.pumpAndSettle();
        expect(transport.deleteCalls, 2);
        expect(await db.select(db.habits).get(), hasLength(beforeHabits.length));
        expect(
          await db.select(db.syncOutbox).get(),
          hasLength(beforeOutbox.length),
        );
      },
    );

    testWidgets('AccountClaimScreen validates email and shows privacy rules', (
      tester,
    ) async {
      final container = await pumpApp(
        tester,
        authGateway: FakeAuthGateway(),
        transport: _FakeSyncTransport(),
        accountState: CloudAccountState.localOnly(
          cloudMode: CloudMode.available,
          isOnline: true,
        ),
      );
      unawaited(container.read(appRouterProvider).push(AppRoutes.accountClaim));
      await tester.pumpAndSettle();

      expect(find.text('Make your streaks recoverable'), findsOneWidget);
      expect(find.text('Pseudonym handle rule'), findsOneWidget);
      expect(find.text("What is & isn't stored"), findsOneWidget);

      await tester.ensureVisible(find.text('Continue with Email'));
      await tester.tap(find.text('Continue with Email'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'not-an-email');
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address.'), findsOneWidget);
    });

    testWidgets(
      'AccountClaimScreen OTP submit succeeds and displays merged counts',
      (tester) async {
        final container = await pumpApp(
          tester,
          authGateway: FakeAuthGateway(),
          transport: _FakeSyncTransport(),
          accountState: CloudAccountState.localOnly(
            cloudMode: CloudMode.available,
            isOnline: true,
          ),
        );
        unawaited(
          container.read(appRouterProvider).push(AppRoutes.accountClaim),
        );
        await tester.pumpAndSettle();
        await advanceToOtp(
          tester,
          route: AppRoutes.accountClaim,
          email: 'user@example.com',
        );

        await tester.enterText(find.byType(TextField), '123456');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Verify & Claim'));
        await tester.pumpAndSettle();

        expect(find.text('Account claimed'), findsOneWidget);
        expect(find.text('Swift-Falcon-4A9F'), findsOneWidget);
        expect(find.text('7'), findsOneWidget);
        expect(find.text('user@example.com'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AccountClaimScreen invalid OTP cancels timers cleanly without crash',
      (tester) async {
        final auth = FakeAuthGateway()
          ..nextVerifyOtpError = const AuthException(
            SyncErrorCode.invalidToken,
            'bad otp',
          );
        final container = await pumpApp(
          tester,
          authGateway: auth,
          transport: _FakeSyncTransport(),
          accountState: CloudAccountState.localOnly(
            cloudMode: CloudMode.available,
            isOnline: true,
          ),
        );
        unawaited(
          container.read(appRouterProvider).push(AppRoutes.accountClaim),
        );
        await tester.pumpAndSettle();
        await advanceToOtp(
          tester,
          route: AppRoutes.accountClaim,
          email: 'user@example.com',
        );

        await tester.enterText(find.byType(TextField), '654321');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Verify & Claim'));
        await tester.pumpAndSettle();
        // Pump past the 250ms/700ms timers to prove they were cancelled before
        // stepLabel.dispose().
        await tester.pump(const Duration(seconds: 1));

        expect(
          find.text(
            "That code didn't work or expired. Check the 6 digits or request "
            'a new code.',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AccountClaimScreen handles device_key_already_bound and account_merged',
      (tester) async {
        final transport = _FakeSyncTransport()
          ..nextClaimError = const SyncException(
            SyncErrorCode.deviceKeyAlreadyBound,
            'already bound',
          );
        final container = await pumpApp(
          tester,
          authGateway: FakeAuthGateway(),
          transport: transport,
          accountState: CloudAccountState.localOnly(
            cloudMode: CloudMode.available,
            isOnline: true,
          ),
        );
        unawaited(
          container.read(appRouterProvider).push(AppRoutes.accountClaim),
        );
        await tester.pumpAndSettle();
        await advanceToOtp(
          tester,
          route: AppRoutes.accountClaim,
          email: 'user@example.com',
        );

        await tester.enterText(find.byType(TextField), '123456');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Verify & Claim'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));

        expect(find.text('Sign In Instead'), findsOneWidget);
        expect(find.text('Keep Using Locally'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Now test account_merged recovery path.
        transport.nextClaimError = const SyncException(
          SyncErrorCode.accountMerged,
          'already merged',
        );
        await tester.tap(find.text('Verify & Claim'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));

        expect(find.text('Sign In to Finish'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AccountSignInScreen OTP submit succeeds and handles device_key_already_bound',
      (tester) async {
        final transport = _FakeSyncTransport();
        final container = await pumpApp(
          tester,
          authGateway: FakeAuthGateway(),
          transport: transport,
          accountState: CloudAccountState.localOnly(
            cloudMode: CloudMode.available,
            isOnline: true,
          ),
        );
        unawaited(
          container.read(appRouterProvider).push(AppRoutes.accountSignIn),
        );
        await tester.pumpAndSettle();
        await advanceToOtp(
          tester,
          route: AppRoutes.accountSignIn,
          email: 'user@example.com',
        );

        // First trigger device_key_already_bound and pump past timer durations.
        transport.nextBindError = const SyncException(
          SyncErrorCode.deviceKeyAlreadyBound,
          'bound elsewhere',
        );
        await tester.enterText(find.byType(TextField), '123456');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Verify & Sign In'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));

        expect(find.text('Try Another Email'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Then succeed cleanly.
        transport.nextBindError = null;
        await tester.tap(find.text('Verify & Sign In'));
        await tester.pumpAndSettle();

        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Steady-Oak-99AA'), findsOneWidget);
        expect(find.text('Secondary device'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('AccountSignInScreen explains union merge and handle rule', (
      tester,
    ) async {
      final container = await pumpApp(
        tester,
        accountState: CloudAccountState.localOnly(
          cloudMode: CloudMode.available,
          isOnline: false,
        ),
      );
      unawaited(
        container.read(appRouterProvider).push(AppRoutes.accountSignIn),
      );
      await tester.pumpAndSettle();

      expect(find.text('Restore your account on this device'), findsOneWidget);
      expect(find.text('Local history kept & merged'), findsOneWidget);
      expect(find.text('Handle preservation rule'), findsOneWidget);
      expect(find.text('Connect to the internet to sign in.'), findsOneWidget);
    });

    testWidgets('SbOtpCodeField sanitizes pasted spaces and dashes', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SbOtpCodeField(controller: controller)),
        ),
      );

      await tester.enterText(find.byType(TextField), '123-456 789');
      await tester.pumpAndSettle();
      expect(controller.text, '123456');
    });

    testWidgets(
      'AccountDevicesScreen shows current device and truthful disabled Remove',
      (tester) async {
        final identityService = IdentityService(
          database: db,
          keyStore: keyStore,
          clock: clock,
        );
        await identityService.ensureIdentity();
        await identityService.acknowledgeDeviceLossDisclosure();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              secureKeyStoreProvider.overrideWithValue(keyStore),
              localDateClockProvider.overrideWithValue(clock),
              supabaseConfigProvider.overrideWithValue(
                const SupabaseConfig(
                  url: 'https://example.supabase.co',
                  anonKey: 'test-anon-key-placeholder',
                ),
              ),
              supabaseClientProvider.overrideWithValue(null),
              cloudAccountStateProvider.overrideWith(
                (ref) => Stream.value(
                  const CloudAccountState(
                    accountState: AccountState.claimed,
                    userId: 'claimed-1',
                    visibilityTier: VisibilityTier.anonymous,
                    pendingOutboxCount: 0,
                    deadOutboxCount: 0,
                    isSyncing: false,
                    isOnline: true,
                    cloudMode: CloudMode.available,
                    hasPendingClaimKey: false,
                  ),
                ),
              ),
            ],
            child: const MaterialApp(
              home: AccountDevicesScreen(
                devicesOverride: [
                  BoundDeviceEntry(
                    displayHandle: 'Swift-Falcon-4A9F',
                    publicKeyFingerprint: 'AAAA-BBBB-CCCC-DDDD',
                    isPrimary: true,
                    isCurrentDevice: true,
                  ),
                  BoundDeviceEntry(
                    displayHandle: 'Calm-River-1B2C',
                    publicKeyFingerprint: '1111-2222-3333-4444',
                    isPrimary: false,
                    isCurrentDevice: false,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Swift-Falcon-4A9F'), findsOneWidget);
        expect(find.text('This device'), findsOneWidget);
        expect(find.text('Calm-River-1B2C'), findsOneWidget);
        final removeButton = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Remove'),
        );
        expect(removeButton.onPressed, isNull);
        expect(
          find.text("Device removal isn't available yet in this build."),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'AccountDevicesScreen marks a secondary device truthfully with the account primary handle',
      (tester) async {
        final identityService = IdentityService(
          database: db,
          keyStore: keyStore,
          clock: clock,
        );
        final identity = await identityService.ensureIdentity();
        await identityService.acknowledgeDeviceLossDisclosure();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              secureKeyStoreProvider.overrideWithValue(keyStore),
              localDateClockProvider.overrideWithValue(clock),
              supabaseConfigProvider.overrideWithValue(
                const SupabaseConfig(
                  url: 'https://example.supabase.co',
                  anonKey: 'test-anon-key-placeholder',
                ),
              ),
              supabaseClientProvider.overrideWithValue(null),
              cloudAccountStateProvider.overrideWith(
                (ref) => Stream.value(
                  const CloudAccountState(
                    accountState: AccountState.claimed,
                    userId: 'claimed-1',
                    primaryHandle: 'Swift-Falcon-4A9F',
                    visibilityTier: VisibilityTier.anonymous,
                    pendingOutboxCount: 0,
                    deadOutboxCount: 0,
                    isSyncing: false,
                    isOnline: true,
                    cloudMode: CloudMode.available,
                    hasPendingClaimKey: false,
                  ),
                ),
              ),
            ],
            child: const MaterialApp(home: AccountDevicesScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Account primary handle: Swift-Falcon-4A9F'),
          findsOneWidget,
        );
        expect(find.text(identity.displayHandle), findsOneWidget);
        expect(find.text('Secondary'), findsOneWidget);
        expect(find.text('This device'), findsOneWidget);
        expect(find.text('Primary'), findsNothing);
      },
    );
  });
}
