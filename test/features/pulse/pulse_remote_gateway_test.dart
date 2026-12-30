import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart'
    show InMemorySecureKeyStore;
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/data/pulse_remote_gateway.dart';
import 'package:streak_buddy/features/pulse/data/pulse_sync_engine.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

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

void main() {
  group('PulseActivitySyncResponse', () {
    test('parses strict sorted unique LocalDate list and toJson', () {
      final response = PulseActivitySyncResponse.fromJson(<String, Object?>{
        'dates': <Object?>['2026-12-30', '2026-12-28', '2026-12-30'],
      });

      expect(response.dates, [
        LocalDate(2026, 12, 28),
        LocalDate(2026, 12, 30),
      ]);
      expect(response.toJson(), <String, Object?>{
        'dates': <String>['2026-12-28', '2026-12-30'],
      });

      final empty = PulseActivitySyncResponse.fromJson(<String, Object?>{
        'dates': <Object?>[],
      });
      expect(empty.dates, isEmpty);
    });

    test('rejects malformed server responses with invalid_payload', () {
      final invalidPayloads = <Map<String, Object?>>[
        <String, Object?>{},
        <String, Object?>{'dates': '2026-12-30'},
        <String, Object?>{
          'dates': <Object?>[123],
        },
        <String, Object?>{
          'dates': <Object?>['2026-02-30'],
        },
        <String, Object?>{
          'dates': <Object?>['2026-12-30T00:00:00Z'],
        },
        <String, Object?>{
          'dates': <Object?>[null],
        },
      ];

      for (final payload in invalidPayloads) {
        expect(
          () => PulseActivitySyncResponse.fromJson(payload),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
          reason: 'payload $payload',
        );
      }
    });
  });

  group('PulseActivitySyncRequest', () {
    test(
      'maps LocalDate list to YYYY-MM-DD strings and enforces 1000 limit',
      () {
        final dates = <LocalDate>[
          for (var i = 0; i < PulseActivitySyncRequest.maxDatesPerCall; i++)
            LocalDate(2021, 1, 1).addDays(i),
        ];
        final request = PulseActivitySyncRequest(dates: dates);
        expect(request.toDateStrings(), hasLength(1000));
        expect(request.toDateStrings().first, '2021-01-01');
        expect(request.toJson()['dates'], request.toDateStrings());

        final decoded = PulseActivitySyncRequest.fromJson(<String, Object?>{
          'dates': <Object?>['2026-12-30', '2026-12-28'],
        });
        expect(decoded.toDateStrings(), ['2026-12-30', '2026-12-28']);

        expect(
          () => PulseActivitySyncRequest(
            dates: <LocalDate>[
              for (
                var i = 0;
                i < PulseActivitySyncRequest.maxDatesPerCall + 1;
                i++
              )
                LocalDate(2021, 1, 1),
            ],
          ),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
        );

        expect(
          () => PulseActivitySyncRequest.fromJson(<String, Object?>{
            'dates': <Object?>[
              for (
                var i = 0;
                i < PulseActivitySyncRequest.maxDatesPerCall + 1;
                i++
              )
                '2021-01-01',
            ],
          }),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
        );
        expect(
          () => PulseActivitySyncRequest.fromJson(<String, Object?>{
            'dates': <Object?>['not-a-date'],
          }),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
        );
      },
    );
  });

  group('SupabasePulseRemoteGateway.pulseActivitySync', () {
    test(
      'invokes pulse_activity_sync with snake_case params and parses union',
      () async {
        http.Request? captured;
        final client = _clientFor(
          MockClient((request) async {
            captured = request;
            return _jsonResponse(<String, Object?>{
              'dates': <String>['2026-12-30', '2026-12-28'],
            }, request: request);
          }),
        );
        addTearDown(client.dispose);

        final gateway = SupabasePulseRemoteGateway(client);
        final response = await gateway.pulseActivitySync(
          devicePublicKey: 'device-key-b64',
          dates: <LocalDate>[LocalDate(2026, 12, 30), LocalDate(2026, 12, 28)],
        );

        expect(response.dates, [
          LocalDate(2026, 12, 28),
          LocalDate(2026, 12, 30),
        ]);
        expect(captured, isNotNull);
        expect(captured!.method, 'POST');
        expect(captured!.url.path, '/rest/v1/rpc/pulse_activity_sync');
        final body = (jsonDecode(captured!.body) as Map)
            .cast<String, Object?>();
        expect(body['p_device_public_key'], 'device-key-b64');
        expect(body['p_dates'], <String>['2026-12-30', '2026-12-28']);
      },
    );

    test(
      'maps known PostgREST error codes to sanitized PulseException',
      () async {
        const sentinel = 'ACTIVITY_SECRET_SENTINEL_4411';
        final client = _clientFor(
          MockClient((request) async {
            return _jsonResponse(
              <String, Object?>{
                'code': 'P0001',
                'message': 'invalid_payload: $sentinel',
                'details': null,
                'hint': null,
              },
              status: 400,
              request: request,
            );
          }),
        );
        addTearDown(client.dispose);

        final gateway = SupabasePulseRemoteGateway(client);
        await expectLater(
          gateway.pulseActivitySync(
            devicePublicKey: 'device-key-b64',
            dates: <LocalDate>[LocalDate(2026, 12, 30)],
          ),
          throwsA(
            isA<PulseException>()
                .having((e) => e.code, 'code', PulseErrorCode.invalidPayload)
                .having(
                  (e) => e.message,
                  'message',
                  'Invalid Social Pulse payload.',
                )
                .having(
                  (e) => e.toString(),
                  'toString',
                  isNot(contains(sentinel)),
                ),
          ),
        );
      },
    );

    test('rejects more than 1000 dates before issuing HTTP request', () async {
      var called = false;
      final client = _clientFor(
        MockClient((request) async {
          called = true;
          return _jsonResponse(<String, Object?>{
            'dates': <String>[],
          }, request: request);
        }),
      );
      addTearDown(client.dispose);

      final gateway = SupabasePulseRemoteGateway(client);
      await expectLater(
        gateway.pulseActivitySync(
          devicePublicKey: 'device-key-b64',
          dates: <LocalDate>[
            for (
              var i = 0;
              i < PulseActivitySyncRequest.maxDatesPerCall + 1;
              i++
            )
              LocalDate(2021, 1, 1).addDays(i),
          ],
        ),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.invalidPayload,
          ),
        ),
      );
      expect(called, isFalse);
    });

    test('maps account_merged to a sanitized static message', () async {
      const sentinel = 'MERGED_SECRET_SENTINEL_4499';
      final client = _clientFor(
        MockClient((request) async {
          return _jsonResponse(
            <String, Object?>{
              'code': 'P0001',
              'message': 'account_merged $sentinel',
              'details': null,
              'hint': null,
            },
            status: 400,
            request: request,
          );
        }),
      );
      addTearDown(client.dispose);

      final gateway = SupabasePulseRemoteGateway(client);
      await expectLater(
        gateway.pulseActivitySync(
          devicePublicKey: 'device-key-b64',
          dates: const <LocalDate>[],
        ),
        throwsA(
          isA<PulseException>()
              .having((e) => e.code, 'code', SyncErrorCode.accountMerged)
              .having(
                (e) => e.message,
                'message',
                'Account has already been merged.',
              )
              .having(
                (e) => e.toString(),
                'toString',
                isNot(contains(sentinel)),
              ),
        ),
      );
    });

    test('maps malformed response JSON body to invalid_payload', () async {
      final client = _clientFor(
        MockClient((request) async {
          return _jsonResponse(<String, Object?>{
            'dates': 'not-a-list',
          }, request: request);
        }),
      );
      addTearDown(client.dispose);

      final gateway = SupabasePulseRemoteGateway(client);
      await expectLater(
        gateway.pulseActivitySync(
          devicePublicKey: 'device-key-b64',
          dates: const <LocalDate>[],
        ),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.invalidPayload,
          ),
        ),
      );
    });

    test(
      'maps transport failures to network_unavailable without leaking',
      () async {
        const sentinel = 'SOCKET_SECRET_SENTINEL_4422';
        final client = _clientFor(
          MockClient((request) async {
            throw const SocketException('offline $sentinel');
          }),
        );
        addTearDown(client.dispose);

        final gateway = SupabasePulseRemoteGateway(client);
        await expectLater(
          gateway.pulseActivitySync(
            devicePublicKey: 'device-key-b64',
            dates: const <LocalDate>[],
          ),
          throwsA(
            isA<PulseException>()
                .having((e) => e.code, 'code', SyncErrorCode.networkUnavailable)
                .having(
                  (e) => e.toString(),
                  'toString',
                  isNot(contains(sentinel)),
                ),
          ),
        );
      },
    );
  });

  group('UnavailablePulseRemoteGateway', () {
    test('pulseActivitySync throws CloudUnavailableException', () async {
      const gateway = UnavailablePulseRemoteGateway();
      await expectLater(
        gateway.pulseActivitySync(
          devicePublicKey: 'device-key-b64',
          dates: const <LocalDate>[],
        ),
        throwsA(isA<CloudUnavailableException>()),
      );
    });
  });

  group('FakePulseRemoteGateway', () {
    test(
      'records calls, unions server dates, and supports error injection',
      () async {
        final fake = FakePulseRemoteGateway();
        final first = await fake.pulseActivitySync(
          devicePublicKey: 'device-key-b64',
          dates: <LocalDate>[LocalDate(2026, 12, 28)],
        );
        expect(first.dates, [LocalDate(2026, 12, 28)]);

        final second = await fake.pulseActivitySync(
          devicePublicKey: 'device-key-b64',
          dates: <LocalDate>[LocalDate(2026, 12, 30)],
        );
        expect(second.dates, [
          LocalDate(2026, 12, 28),
          LocalDate(2026, 12, 30),
        ]);
        expect(fake.calls, hasLength(2));
        expect(fake.calls.last.method, 'pulseActivitySync');
        expect(fake.calls.last.args['p_device_public_key'], 'device-key-b64');
        expect(fake.calls.last.args['p_dates'], <String>['2026-12-30']);

        fake.nextActivitySyncError = const SocketException('offline');
        await expectLater(
          fake.pulseActivitySync(
            devicePublicKey: 'device-key-b64',
            dates: const <LocalDate>[],
          ),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              SyncErrorCode.networkUnavailable,
            ),
          ),
        );
      },
    );
  });

  group('Pulse providers wiring', () {
    const availableConfig = SupabaseConfig(
      url: 'https://example.supabase.co',
      anonKey: 'public-anon-key-placeholder',
    );
    const unavailableConfig = SupabaseConfig(url: '', anonKey: '');

    test(
      'pulseRemoteGatewayProvider selects unavailable vs Supabase gateway',
      () async {
        final unavailable = ProviderContainer(
          overrides: [
            supabaseConfigProvider.overrideWithValue(unavailableConfig),
          ],
        );
        addTearDown(unavailable.dispose);
        expect(
          unavailable.read(pulseRemoteGatewayProvider),
          isA<UnavailablePulseRemoteGateway>(),
        );

        final client = _clientFor(
          MockClient(
            (request) async => _jsonResponse(<String, Object?>{
              'dates': <String>[],
            }, request: request),
          ),
        );
        addTearDown(client.dispose);
        final available = ProviderContainer(
          overrides: [
            supabaseConfigProvider.overrideWithValue(availableConfig),
            supabaseClientProvider.overrideWithValue(client),
          ],
        );
        addTearDown(available.dispose);
        expect(
          available.read(pulseRemoteGatewayProvider),
          isA<SupabasePulseRemoteGateway>(),
        );
      },
    );

    test(
      'pulseSyncEngineProvider uses overridden gateway for activity sync',
      () async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final clock = FakeLocalDateClock(
          today: LocalDate(2026, 12, 30),
          nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
        );
        await db
            .into(db.cloudAccount)
            .insert(
              CloudAccountCompanion.insert(
                id: const Value('local'),
                userId: const Value('user-cloud'),
                accountState: const Value('claimed'),
                createdAt: clock.nowUtc().toIso8601String(),
                updatedAt: clock.nowUtc().toIso8601String(),
              ),
            );
        final gateway = FakePulseRemoteGateway();
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            localDateClockProvider.overrideWithValue(clock),
            secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
            pulseKeyStoreProvider.overrideWithValue(InMemoryPulseKeyStore()),
            supabaseConfigProvider.overrideWithValue(availableConfig),
            supabaseClientProvider.overrideWithValue(null),
            pulseRemoteGatewayProvider.overrideWithValue(gateway),
          ],
        );
        addTearDown(container.dispose);

        final engine = container.read(pulseSyncEngineProvider);
        expect(engine, isA<PulseSyncEngine>());
        final result = await engine.syncNow();
        expect(result.succeeded, isTrue);
        expect(
          gateway.calls.where((c) => c.method == 'pulseActivitySync'),
          hasLength(1),
        );
      },
    );
  });
}
