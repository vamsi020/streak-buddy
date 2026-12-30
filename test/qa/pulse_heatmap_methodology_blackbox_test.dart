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
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_heatmap_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_index_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_heatmap_remote_data_source.dart';
import 'package:streak_buddy/features/pulse/data/pulse_index_remote_data_source.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';

// ---------------------------------------------------------------------------
// Fixture + fake helpers (all expected values come from spec 004, the approved
// design handoff, ADR 010/011/016, and test/fixtures/*.json).
// ---------------------------------------------------------------------------

Map<String, Object?> _deepCopy(Object? value) =>
    _asObjectMap(jsonDecode(jsonEncode(value)));

Object? _normalize(Object? value) {
  if (value is Map) {
    return <String, Object?>{
      for (final entry in value.entries)
        entry.key.toString(): _normalize(entry.value),
    };
  }
  if (value is List) {
    return value.map(_normalize).toList();
  }
  return value;
}

Map<String, Object?> _asObjectMap(Object? value) =>
    (_normalize(value) as Map).cast<String, Object?>();

class _HeatmapCall {
  const _HeatmapCall(this.window, this.topicId);

  final PulseHeatmapWindow window;
  final String? topicId;

  @override
  String toString() => 'window=${window.wireValue}, topicId=$topicId';
}

class _RecordingHeatmapSource implements PulseHeatmapRemoteDataSource {
  _RecordingHeatmapSource(this._handler);

  final FutureOr<PulseHeatmapResponse> Function(
    PulseHeatmapWindow window,
    String? topicId,
  )
  _handler;

  final List<_HeatmapCall> calls = <_HeatmapCall>[];

  @override
  Future<PulseHeatmapResponse> fetchHeatmap({
    required PulseHeatmapWindow window,
    String? topicId,
  }) async {
    calls.add(_HeatmapCall(window, topicId));
    return Future<PulseHeatmapResponse>.value(_handler(window, topicId));
  }
}

class _RecordingIndexSource implements PulseIndexRemoteDataSource {
  _RecordingIndexSource({this.methodHandler, this.snapshotsHandler});

  final FutureOr<PulseIndexMethod?> Function()? methodHandler;
  final FutureOr<List<PulseIndexSnapshot>> Function()? snapshotsHandler;

  int methodCalls = 0;
  int snapshotCalls = 0;

  @override
  Future<PulseIndexMethod?> fetchActiveMethod() async {
    methodCalls++;
    final handler = methodHandler;
    if (handler == null) return null;
    return Future<PulseIndexMethod?>.value(handler());
  }

  @override
  Future<List<PulseIndexSnapshot>> fetchLatestSnapshots({
    int limit = 20,
  }) async {
    snapshotCalls++;
    final handler = snapshotsHandler;
    if (handler == null) return const <PulseIndexSnapshot>[];
    return List<PulseIndexSnapshot>.of(await Future.value(handler()));
  }
}

// ---------------------------------------------------------------------------
// Spec/design exact copy assertions.
// ---------------------------------------------------------------------------

const List<String> _privacyLegendCopy = <String>[
  'Approximate location from your IP region',
  'VPN or proxy may shift your region',
  'Only regions with 20+ distinct contributors',
  'Counts rounded to the nearest 5',
  'No raw IP is stored or logged',
];

const String _suppressedCopy = 'Not enough contributors yet in this region';

void _expectPrivacyLegendVisible() {
  for (final line in _privacyLegendCopy) {
    expect(
      find.text(line, findRichText: true),
      findsWidgets,
      reason: 'Privacy legend must be persistently visible: "$line"',
    );
  }
}

void _expectNoSuppressedZeroCell() {
  expect(find.textContaining(RegExp(r'~0\b')), findsNothing);
  expect(
    find.textContaining(RegExp(r'(^|[^0-9])0 contributors')),
    findsNothing,
  );
}

Future<void> _expectMinTapTarget(
  WidgetTester tester,
  Finder finder, {
  required String label,
}) async {
  final size = tester.getSize(finder);
  expect(
    size.height,
    greaterThanOrEqualTo(48),
    reason: '$label height must be >= 48dp, got ${size.height}',
  );
  expect(
    size.width,
    greaterThanOrEqualTo(48),
    reason: '$label width must be >= 48dp, got ${size.width}',
  );
}

Finder _tapTargetAncestor(Finder label) => find.ancestor(
  of: label,
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is ButtonStyleButton ||
        widget is InkResponse ||
        widget is RawMaterialButton ||
        widget is IconButton,
  ),
);

void main() {
  late final Map<String, Object?> heatmapVectors;
  late final Map<String, Object?> indexVectors;
  late final String bundledCatalogJson;

  late AppDatabase db;
  late InMemorySecureKeyStore identityKeyStore;
  late InMemoryPulseKeyStore pulseKeyStore;
  late FakeLocalDateClock clock;
  late PulseCatalogRepository catalogRepo;

  setUpAll(() {
    heatmapVectors = _asObjectMap(
      jsonDecode(
        File('test/fixtures/pulse_heatmap_response_vectors.json')
            .readAsStringSync(),
      ),
    );
    indexVectors = _asObjectMap(
      jsonDecode(
        File('test/fixtures/pulse_index_vectors.json').readAsStringSync(),
      ),
    );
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

  Map<String, Object?> heatmapResponseRaw(String name) {
    final valid = (heatmapVectors['valid_responses'] as List)
        .cast<Map<String, Object?>>();
    final entry = valid.firstWhere((item) => item['name'] == name);
    return _deepCopy(entry['response']);
  }

  PulseHeatmapResponse heatmapResponse(String name) =>
      PulseHeatmapResponse.fromJson(heatmapResponseRaw(name));

  PulseHeatmapResponse heatmapResponseMutated(
    String name,
    void Function(Map<String, Object?> raw) mutate,
  ) {
    final raw = heatmapResponseRaw(name);
    mutate(raw);
    return PulseHeatmapResponse.fromJson(_asObjectMap(raw));
  }

  PulseIndexMethod fixtureIndexMethod() =>
      PulseIndexMethod.fromJson(_asObjectMap(indexVectors['method_v1']));

  List<PulseIndexSnapshot> fixtureIndexSnapshots({
    String? overrideWeightsVersion,
  }) {
    final snapshotVectors = indexVectors['snapshot_vectors'] as Map;
    final rows = (snapshotVectors['valid'] as List)
        .cast<Map<String, Object?>>();
    return rows.map((entry) {
      final row = _deepCopy(entry['row']);
      if (overrideWeightsVersion != null) {
        row['weights_version'] = overrideWeightsVersion;
      }
      return PulseIndexSnapshot.fromJson(_asObjectMap(row));
    }).toList();
  }

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    bool acknowledge = true,
    double textScale = 1.0,
    Size size = const Size(390, 844),
    ThemeMode themeMode = ThemeMode.light,
    PulseHeatmapRemoteDataSource? heatmapSource,
    PulseIndexRemoteDataSource? indexSource,
    String? catalogJson,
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

    final repo = catalogJson == null
        ? catalogRepo
        : PulseCatalogRepository(
            database: db,
            assetLoader: (_) async => catalogJson,
          );

    late ProviderContainer container;
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: KeyedSubtree(
          key: UniqueKey(),
          child: ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              secureKeyStoreProvider.overrideWithValue(identityKeyStore),
              pulseKeyStoreProvider.overrideWithValue(pulseKeyStore),
              localDateClockProvider.overrideWithValue(clock),
              pulseCatalogRepositoryProvider.overrideWithValue(repo),
              supabaseConfigProvider.overrideWithValue(
                const SupabaseConfig(url: '', anonKey: ''),
              ),
              supabaseClientProvider.overrideWithValue(null),
              if (heatmapSource != null)
                pulseHeatmapRemoteDataSourceProvider.overrideWithValue(
                  heatmapSource,
                ),
              if (indexSource != null)
                pulseIndexRemoteDataSourceProvider.overrideWithValue(
                  indexSource,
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

  group('Spec 004 — Device-Loss Disclosure guard', () {
    testWidgets(
      'redirects /pulse/heatmap, drill-down, and methodology to /onboarding',
      (tester) async {
        final container = await pumpApp(tester, acknowledge: false);
        final router = container.read(appRouterProvider);

        for (final route in const [
          '/pulse/heatmap',
          '/pulse/heatmap/climate',
          '/pulse/methodology',
        ]) {
          unawaited(router.push(route));
          await tester.pumpAndSettle();
          expect(
            find.text('Start Tracking Offline'),
            findsOneWidget,
            reason:
                'Unacknowledged disclosure must redirect $route to onboarding',
          );
        }
      },
    );
  });

  group('Spec 004 — Global heatmap', () {
    testWidgets(
      'renders fixture cells with rounded counts, labels, heat levels, freshness cue, and persistent privacy legend',
      (tester) async {
        final source = _RecordingHeatmapSource((window, topicId) {
          expect(topicId, isNull);
          return window == PulseHeatmapWindow.thirtyDays
              ? heatmapResponse('heatmap_30d_topic_drilldown')
              : heatmapResponse('heatmap_7d_base');
        });
        final container = await pumpApp(tester, heatmapSource: source);
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulseHeatmap));
        await tester.pumpAndSettle();

        expect(source.calls, isNotEmpty);
        expect(source.calls.first.window, PulseHeatmapWindow.thirtyDays);
        expect(source.calls.first.topicId, isNull);

        // Screen chrome + heat scale legend.
        expect(find.text('Global heatmap'), findsOneWidget);
        expect(find.text('7d'), findsOneWidget);
        expect(find.text('30d'), findsOneWidget);
        expect(find.text('All'), findsOneWidget);
        expect(find.text('Higher = more rounded writings'), findsOneWidget);
        expect(find.textContaining('L1'), findsWidgets);
        expect(find.textContaining('L5'), findsWidgets);
        // Level names are encoded beyond color.
        expect(find.textContaining('High', findRichText: true), findsWidgets);

        // Freshness cue derived from generated_at 2026-12-30T12:00:00.250Z.
        expect(find.textContaining('Updated 12:00 UTC'), findsOneWidget);

        // Ranked cells + rounded counts + human-readable labels/topic labels.
        expect(find.text('#1'), findsOneWidget);
        expect(
          find.textContaining('~30 contributors · ~30 writings'),
          findsWidgets,
        );
        expect(
          find.textContaining('~25 contributors · ~30 writings'),
          findsWidgets,
        );
        expect(find.text('Maharashtra'), findsWidgets);
        expect(find.text('Other areas in India'), findsWidgets);
        expect(
          find.textContaining('Climate & Environment', findRichText: true),
          findsWidgets,
        );
        expect(find.textContaining('Region', findRichText: true), findsWidgets);
        expect(
          find.textContaining('Country remainder', findRichText: true),
          findsWidgets,
        );

        // Heat levels `L#` and textual level names are exposed, not color-only.
        expect(find.textContaining('L4', findRichText: true), findsWidgets);

        _expectPrivacyLegendVisible();
        _expectNoSuppressedZeroCell();
      },
    );

    testWidgets(
      'window switch issues a new request with selected window and updates displayed data',
      (tester) async {
        final source = _RecordingHeatmapSource((window, topicId) {
          if (window == PulseHeatmapWindow.sevenDays) {
            return heatmapResponse('heatmap_7d_base');
          }
          if (window == PulseHeatmapWindow.thirtyDays) {
            return heatmapResponse('heatmap_30d_topic_drilldown');
          }
          return heatmapResponse('heatmap_all_suppressed_empty');
        });
        final container = await pumpApp(tester, heatmapSource: source);
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulseHeatmap));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('~30 contributors · ~30 writings'),
          findsWidgets,
        );
        expect(
          find.textContaining('~25 contributors · ~25 writings'),
          findsNothing,
        );

        await tester.tap(find.text('7d'));
        await tester.pumpAndSettle();
        expect(source.calls.last.window, PulseHeatmapWindow.sevenDays);
        expect(
          find.textContaining('~25 contributors · ~25 writings'),
          findsWidgets,
        );
        expect(
          find.textContaining('~25 contributors · ~30 writings'),
          findsNothing,
        );
        expect(
          find.textContaining('~30 contributors · ~30 writings'),
          findsNothing,
        );

        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();
        expect(source.calls.last.window, PulseHeatmapWindow.all);
        expect(find.text(_suppressedCopy), findsOneWidget);
      },
    );

    testWidgets(
      'suppressed/empty response renders exact copy, never 0, Try All time, and legend',
      (tester) async {
        final empty7d = heatmapResponseMutated(
          'heatmap_all_suppressed_empty',
          (raw) => raw['window'] = '7d',
        );
        final source = _RecordingHeatmapSource((window, topicId) {
          if (window == PulseHeatmapWindow.sevenDays) {
            return empty7d;
          }
          if (window == PulseHeatmapWindow.all) {
            return heatmapResponse('heatmap_all_suppressed_empty');
          }
          return heatmapResponse('heatmap_30d_topic_drilldown');
        });
        final container = await pumpApp(tester, heatmapSource: source);
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulseHeatmap));
        await tester.pumpAndSettle();

        await tester.tap(find.text('7d'));
        await tester.pumpAndSettle();

        expect(find.text(_suppressedCopy), findsOneWidget);
        expect(find.text('Try All time'), findsOneWidget);
        _expectNoSuppressedZeroCell();
        _expectPrivacyLegendVisible();

        final callsBeforeTryAllTime = source.calls.length;
        await tester.ensureVisible(find.text('Try All time'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Try All time'));
        await tester.pumpAndSettle();
        expect(source.calls.length, greaterThan(callsBeforeTryAllTime));
        expect(source.calls.last.window, PulseHeatmapWindow.all);
        expect(find.text(_suppressedCopy), findsOneWidget);
      },
    );

    testWidgets(
      'mixed suppression (suppressed_notice true with cells) shows cells plus exact-copy banner',
      (tester) async {
        final mixed = heatmapResponseMutated('heatmap_7d_base', (raw) {
          raw['suppressed_notice'] = true;
          raw['window'] = '30d';
          for (final cell in (raw['cells'] as List)) {
            (cell as Map<String, Object?>)['period_key'] = '30d';
          }
        });
        final source = _RecordingHeatmapSource((window, topicId) => mixed);
        final container = await pumpApp(tester, heatmapSource: source);
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulseHeatmap));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('~20 contributors · ~20 writings'),
          findsWidgets,
        );
        expect(find.text(_suppressedCopy), findsOneWidget);
        _expectNoSuppressedZeroCell();
        _expectPrivacyLegendVisible();
      },
    );

    testWidgets(
      'offline/unavailable (no Supabase config/client) shows truthful placeholder, Retry, legend, and no cached counts/timestamp',
      (tester) async {
        final container = await pumpApp(tester);
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulseHeatmap));
        await tester.pumpAndSettle();

        expect(find.text('Retry'), findsOneWidget);
        expect(find.text("You're offline"), findsOneWidget);
        expect(find.text('No cached snapshot on this device'), findsOneWidget);
        expect(find.textContaining('Updated'), findsNothing);
        expect(find.textContaining('~'), findsNothing);
        _expectNoSuppressedZeroCell();
        _expectPrivacyLegendVisible();
      },
    );
  });

  group('Spec 004 — Topic drill-down', () {
    testWidgets(
      'renders canonical topic label, 12-week numeric trend, top regions with remainder, and back wiring',
      (tester) async {
        final source = _RecordingHeatmapSource((window, topicId) {
          if (topicId == 'climate') {
            return heatmapResponse('heatmap_30d_topic_drilldown');
          }
          return heatmapResponse('heatmap_30d_topic_drilldown');
        });
        final container = await pumpApp(tester, heatmapSource: source);
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulseHeatmap));
        await tester.pumpAndSettle();

        // Scroll the ranked list so the cell is above the pinned privacy
        // legend, then tap it to enter the drill-down.
        final cellFinder = find
            .textContaining('~25 contributors · ~30 writings')
            .first;
        await tester.ensureVisible(cellFinder);
        await tester.pumpAndSettle();
        await tester.tap(cellFinder);
        await tester.pumpAndSettle();

        expect(source.calls.last.topicId, 'climate');
        expect(source.calls.last.window, PulseHeatmapWindow.thirtyDays);

        expect(find.text('Topic trends'), findsOneWidget);
        expect(
          find.text('Climate & Environment', findRichText: true),
          findsWidgets,
        );
        expect(
          find.textContaining('Canonical topic · last 12 complete ISO weeks'),
          findsOneWidget,
        );
        expect(find.textContaining('k ≥ 20'), findsWidgets);

        expect(find.text('Writings trend'), findsOneWidget);
        expect(find.text('2026 · rounded to 5'), findsOneWidget);
        expect(find.text('W39'), findsOneWidget);
        expect(find.text('W44'), findsOneWidget);
        expect(find.text('W50'), findsOneWidget);
        expect(find.text('W51'), findsNothing);
        expect(find.text('35'), findsWidgets);
        expect(
          find.text('Complete UTC ISO weeks · k ≥ 20 every week'),
          findsOneWidget,
        );

        expect(find.text('Top regions'), findsOneWidget);
        expect(find.text('30d · k ≥ 20 · rounded to 5'), findsOneWidget);
        expect(find.text('Maharashtra'), findsWidgets);
        expect(find.text('Other areas in India'), findsWidgets);
        expect(
          find.textContaining('Remainder', findRichText: true),
          findsWidgets,
        );
        expect(
          find.textContaining('~25 contributors · ~30 writings'),
          findsWidgets,
        );
        expect(
          find.textContaining('~30 contributors · ~30 writings'),
          findsWidgets,
        );

        _expectPrivacyLegendVisible();
        _expectNoSuppressedZeroCell();

        // Back returns to /pulse/heatmap.
        await tester.tap(find.byTooltip('Back').first);
        await tester.pumpAndSettle();
        expect(find.text('Global heatmap'), findsOneWidget);
        expect(find.text('Topic trends'), findsNothing);
      },
    );

    testWidgets(
      'drill-down deep link respects window query and resolves retired alias to canonical label',
      (tester) async {
        final catalog = _asObjectMap(jsonDecode(bundledCatalogJson));
        final topics = (catalog['topics'] as List).cast<Map<String, Object?>>();
        topics.add(<String, Object?>{
          'id': 'old-climate-v1',
          'label': 'Old Climate',
          'description': 'Retired alias',
          'active': false,
          'alias_of': 'climate',
          'version': 1,
          'synced_at': '2026-12-30T00:00:00.000Z',
        });
        final source = _RecordingHeatmapSource((window, topicId) {
          return heatmapResponse('heatmap_30d_topic_drilldown');
        });
        final container = await pumpApp(
          tester,
          heatmapSource: source,
          catalogJson: jsonEncode(catalog),
        );
        final router = container.read(appRouterProvider);

        unawaited(router.push('/pulse/heatmap/old-climate-v1?window=30d'));
        await tester.pumpAndSettle();

        expect(source.calls.last.window, PulseHeatmapWindow.thirtyDays);
        expect(
          find.text('Climate & Environment', findRichText: true),
          findsWidgets,
        );
        expect(find.text('Old Climate'), findsNothing);
        expect(find.textContaining('Writings trend'), findsOneWidget);
      },
    );

    testWidgets(
      'suppressed drill-down shows exact copy, Try All time, no 0, and keeps legend',
      (tester) async {
        final source = _RecordingHeatmapSource((window, topicId) {
          return heatmapResponse('heatmap_all_topic_suppressed_empty');
        });
        final container = await pumpApp(tester, heatmapSource: source);
        final router = container.read(appRouterProvider);

        unawaited(router.push('/pulse/heatmap/climate?window=all'));
        await tester.pumpAndSettle();

        expect(source.calls.last.topicId, 'climate');
        expect(source.calls.last.window, PulseHeatmapWindow.all);
        expect(find.text(_suppressedCopy), findsOneWidget);
        expect(
          find.textContaining(
            'Topic trends appear only once at least 20 distinct contributors have shared in a region for the selected window.',
          ),
          findsOneWidget,
        );
        expect(find.text('Try All time'), findsOneWidget);
        expect(
          find.text('Climate & Environment', findRichText: true),
          findsWidgets,
        );
        _expectNoSuppressedZeroCell();
        _expectPrivacyLegendVisible();
      },
    );
  });

  group('Spec 004 — Pulse entry card and Collective Wellbeing Index / Methodology', () {
    testWidgets(
      '/pulse Collective pulse entry card navigates to Heatmap and Methodology',
      (tester) async {
        final heatmapSource = _RecordingHeatmapSource(
          (window, topicId) => heatmapResponse('heatmap_30d_topic_drilldown'),
        );
        final indexSource = _RecordingIndexSource(
          methodHandler: fixtureIndexMethod,
          snapshotsHandler: fixtureIndexSnapshots,
        );
        final container = await pumpApp(
          tester,
          heatmapSource: heatmapSource,
          indexSource: indexSource,
        );
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulse));
        await tester.pumpAndSettle();

        expect(find.text('Collective pulse'), findsOneWidget);
        expect(find.textContaining('20+ distinct contributors'), findsWidgets);
        expect(find.text('Heatmap'), findsOneWidget);
        expect(find.text('Methodology'), findsOneWidget);

        await tester.tap(find.text('Heatmap'));
        await tester.pumpAndSettle();
        expect(find.text('Global heatmap'), findsOneWidget);
        expect(find.text('Collective pulse'), findsNothing);

        router.go(AppRoutes.pulse);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Methodology'));
        await tester.pumpAndSettle();
        expect(find.text('Week 2026-W52'), findsWidgets);
        expect(find.text('Global heatmap'), findsNothing);
      },
    );

    testWidgets(
      'loaded methodology renders dimensions, weights version, scores + 95% bands, confidence explanation, caveats, and GLOBAL first',
      (tester) async {
        final indexSource = _RecordingIndexSource(
          methodHandler: fixtureIndexMethod,
          snapshotsHandler: fixtureIndexSnapshots,
        );
        final container = await pumpApp(tester, indexSource: indexSource);
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulseMethodology));
        await tester.pumpAndSettle();

        expect(indexSource.methodCalls, greaterThan(0));
        expect(indexSource.snapshotCalls, greaterThan(0));

        expect(find.text('Week 2026-W52'), findsWidgets);
        expect(
          find.text(
            'Complete UTC ISO week · Dec 21–27, 2026',
            findRichText: true,
          ),
          findsWidgets,
        );
        expect(find.text('Weights v1'), findsWidgets);

        // All four named dimensions.
        for (final name in const [
          'Consistency',
          'Connection',
          'Expressed strain',
          'Agency & hopefulness',
        ]) {
          expect(find.text(name), findsWidgets, reason: 'dimension $name');
        }

        // Explicit scores and `95% band low–high` per fixture snapshot.
        for (final band in const [
          '95% band 45–65',
          '95% band 45–75',
          '95% band 35–55',
          '95% band 40–60',
          '95% band 30–70',
          '95% band 20–50',
          '95% band 10–20',
        ]) {
          expect(
            find.textContaining(band),
            findsWidgets,
            reason: 'methodology must render $band',
          );
        }

        // Explicit score numerals (GLOBAL: 55/60/45/50; US: 50/50/35/15).
        expect(find.text('55'), findsWidgets);
        expect(find.text('60'), findsWidgets);
        expect(find.text('35'), findsWidgets);
        expect(find.text('15'), findsWidgets);

        // Confidence band explanation.
        expect(
          find.textContaining(
            '95% contributor-level interval, minimum 5 points wide',
          ),
          findsWidgets,
        );

        // Non-diagnostic caveats.
        expect(
          find.text(
            'Self-selected sample of Streak Buddy users — not a prevalence estimate.',
            findRichText: true,
          ),
          findsWidgets,
        );
        expect(
          find.text('Not a diagnosis or clinical advice.', findRichText: true),
          findsWidgets,
        );
        expect(
          find.text(
            'No individual scores. Regions need 20+ distinct contributors.',
            findRichText: true,
          ),
          findsWidgets,
        );
        expect(
          find.text(
            'Scores 0–100, rounded to nearest 5, with 95% bands.',
            findRichText: true,
          ),
          findsWidgets,
        );
        expect(
          find.textContaining('Weights published as version'),
          findsWidgets,
        );

        // GLOBAL first, followed by qualifying country rows only.
        expect(find.text('GLOBAL'), findsWidgets);
        expect(find.text('United States'), findsWidgets);
        final globalY = tester.getTopLeft(find.text('GLOBAL').first).dy;
        final countryY = tester.getTopLeft(find.text('United States').first).dy;
        expect(globalY, lessThan(countryY));

        // Contributor count rendering from fixture (125 GLOBAL, 20 US).
        expect(find.textContaining('125'), findsWidgets);
        expect(find.textContaining('20'), findsWidgets);
      },
    );

    testWidgets(
      'unknown future weights_version is displayed verbatim and never relabeled as v1',
      (tester) async {
        const futureVersion = 'v9-future';
        final methodMap = _deepCopy(indexVectors['method_v1']);
        methodMap['version'] = futureVersion;
        final method = PulseIndexMethod.fromJson(_asObjectMap(methodMap));
        final indexSource = _RecordingIndexSource(
          methodHandler: () => method,
          snapshotsHandler: () =>
              fixtureIndexSnapshots(overrideWeightsVersion: futureVersion),
        );
        final container = await pumpApp(tester, indexSource: indexSource);
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulseMethodology));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Weights $futureVersion', findRichText: true),
          findsWidgets,
        );
        expect(find.textContaining(futureVersion), findsWidgets);
        expect(find.text('Weights v1', findRichText: true), findsNothing);
      },
    );

    testWidgets(
      'methodology offline/unavailable shows unavailable card, Retry, bundled v1 dimensions + caveats, and no fabricated scores',
      (tester) async {
        final container = await pumpApp(tester);
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulseMethodology));
        await tester.pumpAndSettle();

        expect(find.text('Wellbeing Index unavailable'), findsWidgets);
        expect(find.text('No cached snapshots on this device'), findsWidgets);
        expect(find.text('Retry'), findsOneWidget);
        expect(
          find.textContaining(
            'Connect to load the latest weekly snapshots. The v1 method and caveats are bundled on this device.',
          ),
          findsWidgets,
        );
        expect(find.textContaining('Bundled v1 method'), findsWidgets);
        expect(
          find.text('Scores and bands load only when online.'),
          findsWidgets,
        );

        for (final name in const [
          'Consistency',
          'Connection',
          'Expressed strain',
          'Agency & hopefulness',
        ]) {
          expect(
            find.textContaining(name, findRichText: true),
            findsWidgets,
            reason: 'bundled dimension $name',
          );
        }
        expect(
          find.text(
            'Self-selected sample of Streak Buddy users — not a prevalence estimate.',
            findRichText: true,
          ),
          findsWidgets,
        );
        expect(
          find.text('Not a diagnosis or clinical advice.', findRichText: true),
          findsWidgets,
        );

        // No cached/fabricated snapshot rows or score bands.
        expect(find.text('GLOBAL'), findsNothing);
        expect(find.textContaining('95% band '), findsNothing);
        _expectNoSuppressedZeroCell();
      },
    );

    testWidgets(
      'methodology empty state shows exact empty copy + explanation + Retry and keeps methodology visible',
      (tester) async {
        final indexSource = _RecordingIndexSource(
          methodHandler: fixtureIndexMethod,
          snapshotsHandler: () => const <PulseIndexSnapshot>[],
        );
        final container = await pumpApp(tester, indexSource: indexSource);
        final router = container.read(appRouterProvider);

        unawaited(router.push(AppRoutes.pulseMethodology));
        await tester.pumpAndSettle();

        expect(
          find.text('No Wellbeing Index snapshots published yet'),
          findsWidgets,
        );
        expect(
          find.textContaining(
            'Snapshots appear once a complete UTC ISO week reaches at least 20 distinct contributors.',
          ),
          findsWidgets,
        );
        expect(find.text('Retry'), findsOneWidget);
        for (final name in const [
          'Consistency',
          'Connection',
          'Expressed strain',
          'Agency & hopefulness',
        ]) {
          expect(find.text(name), findsWidgets);
        }
        expect(find.text('GLOBAL'), findsNothing);
        _expectNoSuppressedZeroCell();
      },
    );
  });

  group('Spec 004 — Accessibility smoke at 2.0x text scaling', () {
    for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
      for (final entry in <String, Size>{
        'compact': const Size(390, 844),
        'wide': const Size(1024, 960),
      }.entries) {
        testWidgets(
          '${mode.name} ${entry.key}: heatmap/drilldown/methodology loaded + offline render unclipped with >=48dp targets',
          (tester) async {
            final heatmapSource = _RecordingHeatmapSource((window, topicId) {
              if (topicId != null) {
                return heatmapResponse('heatmap_30d_topic_drilldown');
              }
              return heatmapResponse('heatmap_30d_topic_drilldown');
            });
            final indexSource = _RecordingIndexSource(
              methodHandler: fixtureIndexMethod,
              snapshotsHandler: fixtureIndexSnapshots,
            );

            // Loaded screens.
            final container = await pumpApp(
              tester,
              textScale: 2.0,
              size: entry.value,
              themeMode: mode,
              heatmapSource: heatmapSource,
              indexSource: indexSource,
            );
            final router = container.read(appRouterProvider);

            unawaited(router.push(AppRoutes.pulseHeatmap));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            _expectPrivacyLegendVisible();
            final windowSelector = find.byType(
              SegmentedButton<PulseHeatmapWindow>,
            );
            expect(windowSelector, findsOneWidget);
            await _expectMinTapTarget(
              tester,
              windowSelector,
              label: 'window selector',
            );
            await _expectMinTapTarget(
              tester,
              _tapTargetAncestor(find.text('30d')).first,
              label: '30d window segment',
            );

            await tester.tap(find.byTooltip('Back').first);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            unawaited(router.push('/pulse/heatmap/climate?window=30d'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            _expectPrivacyLegendVisible();
            await _expectMinTapTarget(
              tester,
              _tapTargetAncestor(find.byTooltip('Back').first).first,
              label: 'drill-down back',
            );

            unawaited(router.push(AppRoutes.pulseMethodology));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.text('Weights v1'), findsWidgets);

            // Offline heatmap and methodology (no config/client => unavailable).
            final offlineContainer = await pumpApp(
              tester,
              textScale: 2.0,
              size: entry.value,
              themeMode: mode,
            );
            final offlineRouter = offlineContainer.read(appRouterProvider);

            unawaited(offlineRouter.push(AppRoutes.pulseHeatmap));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            _expectPrivacyLegendVisible();
            await _expectMinTapTarget(
              tester,
              _tapTargetAncestor(find.text('Retry')).first,
              label: 'offline heatmap Retry',
            );

            unawaited(offlineRouter.push('/pulse/heatmap/climate?window=30d'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            _expectPrivacyLegendVisible();

            unawaited(offlineRouter.push(AppRoutes.pulseMethodology));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.text('Wellbeing Index unavailable'), findsWidgets);
            await _expectMinTapTarget(
              tester,
              _tapTargetAncestor(find.text('Retry')).first,
              label: 'offline methodology Retry',
            );
          },
        );
      }
    }
  });
}
