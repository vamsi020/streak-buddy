import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/pulse/application/pulse_heatmap_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_heatmap_remote_data_source.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

Map<String, Object?> _loadFixture() {
  final decoded = jsonDecode(
    File('test/fixtures/pulse_heatmap_response_vectors.json')
        .readAsStringSync(),
  );
  return (decoded as Map).cast<String, Object?>();
}

void main() {
  final fixture = _loadFixture();
  final validVectors = (fixture['valid_responses'] as List)
      .cast<Map>()
      .map((entry) => entry.cast<String, Object?>())
      .toList(growable: false);

  PulseHeatmapResponse vectorResponse(String name) {
    final vector = validVectors.firstWhere((entry) => entry['name'] == name);
    final responseJson = (vector['response'] as Map).cast<String, Object?>();
    return PulseHeatmapResponse.fromJson(responseJson);
  }

  ProviderContainer createContainer(FakePulseHeatmapRemoteDataSource fake) {
    final container = ProviderContainer(
      overrides: [pulseHeatmapRemoteDataSourceProvider.overrideWithValue(fake)],
    );
    final subscription = container.listen(
      pulseHeatmapControllerProvider,
      (_, _) {},
    );
    addTearDown(() {
      subscription.close();
      container.dispose();
    });
    return container;
  }

  group('PulseHeatmapController', () {
    test(
      'initial load transitions loading -> loaded for default 30d',
      () async {
        final fake = FakePulseHeatmapRemoteDataSource();
        final response = vectorResponse('heatmap_30d_topic_drilldown');
        fake.enqueueResponse(response);
        final container = createContainer(fake);

        final initial = container.read(pulseHeatmapControllerProvider);
        expect(initial.status, PulseHeatmapLoadStatus.loading);
        expect(initial.isLoading, isTrue);
        expect(initial.window, PulseHeatmapWindow.thirtyDays);
        expect(initial.topicId, isNull);

        await pumpEventQueue();

        final loaded = container.read(pulseHeatmapControllerProvider);
        expect(loaded.status, PulseHeatmapLoadStatus.loaded);
        expect(loaded.isLoaded, isTrue);
        expect(loaded.response, response);
        expect(fake.calls, hasLength(1));
        expect(
          fake.calls.single,
          const PulseHeatmapCall(window: PulseHeatmapWindow.thirtyDays),
        );
      },
    );

    test(
      'suppressed empty response remains loaded, never error/zero',
      () async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        final container = createContainer(fake);
        await pumpEventQueue();

        final suppressed = vectorResponse('heatmap_all_suppressed_empty');
        fake.enqueueResponse(suppressed);
        await container
            .read(pulseHeatmapControllerProvider.notifier)
            .setWindow(PulseHeatmapWindow.all);

        final state = container.read(pulseHeatmapControllerProvider);
        expect(state.status, PulseHeatmapLoadStatus.loaded);
        expect(state.isLoaded, isTrue);
        expect(state.isError, isFalse);
        expect(state.isOffline, isFalse);
        expect(state.isSuppressedEmpty, isTrue);
        expect(state.response, suppressed);
        expect(state.response!.cells, isEmpty);
        expect(state.response!.suppressedNotice, isTrue);
      },
    );

    test(
      'offline state keeps truthful placeholder and retry reloads',
      () async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueError(const CloudUnavailableException());
        final container = createContainer(fake);
        await pumpEventQueue();

        final offline = container.read(pulseHeatmapControllerProvider);
        expect(offline.status, PulseHeatmapLoadStatus.offline);
        expect(offline.isOffline, isTrue);
        expect(offline.canRetry, isTrue);
        expect(offline.errorCode, SyncErrorCode.networkUnavailable);
        expect(offline.errorMessage, isNotEmpty);
        expect(offline.response, isNull);

        final response = vectorResponse('heatmap_30d_topic_drilldown');
        fake.enqueueResponse(response);
        await container.read(pulseHeatmapControllerProvider.notifier).retry();

        final loaded = container.read(pulseHeatmapControllerProvider);
        expect(loaded.status, PulseHeatmapLoadStatus.loaded);
        expect(loaded.response, response);
        expect(fake.calls, hasLength(2));
        expect(fake.calls[1], fake.calls[0]);
      },
    );

    test('server errors map to a safe error state with retry', () async {
      const sentinel = 'SERVER_ERROR_SENTINEL_004';
      final fake = FakePulseHeatmapRemoteDataSource();
      fake.enqueueError(
        const supabase.FunctionException(
          status: 429,
          details: <String, Object?>{
            'error': <String, Object?>{
              'code': PulseErrorCode.rateLimited,
              'message': 'raw $sentinel alice@example.com',
            },
          },
        ),
      );
      final container = createContainer(fake);
      await pumpEventQueue();

      final state = container.read(pulseHeatmapControllerProvider);
      expect(state.status, PulseHeatmapLoadStatus.error);
      expect(state.isError, isTrue);
      expect(state.canRetry, isTrue);
      expect(state.errorCode, PulseErrorCode.rateLimited);
      expect(state.errorMessage, 'Rate limit exceeded. Try again later.');
      expect(state.errorMessage, isNot(contains(sentinel)));
      expect(state.response, isNull);
    });

    test(
      'window switch triggers a new request and late older response is ignored',
      () async {
        final fake = FakePulseHeatmapRemoteDataSource();
        final olderCompleter = Completer<PulseHeatmapResponse>();
        final newerCompleter = Completer<PulseHeatmapResponse>();
        fake.enqueueCompleter(olderCompleter);
        fake.enqueueCompleter(newerCompleter);
        final container = createContainer(fake);
        await pumpEventQueue();
        expect(fake.calls, hasLength(1));

        final controller = container.read(
          pulseHeatmapControllerProvider.notifier,
        );
        final switchFuture = controller.setWindow(PulseHeatmapWindow.sevenDays);

        expect(fake.calls, hasLength(2));
        expect(
          container.read(pulseHeatmapControllerProvider).window,
          PulseHeatmapWindow.sevenDays,
        );
        expect(
          container.read(pulseHeatmapControllerProvider).isLoading,
          isTrue,
        );

        final newerResponse = vectorResponse('heatmap_7d_base');
        newerCompleter.complete(newerResponse);
        await switchFuture;
        await pumpEventQueue();

        final loaded = container.read(pulseHeatmapControllerProvider);
        expect(loaded.status, PulseHeatmapLoadStatus.loaded);
        expect(loaded.window, PulseHeatmapWindow.sevenDays);
        expect(loaded.response, newerResponse);

        final olderResponse = vectorResponse('heatmap_30d_topic_drilldown');
        olderCompleter.complete(olderResponse);
        await pumpEventQueue();

        final afterLate = container.read(pulseHeatmapControllerProvider);
        expect(afterLate.status, PulseHeatmapLoadStatus.loaded);
        expect(afterLate.window, PulseHeatmapWindow.sevenDays);
        expect(afterLate.response, newerResponse);
        expect(
          fake.calls.map((call) => call.window),
          const <PulseHeatmapWindow>[
            PulseHeatmapWindow.thirtyDays,
            PulseHeatmapWindow.sevenDays,
          ],
        );
      },
    );

    test(
      'late error from superseded request cannot overwrite newer loaded state',
      () async {
        final fake = FakePulseHeatmapRemoteDataSource();
        final staleCompleter = Completer<PulseHeatmapResponse>();
        final freshCompleter = Completer<PulseHeatmapResponse>();
        fake.enqueueCompleter(staleCompleter);
        fake.enqueueCompleter(freshCompleter);
        final container = createContainer(fake);
        await pumpEventQueue();

        final controller = container.read(
          pulseHeatmapControllerProvider.notifier,
        );
        final switchFuture = controller.setWindow(PulseHeatmapWindow.sevenDays);
        final freshResponse = vectorResponse('heatmap_7d_base');
        freshCompleter.complete(freshResponse);
        await switchFuture;
        await pumpEventQueue();

        staleCompleter.completeError(const SocketException('offline'));
        await pumpEventQueue();

        final state = container.read(pulseHeatmapControllerProvider);
        expect(state.status, PulseHeatmapLoadStatus.loaded);
        expect(state.response, freshResponse);
      },
    );

    test(
      'topic switch reloads with canonical topic id and updates query',
      () async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        final container = createContainer(fake);
        await pumpEventQueue();

        final controller = container.read(
          pulseHeatmapControllerProvider.notifier,
        );
        final drilldown = vectorResponse('heatmap_30d_topic_drilldown');
        fake.enqueueResponse(drilldown);
        await controller.setTopicId('climate');

        final state = container.read(pulseHeatmapControllerProvider);
        expect(state.window, PulseHeatmapWindow.thirtyDays);
        expect(state.topicId, 'climate');
        expect(
          state.query,
          const PulseHeatmapQuery(
            window: PulseHeatmapWindow.thirtyDays,
            topicId: 'climate',
          ),
        );
        expect(state.response, drilldown);
        expect(fake.calls, hasLength(2));
        expect(
          fake.calls.last,
          const PulseHeatmapCall(
            window: PulseHeatmapWindow.thirtyDays,
            topicId: 'climate',
          ),
        );

        // Empty/whitespace topic clears the drill-down filter.
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        await controller.setTopicId('   ');
        final cleared = container.read(pulseHeatmapControllerProvider);
        expect(cleared.topicId, isNull);
        expect(fake.calls.last.topicId, isNull);
      },
    );

    test(
      'setQuery updates window and topic atomically with one request',
      () async {
        final fake = FakePulseHeatmapRemoteDataSource();
        fake.enqueueResponse(vectorResponse('heatmap_30d_topic_drilldown'));
        final container = createContainer(fake);
        await pumpEventQueue();
        expect(fake.calls, hasLength(1));

        final controller = container.read(
          pulseHeatmapControllerProvider.notifier,
        );

        // Same query is a no-op and does not issue a duplicate request.
        await controller.setQuery(window: PulseHeatmapWindow.thirtyDays);
        expect(fake.calls, hasLength(1));

        final drilldown = vectorResponse('heatmap_7d_base');
        fake.enqueueResponse(drilldown);
        await controller.setQuery(
          window: PulseHeatmapWindow.sevenDays,
          topicId: '  climate  ',
        );

        final state = container.read(pulseHeatmapControllerProvider);
        expect(state.window, PulseHeatmapWindow.sevenDays);
        expect(state.topicId, 'climate');
        expect(state.response, drilldown);
        expect(fake.calls, hasLength(2));
        expect(
          fake.calls.last,
          const PulseHeatmapCall(
            window: PulseHeatmapWindow.sevenDays,
            topicId: 'climate',
          ),
        );

        // Clearing a whitespace topic via setQuery normalizes to global.
        fake.enqueueResponse(vectorResponse('heatmap_all_suppressed_empty'));
        await controller.setQuery(
          window: PulseHeatmapWindow.all,
          topicId: '   ',
        );
        final cleared = container.read(pulseHeatmapControllerProvider);
        expect(cleared.window, PulseHeatmapWindow.all);
        expect(cleared.topicId, isNull);
        expect(fake.calls, hasLength(3));
        expect(
          fake.calls.last,
          const PulseHeatmapCall(window: PulseHeatmapWindow.all),
        );
      },
    );

    test(
      'setQuery latest selection wins over a superseded in-flight request',
      () async {
        final fake = FakePulseHeatmapRemoteDataSource();
        final initialCompleter = Completer<PulseHeatmapResponse>();
        final staleCompleter = Completer<PulseHeatmapResponse>();
        final latestCompleter = Completer<PulseHeatmapResponse>();
        fake.enqueueCompleter(initialCompleter);
        fake.enqueueCompleter(staleCompleter);
        fake.enqueueCompleter(latestCompleter);
        final container = createContainer(fake);
        await pumpEventQueue();
        expect(fake.calls, hasLength(1));

        final controller = container.read(
          pulseHeatmapControllerProvider.notifier,
        );
        final staleFuture = controller.setQuery(
          window: PulseHeatmapWindow.sevenDays,
          topicId: 'climate',
        );
        final latestFuture = controller.setQuery(
          window: PulseHeatmapWindow.all,
          topicId: 'climate',
        );
        expect(fake.calls, hasLength(3));
        expect(
          container.read(pulseHeatmapControllerProvider).isLoading,
          isTrue,
        );
        expect(
          container.read(pulseHeatmapControllerProvider).window,
          PulseHeatmapWindow.all,
        );

        final latest = vectorResponse('heatmap_all_topic_suppressed_empty');
        latestCompleter.complete(latest);
        await latestFuture;
        await pumpEventQueue();

        final stale = vectorResponse('heatmap_7d_base');
        staleCompleter.complete(stale);
        await staleFuture;
        await pumpEventQueue();

        final state = container.read(pulseHeatmapControllerProvider);
        expect(state.status, PulseHeatmapLoadStatus.loaded);
        expect(state.window, PulseHeatmapWindow.all);
        expect(state.topicId, 'climate');
        expect(state.response, latest);
      },
    );

    test('no state update or unhandled error after dispose', () async {
      final fake = FakePulseHeatmapRemoteDataSource();
      final completer = Completer<PulseHeatmapResponse>();
      fake.enqueueCompleter(completer);
      final container = ProviderContainer(
        overrides: [
          pulseHeatmapRemoteDataSourceProvider.overrideWithValue(fake),
        ],
      );
      final subscription = container.listen(
        pulseHeatmapControllerProvider,
        (_, _) {},
      );
      await pumpEventQueue();
      expect(fake.calls, hasLength(1));

      subscription.close();
      container.dispose();
      completer.complete(vectorResponse('heatmap_30d_topic_drilldown'));
      await pumpEventQueue();
      expect(fake.calls, hasLength(1));
    });
  });

  group('pulseHeatmapRemoteDataSourceProvider', () {
    test(
      'returns unavailable source when cloud config is unavailable',
      () async {
        final container = ProviderContainer(
          overrides: [
            supabaseConfigProvider.overrideWithValue(
              const SupabaseConfig(url: '', anonKey: ''),
            ),
          ],
        );
        addTearDown(container.dispose);

        final source = container.read(pulseHeatmapRemoteDataSourceProvider);
        expect(source, isA<UnavailablePulseHeatmapRemoteDataSource>());
        await expectLater(
          source.fetchHeatmap(window: PulseHeatmapWindow.sevenDays),
          throwsA(isA<CloudUnavailableException>()),
        );
      },
    );

    test('returns unavailable source when cloud config is available but client is null', () async {
      final container = ProviderContainer(
        overrides: [
          supabaseConfigProvider.overrideWithValue(
            const SupabaseConfig(
              url: 'https://example.supabase.co',
              anonKey: 'public-anon-key-placeholder',
            ),
          ),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(pulseHeatmapRemoteDataSourceProvider),
        isA<UnavailablePulseHeatmapRemoteDataSource>(),
      );
    });

    test(
      'returns Supabase source when cloud available and client present',
      () async {
        final client = supabase.SupabaseClient(
          'https://example.supabase.co',
          'public-anon-key-placeholder',
          httpClient: MockClient((request) async => throw UnimplementedError()),
          authOptions: const supabase.AuthClientOptions(
            autoRefreshToken: false,
            authFlowType: supabase.AuthFlowType.implicit,
          ),
        );
        addTearDown(client.dispose);
        final container = ProviderContainer(
          overrides: [
            supabaseConfigProvider.overrideWithValue(
              const SupabaseConfig(
                url: 'https://example.supabase.co',
                anonKey: 'public-anon-key-placeholder',
              ),
            ),
            supabaseClientProvider.overrideWithValue(client),
          ],
        );
        addTearDown(container.dispose);

        expect(
          container.read(pulseHeatmapRemoteDataSourceProvider),
          isA<SupabasePulseHeatmapRemoteDataSource>(),
        );
      },
    );

    test(
      'cloud-unavailable build resolves controller to offline state',
      () async {
        final container = ProviderContainer(
          overrides: [
            supabaseConfigProvider.overrideWithValue(
              const SupabaseConfig(url: '', anonKey: ''),
            ),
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
        final state = container.read(pulseHeatmapControllerProvider);
        expect(state.status, PulseHeatmapLoadStatus.offline);
        expect(state.errorCode, SyncErrorCode.networkUnavailable);
        expect(state.canRetry, isTrue);
      },
    );
  });

  group('pulseHeatmapTopicLabelProvider (cached catalog)', () {
    late AppDatabase db;
    late PulseCatalogRepository repo;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = PulseCatalogRepository(
        database: db,
        assetLoader: (path) => File(path).readAsString(),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('resolves canonical labels and retrofitted aliases offline', () async {
      await repo.ensureBundledCatalogSeeded();
      await repo.upsertCatalog(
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

      final container = ProviderContainer(
        overrides: [pulseCatalogRepositoryProvider.overrideWithValue(repo)],
      );
      final subscription = container.listen(
        pulseHeatmapCatalogTopicsProvider,
        (_, _) {},
      );
      addTearDown(() {
        subscription.close();
        container.dispose();
      });

      await pumpEventQueue();

      expect(
        container.read(pulseHeatmapTopicLabelProvider('climate')),
        'Climate & Environment',
      );
      expect(
        container.read(pulseHeatmapTopicLabelProvider('technology')),
        'Technology',
      );
      expect(
        container.read(pulseHeatmapTopicLabelProvider('digital-wellness')),
        'Technology',
      );
      expect(
        container.read(pulseHeatmapTopicLabelProvider('unknown-topic')),
        'unknown-topic',
      );
    });
  });
}
