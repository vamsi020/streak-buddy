import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_heatmap_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_index_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_heatmap_remote_data_source.dart';
import 'package:streak_buddy/features/pulse/data/pulse_index_remote_data_source.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/presentation/pulse_heatmap_screen.dart';
import 'package:streak_buddy/features/pulse/presentation/pulse_methodology_screen.dart';
import 'package:streak_buddy/features/pulse/presentation/widgets/sb_methodology_widgets.dart';

Map<String, Object?> _deepCopyMap(Object? value) {
  final decoded = jsonDecode(jsonEncode(value));
  return (decoded as Map).cast<String, Object?>();
}

PulseHeatmapResponse _emptyHeatmapResponse() {
  return PulseHeatmapResponse(
    window: PulseHeatmapWindow.thirtyDays,
    generatedAt: DateTime.utc(2026, 12, 30, 12),
    cells: const <PulseHeatmapCell>[],
    suppressedNotice: true,
    trend: const <PulseHeatmapTrendPoint>[],
    topRegions: const <PulseHeatmapTopRegion>[],
    hasDrilldown: true,
  );
}

void main() {
  final fixture = (jsonDecode(
    File('test/fixtures/pulse_index_vectors.json').readAsStringSync(),
  ) as Map).cast<String, Object?>();
  final methodRowFixture = (fixture['method_v1'] as Map)
      .cast<String, Object?>();
  final snapshotVectors = (fixture['snapshot_vectors'] as Map)
      .cast<String, Object?>();
  final validSnapshotVectors = (snapshotVectors['valid'] as List)
      .cast<Map>()
      .map((entry) => entry.cast<String, Object?>())
      .toList(growable: false);

  PulseIndexMethod methodFixture({String? version}) {
    final row = _deepCopyMap(methodRowFixture);
    if (version != null) row['version'] = version;
    return PulseIndexMethod.fromJson(row);
  }

  PulseIndexSnapshot snapshotFixture(String name, {String? weightsVersion}) {
    final vector = validSnapshotVectors.firstWhere(
      (entry) => entry['name'] == name,
    );
    final row = _deepCopyMap(vector['row']);
    if (weightsVersion != null) row['weights_version'] = weightsVersion;
    return PulseIndexSnapshot.fromJson(row);
  }

  List<PulseIndexSnapshot> defaultSnapshots() => <PulseIndexSnapshot>[
    snapshotFixture('global_v1_2026_w52'),
    snapshotFixture('country_us_v1_2026_w52'),
  ];

  group('Social Pulse Collective Wellbeing Index & Methodology UI (H7b)', () {
    late final String bundledCatalogJson;
    late AppDatabase db;
    late InMemorySecureKeyStore identityKeyStore;
    late InMemoryPulseKeyStore pulseKeyStore;
    late FakeLocalDateClock clock;
    late PulseCatalogRepository catalogRepo;

    setUpAll(() {
      bundledCatalogJson = File('assets/pulse/catalog.json').readAsStringSync();
    });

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
      required PulseIndexRemoteDataSource indexRemote,
      FakePulseHeatmapRemoteDataSource? heatmapFake,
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
              pulseIndexRemoteDataSourceProvider.overrideWithValue(indexRemote),
              pulseHeatmapRemoteDataSourceProvider.overrideWithValue(
                heatmapFake ?? FakePulseHeatmapRemoteDataSource(),
              ),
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

    void expectNoMutedText(WidgetTester tester) {
      const legacyLightTextMuted = Color(0xFF858E9E);
      const legacyDarkTextMuted = Color(0xFF6E7787);
      for (final text in tester.widgetList<Text>(find.byType(Text))) {
        final color = text.style?.color;
        if (color == null) continue;
        expect(
          color,
          isNot(legacyLightTextMuted),
          reason: 'Text "${text.data}" uses textMuted in Light',
        );
        expect(
          color,
          isNot(legacyDarkTextMuted),
          reason: 'Text "${text.data}" uses textMuted in Dark',
        );
      }
    }

    testWidgets(
      'Device-Loss Disclosure guard redirects /pulse/methodology to /onboarding',
      (tester) async {
        final fake = FakePulseIndexRemoteDataSource(
          activeMethod: methodFixture(),
          snapshots: defaultSnapshots(),
        );
        final container = await pumpApp(
          tester,
          indexRemote: fake,
          acknowledge: false,
        );
        final router = container.read(appRouterProvider);

        router.go(AppRoutes.pulseMethodology);
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.onboarding,
        );
        expect(find.text('Start Tracking Offline'), findsOneWidget);
        expect(find.byType(PulseMethodologyScreen), findsNothing);
        expect(fake.methodFetchCount, 0);
        expect(fake.snapshotsFetchCount, 0);
      },
    );

    testWidgets(
      'loaded state renders GLOBAL/country snapshots, all dimensions, scores with 95% bands, published method, descriptions, bands explanation, and caveats',
      (tester) async {
        final method = methodFixture();
        final snapshots = defaultSnapshots();
        checksForLoadedState() {
          expect(find.text('Wellbeing Index'), findsOneWidget);
          expect(find.byType(PulseMethodologyScreen), findsOneWidget);
          expect(find.text('COLLECTIVE WELLBEING INDEX'), findsOneWidget);
          expect(find.text('Week 2026-W52'), findsOneWidget);
          expect(
            find.text('Complete UTC ISO week · Dec 21–27, 2026'),
            findsOneWidget,
          );
          expect(find.text('Weights v1'), findsAtLeastNWidgets(1));
          expect(find.byType(SbSnapshotRegionCard), findsNWidgets(2));
          expect(find.text('GLOBAL'), findsOneWidget);
          expect(find.text('United States'), findsOneWidget);
          expect(find.text('~125 contributors (rounded)'), findsOneWidget);
          expect(find.text('~20 contributors (rounded)'), findsOneWidget);
          expect(find.text('2026-W52'), findsNWidgets(2));

          final cards = tester
              .widgetList<SbSnapshotRegionCard>(
                find.byType(SbSnapshotRegionCard),
              )
              .toList(growable: false);
          expect(cards.map((card) => card.snapshot.regionCode).toList(), const [
            'GLOBAL',
            'US',
          ]);

          final globalCard = find.byType(SbSnapshotRegionCard).first;
          for (final dimension in PulseIndexDimension.values) {
            final definition = method.dimensions[dimension]!;
            expect(
              find.descendant(
                of: globalCard,
                matching: find.text(definition.label),
              ),
              findsOneWidget,
              reason: definition.label,
            );
            expect(find.text(definition.description), findsOneWidget);
          }
          expect(
            find.descendant(of: globalCard, matching: find.text('55')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: globalCard, matching: find.text('60')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: globalCard, matching: find.text('45')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: globalCard, matching: find.text('50')),
            findsOneWidget,
          );
          for (final bandLabel in const [
            '95% band 45–65',
            '95% band 45–75',
            '95% band 35–55',
            '95% band 40–60',
          ]) {
            expect(
              find.descendant(of: globalCard, matching: find.text(bandLabel)),
              findsOneWidget,
              reason: bandLabel,
            );
          }

          // Methodology section.
          expect(find.text('PUBLISHED METHOD'), findsOneWidget);
          expect(find.text('Collective Wellbeing Index'), findsOneWidget);
          expect(
            find.text('Contributor-equal · weekly UTC ISO week'),
            findsOneWidget,
          );
          expect(find.text('Named dimensions'), findsOneWidget);
          expect(find.text('Confidence bands'), findsOneWidget);
          expect(
            find.text('95% contributor-level interval, minimum 5 points wide.'),
            findsOneWidget,
          );
          expect(find.text('example: 65 [45–85]'), findsOneWidget);
          // 4 rows × 2 snapshots + the explanation example bar.
          expect(find.byType(SbConfidenceBandBar), findsNWidgets(9));
          for (final caveat in pulseIndexCaveats('v1')) {
            expect(find.text(caveat), findsOneWidget, reason: caveat);
          }
          // No sub-threshold or fabricated region rows.
          expect(find.text('ZZ'), findsNothing);
          expect(find.text('India'), findsNothing);
        }

        final fake = FakePulseIndexRemoteDataSource(
          activeMethod: method,
          // Intentionally out of GLOBAL-first order to verify UI sorting.
          snapshots: snapshots.reversed.toList(growable: false),
        );
        final container = await pumpApp(tester, indexRemote: fake);
        await openRoute(tester, container, AppRoutes.pulseMethodology);
        checksForLoadedState();
      },
    );

    testWidgets(
      'future/unknown weights_version is displayed verbatim and never relabeled',
      (tester) async {
        final fake = FakePulseIndexRemoteDataSource(
          activeMethod: methodFixture(version: 'v2-future'),
          snapshots: <PulseIndexSnapshot>[
            snapshotFixture('global_v1_2026_w52', weightsVersion: 'v2-future'),
            snapshotFixture(
              'country_us_v1_2026_w52',
              weightsVersion: 'v2-future',
            ),
          ],
        );
        final container = await pumpApp(tester, indexRemote: fake);
        await openRoute(tester, container, AppRoutes.pulseMethodology);

        expect(find.text('Weights v2-future'), findsNWidgets(4));
        expect(find.text('Weights v1'), findsNothing);
        expect(
          find.text('Weights published as version v2-future.'),
          findsOneWidget,
        );
        expect(find.text('Week 2026-W52'), findsOneWidget);
      },
    );

    testWidgets(
      'empty state shows exact copy, Retry, and keeps bundled methodology visible',
      (tester) async {
        final fake = FakePulseIndexRemoteDataSource(
          activeMethod: methodFixture(),
        );
        final container = await pumpApp(tester, indexRemote: fake);
        await openRoute(tester, container, AppRoutes.pulseMethodology);

        expect(find.text(kPulseIndexEmptyTitle), findsOneWidget);
        expect(find.text(kPulseIndexEmptyExplanation), findsOneWidget);
        expect(find.byType(SbSnapshotRegionCard), findsNothing);
        expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);

        // Bundled/loaded methodology remains readable below.
        expect(find.text('PUBLISHED METHOD'), findsOneWidget);
        expect(find.text('Named dimensions'), findsOneWidget);
        expect(find.text('Confidence bands'), findsOneWidget);
        for (final caveat in pulseIndexCaveats('v1')) {
          expect(find.text(caveat), findsOneWidget, reason: caveat);
        }

        final retry = find.widgetWithText(FilledButton, 'Retry');
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(fake.methodFetchCount, 2);
        expect(fake.snapshotsFetchCount, 2);
      },
    );

    testWidgets(
      'loading state shows skeletons with no fake numbers, bundled method, live caption, and no Retry',
      (tester) async {
        final methodCompleter = Completer<PulseIndexMethod?>();
        final snapshotsCompleter = Completer<List<PulseIndexSnapshot>>();
        final fake = FakePulseIndexRemoteDataSource()
          ..onFetchActiveMethod = (() => methodCompleter.future)
          ..onFetchLatestSnapshots = ((_) => snapshotsCompleter.future);
        final container = await pumpApp(tester, indexRemote: fake);

        unawaited(
          container.read(appRouterProvider).push(AppRoutes.pulseMethodology),
        );
        await tester.pump();
        await tester.pump();

        expect(find.text('Loading the Wellbeing Index…'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('pulse-index-loading-skeleton')),
          findsOneWidget,
        );
        // Bundled methodology renders immediately while snapshots load.
        expect(find.text('PUBLISHED METHOD'), findsOneWidget);
        expect(find.text('Named dimensions'), findsOneWidget);
        expect(find.text('Consistency'), findsOneWidget);
        expect(find.text('Confidence bands'), findsOneWidget);
        for (final caveat in pulseIndexCaveats('v1')) {
          expect(find.text(caveat), findsOneWidget, reason: caveat);
        }
        // No fake snapshot numbers and no Retry during first load.
        expect(find.byType(SbSnapshotRegionCard), findsNothing);
        expect(find.byType(SbDimensionScoreRow), findsNothing);
        expect(find.textContaining('~'), findsNothing);
        expect(find.textContaining('Week '), findsNothing);
        expect(find.widgetWithText(FilledButton, 'Retry'), findsNothing);

        final loadingCaption = find.text('Loading the Wellbeing Index…');
        final liveRegionSemantics = tester
            .widgetList<Semantics>(
              find.ancestor(
                of: loadingCaption,
                matching: find.byType(Semantics),
              ),
            )
            .where((widget) => widget.properties.liveRegion == true);
        expect(liveRegionSemantics, isNotEmpty);

        methodCompleter.complete(methodFixture());
        snapshotsCompleter.complete(defaultSnapshots());
        await tester.pumpAndSettle();

        expect(find.text('Loading the Wellbeing Index…'), findsNothing);
        expect(find.byType(SbSnapshotRegionCard), findsNWidgets(2));
        expect(find.text('Week 2026-W52'), findsOneWidget);
      },
    );

    testWidgets(
      'error state shows safe Couldn\'t load message, Retry, bundled methodology, and Retry recovers',
      (tester) async {
        const rawSecret = 'RAW_SERVER_SECRET_004';
        final fake =
            FakePulseIndexRemoteDataSource(
                activeMethod: methodFixture(),
                snapshots: defaultSnapshots(),
              )
              ..nextMethodError = const PulseException(
                PulseErrorCode.invalidPayload,
                rawSecret,
              )
              ..nextSnapshotsError = const PulseException(
                PulseErrorCode.invalidPayload,
                rawSecret,
              );
        final container = await pumpApp(tester, indexRemote: fake);
        await openRoute(tester, container, AppRoutes.pulseMethodology);

        expect(find.text(kPulseIndexErrorTitle), findsOneWidget);
        expect(find.text(kPulseIndexErrorSafeMessage), findsOneWidget);
        expect(find.textContaining(rawSecret), findsNothing);
        expect(find.byType(SbSnapshotRegionCard), findsNothing);
        expect(find.text('Named dimensions'), findsOneWidget);
        for (final caveat in pulseIndexCaveats('v1')) {
          expect(find.text(caveat), findsOneWidget, reason: caveat);
        }

        final retry = find.widgetWithText(FilledButton, 'Retry');
        expect(retry, findsOneWidget);
        expectMinSize(tester, retry, reason: 'Retry');
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        await tester.tap(retry);
        await tester.pumpAndSettle();

        expect(fake.methodFetchCount, 2);
        expect(fake.snapshotsFetchCount, 2);
        expect(find.text(kPulseIndexErrorTitle), findsNothing);
        expect(find.byType(SbSnapshotRegionCard), findsNWidgets(2));
        expect(find.text('Week 2026-W52'), findsOneWidget);
      },
    );

    testWidgets(
      'offline state shows unavailable copy, Retry, no-cached pill, bundled method and caveats with no fabricated scores',
      (tester) async {
        final fake =
            FakePulseIndexRemoteDataSource(
                activeMethod: methodFixture(),
                snapshots: defaultSnapshots(),
              )
              ..nextMethodError = const CloudUnavailableException()
              ..nextSnapshotsError = const CloudUnavailableException();
        final container = await pumpApp(tester, indexRemote: fake);
        await openRoute(tester, container, AppRoutes.pulseMethodology);

        expect(find.text(kPulseIndexOfflineTitle), findsOneWidget);
        expect(
          find.text(
            'Connect to load the latest weekly snapshots. The v1 method and '
            'caveats are bundled on this device.',
          ),
          findsOneWidget,
        );
        expect(find.text(kPulseIndexNoCachedSnapshotsPill), findsOneWidget);
        expect(
          find.text('Bundled v1 method · What this is — and is not'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Consistency · Connection · Expressed strain & hopefulness',
          ),
          findsNothing,
        );
        expect(
          find.text(
            'Consistency · Connection · Expressed strain · Agency & hopefulness',
          ),
          findsOneWidget,
        );
        for (final caveat in pulseIndexCaveats('v1')) {
          expect(find.text(caveat), findsOneWidget, reason: caveat);
        }
        expect(find.text(kPulseIndexOfflineFootnote), findsOneWidget);
        expect(find.byType(SbSnapshotRegionCard), findsNothing);
        expect(find.byType(SbDimensionScoreRow), findsNothing);
        expect(find.byType(SbConfidenceBandBar), findsNothing);
        expect(find.text('0'), findsNothing);
        expect(find.text('Week 2026-W52'), findsNothing);
        expectMinSize(
          tester,
          find.widgetWithText(FilledButton, 'Retry'),
          reason: 'Retry',
        );

        // Unavailable remote data source follows the same bundled fallback.
        final unavailableContainer = await pumpApp(
          tester,
          indexRemote: const UnavailablePulseIndexRemoteDataSource(),
        );
        await openRoute(
          tester,
          unavailableContainer,
          AppRoutes.pulseMethodology,
        );
        expect(find.text(kPulseIndexOfflineTitle), findsOneWidget);
        expect(
          find.text('Bundled v1 method · What this is — and is not'),
          findsOneWidget,
        );
        for (final caveat in pulseIndexCaveats('v1')) {
          expect(find.text(caveat), findsOneWidget, reason: caveat);
        }
        expect(find.byType(SbConfidenceBandBar), findsNothing);
      },
    );

    testWidgets(
      'Collective pulse Methodology action on /pulse navigates to /pulse/methodology',
      (tester) async {
        final fake = FakePulseIndexRemoteDataSource(
          activeMethod: methodFixture(),
          snapshots: defaultSnapshots(),
        );
        final container = await pumpApp(tester, indexRemote: fake);
        await openRoute(tester, container, AppRoutes.pulse);

        expect(find.text('Collective pulse'), findsOneWidget);
        final methodologyButton = find.widgetWithText(
          OutlinedButton,
          'Methodology',
        );
        expect(methodologyButton, findsOneWidget);
        await tester.ensureVisible(methodologyButton);
        await tester.pumpAndSettle();
        await tester.tap(methodologyButton);
        await tester.pumpAndSettle();

        expect(find.byType(PulseMethodologyScreen), findsOneWidget);
        expect(
          GoRouterState.of(tester.element(find.byType(PulseMethodologyScreen)))
              .matchedLocation,
          AppRoutes.pulseMethodology,
        );
        expect(find.text('Week 2026-W52'), findsOneWidget);
        expect(fake.snapshotsFetchCount, 1);
      },
    );

    testWidgets(
      'heatmap app bar Methodology action navigates to /pulse/methodology',
      (tester) async {
        final indexFake = FakePulseIndexRemoteDataSource(
          activeMethod: methodFixture(),
          snapshots: defaultSnapshots(),
        );
        final heatmapFake = FakePulseHeatmapRemoteDataSource()
          ..enqueueResponse(_emptyHeatmapResponse());
        final container = await pumpApp(
          tester,
          indexRemote: indexFake,
          heatmapFake: heatmapFake,
        );
        await openRoute(tester, container, AppRoutes.pulseHeatmap);

        expect(find.byType(PulseHeatmapScreen), findsOneWidget);
        final methodologyAction = find.widgetWithText(
          TextButton,
          'Methodology',
        );
        expect(methodologyAction, findsOneWidget);
        await tester.tap(methodologyAction);
        await tester.pumpAndSettle();

        expect(find.byType(PulseMethodologyScreen), findsOneWidget);
        expect(
          GoRouterState.of(tester.element(find.byType(PulseMethodologyScreen)))
              .matchedLocation,
          AppRoutes.pulseMethodology,
        );
        expect(find.text('Week 2026-W52'), findsOneWidget);
        expect(indexFake.snapshotsFetchCount, 1);
      },
    );

    testWidgets(
      're-entering /pulse/methodology triggers a fresh load',
      (tester) async {
        final fake = FakePulseIndexRemoteDataSource(
          activeMethod: methodFixture(),
          snapshots: defaultSnapshots(),
        );
        final container = await pumpApp(tester, indexRemote: fake);
        await openRoute(tester, container, AppRoutes.pulse);
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulseMethodology));
        await tester.pumpAndSettle();
        expect(fake.snapshotsFetchCount, 1);
        expect(fake.methodFetchCount, 1);
        expect(find.text('Week 2026-W52'), findsOneWidget);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(PulseMethodologyScreen), findsNothing);

        unawaited(router.push(AppRoutes.pulseMethodology));
        await tester.pumpAndSettle();
        expect(fake.snapshotsFetchCount, 2);
        expect(fake.methodFetchCount, 2);
        expect(find.text('Week 2026-W52'), findsOneWidget);
      },
    );

    testWidgets(
      'dimension rows expose merged semantics, weights pill semantics, and band bars are excluded from semantics',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          final fake = FakePulseIndexRemoteDataSource(
            activeMethod: methodFixture(),
            snapshots: defaultSnapshots(),
          );
          final container = await pumpApp(tester, indexRemote: fake);
          await openRoute(tester, container, AppRoutes.pulseMethodology);

          expect(
            find.bySemanticsLabel(
              'Connection score 60 out of 100. 95% confidence band 45 to 75.',
            ),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel(
              'Agency & hopefulness score 50 out of 100. 95% confidence band '
              '40 to 60.',
            ),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel('Published weights version v1.'),
            findsAtLeastNWidgets(1),
          );
          expect(
            find.bySemanticsLabel(
              'GLOBAL, about 125 contributors, week 2026-W52.',
            ),
            findsOneWidget,
          );
          // Each band bar is decorative and wrapped in ExcludeSemantics.
          expect(
            find.descendant(
              of: find.byType(SbConfidenceBandBar),
              matching: find.byType(ExcludeSemantics),
            ),
            findsNWidgets(9),
          );
        } finally {
          semantics.dispose();
        }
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
          'methodology renders unclipped at 2.0x across loaded/offline/empty/error ($label, ${mode.name})',
          (tester) async {
            // Loaded.
            final loadedFake = FakePulseIndexRemoteDataSource(
              activeMethod: methodFixture(),
              snapshots: defaultSnapshots(),
            );
            final loadedContainer = await pumpApp(
              tester,
              indexRemote: loadedFake,
              textScale: 2.0,
              size: size,
              themeMode: mode,
            );
            await openRoute(
              tester,
              loadedContainer,
              AppRoutes.pulseMethodology,
            );
            expect(tester.takeException(), isNull);
            expect(find.text('Week 2026-W52'), findsOneWidget);
            expect(find.byType(SbSnapshotRegionCard), findsNWidgets(2));
            expect(find.text('Weights v1'), findsAtLeastNWidgets(1));
            expectMinSize(
              tester,
              find.widgetWithIcon(IconButton, Icons.arrow_back_rounded),
              reason: 'back button',
            );
            expectNoMutedText(tester);
            expect(
              find.descendant(
                of: find.byType(SbConfidenceBandBar),
                matching: find.byType(ExcludeSemantics),
              ),
              findsWidgets,
            );

            // Offline.
            final offlineFake =
                FakePulseIndexRemoteDataSource(
                    activeMethod: methodFixture(),
                    snapshots: defaultSnapshots(),
                  )
                  ..nextMethodError = const CloudUnavailableException()
                  ..nextSnapshotsError = const CloudUnavailableException();
            final offlineContainer = await pumpApp(
              tester,
              indexRemote: offlineFake,
              textScale: 2.0,
              size: size,
              themeMode: mode,
            );
            await openRoute(
              tester,
              offlineContainer,
              AppRoutes.pulseMethodology,
            );
            expect(tester.takeException(), isNull);
            expect(find.text(kPulseIndexOfflineTitle), findsOneWidget);
            expect(
              find.text('Bundled v1 method · What this is — and is not'),
              findsOneWidget,
            );
            expectMinSize(
              tester,
              find.widgetWithText(FilledButton, 'Retry'),
              reason: 'offline Retry',
            );
            expectMinSize(
              tester,
              find.widgetWithIcon(IconButton, Icons.arrow_back_rounded),
              reason: 'back button',
            );
            expectNoMutedText(tester);

            // Empty.
            final emptyFake = FakePulseIndexRemoteDataSource(
              activeMethod: methodFixture(),
            );
            final emptyContainer = await pumpApp(
              tester,
              indexRemote: emptyFake,
              textScale: 2.0,
              size: size,
              themeMode: mode,
            );
            await openRoute(tester, emptyContainer, AppRoutes.pulseMethodology);
            expect(tester.takeException(), isNull);
            expect(find.text(kPulseIndexEmptyTitle), findsOneWidget);
            expectMinSize(
              tester,
              find.widgetWithText(FilledButton, 'Retry'),
              reason: 'empty Retry',
            );
            expectMinSize(
              tester,
              find.widgetWithIcon(IconButton, Icons.arrow_back_rounded),
              reason: 'back button',
            );
            expectNoMutedText(tester);

            // Error.
            final errorFake =
                FakePulseIndexRemoteDataSource(
                    activeMethod: methodFixture(),
                    snapshots: defaultSnapshots(),
                  )
                  ..nextMethodError = const PulseException(
                    PulseErrorCode.invalidPayload,
                    'raw detail',
                  )
                  ..nextSnapshotsError = const PulseException(
                    PulseErrorCode.invalidPayload,
                    'raw detail',
                  );
            final errorContainer = await pumpApp(
              tester,
              indexRemote: errorFake,
              textScale: 2.0,
              size: size,
              themeMode: mode,
            );
            await openRoute(tester, errorContainer, AppRoutes.pulseMethodology);
            expect(tester.takeException(), isNull);
            expect(find.text(kPulseIndexErrorTitle), findsOneWidget);
            expectMinSize(
              tester,
              find.widgetWithText(FilledButton, 'Retry'),
              reason: 'error Retry',
            );
            expectMinSize(
              tester,
              find.widgetWithIcon(IconButton, Icons.arrow_back_rounded),
              reason: 'back button',
            );
            expectNoMutedText(tester);
          },
        );
      }
    }
  });
}
