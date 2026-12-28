import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/sync/data/sync_data_providers.dart';
import 'package:streak_buddy/features/sync/data/sync_transport.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

void main() {
  final sampleEvent = OutboxWireEvent(
    eventId: 'evt-001',
    entityType: SyncEntityType.checkIn,
    entityId: 'ci-1',
    operation: SyncOperation.upsert,
    payload: CheckInWirePayload(
      id: 'ci-1',
      habitId: 'habit-1',
      localDate: LocalDate.fromDateTime(DateTime.utc(2026, 12, 27)),
      note: 'Morning run',
      createdAt: DateTime.utc(2026, 12, 27, 8, 0),
      updatedAt: DateTime.utc(2026, 12, 27, 8, 0),
    ),
    createdAt: DateTime.utc(2026, 12, 27, 8, 0),
  );

  final sampleSigned = const SignedPayload(
    publicKeyB64: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    signatureB64:
        'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB',
    payloadUtf8: '{"purpose":"bind_device","user_id":"user-1"}',
  );

  group('DTO serialization & sanitization', () {
    test('SignedPayload and ClaimAccountRequest omit secrets from toString()',
        () {
      expect(
        sampleSigned.toString(),
        isNot(contains(sampleSigned.signatureB64)),
      );
      expect(
        sampleSigned.toString(),
        isNot(contains(sampleSigned.payloadUtf8)),
      );

      final claimReq = ClaimAccountRequest(
        idempotencyKey: 'idem-1',
        sourceUserId: 'src-1',
        sourceToken: 'eyJhbGciOiJIUzI1NiJ9.secret.sig',
        signed: sampleSigned,
      );
      final reqText = claimReq.toString();
      expect(reqText, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
      expect(reqText, isNot(contains(sampleSigned.signatureB64)));

      final json = claimReq.toJson();
      expect(json['idempotency_key'], equals('idem-1'));
      expect(json['source_user_id'], equals('src-1'));
      expect(json['source_token'], equals('eyJhbGciOiJIUzI1NiJ9.secret.sig'));
      expect(json['signed'], equals(sampleSigned.toJson()));
    });

    test('parses SyncPushResponse, SyncPullResponse, Bind/Claim responses', () {
      final push = SyncPushResponse.fromJson(<String, Object?>{
        'results': <Map<String, Object?>>[
          <String, Object?>{
            'event_id': 'evt-001',
            'status': 'applied',
            'error_code': null,
            'canonical': sampleEvent.payload.toJson(),
          },
        ],
        'server_rev_high_water': 42,
      });
      expect(push.serverRevHighWater, equals(42));
      expect(push.results.single.eventId, equals('evt-001'));
      expect(push.results.single.status, equals('applied'));

      final pull = SyncPullResponse.fromJson(<String, Object?>{
        'rows': <Map<String, Object?>>[
          <String, Object?>{
            'entity_type': 'check_in',
            'server_rev': 42,
            'payload': sampleEvent.payload.toJson(),
          },
        ],
        'next_since_rev': 42,
        'has_more': false,
        'profile': <String, Object?>{'visibility_tier': 'anonymous'},
        'latest_rev': 42,
      });
      expect(pull.nextSinceRev, equals(42));
      expect(pull.hasMore, isFalse);
      expect(pull.rows.single.entityType, equals('check_in'));

      final bind = BindDeviceResponse.fromJson(<String, Object?>{
        'user_id': 'user-1',
        'device': <String, Object?>{'is_primary': true},
        'profile': <String, Object?>{'visibility_tier': 'anonymous'},
        'server_rev': 10,
      });
      expect(bind.serverRev, equals(10));

      final claim = ClaimAccountResponse.fromJson(<String, Object?>{
        'status': 'claimed',
        'target_user_id': 'target-1',
        'primary_handle': 'Swift-Falcon-0001',
        'merged_counts': <String, Object?>{'habits': 2, 'check_ins': 5},
        'server_rev': 20,
      });
      expect(claim.mergedCounts['check_ins'], equals(5));

      expect(
        () => ClaimAccountResponse.fromJson(<String, Object?>{
          'status': 'claimed',
          'target_user_id': 'target-1',
          'primary_handle': 'Swift-Falcon-0001',
          'merged_counts': <String, Object?>{'habits': '2'},
          'server_rev': 20,
        }),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );
    });
  });

  group('mapSupabaseSyncError', () {
    test('maps Edge Function error envelopes and sanitizes messages', () {
      final err = supabase.FunctionException(
        status: 422,
        details: <String, Object?>{
          'error': <String, Object?>{
            'code': SyncErrorCode.signatureExpired,
            'message': 'Expired for alice@example.com with '
                'eyJhbGciOiJIUzI1NiJ9.a.b',
          },
        },
        reasonPhrase: 'Unprocessable Entity',
      );
      final mapped = mapSupabaseSyncError(err);
      expect(mapped.code, equals(SyncErrorCode.signatureExpired));
      expect(mapped.toString(), isNot(contains('alice@example.com')));
      expect(mapped.toString(), isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
    });

    test('maps PostgrestException and transport exceptions', () {
      final pg = const supabase.PostgrestException(
        message: 'device_key_not_bound for this request',
        code: 'P0001',
      );
      expect(
        mapSupabaseSyncError(pg).code,
        equals(SyncErrorCode.deviceKeyNotBound),
      );

      expect(
        mapSupabaseSyncError(
          const supabase.PostgrestException(message: 'expired', code: 'PGRST301'),
        ).code,
        equals(SyncErrorCode.sessionExpired),
      );

      expect(
        mapSupabaseSyncError(const SocketException('down')).code,
        equals(SyncErrorCode.networkUnavailable),
      );
      expect(
        mapSupabaseSyncError(http.ClientException('Failed to fetch')).code,
        equals(SyncErrorCode.networkUnavailable),
      );
      expect(
        mapSupabaseSyncError(TimeoutException('timed out')).code,
        equals(SyncErrorCode.networkUnavailable),
      );
    });
  });

  group('UnavailableSyncTransport & providers', () {
    test('returns UnavailableSyncTransport when CloudMode.unavailable',
        () async {
      final container = ProviderContainer(
        overrides: [
          supabaseConfigProvider.overrideWithValue(
            const SupabaseConfig(url: 'http://insecure.local', anonKey: 'key'),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(supabaseClientProvider), isNull);
      final transport = container.read(syncTransportProvider);
      expect(transport, isA<UnavailableSyncTransport>());

      await expectLater(
        transport.pushBatch('pk', [sampleEvent]),
        throwsA(isA<CloudUnavailableException>()),
      );
      await expectLater(
        transport.pullChanges('pk', sinceRev: 0),
        throwsA(isA<CloudUnavailableException>()),
      );
      await expectLater(
        transport.bindDevice(sampleSigned),
        throwsA(isA<CloudUnavailableException>()),
      );
      await expectLater(
        transport.claimAccount(
          ClaimAccountRequest(idempotencyKey: 'k', signed: sampleSigned),
        ),
        throwsA(isA<CloudUnavailableException>()),
      );
      await expectLater(
        transport.deleteCloudAccount(
          scope: DeleteCloudScope.cloudCopy,
          confirm: true,
        ),
        throwsA(isA<CloudUnavailableException>()),
      );
    });
  });

  group('FakeSyncTransport', () {
    test('records exact wire payloads matching S2-1 fixtures', () async {
      final fake = FakeSyncTransport();
      final pushRes = await fake.pushBatch('pk-1', [sampleEvent]);
      expect(pushRes.results.single.status, equals('applied'));

      await fake.pullChanges('pk-1', sinceRev: 5, limit: 100);
      await fake.bindDevice(sampleSigned);
      await fake.claimAccount(
        ClaimAccountRequest(idempotencyKey: 'idem-1', signed: sampleSigned),
      );
      await fake.deleteCloudAccount(
        scope: DeleteCloudScope.cloudCopy,
        confirm: true,
      );

      expect(fake.calls.map((c) => c.method).toList(), equals([
        'pushBatch',
        'pullChanges',
        'bindDevice',
        'claimAccount',
        'deleteCloudAccount',
      ]));

      final pushArgs = fake.calls[0].args;
      expect(pushArgs['p_device_public_key'], equals('pk-1'));
      final eventsList = pushArgs['p_events'] as List<Map<String, Object?>>;
      expect(eventsList.single, equals(sampleEvent.toJson()));

      expect(
        fake.calls[1].args,
        equals(<String, Object?>{
          'p_device_public_key': 'pk-1',
          'p_since_rev': 5,
          'p_limit': 100,
        }),
      );
      expect(
        fake.calls[4].args,
        equals(<String, Object?>{'scope': 'cloud_copy', 'confirm': true}),
      );
    });

    test('rejects deleteCloudAccount when confirm is false', () async {
      final fake = FakeSyncTransport();
      await expectLater(
        fake.deleteCloudAccount(
          scope: DeleteCloudScope.account,
          confirm: false,
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.confirmationRequired,
          ),
        ),
      );
    });
  });
}
