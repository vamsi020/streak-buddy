import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/app.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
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
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';

void main() {
  group('Social Pulse Writing UI (S11)', () {
    late final String bundledCatalogJson;
    late AppDatabase db;
    late InMemorySecureKeyStore identityKeyStore;
    late InMemoryPulseKeyStore pulseKeyStore;
    late FakeLocalDateClock clock;
    late PulseCatalogRepository catalogRepo;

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
    });

    tearDown(() async {
      await db.close();
    });

    Future<ProviderContainer> pumpApp(
      WidgetTester tester, {
      bool acknowledge = true,
      double textScale = 1.0,
      Size size = const Size(390, 844),
      ThemeMode themeMode = ThemeMode.light,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      if (acknowledge) {
        final identityService = IdentityService(
          database: db,
          keyStore: identityKeyStore,
          clock: clock,
        );
        await identityService.ensureIdentity();
        await identityService.acknowledgeDeviceLossDisclosure();
      }

      late ProviderContainer container;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              secureKeyStoreProvider.overrideWithValue(identityKeyStore),
              pulseKeyStoreProvider.overrideWithValue(pulseKeyStore),
              localDateClockProvider.overrideWithValue(clock),
              pulseCatalogRepositoryProvider.overrideWithValue(catalogRepo),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return const StreakBuddyApp();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      container.read(themeModeProvider.notifier).setThemeMode(themeMode);
      await tester.pumpAndSettle();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      });
      return container;
    }

    testWidgets(
      'Device-Loss Disclosure guard redirects all /pulse routes to /onboarding',
      (tester) async {
        final container = await pumpApp(tester, acknowledge: false);
        final router = container.read(appRouterProvider);

        for (final route in const [
          AppRoutes.pulseQuestions,
          AppRoutes.pulseWrite,
          AppRoutes.pulseWritings,
        ]) {
          unawaited(router.push(route));
          await tester.pumpAndSettle();
          expect(find.text('Start Tracking Offline'), findsOneWidget);
        }
      },
    );

    testWidgets(
      'Question browser loads offline catalog, filters family/topic, and shows 1/3 vs 3/3 state',
      (tester) async {
        final container = await pumpApp(tester);
        final writingRepo = container.read(pulseWritingRepositoryProvider);
        final router = container.read(appRouterProvider);

        // Seed 1 writing -> quota 1 / 3.
        await writingRepo.createWriting(
          authorId: 'author-1',
          bodyText: 'First reflection this week.',
          syncState: PulseSyncState.localOnly,
        );

        unawaited(router.push(AppRoutes.pulseQuestions));
        await tester.pumpAndSettle();

        expect(find.text('Questions'), findsOneWidget);
        expect(find.text('1 / 3 used this week'), findsOneWidget);
        expect(find.text('Self-reflection'), findsAtLeastNWidgets(1));
        expect(find.text('Societal'), findsAtLeastNWidgets(1));

        // Filter by Societal family.
        await tester.tap(find.widgetWithText(ChoiceChip, 'Societal'));
        await tester.pumpAndSettle();
        final societalQuestions = await catalogRepo.getActiveQuestions(
          family: PulseQuestionFamily.societal,
        );
        expect(societalQuestions, isNotEmpty);
        expect(find.text(societalQuestions.first.prompt), findsOneWidget);

        // Reset to All and filter by a topic chip.
        await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
        await tester.pumpAndSettle();
        final topics = await catalogRepo.getActiveTopics();
        expect(topics, isNotEmpty);
        final firstTopicChip = find.widgetWithText(
          FilterChip,
          topics.first.label,
        );
        await tester.ensureVisible(firstTopicChip);
        await tester.tap(firstTopicChip);
        await tester.pumpAndSettle();
        expect(find.text('Free write'), findsOneWidget);

        // Fill remaining 2 slots -> quota 3 / 3 disables Free write.
        await writingRepo.createWriting(
          authorId: 'author-1',
          bodyText: 'Second reflection.',
          syncState: PulseSyncState.localOnly,
        );
        await writingRepo.createWriting(
          authorId: 'author-1',
          bodyText: 'Third reflection.',
          syncState: PulseSyncState.localOnly,
        );
        await tester.pumpAndSettle();

        expect(find.text('3 / 3 used this week'), findsOneWidget);
        expect(find.text('Weekly limit reached'), findsOneWidget);
        expect(
          find.text('Extend an existing writing'),
          findsAtLeastNWidgets(1),
        );

        final freeWriteButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Free write'),
        );
        expect(freeWriteButton.onPressed, isNull);
      },
    );

    testWidgets(
      'Editor shows create vs extend modes, privacy badge, 10k counter, and delete sheet refills quota',
      (tester) async {
        final container = await pumpApp(tester);
        final writingRepo = container.read(pulseWritingRepositoryProvider);
        final router = container.read(appRouterProvider);

        // Create mode.
        unawaited(router.push(AppRoutes.pulseWrite));
        await tester.pumpAndSettle();

        expect(find.text('New writing'), findsOneWidget);
        expect(find.text('Only you can ever read this'), findsOneWidget);
        expect(find.text('Uses 1 of 3 weekly slots'), findsOneWidget);
        expect(find.text('0 / 10,000'), findsOneWidget);

        // Verify live counter & over-limit protection.
        final tooLong = 'a' * (kPulseMaxBodyChars + 5);
        await tester.enterText(find.byType(TextField), tooLong);
        await tester.pumpAndSettle();
        expect(find.text('10,005 / 10,000'), findsOneWidget);
        expect(
          find.text('Maximum 10,000 characters — shorten by 5 to save.'),
          findsOneWidget,
        );
        final disabledSave = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Save'),
        );
        expect(disabledSave.onPressed, isNull);

        // Create valid writing directly and open in extend/edit mode.
        final created = await writingRepo.createWriting(
          authorId: 'author-1',
          bodyText: 'Initial thought to extend.',
          syncState: PulseSyncState.localOnly,
        );

        unawaited(router.push('/pulse/writings/${created.metadata.id}'));
        await tester.pumpAndSettle();

        expect(find.text('Edit writing'), findsOneWidget);
        expect(find.text('Only you can ever read this'), findsOneWidget);
        expect(find.text('Extending — 0 slots used'), findsOneWidget);

        // Open Delete Confirmation Sheet and confirm deletion.
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(find.text('Delete this writing?'), findsOneWidget);
        expect(
          find.text('Your weekly creation slot refills immediately.'),
          findsOneWidget,
        );
        expect(find.text('Keep writing'), findsOneWidget);
        await tester.tap(find.text('Delete writing'));
        await tester.pumpAndSettle();

        final quotaAfterDelete = await writingRepo.getQuotaSnapshot();
        expect(quotaAfterDelete.used, 0);
      },
    );

    testWidgets(
      'My Writings groups by week, searches decrypted text, and hides ciphertext when locked',
      (tester) async {
        final container = await pumpApp(tester);
        final writingRepo = container.read(pulseWritingRepositoryProvider);
        final router = container.read(appRouterProvider);

        // Create a current-week writing.
        await writingRepo.createWriting(
          authorId: 'author-1',
          bodyText: 'Morning sunlight helped my focus today.',
          syncState: PulseSyncState.synced,
        );

        // Create a previous-week writing.
        clock.setToday(
          LocalDate(2026, 12, 23),
          nowUtc: DateTime.utc(2026, 12, 23, 12, 0),
        );
        await writingRepo.createWriting(
          authorId: 'author-1',
          bodyText: 'Deep rest over the weekend felt restorative.',
          syncState: PulseSyncState.localOnly,
        );

        // Restore clock to current week.
        clock.setToday(
          LocalDate(2026, 12, 30),
          nowUtc: DateTime.utc(2026, 12, 30, 12, 0),
        );

        unawaited(router.push(AppRoutes.pulseWritings));
        await tester.pumpAndSettle();

        expect(find.textContaining('This week ·'), findsOneWidget);
        expect(find.textContaining('Previous week ·'), findsOneWidget);
        expect(find.text('Synced'), findsOneWidget);
        expect(find.text('Local'), findsOneWidget);

        // Client-side search filters decrypted text.
        await tester.enterText(find.byType(TextField), 'sunlight');
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Morning sunlight helped my focus today.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Deep rest over the weekend felt restorative.'),
          findsNothing,
        );

        // Clear key store to simulate locked vault on a new device.
        await pulseKeyStore.deleteDek();
        container.invalidate(pulseWritingsProvider);
        await tester.pumpAndSettle();

        expect(find.text('Your writings are encrypted'), findsOneWidget);
        expect(find.text('Unlock writings'), findsOneWidget);
        expect(find.text('Encrypted writing'), findsAtLeastNWidgets(1));
        expect(find.byType(TextField), findsNothing);
        expect(
          find.textContaining('Morning sunlight helped my focus today.'),
          findsNothing,
        );
      },
    );

    for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'Accessibility: 2.0x text scaling & >=48dp tap targets (${mode.name})',
        (tester) async {
          final container = await pumpApp(
            tester,
            textScale: 2.0,
            themeMode: mode,
          );
          final router = container.read(appRouterProvider);

          unawaited(router.push(AppRoutes.pulseQuestions));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final freeWriteSize = tester.getSize(
            find.widgetWithText(FilledButton, 'Free write'),
          );
          expect(freeWriteSize.height, greaterThanOrEqualTo(48));

          unawaited(router.push(AppRoutes.pulseWrite));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final saveSize = tester.getSize(
            find.widgetWithText(FilledButton, 'Save'),
          );
          expect(saveSize.height, greaterThanOrEqualTo(48));

          unawaited(router.push(AppRoutes.pulseWritings));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'cold-start deep link preserves the requested Pulse route once identity resolves',
      (tester) async {
        tester.binding.platformDispatcher.defaultRouteNameTestValue =
            AppRoutes.pulseQuestions;
        addTearDown(
          tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
        );

        final container = await pumpApp(tester);
        expect(
          container
              .read(appRouterProvider)
              .routerDelegate
              .currentConfiguration
              .uri
              .path,
          AppRoutes.pulseQuestions,
        );
        expect(find.text('Questions'), findsOneWidget);
      },
    );
  });
}
