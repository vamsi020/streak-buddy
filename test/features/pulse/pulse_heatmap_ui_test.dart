import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
import 'package:streak_buddy/core/router/app_router.dart';
import 'package:streak_buddy/core/theme/app_theme.dart';
import 'package:streak_buddy/core/theme/widgets/sb_primitives.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_heatmap.dart';
import 'package:streak_buddy/domain/pulse/pulse_models.dart';
import 'package:streak_buddy/domain/pulse/pulse_wire.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_heatmap_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_heatmap_remote_data_source.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/presentation/pulse_heatmap_screen.dart';
import 'package:streak_buddy/features/pulse/presentation/pulse_topic_drilldown_screen.dart';
import 'package:streak_buddy/features/pulse/presentation/widgets/pulse_heatmap_formatters.dart';
import 'package:streak_buddy/features/pulse/presentation/widgets/sb_heat_state_widgets.dart';
import 'package:streak_buddy/features/pulse/presentation/widgets/sb_heat_widgets.dart';

const List<String> _privacyFacts = <String>[
  'Approximate location from your IP region',
  'VPN or proxy may shift your region',
  'Only regions with 20+ distinct contributors',
  'Counts rounded to the nearest 5',
  'No raw IP is stored or logged',
];

PulseHeatmapResponse _emptyResponse(PulseHeatmapWindow window) {
  return PulseHeatmapResponse(
    window: window,
    generatedAt: DateTime.utc(2026, 12, 30, 12),
    cells: const <PulseHeatmapCell>[],
    suppressedNotice: true,
    trend: const <PulseHeatmapTrendPoint>[],
    topRegions: const <PulseHeatmapTopRegion>[],
    hasDrilldown: true,
  );
}

PulseHeatmapResponse _mixedSuppressionResponse(PulseHeatmapResponse base) {
  return PulseHeatmapResponse(
    window: base.window,
    generatedAt: base.generatedAt,
    cells: base.cells,
    suppressedNotice: true,
    trend: base.trend,
    topRegions: base.topRegions,
    hasDrilldown: base.hasDrilldown,
  );
}

void main() {
  group('Social Pulse Heatmap & Drill-Down UI (H5)', () {
    late final String bundledCatalogJson;
    late final Map<String, Object?> fixtureJson;
    late final List<Map<String, Object?>> validVectors;

    late AppDatabase db;
    late InMemorySecureKeyStore identityKeyStore;
    late InMemoryPulseKeyStore pulseKeyStore;
    late FakeLocalDateClock clock;
    late PulseCatalogRepository catalogRepo;

    setUpAll(() {
      bundledCatalogJson = File('assets/pulse/catalog.json').readAsStringSync();
      final decoded = jsonDecode(
        File('test/fixtures/pulse_heatmap_response_vectors.json')
            .readAsStringSync(),
      );
      fixtureJson = (decoded as Map).cast<String, Object?>();
      validVectors = (fixtureJson['valid_responses'] as List)
          .cast<Map>()
          .map((entry) => entry.cast<String, Object?>())
          .toList(growable: false);
    });

    PulseHeatmapResponse vectorResponse(String name) {
      final vector = validVectors.firstWhere(
        (entry) => entry['name'] == name,
      );
      final responseJson = (vector['response'] as Map)
          .cast<String, Object?>();
      return PulseHeatmapResponse.fromJson(responseJson);
    }

    setUp(() async {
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
      await catalogRepo.ensureBundledCatalogSeeded();
    });

    tearDown(() async {
      await db.close();
    });

    Future<ProviderContainer> pumpApp(
      WidgetTester tester, {
      required FakePulseHeatmapRemoteDataSource fake,
      bool acknowledge = true,
      double textScale = 1.0,
      Size size = const Size(390, 844),
      ThemeMode themeMode = ThemeMode.light,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      if (acknowledge) {
        final identityService = IdentityService(
          database: db,
          keyStore: identityKeyStore,
          clock: clock,
        );
        await identityService.ensureIdentity();
        await identityService.acknowledgeDeviceLossDisclosure();
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      late ProviderContainer container;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: ProviderScope(
            key: UniqueKey(),
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              secureKeyStoreProvider.overrideWithValue(identityKeyStore),
              pulseKeyStoreProvider.overrideWithValue(pulseKeyStore),
              localDateClockProvider.overrideWithValue(clock),
              pulseCatalogRepositoryProvider.overrideWithValue(catalogRepo),
              supabaseConfigProvider.overrideWithValue(
                const SupabaseConfig(
                  url: 'https://example.supabase.co',
                  anonKey: 'test-anon-key-placeholder',
                ),
              ),
              supabaseClientProvider.overrideWithValue(null),
              pulseHeatmapRemoteDataSourceProvider.overrideWithValue(fake),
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

    Future<void> openRoute(
      WidgetTester tester,
      ProviderContainer container,
      String route,
    ) async {
      unawaited(container.read(appRouterProvider).push(route));
      await tester.pumpAndSettle();
    }

    void expectPrivacyLegendVisible() {
      for (final fact in _privacyFacts) {
        expect(find.text(fact), findsAtLeastNWidgets(1), reason: fact);
      }
      expect(find.text('Approximate location & privacy'), findsAtLeastNWidgets(1));
    }

    void expectNoZeroCount() {
      expect(find.text('0'), findsNothing);
      expect(find.textContaining('~0'), findsNothing);
    }

    void expectMinSize(
      WidgetTester tester,
      Finder finder, {
      String reason = 'target',
      double min = 48,
    }) {
      expect(finder, findsWidgets, reason: reason);
      final size = tester.getSize(finder.first);
      expect(
        size.width,
        greaterThanOrEqualTo(min),
        reason: '$reason width ${size.width} < $min',
      );
      expect(
        size.height,
        greaterThanOrEqualTo(min),
        reason: '$reason height ${size.height} < $min',
      );
    }

    testWidgets(
      'Device-Loss Disclosure guard redirects /pulse/heatmap and drill-down to /onboarding',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource();
        final container = await pumpApp(
          tester,
          fake: fake,
          acknowledge: false,
        );
        final router = container.read(appRouterProvider);

        router.go(AppRoutes.pulseHeatmap);
        await tester.pumpAndSettle();
        expect(router.routerDelegate.currentConfiguration.uri.path,
            AppRoutes.onboarding);
        expect(find.text('Start Tracking Offline'), findsOneWidget);

        router.go('/pulse/heatmap/climate');
        await tester.pumpAndSettle();
        expect(router.routerDelegate.currentConfiguration.uri.path,
            AppRoutes.onboarding);
        expect(find.text('Start Tracking Offline'), findsOneWidget);
        expect(fake.calls, isEmpty);
      },
    );

    testWidgets(
      'loaded 30d heatmap renders ranked cells, human region labels, remainder, topic labels, legend, heat scale, and opens drill-down with window',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        final container = await pumpApp(tester, fake: fake);

        await openRoute(tester, container, AppRoutes.pulseHeatmap);

        expect(find.text('Global heatmap'), findsOneWidget);
        expect(find.byType(PulseHeatmapScreen), findsOneWidget);
        expect(find.textContaining('Climate & Environment'), findsNWidgets(5));
        expect(find.text('London'), findsOneWidget);
        expect(find.text('Maharashtra'), findsOneWidget);
        expect(find.text('California'), findsOneWidget);
        expect(find.text('Other areas in India'), findsOneWidget);
        expect(find.text('Other areas in United States'), findsOneWidget);
        expect(find.text('Region · Climate & Environment'), findsNWidgets(3));
        expect(
          find.text('Country remainder · Climate & Environment'),
          findsNWidgets(2),
        );
        expect(find.byType(SbHeatmapCellCard), findsNWidgets(5));
        expect(find.byType(SbHeatLevelBadge), findsAtLeastNWidgets(5));

        // Ranked order: contributors desc, writings desc, region_code asc.
        expect(find.text('#1'), findsOneWidget);
        expect(find.text('#5'), findsOneWidget);
        final firstCard = find.byKey(
          const ValueKey<String>('heatmap-cell-climate-GB-LND'),
        );
        expect(firstCard, findsOneWidget);
        expect(
          find.descendant(of: firstCard, matching: find.text('#1')),
          findsOneWidget,
        );

        // Heat scale and monochrome/text redundancy.
        expect(find.text('Heat scale'), findsOneWidget);
        expect(find.text('Higher = more rounded writings'), findsOneWidget);
        for (final code in const ['L1', 'L2', 'L3', 'L4', 'L5']) {
          expect(find.text(code), findsAtLeastNWidgets(1), reason: code);
        }
        expect(find.text('Moderate'), findsAtLeastNWidgets(1));
        expect(find.text('Low'), findsAtLeastNWidgets(1));

        // Freshness cue is derived from generated_at UTC.
        expect(find.text('Updated 12:00 UTC'), findsOneWidget);

        // Legend visible in loaded state.
        expectPrivacyLegendVisible();

        // Tapping a cell opens the drill-down for that topic + selected window.
        await tester.tap(firstCard);
        await tester.pumpAndSettle();

        expect(find.byType(PulseTopicDrilldownScreen), findsOneWidget);
        final drilldown = tester.widget<PulseTopicDrilldownScreen>(
          find.byType(PulseTopicDrilldownScreen),
        );
        expect(drilldown.topicId, 'climate');
        expect(drilldown.initialWindow, PulseHeatmapWindow.thirtyDays);
        expect(find.text('Topic trends'), findsOneWidget);
        expect(find.text('Climate & Environment'), findsOneWidget);
        expect(
          fake.calls.last,
          const PulseHeatmapCall(
            window: PulseHeatmapWindow.thirtyDays,
            topicId: 'climate',
          ),
        );
      },
    );

    testWidgets(
      'window switch issues new request and shows new data; latest selection wins over stale completions',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        final container = await pumpApp(tester, fake: fake);
        await openRoute(tester, container, AppRoutes.pulseHeatmap);

        expect(fake.calls, hasLength(1));
        expect(fake.calls.last.window, PulseHeatmapWindow.thirtyDays);
        expect(find.text('California'), findsOneWidget);

        // Switch to 7d -> request + new cells.
        fake.enqueueResponse(vectorResponse('heatmap_7d_base'));
        await tester.tap(find.text('7d'));
        await tester.pumpAndSettle();

        expect(
          fake.calls.last,
          const PulseHeatmapCall(window: PulseHeatmapWindow.sevenDays),
        );
        expect(find.text('California'), findsNothing);
        expect(find.text('Other areas in India'), findsOneWidget);
        final segmented = tester.widget<SegmentedButton<PulseHeatmapWindow>>(
          find.byType(SegmentedButton<PulseHeatmapWindow>),
        );
        expect(segmented.selected, {PulseHeatmapWindow.sevenDays});

        // Rapid 7d -> All with completers; stale 7d completion must be ignored.
        final sevenCompleter = Completer<PulseHeatmapResponse>();
        final allCompleter = Completer<PulseHeatmapResponse>();
        fake.enqueueCompleter(sevenCompleter);
        fake.enqueueCompleter(allCompleter);
        fake.calls.clear();

        await tester.tap(find.text('30d'));
        await tester.pump();
        await tester.tap(find.text('All'));
        await tester.pump();

        expect(
          fake.calls.map((call) => call.window).toList(),
          const [
            PulseHeatmapWindow.thirtyDays,
            PulseHeatmapWindow.all,
          ],
        );

        allCompleter.complete(vectorResponse('heatmap_all_suppressed_empty'));
        await tester.pumpAndSettle();
        expect(find.text(kPulseHeatmapSuppressedCopy), findsOneWidget);
        expect(find.text('London'), findsNothing);

        sevenCompleter.complete(vectorResponse('heatmap_7d_base'));
        await tester.pumpAndSettle();
        expect(find.text(kPulseHeatmapSuppressedCopy), findsOneWidget);
        expect(find.text('London'), findsNothing);
        expect(
          tester
              .widget<SegmentedButton<PulseHeatmapWindow>>(
                find.byType(SegmentedButton<PulseHeatmapWindow>),
              )
              .selected,
          {PulseHeatmapWindow.all},
        );
      },
    );

    testWidgets(
      'suppressed/empty heatmap shows exact copy, never 0, keeps legend, and Try All time switches to all',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueResponse(_emptyResponse(PulseHeatmapWindow.thirtyDays));
        final container = await pumpApp(tester, fake: fake);
        await openRoute(tester, container, AppRoutes.pulseHeatmap);

        expect(find.text(kPulseHeatmapSuppressedCopy), findsOneWidget);
        expect(
          find.text(
            'Regions and topics appear only once at least 20 distinct '
            'contributors have shared in the selected window.',
          ),
          findsOneWidget,
        );
        expect(find.text('No count is shown for smaller groups.'), findsOneWidget);
        expect(find.byType(SbHeatmapCellCard), findsNothing);
        expect(find.text('0'), findsNothing);
        expectNoZeroCount();
        expectPrivacyLegendVisible();
        expect(find.text('20+ distinct contributors'), findsOneWidget);

        final tryAll = find.widgetWithText(FilledButton, 'Try All time');
        expectMinSize(tester, tryAll, reason: 'Try All time');
        await tester.ensureVisible(tryAll);
        await tester.pumpAndSettle();

        fake.enqueueResponse(_emptyResponse(PulseHeatmapWindow.all));
        await tester.tap(tryAll);
        await tester.pumpAndSettle();

        expect(
          fake.calls.last,
          const PulseHeatmapCall(window: PulseHeatmapWindow.all),
        );
        expect(
          tester
              .widget<SegmentedButton<PulseHeatmapWindow>>(
                find.byType(SegmentedButton<PulseHeatmapWindow>),
              )
              .selected,
          {PulseHeatmapWindow.all},
        );
        expectPrivacyLegendVisible();
      },
    );

    testWidgets(
      'mixed suppressed notice renders cells plus neutral exact-copy banner and never a zero row',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource();
        final base = vectorResponse('heatmap_30d_topic_drilldown');
        fake.enqueueResponse(_mixedSuppressionResponse(base));
        final container = await pumpApp(tester, fake: fake);
        await openRoute(tester, container, AppRoutes.pulseHeatmap);

        expect(find.byType(SbHeatmapCellCard), findsNWidgets(5));
        expect(find.byType(SbInfoBanner), findsOneWidget);
        final banner = tester.widget<SbInfoBanner>(find.byType(SbInfoBanner));
        expect(banner.neutral, isTrue);
        expect(banner.title, kPulseHeatmapSuppressedCopy);
        expect(
          find.descendant(
            of: find.byType(SbInfoBanner),
            matching: find.text(kPulseHeatmapSuppressedCopy),
          ),
          findsOneWidget,
        );
        expect(find.byType(SbEmptySuppressionCard), findsNothing);
        expectNoZeroCount();
      },
    );

    testWidgets(
      'loading skeleton shows no numbers; offline card shows Retry and no-cached pill; Retry reloads',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource();
        final completer = Completer<PulseHeatmapResponse>();
        fake.enqueueCompleter(completer);
        final container = await pumpApp(tester, fake: fake);

        unawaited(container.read(appRouterProvider).push(AppRoutes.pulseHeatmap));
        await tester.pump();
        await tester.pump();

        expect(find.text('Loading collective trends…'), findsOneWidget);
        expect(find.byType(SbHeatmapCellCard), findsNothing);
        expect(find.textContaining('Updated'), findsNothing);
        expect(find.textContaining('~'), findsNothing);
        expect(tester.takeException(), isNull);
        expectPrivacyLegendVisible();

        completer.complete(vectorResponse('heatmap_30d_topic_drilldown'));
        await tester.pumpAndSettle();
        expect(find.text('London'), findsOneWidget);

        // Offline state with Retry.
        final offlineFake = FakePulseHeatmapRemoteDataSource();
        offlineFake.enqueueError(const CloudUnavailableException());
        final offlineContainer = await pumpApp(tester, fake: offlineFake);
        await openRoute(tester, offlineContainer, AppRoutes.pulseHeatmap);

        expect(find.text("You're offline"), findsOneWidget);
        expect(find.text('No cached snapshot on this device'), findsOneWidget);
        expect(find.textContaining('Nothing is saved on this device'), findsWidgets);
        expect(find.textContaining('Updated'), findsNothing);
        expect(find.byType(SbHeatmapCellCard), findsNothing);
        expectPrivacyLegendVisible();

        final retry = find.widgetWithText(FilledButton, 'Retry');
        expectMinSize(tester, retry, reason: 'Retry');
        offlineFake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(
          offlineFake.calls.last,
          const PulseHeatmapCall(window: PulseHeatmapWindow.thirtyDays),
        );
        expect(find.text('London'), findsOneWidget);
      },
    );

    testWidgets(
      'heatmap error card shows Couldn\'t load trends and calm cloud-unavailable copy for auth errors',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueError(
          const PulseException(PulseErrorCode.rateLimited, 'rate limited'),
        );
        final container = await pumpApp(tester, fake: fake);
        await openRoute(tester, container, AppRoutes.pulseHeatmap);

        expect(find.text("Couldn't load trends"), findsOneWidget);
        expect(find.text('Rate limit exceeded. Try again later.'), findsOneWidget);
        expect(find.textContaining('Nothing is saved on this device'), findsOneWidget);
        expect(find.text('No cached snapshot on this device'), findsNothing);
        expectMinSize(
          tester,
          find.widgetWithText(FilledButton, 'Retry'),
          reason: 'Retry',
        );
        expectPrivacyLegendVisible();

        final authFake = FakePulseHeatmapRemoteDataSource();
        authFake.enqueueError(
          const PulseException(SyncErrorCode.authRequired, 'auth required'),
        );
        final authContainer = await pumpApp(tester, fake: authFake);
        await openRoute(tester, authContainer, AppRoutes.pulseHeatmap);

        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text(
            'Collective trends need a cloud connection. Nothing is saved on '
            'this device.',
          ),
          findsOneWidget,
        );
        expect(find.text('No cached snapshot on this device'), findsOneWidget);
        expectPrivacyLegendVisible();
      },
    );

    testWidgets(
      'drill-down renders cached topic label, trend numeric labels, top regions, remainder labels, legend, and keeps trend at 12 weeks',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        final container = await pumpApp(tester, fake: fake);

        await openRoute(
          tester,
          container,
          '/pulse/heatmap/climate?window=30d',
        );

        // Single atomic setQuery request on mount.
        expect(fake.calls, hasLength(1));
        expect(
          fake.calls.single,
          const PulseHeatmapCall(
            window: PulseHeatmapWindow.thirtyDays,
            topicId: 'climate',
          ),
        );

        expect(find.text('Topic trends'), findsOneWidget);
        expect(find.text('Climate & Environment'), findsOneWidget);
        expect(
          find.text('Canonical topic · last 12 complete ISO weeks'),
          findsOneWidget,
        );
        expect(find.text('k ≥ 20'), findsOneWidget);
        expect(find.byType(SbTrendBars), findsOneWidget);
        expect(find.text('Writings trend'), findsOneWidget);
        expect(find.text('2026 · rounded to 5'), findsOneWidget);
        expect(find.text('W39'), findsOneWidget);
        expect(find.text('W50'), findsOneWidget);
        expect(find.text('35'), findsOneWidget);
        expect(
          find.text('Complete UTC ISO weeks · k ≥ 20 every week'),
          findsOneWidget,
        );

        expect(find.text('Top regions'), findsOneWidget);
        expect(find.text('30d · k ≥ 20 · rounded to 5'), findsOneWidget);
        expect(find.byType(SbTopRegionRow), findsNWidgets(5));
        expect(find.text('London'), findsOneWidget);
        expect(find.text('Maharashtra'), findsOneWidget);
        expect(find.text('California'), findsOneWidget);
        expect(find.text('Other areas in India'), findsOneWidget);
        expect(find.text('Other areas in United States'), findsOneWidget);
        expect(find.textContaining('~25 contributors'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SbTopRegionRow),
            matching: find.byType(Icon),
          ),
          findsNothing,
        );

        expect(find.text('Updated 12:00 UTC'), findsOneWidget);
        expectPrivacyLegendVisible();
        expectNoZeroCount();

        // Window query parameter drives the drill-down request; invalid values
        // fall back to the 30d default.
        final queryFake = FakePulseHeatmapRemoteDataSource();
        final sevenDayResponse = PulseHeatmapResponse(
          window: PulseHeatmapWindow.sevenDays,
          generatedAt: DateTime.utc(2026, 12, 30, 12),
          cells: const <PulseHeatmapCell>[],
          suppressedNotice: true,
          trend: vectorResponse('heatmap_30d_topic_drilldown').trend,
          topRegions: vectorResponse('heatmap_30d_topic_drilldown').topRegions,
        );
        queryFake.enqueueResponse(sevenDayResponse);
        final queryContainer = await pumpApp(tester, fake: queryFake);
        await openRoute(
          tester,
          queryContainer,
          '/pulse/heatmap/climate?window=7d',
        );
        expect(
          queryFake.calls.single.window,
          PulseHeatmapWindow.sevenDays,
        );
        expect(find.text('7d · k ≥ 20 · rounded to 5'), findsOneWidget);

        final invalidFake = FakePulseHeatmapRemoteDataSource();
        invalidFake.enqueueResponse(
          vectorResponse('heatmap_30d_topic_drilldown'),
        );
        final invalidContainer = await pumpApp(tester, fake: invalidFake);
        await openRoute(
          tester,
          invalidContainer,
          '/pulse/heatmap/climate?window=bogus',
        );
        expect(
          invalidFake.calls.single.window,
          PulseHeatmapWindow.thirtyDays,
        );
      },
    );

    testWidgets(
      'drill-down suppressed/empty shows exact copy, Try All time switches window, and loading/offline keep header + legend',
      (tester) async {
        // Suppressed/empty state.
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueResponse(_emptyResponse(PulseHeatmapWindow.thirtyDays));
        final container = await pumpApp(tester, fake: fake);
        await openRoute(
          tester,
          container,
          '/pulse/heatmap/climate?window=30d',
        );

        expect(find.text('Climate & Environment'), findsOneWidget);
        expect(find.text(kPulseHeatmapSuppressedCopy), findsOneWidget);
        expect(
          find.text(
            'Topic trends appear only once at least 20 distinct contributors '
            'have shared in a region for the selected window.',
          ),
          findsOneWidget,
        );
        expect(find.byType(SbTrendBars), findsNothing);
        expect(find.byType(SbTopRegionRow), findsNothing);
        expectNoZeroCount();
        expectPrivacyLegendVisible();

        final tryAll = find.widgetWithText(FilledButton, 'Try All time');
        await tester.ensureVisible(tryAll);
        await tester.pumpAndSettle();
        fake.enqueueResponse(_emptyResponse(PulseHeatmapWindow.all));
        await tester.tap(tryAll);
        await tester.pumpAndSettle();
        expect(
          fake.calls.last,
          const PulseHeatmapCall(
            window: PulseHeatmapWindow.all,
            topicId: 'climate',
          ),
        );

        // Loading state keeps cached topic label + legend and shows no counts.
        final loadingFake = FakePulseHeatmapRemoteDataSource();
        final completer = Completer<PulseHeatmapResponse>();
        loadingFake.enqueueCompleter(completer);
        final loadingContainer = await pumpApp(tester, fake: loadingFake);
        unawaited(
          loadingContainer
              .read(appRouterProvider)
              .push('/pulse/heatmap/climate?window=30d'),
        );
        await tester.pump();
        await tester.pump();

        expect(find.text('Climate & Environment'), findsOneWidget);
        expect(find.text('Loading trend…'), findsOneWidget);
        expect(find.byType(SbTrendBars), findsNothing);
        expect(find.textContaining('Updated'), findsNothing);
        expect(find.textContaining('~'), findsNothing);
        expectPrivacyLegendVisible();

        completer.complete(vectorResponse('heatmap_30d_topic_drilldown'));
        await tester.pumpAndSettle();
        expect(find.byType(SbTrendBars), findsOneWidget);

        // Offline state keeps cached topic label, Retry, no-cached pill, and legend.
        final offlineFake = FakePulseHeatmapRemoteDataSource();
        offlineFake.enqueueError(const CloudUnavailableException());
        final offlineContainer = await pumpApp(tester, fake: offlineFake);
        await openRoute(
          tester,
          offlineContainer,
          '/pulse/heatmap/climate?window=30d',
        );

        expect(find.text('Climate & Environment'), findsOneWidget);
        expect(find.text("You're offline"), findsOneWidget);
        expect(find.text('No cached snapshot on this device'), findsOneWidget);
        expect(find.textContaining('Nothing is saved on this device'), findsWidgets);
        expect(find.textContaining('Updated'), findsNothing);
        expect(find.byType(SbTrendBars), findsNothing);
        expectPrivacyLegendVisible();

        offlineFake.enqueueResponse(
          vectorResponse('heatmap_30d_topic_drilldown'),
        );
        final retry = find.widgetWithText(FilledButton, 'Retry');
        expectMinSize(tester, retry, reason: 'Retry');
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(find.byType(SbTrendBars), findsOneWidget);
      },
    );

    testWidgets(
      'drill-down resolves retired aliases from cached catalog and falls back to monospace topic ID when unknown',
      (tester) async {
        await catalogRepo.upsertCatalog(
          PulseCatalogResponse(
            questionsVersion: 2,
            topicsVersion: 2,
            topics: <PulseTopic>[
              PulseTopic(
                id: 'digital-wellness',
                label: 'Digital Wellness (Retired)',
                active: false,
                aliasOf: 'technology',
                version: 2,
                syncedAt: DateTime.utc(2026, 12, 30, 12),
              ),
            ],
            questions: const <PulseQuestion>[],
          ),
        );

        final aliasFake = FakePulseHeatmapRemoteDataSource();
        aliasFake.enqueueResponse(
          vectorResponse('heatmap_30d_topic_drilldown'),
        );
        final aliasContainer = await pumpApp(tester, fake: aliasFake);
        await openRoute(
          tester,
          aliasContainer,
          '/pulse/heatmap/digital-wellness?window=30d',
        );
        expect(find.text('Technology'), findsOneWidget);
        expect(find.text('Digital Wellness (Retired)'), findsNothing);

        final unknownFake = FakePulseHeatmapRemoteDataSource();
        unknownFake.enqueueResponse(
          vectorResponse('heatmap_30d_topic_drilldown'),
        );
        final unknownContainer = await pumpApp(tester, fake: unknownFake);
        await openRoute(
          tester,
          unknownContainer,
          '/pulse/heatmap/mystery-topic?window=30d',
        );
        final unknownLabel = find.text('mystery-topic');
        expect(unknownLabel, findsOneWidget);
        final textWidget = tester.widget<Text>(unknownLabel);
        expect(textWidget.style?.fontFamily, AppTheme.monospaceFontFamily);
      },
    );

    testWidgets(
      'drill-down not-found error offers Back to heatmap recovery',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueError(
          const PulseException(PulseErrorCode.writingNotFound, 'not found'),
        );
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        final container = await pumpApp(tester, fake: fake);
        await openRoute(
          tester,
          container,
          '/pulse/heatmap/missing-topic?window=30d',
        );

        expect(find.text('Topic not found'), findsOneWidget);
        expect(find.text('Back to heatmap'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Retry'), findsNothing);
        expectMinSize(
          tester,
          find.widgetWithText(FilledButton, 'Back to heatmap'),
          reason: 'Back to heatmap',
        );

        await tester.tap(find.text('Back to heatmap'));
        await tester.pumpAndSettle();
        expect(find.text('Global heatmap'), findsOneWidget);
      },
    );

    testWidgets(
      'drill-down invalid_topic error renders not-found recovery without a Retry loop',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueError(const PulseException('invalid_topic', 'bad topic'));
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        final container = await pumpApp(tester, fake: fake);
        await openRoute(
          tester,
          container,
          '/pulse/heatmap/not-a-real-topic?window=30d',
        );

        expect(find.text('Topic not found'), findsOneWidget);
        expect(
          find.text(
            'This topic could not be found. It may have been renamed or '
            'retired.',
          ),
          findsOneWidget,
        );
        expect(find.text('Back to heatmap'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Retry'), findsNothing);
        expectMinSize(
          tester,
          find.widgetWithText(FilledButton, 'Back to heatmap'),
          reason: 'Back to heatmap',
        );

        await tester.tap(find.text('Back to heatmap'));
        await tester.pumpAndSettle();
        expect(find.text('Global heatmap'), findsOneWidget);
      },
    );

    testWidgets(
      'multi-topic remainder labeling is scoped to cells of the same topic',
      (tester) async {
        final response = PulseHeatmapResponse(
          window: PulseHeatmapWindow.thirtyDays,
          generatedAt: DateTime.utc(2026, 12, 30, 12),
          cells: const <PulseHeatmapCell>[
            PulseHeatmapCell(
              topicId: 'climate',
              regionCode: 'IN',
              regionLevel: PulseHeatmapRegionLevel.country,
              periodKey: '30d',
              contributorsRounded: 20,
              writingsRounded: 20,
            ),
            PulseHeatmapCell(
              topicId: 'community',
              regionCode: 'IN-MH',
              regionLevel: PulseHeatmapRegionLevel.region,
              periodKey: '30d',
              contributorsRounded: 25,
              writingsRounded: 30,
            ),
            PulseHeatmapCell(
              topicId: 'community',
              regionCode: 'IN',
              regionLevel: PulseHeatmapRegionLevel.country,
              periodKey: '30d',
              contributorsRounded: 20,
              writingsRounded: 25,
            ),
          ],
          suppressedNotice: false,
        );
        final fake = FakePulseHeatmapRemoteDataSource()
          ..enqueueResponse(response);
        final container = await pumpApp(tester, fake: fake);
        await openRoute(tester, container, AppRoutes.pulseHeatmap);

        // Topic A's country cell has no same-topic region -> plain country.
        final climateCountry = find.byKey(
          const ValueKey<String>('heatmap-cell-climate-IN'),
        );
        expect(climateCountry, findsOneWidget);
        expect(
          find.descendant(of: climateCountry, matching: find.text('India')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: climateCountry,
            matching: find.text('Other areas in India'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: climateCountry,
            matching: find.text('Country · Climate & Environment'),
          ),
          findsOneWidget,
        );

        // Topic B's region and country remainder both label as remainder.
        final communityRegion = find.byKey(
          const ValueKey<String>('heatmap-cell-community-IN-MH'),
        );
        expect(communityRegion, findsOneWidget);
        expect(
          find.descendant(
            of: communityRegion,
            matching: find.text('Maharashtra'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: communityRegion,
            matching: find.text('Region · Community'),
          ),
          findsOneWidget,
        );

        final communityCountry = find.byKey(
          const ValueKey<String>('heatmap-cell-community-IN'),
        );
        expect(communityCountry, findsOneWidget);
        expect(
          find.descendant(
            of: communityCountry,
            matching: find.text('Other areas in India'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: communityCountry,
            matching: find.text('Country remainder · Community'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Try All time on heatmap issues a fresh request when All is already selected',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource()
          ..onFetch = (call) => _emptyResponse(call.window);
        final container = await pumpApp(tester, fake: fake);
        await openRoute(tester, container, AppRoutes.pulseHeatmap);

        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();
        expect(fake.calls.last.window, PulseHeatmapWindow.all);
        expect(find.text(kPulseHeatmapSuppressedCopy), findsOneWidget);

        final callsBefore = fake.calls.length;
        final tryAll = find.widgetWithText(FilledButton, 'Try All time');
        await tester.ensureVisible(tryAll);
        await tester.pumpAndSettle();
        await tester.tap(tryAll);
        await tester.pumpAndSettle();

        expect(fake.calls.length, callsBefore + 1);
        expect(
          fake.calls.last,
          const PulseHeatmapCall(window: PulseHeatmapWindow.all),
        );
        expect(
          tester
              .widget<SegmentedButton<PulseHeatmapWindow>>(
                find.byType(SegmentedButton<PulseHeatmapWindow>),
              )
              .selected,
          {PulseHeatmapWindow.all},
        );
      },
    );

    testWidgets(
      'Try All time on drill-down issues a fresh request when All is already selected',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource()
          ..onFetch = (call) => _emptyResponse(call.window);
        final container = await pumpApp(tester, fake: fake);
        await openRoute(
          tester,
          container,
          '/pulse/heatmap/climate?window=all',
        );

        expect(fake.calls, hasLength(1));
        expect(
          fake.calls.last,
          const PulseHeatmapCall(
            window: PulseHeatmapWindow.all,
            topicId: 'climate',
          ),
        );
        expect(find.text(kPulseHeatmapSuppressedCopy), findsOneWidget);

        final tryAll = find.widgetWithText(FilledButton, 'Try All time');
        await tester.ensureVisible(tryAll);
        await tester.pumpAndSettle();
        await tester.tap(tryAll);
        await tester.pumpAndSettle();

        expect(fake.calls, hasLength(2));
        expect(
          fake.calls.last,
          const PulseHeatmapCall(
            window: PulseHeatmapWindow.all,
            topicId: 'climate',
          ),
        );
      },
    );

    testWidgets(
      're-entering /pulse/heatmap forces a fresh fetch instead of reusing stale data',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource()
          ..onFetch = (call) => vectorResponse('heatmap_30d_topic_drilldown');
        final container = await pumpApp(tester, fake: fake);
        await openRoute(tester, container, AppRoutes.pulse);

        await tester.tap(find.widgetWithText(FilledButton, 'Heatmap'));
        await tester.pumpAndSettle();
        expect(fake.calls, hasLength(1));
        expect(find.text('London'), findsOneWidget);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(PulseHeatmapScreen), findsNothing);

        await tester.tap(find.widgetWithText(FilledButton, 'Heatmap'));
        await tester.pumpAndSettle();
        expect(fake.calls, hasLength(2));
        expect(
          fake.calls.last,
          const PulseHeatmapCall(window: PulseHeatmapWindow.thirtyDays),
        );
        expect(find.text('London'), findsOneWidget);
      },
    );

    testWidgets(
      're-entering topic drill-down forces a fresh topic fetch',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource()
          ..onFetch = (call) => vectorResponse('heatmap_30d_topic_drilldown');
        final container = await pumpApp(tester, fake: fake);
        await openRoute(tester, container, AppRoutes.pulse);
        final router = container.read(appRouterProvider);

        unawaited(router.push('/pulse/heatmap/climate?window=30d'));
        await tester.pumpAndSettle();
        expect(fake.calls, hasLength(1));
        expect(fake.calls.single.topicId, 'climate');

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(PulseTopicDrilldownScreen), findsNothing);

        unawaited(router.push('/pulse/heatmap/climate?window=30d'));
        await tester.pumpAndSettle();
        expect(fake.calls, hasLength(2));
        expect(
          fake.calls.last,
          const PulseHeatmapCall(
            window: PulseHeatmapWindow.thirtyDays,
            topicId: 'climate',
          ),
        );
      },
    );

    testWidgets(
      'changing topic or window in place on the drill-down route reloads fresh data',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource()
          ..onFetch = (call) {
            if (call.window == PulseHeatmapWindow.sevenDays) {
              return vectorResponse('heatmap_7d_base');
            }
            return vectorResponse('heatmap_30d_topic_drilldown');
          };
        final container = await pumpApp(tester, fake: fake);
        final router = container.read(appRouterProvider);

        router.go('/pulse/heatmap/climate?window=30d');
        await tester.pumpAndSettle();
        expect(fake.calls, hasLength(1));
        expect(fake.calls.last.window, PulseHeatmapWindow.thirtyDays);
        expect(find.text('London'), findsOneWidget);

        // Hash/deep-link route change without leaving the drill-down route:
        // the screen must be recreated for the new query and fetch again.
        router.go('/pulse/heatmap/community?window=7d');
        await tester.pumpAndSettle();
        expect(fake.calls, hasLength(2));
        expect(
          fake.calls.last,
          const PulseHeatmapCall(
            window: PulseHeatmapWindow.sevenDays,
            topicId: 'community',
          ),
        );
        expect(find.text('Community'), findsOneWidget);
      },
    );

    testWidgets(
      'drill-down with top regions but an empty trend shows accurate trend-empty copy',
      (tester) async {
        final base = vectorResponse('heatmap_30d_topic_drilldown');
        final response = PulseHeatmapResponse(
          window: base.window,
          generatedAt: base.generatedAt,
          cells: base.cells,
          suppressedNotice: false,
          trend: const <PulseHeatmapTrendPoint>[],
          topRegions: base.topRegions,
          hasDrilldown: true,
        );
        final fake = FakePulseHeatmapRemoteDataSource()
          ..enqueueResponse(response);
        final container = await pumpApp(tester, fake: fake);
        await openRoute(
          tester,
          container,
          '/pulse/heatmap/climate?window=30d',
        );

        expect(find.text('No trend data for this window.'), findsNothing);
        expect(find.text('No complete weekly trend yet.'), findsOneWidget);
        expect(find.text('Writings trend'), findsOneWidget);
        expect(find.byType(SbTrendBars), findsNothing);
        expect(find.text('Top regions'), findsOneWidget);
        expect(find.byType(SbTopRegionRow), findsNWidgets(5));
        expect(find.text(kPulseHeatmapSuppressedCopy), findsNothing);
        expect(find.byType(SbEmptySuppressionCard), findsNothing);
      },
    );

    testWidgets(
      'heatmap and drill-down expose merged semantics, legend semantics, and live-region suppressed copy',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          final loadedFake = FakePulseHeatmapRemoteDataSource()
            ..enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
          final loadedContainer = await pumpApp(tester, fake: loadedFake);
          await openRoute(tester, loadedContainer, AppRoutes.pulseHeatmap);

          expect(
            find.bySemanticsLabel(
              'Rank 1. London, Region, Climate & Environment. '
              'Intensity level 3 of 5, Moderate. '
              'About 30 contributors, about 30 writings. '
              'Double tap to open Climate & Environment trends.',
            ),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel(
              'Approximate location and privacy. '
              'Approximate location from your IP region. '
              'VPN or proxy may shift your region. '
              'Only regions with 20+ distinct contributors. '
              'Counts rounded to the nearest 5. '
              'No raw IP is stored or logged.',
            ),
            findsOneWidget,
          );
          for (final fact in _privacyFacts) {
            expect(find.text(fact), findsAtLeastNWidgets(1), reason: fact);
          }

          final drilldownFake = FakePulseHeatmapRemoteDataSource()
            ..enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
          final drilldownContainer = await pumpApp(
            tester,
            fake: drilldownFake,
          );
          await openRoute(
            tester,
            drilldownContainer,
            '/pulse/heatmap/climate?window=30d',
          );
          expect(
            find.bySemanticsLabel(
              'London, Region, intensity level 3 of 5, Moderate. '
              'About 30 contributors, about 30 writings.',
            ),
            findsOneWidget,
          );

          final suppressedFake = FakePulseHeatmapRemoteDataSource()
            ..enqueueResponse(_emptyResponse(PulseHeatmapWindow.thirtyDays));
          final suppressedContainer = await pumpApp(
            tester,
            fake: suppressedFake,
          );
          await openRoute(
            tester,
            suppressedContainer,
            AppRoutes.pulseHeatmap,
          );

          final liveRegions = tester
              .widgetList<Semantics>(find.byType(Semantics))
              .where(
                (widget) =>
                    widget.properties.liveRegion == true &&
                    (widget.properties.label ?? '').contains(
                      kPulseHeatmapSuppressedCopy,
                    ),
              )
              .toList(growable: false);
          expect(liveRegions, isNotEmpty);
          expect(
            find.bySemanticsLabel(RegExp(kPulseHeatmapSuppressedCopy)),
            findsOneWidget,
          );
        } finally {
          semantics.dispose();
        }
      },
    );

    test(
      'controller setQuery force re-requests an unchanged query',
      () async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        final container = ProviderContainer(
          overrides: [
            pulseHeatmapRemoteDataSourceProvider.overrideWithValue(fake),
          ],
        );
        final subscription = container.listen(
          pulseHeatmapControllerProvider,
          (_, _) {},
        );
        addTearDown(() {
          subscription.close();
          container.dispose();
        });
        await pumpEventQueue();
        expect(fake.calls, hasLength(1));

        final controller = container.read(
          pulseHeatmapControllerProvider.notifier,
        );
        await controller.setQuery(window: PulseHeatmapWindow.thirtyDays);
        expect(fake.calls, hasLength(1));

        await controller.setQuery(
          window: PulseHeatmapWindow.thirtyDays,
          force: true,
        );
        expect(fake.calls, hasLength(2));
        expect(
          fake.calls.last,
          const PulseHeatmapCall(window: PulseHeatmapWindow.thirtyDays),
        );
      },
    );

    testWidgets(
      'Collective pulse entry card on /pulse navigates to the heatmap',
      (tester) async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        final container = await pumpApp(tester, fake: fake);
        await openRoute(tester, container, AppRoutes.pulse);

        expect(find.text('Collective pulse'), findsOneWidget);
        expect(
          find.text(
            'Aggregate trends · 20+ distinct contributors · rounded to 5',
          ),
          findsOneWidget,
        );
        expect(find.widgetWithText(FilledButton, 'Heatmap'), findsOneWidget);
        expect(
          find.widgetWithText(OutlinedButton, 'Methodology'),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Heatmap'));
        await tester.pumpAndSettle();

        expect(find.byType(PulseHeatmapScreen), findsOneWidget);
        expect(find.text('Global heatmap'), findsOneWidget);
        expect(
          fake.calls.single,
          const PulseHeatmapCall(window: PulseHeatmapWindow.thirtyDays),
        );
        expect(find.text('London'), findsOneWidget);
      },
    );

    testWidgets(
      'SbHeatRampColors keeps >= 4.5:1 foreground/fill contrast in Light and Dark',
      (tester) async {
        for (final (name, theme) in <(String, ThemeData)>[
          ('light', AppTheme.light()),
          ('dark', AppTheme.dark()),
        ]) {
          final resolved = <SbHeatLevel, SbHeatRampColors>{};
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Builder(
                builder: (context) {
                  for (final level in SbHeatLevel.values) {
                    resolved[level] = SbHeatRampColors.of(context, level);
                  }
                  return const SizedBox.shrink();
                },
              ),
            ),
          );
          await tester.pump();
          for (final level in SbHeatLevel.values) {
            final ramp = resolved[level]!;
            final ratio = _contrastRatio(ramp.foreground, ramp.fill);
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason: '${level.code} contrast in $name was $ratio',
            );
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    // Accessibility matrix: 2.0x text scale, Light/Dark, compact/medium/wide.
    const viewports = <(String, Size)>[
      ('compact', Size(390, 844)),
      ('medium', Size(720, 960)),
      ('wide', Size(1024, 960)),
    ];

    for (final (label, size) in viewports) {
      for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          'heatmap renders unclipped at 2.0x across loaded/suppressed/offline ($label, ${mode.name})',
          (tester) async {
            // Loaded.
            final loadedFake = FakePulseHeatmapRemoteDataSource();
            loadedFake.enqueueResponse(
              vectorResponse('heatmap_30d_topic_drilldown'),
            );
            final loadedContainer = await pumpApp(
              tester,
              fake: loadedFake,
              textScale: 2.0,
              size: size,
              themeMode: mode,
            );
            await openRoute(
              tester,
              loadedContainer,
              AppRoutes.pulseHeatmap,
            );
            expect(tester.takeException(), isNull);
            expect(find.text('Global heatmap'), findsOneWidget);
            expect(find.byType(SbHeatmapCellCard), findsNWidgets(5));
            expectPrivacyLegendVisible();
            // Grayscale/text redundancy: every cell exposes L# and a level name.
            final cellCards = find.byType(SbHeatmapCellCard);
            expect(
              find.descendant(
                of: cellCards,
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Text &&
                      widget.data != null &&
                      RegExp(r'^L[1-5]$').hasMatch(widget.data!),
                ),
              ),
              findsNWidgets(5),
            );
            // Every cell badge renders a visible level name.
            final levelNameCount = find
                .descendant(
                  of: cellCards,
                  matching: find.byWidgetPredicate(
                    (widget) =>
                        widget is Text &&
                        widget.data != null &&
                        SbHeatLevel.values
                            .map((level) => level.label)
                            .contains(widget.data),
                  ),
                )
                .evaluate()
                .length;
            expect(levelNameCount, 5);
            expectMinSize(
              tester,
              find.byType(SegmentedButton<PulseHeatmapWindow>),
              reason: 'window selector',
            );
            expectMinSize(
              tester,
              find.widgetWithText(TextButton, 'Methodology'),
              reason: 'Methodology action',
            );
            expectMinSize(
              tester,
              find.widgetWithIcon(IconButton, Icons.arrow_back_rounded),
              reason: 'back button',
            );
            expectMinSize(
              tester,
              cellCards,
              reason: 'heatmap cell card',
            );

            // Suppressed / empty.
            final suppressedFake = FakePulseHeatmapRemoteDataSource();
            suppressedFake.enqueueResponse(
              _emptyResponse(PulseHeatmapWindow.thirtyDays),
            );
            final suppressedContainer = await pumpApp(
              tester,
              fake: suppressedFake,
              textScale: 2.0,
              size: size,
              themeMode: mode,
            );
            await openRoute(
              tester,
              suppressedContainer,
              AppRoutes.pulseHeatmap,
            );
            expect(tester.takeException(), isNull);
            expect(find.text(kPulseHeatmapSuppressedCopy), findsOneWidget);
            expectNoZeroCount();
            expectPrivacyLegendVisible();
            expectMinSize(
              tester,
              find.widgetWithText(FilledButton, 'Try All time'),
              reason: 'Try All time',
            );

            // Offline.
            final offlineFake = FakePulseHeatmapRemoteDataSource();
            offlineFake.enqueueError(const CloudUnavailableException());
            final offlineContainer = await pumpApp(
              tester,
              fake: offlineFake,
              textScale: 2.0,
              size: size,
              themeMode: mode,
            );
            await openRoute(
              tester,
              offlineContainer,
              AppRoutes.pulseHeatmap,
            );
            expect(tester.takeException(), isNull);
            expect(find.text("You're offline"), findsOneWidget);
            expect(find.text('No cached snapshot on this device'), findsOneWidget);
            expectPrivacyLegendVisible();
            expectMinSize(
              tester,
              find.widgetWithText(FilledButton, 'Retry'),
              reason: 'Retry',
            );
          },
        );

        testWidgets(
          'drill-down renders unclipped at 2.0x across loaded/suppressed/offline ($label, ${mode.name})',
          (tester) async {
            // Loaded (trend switches to accessible numeric list at 2.0x).
            final loadedFake = FakePulseHeatmapRemoteDataSource();
            loadedFake.enqueueResponse(
              vectorResponse('heatmap_30d_topic_drilldown'),
            );
            final loadedContainer = await pumpApp(
              tester,
              fake: loadedFake,
              textScale: 2.0,
              size: size,
              themeMode: mode,
            );
            await openRoute(
              tester,
              loadedContainer,
              '/pulse/heatmap/climate?window=30d',
            );
            expect(tester.takeException(), isNull);
            expect(find.text('Climate & Environment'), findsOneWidget);
            expect(find.byType(SbTrendBars), findsOneWidget);
            expect(find.text('2026-W39 · 20'), findsOneWidget);
            expect(find.textContaining('2026-W39 · 20'), findsOneWidget);
            expect(find.byType(SbTopRegionRow), findsNWidgets(5));
            expect(find.text('Other areas in India'), findsOneWidget);
            expect(find.text('Other areas in United States'), findsOneWidget);
            expectPrivacyLegendVisible();
            expectMinSize(
              tester,
              find.widgetWithText(TextButton, 'Methodology'),
              reason: 'Methodology action',
            );
            expectMinSize(
              tester,
              find.widgetWithIcon(IconButton, Icons.arrow_back_rounded),
              reason: 'back button',
            );

            // Suppressed / empty.
            final suppressedFake = FakePulseHeatmapRemoteDataSource();
            suppressedFake.enqueueResponse(
              _emptyResponse(PulseHeatmapWindow.thirtyDays),
            );
            final suppressedContainer = await pumpApp(
              tester,
              fake: suppressedFake,
              textScale: 2.0,
              size: size,
              themeMode: mode,
            );
            await openRoute(
              tester,
              suppressedContainer,
              '/pulse/heatmap/climate?window=30d',
            );
            expect(tester.takeException(), isNull);
            expect(find.text(kPulseHeatmapSuppressedCopy), findsOneWidget);
            expectNoZeroCount();
            expectPrivacyLegendVisible();
            expectMinSize(
              tester,
              find.widgetWithText(FilledButton, 'Try All time'),
              reason: 'Try All time',
            );

            // Offline.
            final offlineFake = FakePulseHeatmapRemoteDataSource();
            offlineFake.enqueueError(const CloudUnavailableException());
            final offlineContainer = await pumpApp(
              tester,
              fake: offlineFake,
              textScale: 2.0,
              size: size,
              themeMode: mode,
            );
            await openRoute(
              tester,
              offlineContainer,
              '/pulse/heatmap/climate?window=30d',
            );
            expect(tester.takeException(), isNull);
            expect(find.text('Climate & Environment'), findsOneWidget);
            expect(find.text("You're offline"), findsOneWidget);
            expect(find.text('No cached snapshot on this device'), findsOneWidget);
            expectPrivacyLegendVisible();
            expectMinSize(
              tester,
              find.widgetWithText(FilledButton, 'Retry'),
              reason: 'Retry',
            );
          },
        );
      }
    }
  });
}

double _contrastRatio(Color foreground, Color background) {
  final fg = foreground.computeLuminance();
  final bg = background.computeLuminance();
  final lighter = fg > bg ? fg : bg;
  final darker = fg > bg ? bg : fg;
  return (lighter + 0.05) / (darker + 0.05);
}
