import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart' as crypto;
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/account/data/claim_payload.dart';
import 'package:streak_buddy/features/sync/data/sync_transport.dart';

void main() {
  late AppDatabase db;
  late crypto.InMemorySecureKeyStore keyStore;
  late crypto.IdentityService identityService;
  late FakeLocalDateClock clock;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    keyStore = crypto.InMemorySecureKeyStore();
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 27),
      nowUtc: DateTime.utc(2026, 12, 27, 12, 0, 0),
    );
    identityService = crypto.IdentityService(
      database: db,
      keyStore: keyStore,
      clock: clock,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('bind_device canonical JSON and signature match shared parity fixture', () async {
    final fixtureJson = jsonDecode(
      await File('test/fixtures/crypto_parity_vectors.json').readAsString(),
    ) as Map<String, Object?>;
    final identities = (fixtureJson['identities'] as List).cast<Map>();
    final seedB64 = identities.first['seed_b64'] as String;
    final signedFixtures = (fixtureJson['signed_payloads'] as List).cast<Map>();
    final bindFixture = signedFixtures.firstWhere(
      (f) => f['name'] == 'bind_device_canonical',
    );

    await keyStore.writeSeed(seedB64);
    final identity = await identityService.ensureIdentity();

    final payload = buildBindDevicePayload(
      userId: '11111111-1111-4111-8111-111111111111',
      identity: identity,
      nonce: '22222222-2222-4222-8222-222222222222',
      issuedAt: DateTime.utc(2026, 12, 27, 12, 0, 0),
    );

    expect(
      crypto.canonicalizeJson(payload),
      bindFixture['payload_utf8'],
    );

    final signed = await signBindDevicePayload(
      identityService: identityService,
      userId: '11111111-1111-4111-8111-111111111111',
      identity: identity,
      nonce: '22222222-2222-4222-8222-222222222222',
      issuedAt: DateTime.utc(2026, 12, 27, 12, 0, 0),
    );

    expect(signed.publicKeyB64, bindFixture['public_key_b64']);
    expect(signed.payloadUtf8, bindFixture['payload_utf8']);
    expect(signed.signatureB64, bindFixture['signature_b64']);
    expect(
      await identityService.verifyCanonicalPayload(
        crypto.SignedPayload(
          publicKeyB64: signed.publicKeyB64,
          signatureB64: signed.signatureB64,
          payloadUtf8: signed.payloadUtf8,
        ),
      ),
      isTrue,
    );
  });

  test('claim_account local-only canonical JSON and signature match shared parity fixture', () async {
    final fixtureJson = jsonDecode(
      await File('test/fixtures/crypto_parity_vectors.json').readAsString(),
    ) as Map<String, Object?>;
    final identities = (fixtureJson['identities'] as List).cast<Map>();
    final seedB64 = identities.first['seed_b64'] as String;
    final signedFixtures = (fixtureJson['signed_payloads'] as List).cast<Map>();
    final claimFixture = signedFixtures.firstWhere(
      (f) => f['name'] == 'claim_account_local_only_canonical',
    );

    await keyStore.writeSeed(seedB64);
    final identity = await identityService.ensureIdentity();

    final payload = buildClaimAccountPayload(
      idempotencyKey: '55555555-5555-4555-8555-555555555555',
      sourceUserId: null,
      targetUserId: '33333333-3333-4333-8333-333333333333',
      publicKeyB64: identity.publicKeyB64,
      nonce: '44444444-4444-4444-8444-444444444444',
      issuedAt: DateTime.utc(2026, 12, 27, 12, 5, 0),
    );

    expect(
      crypto.canonicalizeJson(payload),
      claimFixture['payload_utf8'],
    );

    final signed = await signClaimAccountPayload(
      identityService: identityService,
      idempotencyKey: '55555555-5555-4555-8555-555555555555',
      sourceUserId: null,
      targetUserId: '33333333-3333-4333-8333-333333333333',
      publicKeyB64: identity.publicKeyB64,
      nonce: '44444444-4444-4444-8444-444444444444',
      issuedAt: DateTime.utc(2026, 12, 27, 12, 5, 0),
    );

    expect(signed.publicKeyB64, claimFixture['public_key_b64']);
    expect(signed.payloadUtf8, claimFixture['payload_utf8']);
    expect(signed.signatureB64, claimFixture['signature_b64']);
    expect(
      await identityService.verifyCanonicalPayload(
        crypto.SignedPayload(
          publicKeyB64: signed.publicKeyB64,
          signatureB64: signed.signatureB64,
          payloadUtf8: signed.payloadUtf8,
        ),
      ),
      isTrue,
    );
  });

  test('claim_account payload includes non-null source_user_id and verifies signature', () async {
    final identity = await identityService.ensureIdentity();
    final signed = await signClaimAccountPayload(
      identityService: identityService,
      idempotencyKey: 'idem-key-123',
      sourceUserId: 'anon-src-1',
      targetUserId: 'claimed-tgt-1',
      publicKeyB64: identity.publicKeyB64,
      nonce: 'nonce-abc',
      issuedAt: DateTime.utc(2026, 12, 27, 12, 10, 0),
    );

    final decoded = jsonDecode(signed.payloadUtf8) as Map<String, Object?>;
    expect(decoded.keys.toList(), [
      'idempotency_key',
      'issued_at',
      'nonce',
      'public_key_b64',
      'purpose',
      'source_user_id',
      'target_user_id',
    ]);
    expect(decoded['purpose'], 'claim_account');
    expect(decoded['source_user_id'], 'anon-src-1');
    expect(decoded['target_user_id'], 'claimed-tgt-1');
    expect(
      await identityService.verifyCanonicalPayload(
        crypto.SignedPayload(
          publicKeyB64: signed.publicKeyB64,
          signatureB64: signed.signatureB64,
          payloadUtf8: signed.payloadUtf8,
        ),
      ),
      isTrue,
    );
  });

  test('transport SignedPayload and ClaimAccountRequest redact sensitive fields in toString()', () {
    const signed = SignedPayload(
      publicKeyB64: 'super-public-key',
      signatureB64: 'super-secret-signature',
      payloadUtf8: '{"secret":"value"}',
    );
    expect(signed.toString(), isNot(contains('super-secret-signature')));
    expect(signed.toString(), isNot(contains('secret')));

    const req = ClaimAccountRequest(
      idempotencyKey: 'idem-1',
      sourceUserId: 'src-1',
      sourceToken: 'eyJhbGciOiJIUzI1NiJ9.payload.sig',
      signed: signed,
    );
    expect(req.toString(), isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
  });
}
