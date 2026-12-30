import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/pulse/application/pulse_index_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_index_remote_data_source.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

Map<String, Object?> _loadFixture() {
  final decoded = jsonDecode(
    File('test/fixtures/pulse_index_vectors.json').readAsStringSync(),
  );
  return (decoded as Map).cast<String, Object?>();
}

Map<String, Object?> _deepCopyMap(Object? value) {
  final decoded = jsonDecode(jsonEncode(value));
  return (decoded as Map).cast<String, Object?>();
}

supabase.SupabaseClient _clientFor(http.Client httpClient) {
  return supabase.SupabaseClient(
    'https://example.supabase.co',
    'public-anon-key-placeholder',
    httpClient: httpClient,
    authOptions: const supabase.AuthClientOptions(
      autoRefreshToken: false,
      authFlowType: supabase.AuthFlowType.implicit,
    ),
  );
}

http.Response _jsonResponse(
  Object? body, {
  int status = 200,
  http.BaseRequest? request,
}) {
  return http.Response(
    jsonEncode(body),
    status,
    request: request,
    headers: <String, String>{'content-type': 'application/json'},
  );
}

PulseIndexMethod _methodWithVersion(
  Map<String, Object?> methodFixture,
  String version,
) {
  final row = _deepCopyMap(methodFixture);
  row['version'] = version;
  return PulseIndexMethod.fromJson(row);
}

Map<String, Object?> _snapshotRow({
  required String id,
  required String periodKey,
  required String regionCode,
}) {
  final fixture = _loadFixture();
  final snapshotVectors = (fixture['snapshot_vectors'] as Map)
      .cast<String, Object?>();
  final validRows = (snapshotVectors['valid'] as List)
      .cast<Map>()
      .map((entry) => (entry['row'] as Map).cast<String, Object?>())
      .toList(growable: false);
  final row = _deepCopyMap(validRows.first);
  row['id'] = id;
  row['period_key'] = periodKey;
  row['region_code'] = regionCode;
  return row;
}

Future<PulseIndexDataState> _loadState(ProviderContainer container) async {
  container.read(pulseIndexControllerProvider);
  final controller = container.read(pulseIndexControllerProvider.notifier);
  await controller.load();
  return container.read(pulseIndexControllerProvider);
}

void main() {
  final fixture = _loadFixture();
  final methodFixture = (fixture['method_v1'] as Map).cast<String, Object?>();
  final snapshotVectors = (fixture['snapshot_vectors'] as Map)
      .cast<String, Object?>();
  final validSnapshotRows = (snapshotVectors['valid'] as List)
      .cast<Map>()
      .map((entry) => (entry['row'] as Map).cast<String, Object?>())
      .toList(growable: false);
  final fixtureSnapshots = validSnapshotRows
      .map(PulseIndexSnapshot.fromJson)
      .toList(growable: false);

  group('SupabasePulseIndexRemoteDataSource', () {
    test(
      'fetchActiveMethod parses fixture row and issues active/latest query',
      () async {
        http.Request? captured;
        final client = _clientFor(
          MockClient((request) async {
            captured = request;
            return _jsonResponse(<Object?>[methodFixture], request: request);
          }),
        );
        addTearDown(client.dispose);

        final source = SupabasePulseIndexRemoteDataSource(client);
        final method = await source.fetchActiveMethod();

        expect(method, isNotNull);
        expect(method!.toJson(), kPulseIndexMethodV1.toJson());
        expect(method, kPulseIndexMethodV1);
        expect(captured, isNotNull);
        expect(captured!.method, 'GET');
        expect(captured!.url.path, '/rest/v1/pulse_index_methods');
        expect(captured!.url.queryParameters['active'], 'eq.true');
        expect(
          captured!.url.queryParameters['order'],
          'published_at.desc.nullslast,version.desc.nullslast',
        );
        expect(captured!.url.queryParameters['limit'], '1');
        expect(
          captured!.url.queryParameters['select'],
          contains('dimensions_json'),
        );
        expect(
          captured!.url.queryParameters['select'],
          contains('weights_json'),
        );
      },
    );

    test(
      'fetchActiveMethod returns null when no active method is published',
      () async {
        final client = _clientFor(
          MockClient(
            (request) async => _jsonResponse(<Object?>[], request: request),
          ),
        );
        addTearDown(client.dispose);

        final source = SupabasePulseIndexRemoteDataSource(client);
        expect(await source.fetchActiveMethod(), isNull);
      },
    );

    test(
      'fetchLatestSnapshots resolves latest period then parses fixture rows',
      () async {
        final requests = <http.Request>[];
        final client = _clientFor(
          MockClient((request) async {
            requests.add(request);
            final select = request.url.queryParameters['select'] ?? '';
            if (select == 'period_key') {
              return _jsonResponse(<Object?>[
                <String, Object?>{'period_key': '2026-W52'},
              ], request: request);
            }
            return _jsonResponse(validSnapshotRows, request: request);
          }),
        );
        addTearDown(client.dispose);

        final source = SupabasePulseIndexRemoteDataSource(client);
        final snapshots = await source.fetchLatestSnapshots(limit: 5);

        expect(snapshots, hasLength(2));
        expect(snapshots, fixtureSnapshots);
        expect(requests, hasLength(2));

        final latestRequest = requests.first;
        expect(latestRequest.url.path, '/rest/v1/pulse_index_snapshots');
        expect(latestRequest.url.queryParameters['select'], 'period_key');
        expect(latestRequest.url.queryParameters['limit'], '1');
        final latestOrder = latestRequest.url.queryParameters['order']!;
        expect(latestOrder, contains('published_at.desc'));
        expect(latestOrder, contains('period_key.desc'));

        final rowsRequest = requests[1];
        expect(rowsRequest.url.path, '/rest/v1/pulse_index_snapshots');
        expect(rowsRequest.url.queryParameters['period_key'], 'eq.2026-W52');
        expect(
          rowsRequest.url.queryParameters['order'],
          contains('region_code.asc'),
        );
        expect(rowsRequest.url.queryParameters['offset'], '0');
        expect(rowsRequest.url.queryParameters['limit'], '5');
        final select = rowsRequest.url.queryParameters['select']!;
        expect(select, contains('contributor_count_rounded'));
        expect(select, isNot(contains('contributor_count,')));
        expect(select, isNot(contains('*')));
      },
    );

    test('fetchLatestSnapshots returns all latest-period regions without older '
        'week leak or 20-row truncation', () async {
      final olderWeekRows = <Map<String, Object?>>[
        _snapshotRow(
          id: '00000000-0000-4000-8000-000000000900',
          periodKey: '2026-W51',
          regionCode: 'GLOBAL',
        ),
        _snapshotRow(
          id: '00000000-0000-4000-8000-000000000901',
          periodKey: '2026-W51',
          regionCode: 'US',
        ),
      ];
      final latestWeekRows = <Map<String, Object?>>[
        _snapshotRow(
          id: '00000000-0000-4000-8000-000000000800',
          periodKey: '2026-W52',
          regionCode: 'GLOBAL',
        ),
        for (var i = 0; i < 24; i++)
          _snapshotRow(
            id: '00000000-0000-4000-8000-0000000010${i.toString().padLeft(2, '0')}',
            periodKey: '2026-W52',
            regionCode: 'U${String.fromCharCode(65 + i)}',
          ),
      ];
      final allRows = <Map<String, Object?>>[
        ...olderWeekRows,
        ...latestWeekRows,
      ];
      final requests = <http.Request>[];

      final client = _clientFor(
        MockClient((request) async {
          requests.add(request);
          final query = request.url.queryParameters;
          final select = query['select'] ?? '';
          if (select == 'period_key') {
            return _jsonResponse(<Object?>[
              <String, Object?>{'period_key': '2026-W52'},
            ], request: request);
          }

          final periodFilter = query['period_key'];
          final filtered = periodFilter == null
              ? List<Map<String, Object?>>.of(allRows)
              : allRows
                    .where((row) => 'eq.${row['period_key']}' == periodFilter)
                    .toList(growable: false);
          final sorted = List<Map<String, Object?>>.of(filtered)
            ..sort(
              (a, b) => (a['region_code'] as String).compareTo(
                b['region_code'] as String,
              ),
            );
          final offset = int.parse(query['offset'] ?? '0');
          final limit = int.parse(query['limit'] ?? '${sorted.length}');
          final page = offset >= sorted.length
              ? const <Map<String, Object?>>[]
              : sorted.skip(offset).take(limit).toList(growable: false);
          return _jsonResponse(<Object?>[...page], request: request);
        }),
      );
      addTearDown(client.dispose);

      final source = SupabasePulseIndexRemoteDataSource(client);
      final snapshots = await source.fetchLatestSnapshots();

      expect(snapshots, hasLength(25));
      expect(
        snapshots.every((snapshot) => snapshot.periodKey == '2026-W52'),
        isTrue,
      );
      expect(
        snapshots.any((snapshot) => snapshot.periodKey == '2026-W51'),
        isFalse,
      );
      expect(
        snapshots.map((snapshot) => snapshot.regionCode).toList(),
        <String>[
          'GLOBAL',
          for (var i = 0; i < 24; i++) 'U${String.fromCharCode(65 + i)}',
        ],
      );

      final rowRequests = requests
          .where(
            (request) =>
                (request.url.queryParameters['select'] ?? '') != 'period_key',
          )
          .toList(growable: false);
      expect(rowRequests.length, greaterThan(1));
      for (final request in rowRequests) {
        expect(request.url.queryParameters['period_key'], 'eq.2026-W52');
        expect(
          request.url.queryParameters['order'],
          contains('region_code.asc'),
        );
      }
    });

    test(
      'fetchLatestSnapshots rejects invalid rows with sanitized error',
      () async {
        const sentinel = 'RAW_ROW_SENTINEL_004';
        final invalidRow = _deepCopyMap(validSnapshotRows.first);
        invalidRow['region_code'] = sentinel;
        final client = _clientFor(
          MockClient(
            (request) async =>
                _jsonResponse(<Object?>[invalidRow], request: request),
          ),
        );
        addTearDown(client.dispose);

        final source = SupabasePulseIndexRemoteDataSource(client);
        await expectLater(
          source.fetchLatestSnapshots(),
          throwsA(
            isA<PulseException>()
                .having((e) => e.code, 'code', PulseErrorCode.invalidPayload)
                .having((e) => e.message, 'message', isNot(contains(sentinel))),
          ),
        );
      },
    );

    test('rejects non-positive limit before network access', () async {
      var requests = 0;
      final client = _clientFor(
        MockClient((request) async {
          requests++;
          return _jsonResponse(<Object?>[], request: request);
        }),
      );
      addTearDown(client.dispose);

      final source = SupabasePulseIndexRemoteDataSource(client);
      await expectLater(
        source.fetchLatestSnapshots(limit: 0),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.invalidPayload,
          ),
        ),
      );
      expect(requests, 0);
    });

    test(
      'maps Postgrest errors through the shared pulse error sanitizer',
      () async {
        const sentinel = 'SECRET_SERVER_SENTINEL_004';
        final client = _clientFor(
          MockClient((request) async {
            return _jsonResponse(
              <String, Object?>{
                'message': 'expired $sentinel alice@example.com',
                'code': 'PGRST301',
                'details': null,
                'hint': null,
              },
              status: 401,
              request: request,
            );
          }),
        );
        addTearDown(client.dispose);

        final source = SupabasePulseIndexRemoteDataSource(client);
        await expectLater(
          source.fetchActiveMethod(),
          throwsA(
            isA<PulseException>()
                .having((e) => e.code, 'code', SyncErrorCode.sessionExpired)
                .having(
                  (e) => e.toString(),
                  'toString',
                  isNot(contains(sentinel)),
                )
                .having(
                  (e) => e.toString(),
                  'toString email',
                  isNot(contains('alice@example.com')),
                ),
          ),
        );
      },
    );
  });

  group('pulseIndexRemoteDataSourceProvider', () {
    test('returns unavailable source when cloud is not configured', () {
      final container = ProviderContainer(
        overrides: [
          supabaseConfigProvider.overrideWithValue(
            const SupabaseConfig(url: '', anonKey: ''),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(pulseIndexRemoteDataSourceProvider),
        isA<UnavailablePulseIndexRemoteDataSource>(),
      );
    });
  });

  group('PulseIndexController', () {
    test('loaded state exposes remote method and latest snapshots', () async {
      final remoteMethod = _methodWithVersion(methodFixture, 'v2');
      final fake = FakePulseIndexRemoteDataSource(
        activeMethod: remoteMethod,
        snapshots: fixtureSnapshots,
      );
      final container = ProviderContainer(
        overrides: [pulseIndexRemoteDataSourceProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);

      final state = await _loadState(container);

      expect(state.status, PulseIndexLoadStatus.loaded);
      expect(state.isLoading, isFalse);
      expect(state.isOffline, isFalse);
      expect(state.hasError, isFalse);
      expect(state.hasLoaded, isTrue);
      expect(state.canRetry, isFalse);
      expect(state.method.version, 'v2');
      expect(state.method, remoteMethod);
      expect(state.snapshots, fixtureSnapshots);
      expect(fake.methodFetchCount, 1);
      expect(fake.snapshotsFetchCount, 1);
      expect(fake.requestedSnapshotLimits, <int>[20]);
    });

    test(
      'offline unavailable source falls back to bundled v1 method',
      () async {
        final container = ProviderContainer(
          overrides: [
            pulseIndexRemoteDataSourceProvider.overrideWithValue(
              const UnavailablePulseIndexRemoteDataSource(),
            ),
          ],
        );
        addTearDown(container.dispose);

        final state = await _loadState(container);

        expect(state.status, PulseIndexLoadStatus.offline);
        expect(state.isOffline, isTrue);
        expect(state.isLoading, isFalse);
        expect(state.hasError, isFalse);
        expect(state.hasLoaded, isTrue);
        expect(state.canRetry, isTrue);
        expect(state.method, kPulseIndexMethodV1);
        expect(state.method.version, kPulseIndexMethodV1Version);
        expect(state.snapshots, isEmpty);
      },
    );

    test('empty snapshots is a loaded state, not offline or error', () async {
      final remoteMethod = _methodWithVersion(methodFixture, 'v2');
      final fake = FakePulseIndexRemoteDataSource(activeMethod: remoteMethod);
      final container = ProviderContainer(
        overrides: [pulseIndexRemoteDataSourceProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);

      final state = await _loadState(container);

      expect(state.status, PulseIndexLoadStatus.loaded);
      expect(state.isOffline, isFalse);
      expect(state.hasError, isFalse);
      expect(state.hasLoaded, isTrue);
      expect(state.method, remoteMethod);
      expect(state.snapshots, isEmpty);
    });

    test('missing active method still renders bundled v1 method', () async {
      final fake = FakePulseIndexRemoteDataSource(snapshots: fixtureSnapshots);
      final container = ProviderContainer(
        overrides: [pulseIndexRemoteDataSourceProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);

      final state = await _loadState(container);

      expect(state.status, PulseIndexLoadStatus.loaded);
      expect(state.method, kPulseIndexMethodV1);
      expect(state.snapshots, fixtureSnapshots);
      expect(state.hasError, isFalse);
    });

    test(
      'network failure is surfaced as offline and keeps v1 fallback',
      () async {
        final fake = FakePulseIndexRemoteDataSource()
          ..nextMethodError = const CloudUnavailableException()
          ..nextSnapshotsError = const CloudUnavailableException();
        final container = ProviderContainer(
          overrides: [
            pulseIndexRemoteDataSourceProvider.overrideWithValue(fake),
          ],
        );
        addTearDown(container.dispose);

        final state = await _loadState(container);

        expect(state.status, PulseIndexLoadStatus.offline);
        expect(state.isOffline, isTrue);
        expect(state.hasError, isFalse);
        expect(state.method, kPulseIndexMethodV1);
        expect(state.snapshots, isEmpty);
      },
    );

    test(
      'offline snapshot failure with remote v2 method exposes bundled v1',
      () async {
        final remoteMethod = _methodWithVersion(methodFixture, 'v2');
        final fake = FakePulseIndexRemoteDataSource(activeMethod: remoteMethod)
          ..nextSnapshotsError = const CloudUnavailableException();
        final container = ProviderContainer(
          overrides: [
            pulseIndexRemoteDataSourceProvider.overrideWithValue(fake),
          ],
        );
        addTearDown(container.dispose);

        final state = await _loadState(container);

        expect(state.status, PulseIndexLoadStatus.offline);
        expect(state.isOffline, isTrue);
        expect(state.hasError, isFalse);
        expect(state.method, kPulseIndexMethodV1);
        expect(state.method.version, kPulseIndexMethodV1Version);
        expect(state.method.version, 'v1');
        expect(state.snapshots, isEmpty);
      },
    );

    test('loaded state keeps only the latest period snapshots', () async {
      final remoteMethod = _methodWithVersion(methodFixture, 'v2');
      final latestSnapshot = fixtureSnapshots.first;
      final olderRow = _deepCopyMap(latestSnapshot.toJson());
      olderRow['id'] = '00000000-0000-4000-8000-000000000777';
      olderRow['period_key'] = '2026-W51';
      olderRow['region_code'] = 'US';
      final olderSnapshot = PulseIndexSnapshot.fromJson(olderRow);
      final fake = FakePulseIndexRemoteDataSource(
        activeMethod: remoteMethod,
        snapshots: <PulseIndexSnapshot>[olderSnapshot, latestSnapshot],
      );
      final container = ProviderContainer(
        overrides: [pulseIndexRemoteDataSourceProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);

      final state = await _loadState(container);

      expect(state.status, PulseIndexLoadStatus.loaded);
      expect(state.snapshots, <PulseIndexSnapshot>[latestSnapshot]);
      expect(
        state.snapshots.every((snapshot) => snapshot.periodKey == '2026-W52'),
        isTrue,
      );
    });

    test('error state sanitizes error and retry recovers', () async {
      final remoteMethod = _methodWithVersion(methodFixture, 'v2');
      final fake =
          FakePulseIndexRemoteDataSource(
              activeMethod: remoteMethod,
              snapshots: fixtureSnapshots,
            )
            ..nextMethodError = const PulseException(
              PulseErrorCode.invalidPayload,
              'secret internal detail',
            )
            ..nextSnapshotsError = const PulseException(
              PulseErrorCode.invalidPayload,
              'secret internal detail',
            );
      final container = ProviderContainer(
        overrides: [pulseIndexRemoteDataSourceProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);

      final failed = await _loadState(container);
      expect(failed.status, PulseIndexLoadStatus.error);
      expect(failed.isOffline, isFalse);
      expect(failed.hasError, isTrue);
      expect(failed.error!.code, PulseErrorCode.invalidPayload);
      expect(failed.error!.message, isNot(contains('secret')));
      expect(failed.method, kPulseIndexMethodV1);
      expect(failed.snapshots, isEmpty);
      expect(failed.canRetry, isTrue);

      await container.read(pulseIndexControllerProvider.notifier).retry();
      final recovered = container.read(pulseIndexControllerProvider);
      expect(recovered.status, PulseIndexLoadStatus.loaded);
      expect(recovered.hasError, isFalse);
      expect(recovered.method, remoteMethod);
      expect(recovered.snapshots, fixtureSnapshots);
      expect(recovered.canRetry, isFalse);
      expect(fake.methodFetchCount, 2);
      expect(fake.snapshotsFetchCount, 2);
    });

    test('offline retry recovers once connectivity returns', () async {
      final remoteMethod = _methodWithVersion(methodFixture, 'v2');
      final fake =
          FakePulseIndexRemoteDataSource(
              activeMethod: remoteMethod,
              snapshots: fixtureSnapshots,
            )
            ..nextMethodError = const CloudUnavailableException()
            ..nextSnapshotsError = const CloudUnavailableException();
      final container = ProviderContainer(
        overrides: [pulseIndexRemoteDataSourceProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);

      final offline = await _loadState(container);
      expect(offline.status, PulseIndexLoadStatus.offline);
      expect(offline.method, kPulseIndexMethodV1);

      await container.read(pulseIndexControllerProvider.notifier).retry();
      final recovered = container.read(pulseIndexControllerProvider);
      expect(recovered.status, PulseIndexLoadStatus.loaded);
      expect(recovered.isOffline, isFalse);
      expect(recovered.method, remoteMethod);
      expect(recovered.snapshots, fixtureSnapshots);
    });

    test(
      'concurrent loads share one in-flight request and ignore stale state',
      () async {
        final remoteMethod = _methodWithVersion(methodFixture, 'v2');
        final completer = Completer<PulseIndexMethod?>();
        final fake = FakePulseIndexRemoteDataSource(snapshots: fixtureSnapshots)
          ..onFetchActiveMethod = () => completer.future;
        final container = ProviderContainer(
          overrides: [
            pulseIndexRemoteDataSourceProvider.overrideWithValue(fake),
          ],
        );
        addTearDown(container.dispose);

        container.read(pulseIndexControllerProvider);
        final controller = container.read(
          pulseIndexControllerProvider.notifier,
        );
        final first = controller.load();
        final second = controller.load();
        expect(identical(first, second), isTrue);
        expect(
          container.read(pulseIndexControllerProvider).status,
          PulseIndexLoadStatus.loading,
        );
        expect(fake.methodFetchCount, 1);
        expect(fake.snapshotsFetchCount, 1);

        completer.complete(remoteMethod);
        await first;
        final state = container.read(pulseIndexControllerProvider);
        expect(state.status, PulseIndexLoadStatus.loaded);
        expect(state.method, remoteMethod);
        expect(state.snapshots, fixtureSnapshots);
        expect(fake.methodFetchCount, 1);
      },
    );

    test('rebuilds and reloads when the remote data source changes', () async {
      final firstMethod = _methodWithVersion(methodFixture, 'v2');
      final secondMethod = _methodWithVersion(methodFixture, 'v3');
      final firstSnapshot = fixtureSnapshots.first;
      final secondSnapshot = fixtureSnapshots.last;
      final fake1 = FakePulseIndexRemoteDataSource(
        activeMethod: firstMethod,
        snapshots: <PulseIndexSnapshot>[firstSnapshot],
      );
      final fake2 = FakePulseIndexRemoteDataSource(
        activeMethod: secondMethod,
        snapshots: <PulseIndexSnapshot>[secondSnapshot],
      );
      final sourceState = StateProvider<PulseIndexRemoteDataSource>(
        (ref) => fake1,
      );
      final container = ProviderContainer(
        overrides: [
          pulseIndexRemoteDataSourceProvider.overrideWith(
            (ref) => ref.watch(sourceState),
          ),
        ],
      );
      addTearDown(container.dispose);

      final firstState = await _loadState(container);
      expect(firstState.status, PulseIndexLoadStatus.loaded);
      expect(firstState.method, firstMethod);
      expect(firstState.snapshots, <PulseIndexSnapshot>[firstSnapshot]);

      container.read(sourceState.notifier).state = fake2;
      final rebuilding = container.read(pulseIndexControllerProvider);
      expect(rebuilding.status, PulseIndexLoadStatus.loading);
      expect(rebuilding.method, kPulseIndexMethodV1);

      await container.read(pulseIndexControllerProvider.notifier).load();
      final secondState = container.read(pulseIndexControllerProvider);
      expect(secondState.status, PulseIndexLoadStatus.loaded);
      expect(secondState.method, secondMethod);
      expect(secondState.snapshots, <PulseIndexSnapshot>[secondSnapshot]);
      expect(fake1.methodFetchCount, 1);
      expect(fake1.snapshotsFetchCount, 1);
      expect(fake2.methodFetchCount, 1);
      expect(fake2.snapshotsFetchCount, 1);
    });

    test('state status covers initial loading before completion', () {
      final container = ProviderContainer(
        overrides: [
          pulseIndexRemoteDataSourceProvider.overrideWithValue(
            FakePulseIndexRemoteDataSource(activeMethod: kPulseIndexMethodV1),
          ),
        ],
      );
      addTearDown(container.dispose);

      final initial = container.read(pulseIndexControllerProvider);
      expect(initial.status, PulseIndexLoadStatus.loading);
      expect(initial.isLoading, isTrue);
      expect(initial.hasLoaded, isFalse);
      expect(initial.method, kPulseIndexMethodV1);
      expect(initial.snapshots, isEmpty);
    });
  });
}
