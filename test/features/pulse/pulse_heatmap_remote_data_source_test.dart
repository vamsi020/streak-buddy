import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/pulse/data/pulse_heatmap_remote_data_source.dart';
import 'package:streak_buddy/features/pulse/data/pulse_remote_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

Map<String, Object?> _loadFixture() {
  final decoded = jsonDecode(
    File('test/fixtures/pulse_heatmap_response_vectors.json')
        .readAsStringSync(),
  );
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

void main() {
  final fixture = _loadFixture();
  final validVectors = (fixture['valid_responses'] as List)
      .cast<Map>()
      .map((entry) => entry.cast<String, Object?>())
      .toList(growable: false);
  final invalidVectors = (fixture['invalid_responses'] as List)
      .cast<Map>()
      .map((entry) => entry.cast<String, Object?>())
      .toList(growable: false);

  group('SupabasePulseHeatmapRemoteDataSource', () {
    for (final vector in validVectors) {
      final name = vector['name'] as String;
      final request = (vector['request'] as Map).cast<String, Object?>();
      final responseJson = (vector['response'] as Map).cast<String, Object?>();

      test('parses shared vector "$name" over GET query parameters', () async {
        final window = PulseHeatmapWindow.parse(request['window'] as String);
        final topicId = request['topic_id'] as String?;
        final expected = PulseHeatmapResponse.fromJson(responseJson);

        http.Request? captured;
        final client = _clientFor(
          MockClient((request) async {
            captured = request;
            return http.Response(
              jsonEncode(responseJson),
              200,
              headers: <String, String>{'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(client.dispose);

        final source = SupabasePulseHeatmapRemoteDataSource(client);
        final actual = await source.fetchHeatmap(
          window: window,
          topicId: topicId,
        );

        expect(actual, expected, reason: 'vector "$name"');
        expect(captured, isNotNull);
        expect(captured!.method, 'GET');
        expect(captured!.url.path, '/functions/v1/get-pulse-heatmap');
        expect(captured!.url.queryParameters['window'], window.wireValue);
        if (topicId == null) {
          expect(
            captured!.url.queryParameters.containsKey('topic_id'),
            isFalse,
          );
        } else {
          expect(captured!.url.queryParameters['topic_id'], topicId);
        }
      });
    }

    test('maps server error envelopes to static safe PulseException', () async {
      const sentinel = 'SECRET_SERVER_SENTINEL_004';
      final client = _clientFor(
        MockClient((request) async {
          return http.Response(
            jsonEncode(<String, Object?>{
              'error': <String, Object?>{
                'code': PulseErrorCode.rateLimited,
                'message':
                    'Slow down $sentinel alice@example.com '
                    'eyJhbGciOiJIUzI1NiJ9.secret.sig',
              },
            }),
            429,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);

      final source = SupabasePulseHeatmapRemoteDataSource(client);
      await expectLater(
        source.fetchHeatmap(window: PulseHeatmapWindow.sevenDays),
        throwsA(
          isA<PulseException>()
              .having((e) => e.code, 'code', PulseErrorCode.rateLimited)
              .having(
                (e) => e.message,
                'message',
                'Rate limit exceeded. Try again later.',
              )
              .having(
                (e) => e.toString(),
                'toString',
                isNot(contains(sentinel)),
              )
              .having(
                (e) => e.toString(),
                'toString token',
                isNot(contains('eyJhbGciOiJIUzI1NiJ9')),
              ),
        ),
      );
    });

    test(
      'maps 400 invalid_topic envelope to sanitized invalid_topic error',
      () async {
        const sentinel = 'TOPIC_ERROR_SENTINEL_004';
        final client = _clientFor(
          MockClient((request) async {
            return http.Response(
              jsonEncode(<String, Object?>{
                'error': <String, Object?>{
                  'code': 'invalid_topic',
                  'message':
                      'topic_id is unknown $sentinel alice@example.com '
                      'eyJhbGciOiJIUzI1NiJ9.secret.sig',
                },
              }),
              400,
              headers: <String, String>{'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(client.dispose);

        final source = SupabasePulseHeatmapRemoteDataSource(client);
        await expectLater(
          source.fetchHeatmap(
            window: PulseHeatmapWindow.thirtyDays,
            topicId: 'unknown-topic',
          ),
          throwsA(
            isA<PulseException>()
                .having((e) => e.code, 'code', kPulseInvalidTopicErrorCode)
                .having((e) => e.code, 'code literal', 'invalid_topic')
                .having((e) => e.message, 'message', 'Topic was not found.')
                .having(
                  (e) => e.toString(),
                  'toString sentinel',
                  isNot(contains(sentinel)),
                )
                .having(
                  (e) => e.toString(),
                  'toString token',
                  isNot(contains('eyJhbGciOiJIUzI1NiJ9')),
                ),
          ),
        );
      },
    );

    test('malformed error envelopes sanitize to internal_error', () async {
      const sentinel = 'MALFORMED_ENVELOPE_SENTINEL_004';
      final client = _clientFor(
        MockClient((request) async {
          return http.Response(
            jsonEncode(<String, Object?>{
              'error': <String, Object?>{
                'code': 'not_a_known_code $sentinel',
                'message': 'untrusted $sentinel alice@example.com',
              },
            }),
            400,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);

      final source = SupabasePulseHeatmapRemoteDataSource(client);
      await expectLater(
        source.fetchHeatmap(window: PulseHeatmapWindow.sevenDays),
        throwsA(
          isA<PulseException>()
              .having((e) => e.code, 'code', SyncErrorCode.internalError)
              .having(
                (e) => e.message,
                'message',
                'Social Pulse request failed.',
              )
              .having(
                (e) => e.toString(),
                'toString',
                isNot(contains(sentinel)),
              ),
        ),
      );
    });

    test('maps unknown server text to static internal_error', () async {
      const sentinel = 'RAW_SERVER_BODY_SENTINEL_004';
      final client = _clientFor(
        MockClient((request) async {
          return http.Response(
            'boom $sentinel',
            400,
            headers: <String, String>{'content-type': 'text/plain'},
          );
        }),
      );
      addTearDown(client.dispose);

      final source = SupabasePulseHeatmapRemoteDataSource(client);
      await expectLater(
        source.fetchHeatmap(window: PulseHeatmapWindow.sevenDays),
        throwsA(
          isA<PulseException>()
              .having((e) => e.code, 'code', SyncErrorCode.internalError)
              .having(
                (e) => e.message,
                'message',
                'Social Pulse request failed.',
              )
              .having(
                (e) => e.message,
                'message sentinel',
                isNot(contains(sentinel)),
              ),
        ),
      );
    });

    test('maps transport failures to network_unavailable', () async {
      const sentinel = 'SOCKET_SENTINEL_004';
      final client = _clientFor(
        MockClient((request) async {
          throw const SocketException('offline $sentinel');
        }),
      );
      addTearDown(client.dispose);

      final source = SupabasePulseHeatmapRemoteDataSource(client);
      await expectLater(
        source.fetchHeatmap(window: PulseHeatmapWindow.sevenDays),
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
    });

    test('maps invalid payload vectors to invalid_payload', () async {
      final invalid = invalidVectors.firstWhere(
        (entry) => entry['name'] == 'min_k_not_20',
      );
      final responseJson = (invalid['response'] as Map).cast<String, Object?>();
      final client = _clientFor(
        MockClient((request) async {
          return http.Response(
            jsonEncode(responseJson),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);

      final source = SupabasePulseHeatmapRemoteDataSource(client);
      await expectLater(
        source.fetchHeatmap(window: PulseHeatmapWindow.sevenDays),
        throwsA(
          isA<PulseException>()
              .having((e) => e.code, 'code', PulseErrorCode.invalidPayload)
              .having(
                (e) => e.message,
                'message',
                'Invalid Social Pulse payload.',
              ),
        ),
      );
    });
  });

  group('UnavailablePulseHeatmapRemoteDataSource', () {
    test('throws CloudUnavailableException without network', () async {
      const source = UnavailablePulseHeatmapRemoteDataSource();

      await expectLater(
        source.fetchHeatmap(window: PulseHeatmapWindow.sevenDays),
        throwsA(isA<CloudUnavailableException>()),
      );
      await expectLater(
        source.fetchHeatmap(
          window: PulseHeatmapWindow.thirtyDays,
          topicId: 'climate',
        ),
        throwsA(isA<CloudUnavailableException>()),
      );
    });
  });

  group('decodePulseHeatmapResponse', () {
    test('decodes JSON strings and rejects malformed payloads', () {
      final vector = validVectors.firstWhere(
        (entry) => entry['name'] == 'heatmap_7d_base',
      );
      final responseJson = (vector['response'] as Map).cast<String, Object?>();
      final decoded = decodePulseHeatmapResponse(jsonEncode(responseJson));
      expect(decoded, PulseHeatmapResponse.fromJson(responseJson));

      expect(
        () => decodePulseHeatmapResponse('not json'),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.invalidPayload,
          ),
        ),
      );
    });
  });

  group('FakePulseHeatmapRemoteDataSource', () {
    test('records calls in order and parses queued raw JSON', () async {
      final fake = FakePulseHeatmapRemoteDataSource();
      final vector = validVectors.firstWhere(
        (entry) => entry['name'] == 'heatmap_all_suppressed_empty',
      );
      final responseJson = (vector['response'] as Map).cast<String, Object?>();
      fake.enqueueRawJson(responseJson);

      final response = await fake.fetchHeatmap(
        window: PulseHeatmapWindow.all,
        topicId: 'climate',
      );
      expect(response, PulseHeatmapResponse.fromJson(responseJson));
      expect(fake.calls, const <PulseHeatmapCall>[
        PulseHeatmapCall(window: PulseHeatmapWindow.all, topicId: 'climate'),
      ]);
    });

    test('maps injected errors safely', () async {
      final fake = FakePulseHeatmapRemoteDataSource();
      fake.enqueueError(const CloudUnavailableException());

      await expectLater(
        fake.fetchHeatmap(window: PulseHeatmapWindow.sevenDays),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.networkUnavailable,
          ),
        ),
      );
    });
  });
}
