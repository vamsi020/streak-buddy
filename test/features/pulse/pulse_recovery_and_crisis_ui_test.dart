import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/app.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/core/router/app_router.dart';
import 'package:streak_buddy/core/theme/app_theme.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_encryption_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_envelope_gateway.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/data/pulse_recovery_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_writing_repository.dart';
import 'package:streak_buddy/features/pulse/presentation/pulse_my_writings_screen.dart';
import 'package:streak_buddy/features/pulse/presentation/pulse_recovery_screen.dart';
import 'package:streak_buddy/features/pulse/presentation/widgets/sb_crisis_support_sheet.dart';

const PulseKdfParams _fastTestKdf = PulseKdfParams(
  memoryKib: 8,
  iterations: 1,
  parallelism: 1,
  hashLength: 32,
);

final class _FakeEnvelopeGateway implements PulseEnvelopeGateway {
  PulseKeyEnvelope? envelope;
  int upsertCount = 0;

  @override
  Future<PulseKeyEnvelope?> fetchEnvelope() async => envelope;

  @override
  Future<void> upsertEnvelope(PulseKeyEnvelope envelope) async {
    upsertCount++;
    this.envelope = envelope;
  }
}

void main() {
  group('Social Pulse Recovery & Crisis Support UI (S12)', () {
    late final String bundledCatalogJson;
    late AppDatabase db;
    late InMemorySecureKeyStore identityKeyStore;
    late InMemoryPulseKeyStore pulseKeyStore;
    late FakeLocalDateClock clock;
    late PulseCatalogRepository catalogRepo;
    late PulseEncryptionService encryptionService;
    late _FakeEnvelopeGateway envelopeGateway;
    late PulseRecoveryService recoveryService;
    String? lastClipboardText;

    setUpAll(() {
      bundledCatalogJson = File('assets/pulse/catalog.json').readAsStringSync();
    });

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      identityKeyStore = InMemorySecureKeyStore();
      pulseKeyStore = InMemoryPulseKeyStore();
      clock = FakeLocalDateClock(
        today: LocalDate(2026, 12, 30),
        nowUtc: DateTime.utc(2026, 12, 30, 12, 0),
      );
      catalogRepo = PulseCatalogRepository(
        database: db,
        assetLoader: (_) async => bundledCatalogJson,
      );
      encryptionService = PulseEncryptionService();
      envelopeGateway = _FakeEnvelopeGateway();
      recoveryService = PulseRecoveryService(
        database: db,
        keyStore: pulseKeyStore,
        encryptionService: encryptionService,
        envelopeGateway: envelopeGateway,
        clock: clock,
        cloudMode: CloudMode.available,
        kdfParams: _fastTestKdf,
      );
      lastClipboardText = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<Object?, Object?>;
              lastClipboardText = args['text'] as String?;
            } else if (call.method == 'Clipboard.getData') {
              return <String, Object?>{'text': lastClipboardText};
            }
            return null;
          });
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      await recoveryService.dispose();
      await db.close();
    });

    Future<void> pumpWithProviders(
      WidgetTester tester,
      Widget home, {
      double textScale = 1.0,
      Size size = const Size(390, 844),
      ThemeMode themeMode = ThemeMode.light,
      PulseRecoveryService? recoveryServiceOverride,
      List<dynamic> extraOverrides = const [],
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            secureKeyStoreProvider.overrideWithValue(identityKeyStore),
            pulseKeyStoreProvider.overrideWithValue(pulseKeyStore),
            localDateClockProvider.overrideWithValue(clock),
            pulseCatalogRepositoryProvider.overrideWithValue(catalogRepo),
            pulseEncryptionServiceProvider.overrideWithValue(encryptionService),
            pulseEnvelopeGatewayProvider.overrideWithValue(envelopeGateway),
            pulseRecoveryServiceProvider.overrideWithValue(
              recoveryServiceOverride ?? recoveryService,
            ),
            ...extraOverrides,
          ],
          child: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
            child: MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: themeMode,
              home: home,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      });
    }

    testWidgets(
      'recovery setup gates submit on saved checkbox, copies code, and shows permanent-loss disclosure',
      (tester) async {
        await pumpWithProviders(tester, const PulseRecoveryScreen());

        // Permanent-loss disclosure is visible.
        expect(find.text('Only you can decrypt your writings'), findsOneWidget);
        expect(find.textContaining('cannot be recovered'), findsOneWidget);

        // Save button starts disabled until checkbox is checked.
        final saveButtonFinder = find.widgetWithText(
          FilledButton,
          'Save recovery setup',
        );
        expect(tester.widget<FilledButton>(saveButtonFinder).onPressed, isNull);

        // Copy button copies formatted 160-bit recovery code (32 symbols + 7 hyphens = 39 chars).
        final codeWidget = tester.widget<SelectableText>(
          find.byType(SelectableText),
        );
        final codeLines = codeWidget.data!.split('\n');
        expect(codeLines, hasLength(2));
        for (final line in codeLines) {
          expect(line.split('-'), hasLength(4));
        }

        await tester.tap(find.widgetWithText(OutlinedButton, 'Copy code'));
        await tester.pumpAndSettle();
        expect(lastClipboardText, isNotNull);
        expect(lastClipboardText!.split('-'), hasLength(8));
        expect(find.text('Recovery code copied'), findsWidgets);

        // Dismiss the SnackBar so it doesn't obscure the bottom submit button.
        ScaffoldMessenger.of(tester.element(find.byType(PulseRecoveryScreen)))
            .hideCurrentSnackBar();
        await tester.pumpAndSettle();

        // Check confirmation checkbox and submit.
        await tester.tap(
          find.text('I saved this recovery code somewhere safe'),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<FilledButton>(saveButtonFinder).onPressed,
          isNotNull,
        );

        await tester.ensureVisible(saveButtonFinder);
        await tester.pumpAndSettle();
        await tester.tap(saveButtonFinder);
        await tester.pumpAndSettle();

        expect(envelopeGateway.upsertCount, 1);
        expect(find.text('Recovery is active'), findsOneWidget);
        expect(find.text('Back to My writings'), findsOneWidget);
      },
    );

    testWidgets('passphrase setup validates minimum length and mismatch', (
      tester,
    ) async {
      await pumpWithProviders(tester, const PulseRecoveryScreen());

      await tester.tap(find.text('Passphrase'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'short');
      await tester.enterText(find.byType(TextField).at(1), 'short');
      await tester.tap(find.widgetWithText(FilledButton, 'Save passphrase'));
      await tester.pumpAndSettle();
      expect(find.text('Passphrase is too short'), findsOneWidget);
      expect(envelopeGateway.upsertCount, 0);

      await tester.enterText(find.byType(TextField).at(0), 'correct horse');
      await tester.enterText(find.byType(TextField).at(1), 'different horse');
      await tester.tap(find.widgetWithText(FilledButton, 'Save passphrase'));
      await tester.pumpAndSettle();
      expect(find.text('Passphrases do not match'), findsOneWidget);
      expect(envelopeGateway.upsertCount, 0);
    });

    testWidgets(
      'lockedNewDevice wrong secret shows calm inline error without wiping data; right secret unlocks',
      (tester) async {
        final accountDek = encryptionService.generateDek();
        final recoveryCode = encryptionService.generateRecoveryCode();
        envelopeGateway.envelope = await encryptionService.wrapDek(
          dekBytes: accountDek,
          secret: recoveryCode,
          kdfParams: _fastTestKdf,
          isRecoveryCode: true,
        );
        await recoveryService.checkAccountKeyState();
        expect(recoveryService.currentState, PulseVaultState.lockedNewDevice);

        await pumpWithProviders(tester, const PulseRecoveryScreen());

        expect(find.text('Unlock writings'), findsWidgets);

        // Wrong recovery code.
        final wrongCode = encryptionService.generateRecoveryCode();
        await tester.enterText(find.byType(TextField), wrongCode);
        await tester.tap(find.widgetWithText(FilledButton, 'Unlock writings'));
        await tester.pumpAndSettle();

        expect(find.text("That didn't match"), findsOneWidget);
        expect(find.textContaining('Nothing was erased'), findsOneWidget);
        expect(recoveryService.currentState, PulseVaultState.lockedNewDevice);

        // Correct recovery code transitions to unlocked.
        await tester.enterText(find.byType(TextField), recoveryCode);
        await tester.tap(find.widgetWithText(FilledButton, 'Unlock writings'));
        await tester.pumpAndSettle();

        expect(recoveryService.currentState, PulseVaultState.unlocked);
        expect(find.text('Your writings are unlocked'), findsOneWidget);
        expect(find.text('Back to My writings'), findsOneWidget);
      },
    );

    testWidgets(
      'keyConflictHold shows paused-sync explainer and unlocks/re-encrypts cleanly',
      (tester) async {
        // Seed local writing under old device DEK.
        final localRepo = PulseWritingRepository(
          database: db,
          keyStore: pulseKeyStore,
          encryptionService: encryptionService,
          clock: clock,
        );
        await localRepo.createWriting(
          authorId: 'anon-local',
          bodyText: 'My private reflection before sign-in',
          syncState: PulseSyncState.pending,
        );

        // Remote account has a different DEK wrapped with a recovery code.
        final accountDek = encryptionService.generateDek();
        final recoveryCode = encryptionService.generateRecoveryCode();
        envelopeGateway.envelope = await encryptionService.wrapDek(
          dekBytes: accountDek,
          secret: recoveryCode,
          kdfParams: _fastTestKdf,
          isRecoveryCode: true,
        );

        await recoveryService.checkAccountKeyState();
        expect(recoveryService.currentState, PulseVaultState.keyConflictHold);

        await pumpWithProviders(tester, const PulseRecoveryScreen());

        expect(find.text('Account key conflict'), findsOneWidget);
        expect(find.textContaining('paused from syncing'), findsOneWidget);

        await tester.enterText(find.byType(TextField), recoveryCode);
        await tester.tap(
          find.widgetWithText(FilledButton, 'Unlock & re-encrypt'),
        );
        await tester.pumpAndSettle();

        expect(recoveryService.currentState, PulseVaultState.unlocked);
        expect(find.text('Your writings are unlocked'), findsOneWidget);
      },
    );

    testWidgets(
      'reencrypting state shows Resume re-encryption CTA and resumes',
      (tester) async {
        // Create a writing under old DEK, then begin rotation without finishing.
        final localRepo = PulseWritingRepository(
          database: db,
          keyStore: pulseKeyStore,
          encryptionService: encryptionService,
          clock: clock,
        );
        await localRepo.createWriting(
          authorId: 'anon-local',
          bodyText: 'Mid-migration note',
          syncState: PulseSyncState.pending,
        );
        final newDek = encryptionService.generateDek();
        await pulseKeyStore.beginDekRotation(newDekBytes: newDek);
        await recoveryService.checkAccountKeyState();
        expect(recoveryService.currentState, PulseVaultState.reencrypting);

        await pumpWithProviders(tester, const PulseRecoveryScreen());

        expect(find.text('Re-encryption paused'), findsOneWidget);
        final resumeButton = find.widgetWithText(
          FilledButton,
          'Resume re-encryption',
        );
        expect(resumeButton, findsOneWidget);

        await tester.tap(resumeButton);
        await tester.pumpAndSettle();

        expect(recoveryService.currentState, PulseVaultState.unlocked);
        expect(find.text('Your writings are unlocked'), findsOneWidget);
      },
    );

    testWidgets(
      'SbCrisisSupportSheet renders helplines, copies contact/link, avoids red styling, and passes Light/Dark + 2.0x text scale',
      (tester) async {
        const helplines = <PulseHelplineResource>[
          PulseHelplineResource(
            country: 'US',
            name: '988 Suicide & Crisis Lifeline',
            contact: '988',
            url: 'https://988lifeline.org',
          ),
          PulseHelplineResource(
            country: 'IN',
            name: 'Tele-MANAS',
            contact: '14416',
            url: 'https://telemanas.mohfw.gov.in',
          ),
        ];

        for (final mode in [ThemeMode.light, ThemeMode.dark]) {
          final palette = mode == ThemeMode.dark
              ? StreakBuddyColors.dark
              : StreakBuddyColors.light;

          await pumpWithProviders(
            tester,
            Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showSbCrisisSupportSheet(
                      context: context,
                      helplines: helplines,
                    ),
                    child: const Text('Open support'),
                  ),
                ),
              ),
            ),
            themeMode: mode,
            textScale: 2.0,
          );

          await tester.tap(find.text('Open support'));
          await tester.pumpAndSettle();

          expect(
            find.text("You don't have to carry this alone"),
            findsOneWidget,
          );
          expect(
            find.textContaining('No one else has read what you wrote.'),
            findsOneWidget,
          );
          expect(find.text('988 Suicide & Crisis Lifeline'), findsOneWidget);
          expect(find.text('Tele-MANAS'), findsOneWidget);
          expect(find.text('US'), findsOneWidget);
          expect(find.text('IN'), findsOneWidget);

          // Tap target height >= 48dp.
          final callButtons = find.widgetWithText(FilledButton, 'Call');
          expect(callButtons, findsNWidgets(2));
          expect(
            tester.getSize(callButtons.first).height,
            greaterThanOrEqualTo(48),
          );
          final copyButtons = find.widgetWithText(OutlinedButton, 'Copy');
          expect(copyButtons, findsNWidgets(2));
          expect(
            tester.getSize(copyButtons.first).height,
            greaterThanOrEqualTo(48),
          );
          final visitButtons = find.widgetWithText(TextButton, 'Visit');
          expect(visitButtons, findsNWidgets(2));
          expect(
            tester.getSize(visitButtons.first).height,
            greaterThanOrEqualTo(48),
          );
          final closeButton = find.widgetWithText(OutlinedButton, 'Close');
          expect(tester.getSize(closeButton).height, greaterThanOrEqualTo(48));

          // Verify zero error / errorContainer red surfaces inside the sheet.
          final sheetFinder = find.byType(SbCrisisSupportSheet);
          final containers = find.descendant(
            of: sheetFinder,
            matching: find.byType(Container),
          );
          for (final element in containers.evaluate()) {
            final container = element.widget as Container;
            final decoration = container.decoration;
            if (decoration is BoxDecoration && decoration.color != null) {
              expect(decoration.color, isNot(equals(palette.error)));
              expect(decoration.color, isNot(equals(palette.errorContainer)));
            }
          }

          // Copy contact works (scroll into view at 2.0x text scale).
          await tester.ensureVisible(copyButtons.first);
          await tester.pumpAndSettle();
          await tester.tap(copyButtons.first);
          await tester.pumpAndSettle();
          expect(lastClipboardText, '988');
          expect(
            find.text('988 Suicide & Crisis Lifeline contact copied'),
            findsWidgets,
          );

          // Visit falls back gracefully to copying URL when no launcher is provided.
          await tester.ensureVisible(visitButtons.first);
          await tester.pumpAndSettle();
          await tester.tap(visitButtons.first);
          await tester.pumpAndSettle();
          expect(lastClipboardText, 'https://988lifeline.org');

          await tester.ensureVisible(closeButton);
          await tester.pumpAndSettle();
          await tester.tap(closeButton);
          await tester.pumpAndSettle();
          expect(find.byType(SbCrisisSupportSheet), findsNothing);
        }
      },
    );

    testWidgets(
      'PulseMyWritingsScreen renders accurate banners for keyConflictHold, reencrypting, and lockedNewDevice',
      (tester) async {
        // 1. keyConflictHold
        await pumpWithProviders(
          tester,
          const PulseMyWritingsScreen(),
          extraOverrides: [
            pulseVaultStateProvider.overrideWith(
              (_) => Stream.value(PulseVaultState.keyConflictHold),
            ),
          ],
        );
        expect(find.text('Account key conflict'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Unlock & re-encrypt'),
          findsOneWidget,
        );

        // 2. reencrypting
        await pumpWithProviders(
          tester,
          const PulseMyWritingsScreen(),
          extraOverrides: [
            pulseVaultStateProvider.overrideWith(
              (_) => Stream.value(PulseVaultState.reencrypting),
            ),
          ],
        );
        expect(find.text('Re-encryption paused'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Resume re-encryption'),
          findsOneWidget,
        );

        // 3. lockedNewDevice
        await pumpWithProviders(
          tester,
          const PulseMyWritingsScreen(),
          extraOverrides: [
            pulseVaultStateProvider.overrideWith(
              (_) => Stream.value(PulseVaultState.lockedNewDevice),
            ),
          ],
        );
        expect(find.text('Your writings are encrypted'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Unlock writings'),
          findsOneWidget,
        );
      },
    );

    testWidgets('appRouter mounts PulseRecoveryScreen at /pulse/recovery', (
      tester,
    ) async {
      final identityService = IdentityService(
        database: db,
        keyStore: identityKeyStore,
        clock: clock,
      );
      await identityService.ensureIdentity();
      await identityService.acknowledgeDeviceLossDisclosure();

      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            secureKeyStoreProvider.overrideWithValue(identityKeyStore),
            pulseKeyStoreProvider.overrideWithValue(pulseKeyStore),
            localDateClockProvider.overrideWithValue(clock),
            pulseCatalogRepositoryProvider.overrideWithValue(catalogRepo),
            pulseEncryptionServiceProvider.overrideWithValue(encryptionService),
            pulseEnvelopeGatewayProvider.overrideWithValue(envelopeGateway),
            pulseRecoveryServiceProvider.overrideWithValue(recoveryService),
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

      container.read(appRouterProvider).go(AppRoutes.pulseRecovery);
      await tester.pumpAndSettle();

      expect(find.byType(PulseRecoveryScreen), findsOneWidget);
      expect(find.text('Recovery key'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });

    testWidgets(
      'passphrase setup happy path uploads envelope and clears status on mode switch',
      (tester) async {
        await pumpWithProviders(tester, const PulseRecoveryScreen());

        await tester.tap(find.widgetWithText(OutlinedButton, 'Copy code'));
        await tester.pumpAndSettle();
        expect(find.text('Recovery code copied'), findsWidgets);

        // Switching mode clears stale inline feedback.
        await tester.tap(find.text('Passphrase'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.text('Recovery code copied'),
          ),
          findsNothing,
        );

        await tester.enterText(find.byType(TextField).at(0), 'correct horse');
        await tester.enterText(find.byType(TextField).at(1), 'correct horse');
        await tester.tap(find.widgetWithText(FilledButton, 'Save passphrase'));
        await tester.pumpAndSettle();

        expect(envelopeGateway.upsertCount, 1);
        expect(find.text('Recovery is active'), findsOneWidget);
        expect(find.textContaining('safely backed up'), findsOneWidget);
      },
    );

    testWidgets(
      'offline recovery setup shows truthful local-only copy instead of claiming cloud backup',
      (tester) async {
        final offlineService = PulseRecoveryService(
          database: db,
          keyStore: pulseKeyStore,
          encryptionService: encryptionService,
          envelopeGateway: envelopeGateway,
          clock: clock,
          cloudMode: CloudMode.unavailable,
          kdfParams: _fastTestKdf,
        );
        addTearDown(offlineService.dispose);

        await pumpWithProviders(
          tester,
          const PulseRecoveryScreen(),
          recoveryServiceOverride: offlineService,
        );

        await tester.tap(
          find.text('I saved this recovery code somewhere safe'),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(FilledButton, 'Save recovery setup'),
        );
        await tester.pumpAndSettle();

        expect(envelopeGateway.upsertCount, 0);
        expect(find.text('Recovery saved locally'), findsOneWidget);
        expect(find.textContaining('Connect to back it up'), findsOneWidget);
      },
    );

    testWidgets(
      'keyConflictHold wrong secret stays paused; lost-secret explainer expands',
      (tester) async {
        final localRepo = PulseWritingRepository(
          database: db,
          keyStore: pulseKeyStore,
          encryptionService: encryptionService,
          clock: clock,
        );
        await localRepo.createWriting(
          authorId: 'anon-local',
          bodyText: 'Keep me safe during conflict',
          syncState: PulseSyncState.pending,
        );
        final accountDek = encryptionService.generateDek();
        final recoveryCode = encryptionService.generateRecoveryCode();
        envelopeGateway.envelope = await encryptionService.wrapDek(
          dekBytes: accountDek,
          secret: recoveryCode,
          kdfParams: _fastTestKdf,
          isRecoveryCode: true,
        );
        await recoveryService.checkAccountKeyState();
        expect(recoveryService.currentState, PulseVaultState.keyConflictHold);

        await pumpWithProviders(tester, const PulseRecoveryScreen());

        // Expand lost-secret note.
        final lostSecretButton = find.text(
          'What if I lost my recovery code or passphrase?',
        );
        expect(lostSecretButton, findsOneWidget);
        await tester.tap(lostSecretButton);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('cannot reset or bypass your encryption key'),
          findsOneWidget,
        );

        // Wrong secret leaves vault in keyConflictHold.
        final wrongCode = encryptionService.generateRecoveryCode();
        await tester.enterText(find.byType(TextField), wrongCode);
        await tester.tap(
          find.widgetWithText(FilledButton, 'Unlock & re-encrypt'),
        );
        await tester.pumpAndSettle();

        expect(find.text("That didn't match"), findsOneWidget);
        expect(recoveryService.currentState, PulseVaultState.keyConflictHold);
      },
    );

    testWidgets(
      'SbCrisisSupportSheet renders GLOBAL fallback when helplines list is empty and invokes Call/Visit launcher',
      (tester) async {
        // 1. GLOBAL fallback when helplines is empty.
        await pumpWithProviders(
          tester,
          const Scaffold(body: SbCrisisSupportSheet(helplines: [])),
        );
        expect(find.text('GLOBAL'), findsOneWidget);
        expect(find.text('Find a Helpline'), findsOneWidget);
        expect(find.text('https://findahelpline.com'), findsWidgets);

        // 2. Call & Visit launcher success + fallback-to-copy.
        final launchedUris = <Uri>[];
        await pumpWithProviders(
          tester,
          Scaffold(
            body: SbCrisisSupportSheet(
              helplines: const [
                PulseHelplineResource(
                  country: 'US',
                  name: '988 Suicide & Crisis Lifeline',
                  contact: '988',
                  url: 'https://988lifeline.org',
                ),
              ],
              externalLinkLauncher: (uri) async {
                launchedUris.add(uri);
                return uri.scheme == 'tel';
              },
            ),
          ),
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Call'));
        await tester.pumpAndSettle();
        expect(launchedUris, contains(Uri(scheme: 'tel', path: '988')));
        expect(lastClipboardText, isNull);

        // Visit returns false -> falls back to clipboard copy.
        await tester.tap(find.widgetWithText(TextButton, 'Visit'));
        await tester.pumpAndSettle();
        expect(launchedUris, contains(Uri.parse('https://988lifeline.org')));
        expect(lastClipboardText, 'https://988lifeline.org');
      },
    );

    testWidgets(
      'PulseRecoveryScreen and PulseMyWritingsScreen locked banner pass Light/Dark + 2.0x text scale + >=48dp targets',
      (tester) async {
        for (final mode in [ThemeMode.light, ThemeMode.dark]) {
          // PulseRecoveryScreen setup mode at 2.0x text scale.
          await pumpWithProviders(
            tester,
            const PulseRecoveryScreen(),
            themeMode: mode,
            textScale: 2.0,
          );
          final copyBtn = find.widgetWithText(OutlinedButton, 'Copy code');
          final saveBtn = find.widgetWithText(
            FilledButton,
            'Save recovery setup',
          );
          expect(tester.getSize(copyBtn).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(saveBtn).height, greaterThanOrEqualTo(48));

          // PulseMyWritingsScreen keyConflictHold banner at 2.0x text scale.
          await pumpWithProviders(
            tester,
            const PulseMyWritingsScreen(),
            themeMode: mode,
            textScale: 2.0,
            extraOverrides: [
              pulseVaultStateProvider.overrideWith(
                (_) => Stream.value(PulseVaultState.keyConflictHold),
              ),
            ],
          );
          final unlockBtn = find.widgetWithText(
            FilledButton,
            'Unlock & re-encrypt',
          );
          expect(unlockBtn, findsOneWidget);
          expect(tester.getSize(unlockBtn).height, greaterThanOrEqualTo(48));
        }
      },
    );

    testWidgets(
      'unacknowledged Device-Loss Disclosure redirects /pulse/recovery to /onboarding',
      (tester) async {
        late ProviderContainer container;
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              secureKeyStoreProvider.overrideWithValue(identityKeyStore),
              pulseKeyStoreProvider.overrideWithValue(pulseKeyStore),
              localDateClockProvider.overrideWithValue(clock),
              pulseCatalogRepositoryProvider.overrideWithValue(catalogRepo),
              pulseEncryptionServiceProvider.overrideWithValue(
                encryptionService,
              ),
              pulseEnvelopeGatewayProvider.overrideWithValue(envelopeGateway),
              pulseRecoveryServiceProvider.overrideWithValue(recoveryService),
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

        final router = container.read(appRouterProvider);
        router.go(AppRoutes.pulseRecovery);
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.onboarding,
        );
        expect(find.byType(PulseRecoveryScreen), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );
  });
}
