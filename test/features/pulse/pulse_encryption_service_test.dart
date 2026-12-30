import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/crypto/handle_generator.dart';
import 'package:streak_buddy/domain/pulse/pulse_models.dart';
import 'package:streak_buddy/features/pulse/data/pulse_encryption_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';

void main() {
  // Fast deterministic Argon2id parameters for unit tests (keeps the test
  // suite snappy while exercising the real Argon2id KDF implementation).
  const testKdfParams = PulseKdfParams(
    memoryKib: 64,
    iterations: 1,
    parallelism: 1,
    hashLength: 32,
  );

  group('PulseEncryptionService — AES-256-GCM', () {
    final service = PulseEncryptionService();

    test('round-trips empty string, unicode/emoji, and 10,000-char body', () async {
      final dek = service.generateDek();
      const writingId = '550e8400-e29b-41d4-a716-446655440000';

      final bodies = <String>[
        '',
        'Today felt calmer 🌿 — café, naïve, 日本語, العربية, 👨‍👩‍👧‍👦',
        'A' * 10000,
      ];

      for (final body in bodies) {
        final encrypted = await service.encryptWritingBody(
          dekBytes: dek,
          writingId: writingId,
          plaintext: body,
        );

        expect(encrypted.cipherVersion, 1);
        expect(encrypted.bodyNonce.contains('='), isFalse);
        expect(encrypted.bodyCiphertext.contains('='), isFalse);
        expect(base64UrlNoPadDecode(encrypted.bodyNonce).length, 12);
        expect(
          base64UrlNoPadDecode(encrypted.bodyCiphertext).length,
          utf8.encode(body).length + 16,
        );

        final decrypted = await service.decryptWritingBody(
          dekBytes: dek,
          writingId: writingId,
          cipherVersion: encrypted.cipherVersion,
          bodyCiphertext: encrypted.bodyCiphertext,
          bodyNonce: encrypted.bodyNonce,
        );
        expect(decrypted, body);
      }
    });

    test('generates a fresh unique 96-bit nonce on repeated encrypts', () async {
      final dek = service.generateDek();
      const writingId = '11111111-1111-4111-8111-111111111111';
      const body = 'Identical reflection body';

      final nonces = <String>{};
      final ciphertexts = <String>{};
      for (var i = 0; i < 20; i++) {
        final encrypted = await service.encryptWritingBody(
          dekBytes: dek,
          writingId: writingId,
          plaintext: body,
        );
        expect(base64UrlNoPadDecode(encrypted.bodyNonce).length, 12);
        nonces.add(encrypted.bodyNonce);
        ciphertexts.add(encrypted.bodyCiphertext);
      }

      expect(nonces.length, 20);
      expect(ciphertexts.length, 20);
    });

    test(
      'fails cleanly without leaking key or plaintext on wrong AAD/DEK/tampering',
      () async {
        final dek = service.generateDek();
        final wrongDek = service.generateDek();
        final dekB64 = base64UrlNoPadEncode(dek);
        const secretText = 'SUPER-SENSITIVE-REFLECTION-TEXT-XYZ';
        const writingId = '11111111-1111-4111-8111-111111111111';

        final encrypted = await service.encryptWritingBody(
          dekBytes: dek,
          writingId: writingId,
          plaintext: secretText,
        );

        Future<void> expectCleanFailure(Future<String> Function() action) async {
          try {
            await action();
            fail('Expected PulseCryptoException');
          } on PulseCryptoException catch (err) {
            final text = err.toString();
            expect(text, isNot(contains(secretText)));
            expect(text, isNot(contains(dekB64)));
            expect(text, isNot(contains(encrypted.bodyCiphertext)));
          }
        }

        // Wrong writingId
        await expectCleanFailure(
          () => service.decryptWritingBody(
            dekBytes: dek,
            writingId: '22222222-2222-4222-8222-222222222222',
            cipherVersion: 1,
            bodyCiphertext: encrypted.bodyCiphertext,
            bodyNonce: encrypted.bodyNonce,
          ),
        );

        // Wrong cipherVersion
        await expectCleanFailure(
          () => service.decryptWritingBody(
            dekBytes: dek,
            writingId: writingId,
            cipherVersion: 2,
            bodyCiphertext: encrypted.bodyCiphertext,
            bodyNonce: encrypted.bodyNonce,
          ),
        );

        // Wrong DEK
        await expectCleanFailure(
          () => service.decryptWritingBody(
            dekBytes: wrongDek,
            writingId: writingId,
            cipherVersion: 1,
            bodyCiphertext: encrypted.bodyCiphertext,
            bodyNonce: encrypted.bodyNonce,
          ),
        );

        // Tampered ciphertext (flip last byte = tag byte)
        final ctBytes = Uint8List.fromList(
          base64UrlNoPadDecode(encrypted.bodyCiphertext),
        );
        ctBytes[ctBytes.length - 1] ^= 0x01;
        await expectCleanFailure(
          () => service.decryptWritingBody(
            dekBytes: dek,
            writingId: writingId,
            cipherVersion: 1,
            bodyCiphertext: base64UrlNoPadEncode(ctBytes),
            bodyNonce: encrypted.bodyNonce,
          ),
        );

        // Tampered nonce
        final nonceBytes = Uint8List.fromList(
          base64UrlNoPadDecode(encrypted.bodyNonce),
        );
        nonceBytes[0] ^= 0x80;
        await expectCleanFailure(
          () => service.decryptWritingBody(
            dekBytes: dek,
            writingId: writingId,
            cipherVersion: 1,
            bodyCiphertext: encrypted.bodyCiphertext,
            bodyNonce: base64UrlNoPadEncode(nonceBytes),
          ),
        );

        // Malformed nonce length
        await expectCleanFailure(
          () => service.decryptWritingBody(
            dekBytes: dek,
            writingId: writingId,
            cipherVersion: 1,
            bodyCiphertext: encrypted.bodyCiphertext,
            bodyNonce: base64UrlNoPadEncode(const [1, 2, 3]),
          ),
        );

        // Malformed base64url (padded)
        await expectCleanFailure(
          () => service.decryptWritingBody(
            dekBytes: dek,
            writingId: writingId,
            cipherVersion: 1,
            bodyCiphertext: '${encrypted.bodyCiphertext}=',
            bodyNonce: encrypted.bodyNonce,
          ),
        );
      },
    );

    test('matches frozen PulseAad fixture vectors (ADR 012)', () {
      final fixtureFile = File('test/fixtures/pulse_aad_vectors.json');
      final decoded =
          jsonDecode(fixtureFile.readAsStringSync()) as Map<String, dynamic>;
      final vectors = decoded['vectors'] as List<dynamic>;

      expect(vectors, isNotEmpty);
      for (final raw in vectors) {
        final vector = raw as Map<String, dynamic>;
        final writingId = vector['writing_id'] as String;
        final cipherVersion = vector['cipher_version'] as int;
        final expectedUtf8 = vector['canonical_utf8'] as String;
        final expectedB64 = vector['aad_base64url'] as String;
        final expectedHex = vector['aad_hex'] as String;

        expect(
          PulseAad.encodeString(
            writingId: writingId,
            cipherVersion: cipherVersion,
          ),
          expectedUtf8,
        );
        expect(
          PulseAad.encodeBase64Url(
            writingId: writingId,
            cipherVersion: cipherVersion,
          ),
          expectedB64,
        );
        expect(
          PulseAad.encodeHex(
            writingId: writingId,
            cipherVersion: cipherVersion,
          ),
          expectedHex,
        );
      }
    });
  });

  group('PulseEncryptionService — Argon2id recovery wrap/unwrap', () {
    final service = PulseEncryptionService();

    test('wraps and unwraps DEK with passphrase', () async {
      final dek = service.generateDek();
      const passphrase = '  correct horse battery staple  ';

      final envelope = await service.wrapDek(
        dekBytes: dek,
        secret: passphrase,
        kdfParams: testKdfParams,
      );

      expect(envelope.kdfAlg, 'argon2id');
      expect(envelope.envelopeVersion, 1);
      expect(envelope.kdfParamsJson, testKdfParams.toJson());
      expect(base64UrlNoPadDecode(envelope.kdfSalt).length, 16);
      expect(base64UrlNoPadDecode(envelope.wrappedDekNonce).length, 12);

      // JSON round-trip
      final restored = PulseKeyEnvelope.fromJson(envelope.toJson());
      final unwrapped = await service.unwrapDek(
        envelope: restored,
        secret: 'correct horse battery staple',
      );
      expect(unwrapped, equals(dek));
    });

    test('wraps and unwraps DEK with generated recovery code', () async {
      final dek = service.generateDek();
      final code = service.generateRecoveryCode();

      final envelope = await service.wrapDek(
        dekBytes: dek,
        secret: code,
        kdfParams: testKdfParams,
        isRecoveryCode: true,
      );

      // Lowercase and stripped formats unwrap identically.
      final unwrappedLower = await service.unwrapDek(
        envelope: envelope,
        secret: code.toLowerCase(),
        isRecoveryCode: true,
      );
      final unwrappedRaw = await service.unwrapDek(
        envelope: envelope,
        secret: code.replaceAll('-', ''),
        isRecoveryCode: true,
      );

      expect(unwrappedLower, equals(dek));
      expect(unwrappedRaw, equals(dek));
    });

    test(
      'wrong recovery secret throws PulseWrongRecoverySecretException without leaking secret',
      () async {
        final dek = service.generateDek();
        const rightSecret = 'my-super-secret-passphrase';
        const wrongSecret = 'wrong-secret-attempt-999';
        final dekB64 = base64UrlNoPadEncode(dek);

        final envelope = await service.wrapDek(
          dekBytes: dek,
          secret: rightSecret,
          kdfParams: testKdfParams,
        );

        try {
          await service.unwrapDek(envelope: envelope, secret: wrongSecret);
          fail('Expected PulseWrongRecoverySecretException');
        } on PulseWrongRecoverySecretException catch (err) {
          final text = err.toString();
          expect(text, isNot(contains(rightSecret)));
          expect(text, isNot(contains(wrongSecret)));
          expect(text, isNot(contains(dekB64)));
        }
      },
    );

    test('rejects unsupported kdfAlg or envelopeVersion', () async {
      final dek = service.generateDek();
      final envelope = await service.wrapDek(
        dekBytes: dek,
        secret: 'valid-passphrase',
        kdfParams: testKdfParams,
      );

      final badAlg = PulseKeyEnvelope(
        wrappedDekCiphertext: envelope.wrappedDekCiphertext,
        wrappedDekNonce: envelope.wrappedDekNonce,
        kdfAlg: 'pbkdf2',
        kdfParamsJson: envelope.kdfParamsJson,
        kdfSalt: envelope.kdfSalt,
        envelopeVersion: envelope.envelopeVersion,
      );
      await expectLater(
        () => service.unwrapDek(envelope: badAlg, secret: 'valid-passphrase'),
        throwsA(isA<PulseCryptoException>()),
      );

      final badVersion = PulseKeyEnvelope(
        wrappedDekCiphertext: envelope.wrappedDekCiphertext,
        wrappedDekNonce: envelope.wrappedDekNonce,
        kdfAlg: envelope.kdfAlg,
        kdfParamsJson: envelope.kdfParamsJson,
        kdfSalt: envelope.kdfSalt,
        envelopeVersion: 99,
      );
      await expectLater(
        () => service.unwrapDek(
          envelope: badVersion,
          secret: 'valid-passphrase',
        ),
        throwsA(isA<PulseCryptoException>()),
      );
    });
  });

  group('Recovery code format & normalization', () {
    final service = PulseEncryptionService();

    test('uses unambiguous Crockford Base32 alphabet and 160-bit entropy', () {
      const forbidden = ['I', 'L', 'O', 'U'];
      final seen = <String>{};

      for (var i = 0; i < 50; i++) {
        final code = service.generateRecoveryCode();
        // 8 groups of 4 chars separated by 7 hyphens = 39 chars.
        expect(code.length, 39);
        expect(
          RegExp(r'^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){7}$')
              .hasMatch(code),
          isTrue,
        );
        for (final bad in forbidden) {
          expect(code.contains(bad), isFalse);
        }
        seen.add(code);
      }
      expect(seen.length, 50);
    });

    test('normalizes formatted, raw, and lowercase recovery codes identically', () {
      final code = service.generateRecoveryCode();
      final canonical = PulseEncryptionService.normalizeRecoveryCode(code);
      expect(canonical.length, 32);
      expect(
        PulseEncryptionService.normalizeRecoveryCode('  ${code.toLowerCase()}  '),
        canonical,
      );
      expect(
        PulseEncryptionService.normalizeRecoveryCode(code.replaceAll('-', '')),
        canonical,
      );
      expect(
        PulseEncryptionService.normalizeRecoveryCode(code.replaceAll('-', ' ')),
        canonical,
      );
    });
  });

  group('PulseEncryptionService — reencryptWritingBody (ADR 012)', () {
    final service = PulseEncryptionService();

    test(
      're-encrypts under newDek with fresh nonce and fails under oldDek',
      () async {
        final oldDek = service.generateDek();
        final newDek = service.generateDek();
        const writingId = '550e8400-e29b-41d4-a716-446655440000';
        const plaintext = 'Entry created before account key conflict';

        final original = await service.encryptWritingBody(
          dekBytes: oldDek,
          writingId: writingId,
          plaintext: plaintext,
          cipherVersion: 1,
        );

        final reencrypted = await service.reencryptWritingBody(
          oldDek: oldDek,
          newDek: newDek,
          writingId: writingId,
          cipherVersion: 1,
          bodyCiphertext: original.bodyCiphertext,
          bodyNonce: original.bodyNonce,
        );

        expect(reencrypted.cipherVersion, 1);
        expect(reencrypted.bodyNonce, isNot(equals(original.bodyNonce)));

        final decryptedWithNew = await service.decryptWritingBody(
          dekBytes: newDek,
          writingId: writingId,
          cipherVersion: 1,
          bodyCiphertext: reencrypted.bodyCiphertext,
          bodyNonce: reencrypted.bodyNonce,
        );
        expect(decryptedWithNew, plaintext);

        await expectLater(
          () => service.decryptWritingBody(
            dekBytes: oldDek,
            writingId: writingId,
            cipherVersion: 1,
            bodyCiphertext: reencrypted.bodyCiphertext,
            bodyNonce: reencrypted.bodyNonce,
          ),
          throwsA(isA<PulseCryptoException>()),
        );
      },
    );
  });

  group('PulseKeyStore', () {
    test('creates, reads, and preserves active DEK', () async {
      final store = InMemoryPulseKeyStore();

      expect(await store.readDek(), isNull);
      final created = await store.readOrCreateDekBytes();
      expect(created.length, 32);

      final reread = await store.readOrCreateDekBytes();
      expect(reread, equals(created));
    });

    test(
      'empty or corrupt stored value throws PulseKeyStorageException without overwriting',
      () async {
        final emptyStore = InMemoryPulseKeyStore(initialDek: '');
        await expectLater(
          () => emptyStore.readOrCreateDekBytes(),
          throwsA(isA<PulseKeyStorageException>()),
        );
        expect(emptyStore.rawStoredDek, '');

        const corruptValue = 'not-a-valid-32-byte-dek!!';
        final corruptStore = InMemoryPulseKeyStore(initialDek: corruptValue);
        try {
          await corruptStore.readOrCreateDekBytes();
          fail('Expected PulseKeyStorageException');
        } on PulseKeyStorageException catch (err) {
          expect(err.toString(), isNot(contains(corruptValue)));
        }
        // Corrupt value must remain untouched (never regenerated over).
        expect(corruptStore.rawStoredDek, corruptValue);

        // Wrong byte length (16 bytes instead of 32).
        final shortDek = base64UrlNoPadEncode(List<int>.filled(16, 7));
        final shortStore = InMemoryPulseKeyStore(initialDek: shortDek);
        await expectLater(
          () => shortStore.readDek(),
          throwsA(isA<PulseKeyStorageException>()),
        );
        expect(shortStore.rawStoredDek, shortDek);
      },
    );

    test('pending/old DEK rotation lifecycle is crash-safe and idempotent', () async {
      final service = PulseEncryptionService();
      final store = InMemoryPulseKeyStore();

      final oldDek = service.generateDek();
      final newDek = service.generateDek();
      await store.writeDekBytes(oldDek);

      expect(await store.readPendingDek(), isNull);

      await store.beginDekRotation(newDekBytes: newDek);
      expect(await store.readDekBytes(), equals(newDek));
      expect(await store.readPendingDekBytes(), equals(oldDek));

      // Retrying beginDekRotation before completion must NOT overwrite pending oldDek.
      await store.beginDekRotation(newDekBytes: newDek);
      expect(await store.readDekBytes(), equals(newDek));
      expect(await store.readPendingDekBytes(), equals(oldDek));

      await store.completeDekRotation();
      expect(await store.readDekBytes(), equals(newDek));
      expect(await store.readPendingDek(), isNull);
    });

    test(
      'corrupt pending DEK throws PulseKeyStorageException without overwriting either slot',
      () async {
        final service = PulseEncryptionService();
        final activeDek = service.generateDek();
        final activeDekB64 = base64UrlNoPadEncode(activeDek);
        final newDek = service.generateDek();
        const corruptPending = 'corrupt-pending-dek-value!!';

        final store = InMemoryPulseKeyStore(
          initialDek: activeDekB64,
          initialPendingDek: corruptPending,
        );

        try {
          await store.readPendingDek();
          fail('Expected PulseKeyStorageException');
        } on PulseKeyStorageException catch (err) {
          expect(err.toString(), isNot(contains(corruptPending)));
        }

        await expectLater(
          () => store.beginDekRotation(newDekBytes: newDek),
          throwsA(isA<PulseKeyStorageException>()),
        );

        expect(store.rawStoredDek, activeDekB64);
        expect(store.rawStoredPendingDek, corruptPending);
      },
    );
  });

  group('S3 review targeted negative tests', () {
    final service = PulseEncryptionService();

    // Helper: flips the lowest unused trailing bit of an unpadded base64url
    // string whose decoded length is not a multiple of 3 bytes.
    String flipTrailingBit(String b64Url) {
      const alphabet =
          'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
      final last = b64Url[b64Url.length - 1];
      final idx = alphabet.indexOf(last);
      expect(idx, greaterThanOrEqualTo(0));
      final mutated = alphabet[idx ^ 0x01];
      return '${b64Url.substring(0, b64Url.length - 1)}$mutated';
    }

    test('rejects non-canonical trailing bits in base64url DEK, nonce, and ciphertext', () async {
      // 32-byte DEK -> 43 base64url chars (4 trailing pad bits).
      final dek = service.generateDek();
      final dekB64 = base64UrlNoPadEncode(dek);
      final nonCanonicalDek = flipTrailingBit(dekB64);
      final dekStore = InMemoryPulseKeyStore(initialDek: nonCanonicalDek);
      await expectLater(
        () => dekStore.readDek(),
        throwsA(isA<PulseKeyStorageException>()),
      );
      expect(dekStore.rawStoredDek, nonCanonicalDek);

      // 1-byte plaintext -> 17-byte (ciphertext || 16-byte tag) -> 23 chars
      // (2 trailing pad bits).
      const writingId = '11111111-1111-4111-8111-111111111111';
      final encrypted = await service.encryptWritingBody(
        dekBytes: dek,
        writingId: writingId,
        plaintext: 'a',
      );
      final nonCanonicalCt = flipTrailingBit(encrypted.bodyCiphertext);
      expect(
        () => base64UrlNoPadDecode(nonCanonicalCt),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        () => service.decryptWritingBody(
          dekBytes: dek,
          writingId: writingId,
          cipherVersion: encrypted.cipherVersion,
          bodyCiphertext: nonCanonicalCt,
          bodyNonce: encrypted.bodyNonce,
        ),
        throwsA(isA<PulseCryptoException>()),
      );

      // 12-byte nonce is an exact multiple of 3 bytes (no trailing pad bits),
      // so test non-canonical decoding on a 13-byte nonce-like payload too,
      // and verify wrong-length/non-canonical nonce fails cleanly.
      final nonCanonicalNonce = flipTrailingBit(
        base64UrlNoPadEncode(List<int>.filled(13, 0)),
      );
      await expectLater(
        () => service.decryptWritingBody(
          dekBytes: dek,
          writingId: writingId,
          cipherVersion: encrypted.cipherVersion,
          bodyCiphertext: encrypted.bodyCiphertext,
          bodyNonce: nonCanonicalNonce,
        ),
        throwsA(isA<PulseCryptoException>()),
      );
    });

    test('validates PulseKdfParams types, invariants, and DoS upper bounds', () {
      // Missing / non-int fields
      expect(
        () => PulseKdfParams.fromJson(const <String, Object?>{
          'memory_kib': 64,
          'iterations': 1,
          'parallelism': 1,
        }),
        throwsA(isA<PulseCryptoException>()),
      );
      expect(
        () => PulseKdfParams.fromJson(const <String, Object?>{
          'memory_kib': '64',
          'iterations': 1,
          'parallelism': 1,
          'hash_length': 32,
        }),
        throwsA(isA<PulseCryptoException>()),
      );

      // Below minimums
      expect(
        () => const PulseKdfParams(
          memoryKib: 4,
          iterations: 1,
          parallelism: 1,
          hashLength: 32,
        ).validate(),
        throwsA(isA<PulseCryptoException>()),
      );
      expect(
        () => const PulseKdfParams(
          memoryKib: 64,
          iterations: 0,
          parallelism: 1,
          hashLength: 32,
        ).validate(),
        throwsA(isA<PulseCryptoException>()),
      );
      expect(
        () => const PulseKdfParams(
          memoryKib: 64,
          iterations: 1,
          parallelism: 0,
          hashLength: 32,
        ).validate(),
        throwsA(isA<PulseCryptoException>()),
      );

      // hash_length != 32
      expect(
        () => const PulseKdfParams(
          memoryKib: 64,
          iterations: 1,
          parallelism: 1,
          hashLength: 16,
        ).validate(),
        throwsA(isA<PulseCryptoException>()),
      );

      // RFC 9106 invariant: memory_kib < 8 * parallelism
      expect(
        () => const PulseKdfParams(
          memoryKib: 16,
          iterations: 1,
          parallelism: 4, // requires >= 32 KiB
          hashLength: 32,
        ).validate(),
        throwsA(isA<PulseCryptoException>()),
      );

      // Upper DoS bounds
      expect(
        () => const PulseKdfParams(
          memoryKib: PulseKdfParams.maxMemoryKib + 1,
          iterations: 1,
          parallelism: 1,
          hashLength: 32,
        ).validate(),
        throwsA(isA<PulseCryptoException>()),
      );
      expect(
        () => const PulseKdfParams(
          memoryKib: 64,
          iterations: PulseKdfParams.maxIterations + 1,
          parallelism: 1,
          hashLength: 32,
        ).validate(),
        throwsA(isA<PulseCryptoException>()),
      );
      expect(
        () => const PulseKdfParams(
          memoryKib: 64,
          iterations: 1,
          parallelism: PulseKdfParams.maxParallelism + 1,
          hashLength: 32,
        ).validate(),
        throwsA(isA<PulseCryptoException>()),
      );
    });

    test('rejects tampered PulseKeyEnvelope fields and oversized ciphertext', () async {
      final dek = service.generateDek();
      const secret = 'correct horse battery staple';
      final envelope = await service.wrapDek(
        dekBytes: dek,
        secret: secret,
        kdfParams: testKdfParams,
      );

      String flipByte(String b64Url, int index) {
        final bytes = Uint8List.fromList(base64UrlNoPadDecode(b64Url));
        bytes[index] ^= 0x01;
        return base64UrlNoPadEncode(bytes);
      }

      // Flipped byte in wrappedDekCiphertext
      await expectLater(
        () => service.unwrapDek(
          envelope: PulseKeyEnvelope(
            wrappedDekCiphertext: flipByte(envelope.wrappedDekCiphertext, 0),
            wrappedDekNonce: envelope.wrappedDekNonce,
            kdfAlg: envelope.kdfAlg,
            kdfParamsJson: envelope.kdfParamsJson,
            kdfSalt: envelope.kdfSalt,
            envelopeVersion: envelope.envelopeVersion,
          ),
          secret: secret,
        ),
        throwsA(isA<PulseWrongRecoverySecretException>()),
      );

      // Flipped byte in wrappedDekNonce
      await expectLater(
        () => service.unwrapDek(
          envelope: PulseKeyEnvelope(
            wrappedDekCiphertext: envelope.wrappedDekCiphertext,
            wrappedDekNonce: flipByte(envelope.wrappedDekNonce, 0),
            kdfAlg: envelope.kdfAlg,
            kdfParamsJson: envelope.kdfParamsJson,
            kdfSalt: envelope.kdfSalt,
            envelopeVersion: envelope.envelopeVersion,
          ),
          secret: secret,
        ),
        throwsA(isA<PulseWrongRecoverySecretException>()),
      );

      // Flipped byte in kdfSalt
      await expectLater(
        () => service.unwrapDek(
          envelope: PulseKeyEnvelope(
            wrappedDekCiphertext: envelope.wrappedDekCiphertext,
            wrappedDekNonce: envelope.wrappedDekNonce,
            kdfAlg: envelope.kdfAlg,
            kdfParamsJson: envelope.kdfParamsJson,
            kdfSalt: flipByte(envelope.kdfSalt, 0),
            envelopeVersion: envelope.envelopeVersion,
          ),
          secret: secret,
        ),
        throwsA(isA<PulseWrongRecoverySecretException>()),
      );

      // Wrong kdfSalt length
      await expectLater(
        () => service.unwrapDek(
          envelope: PulseKeyEnvelope(
            wrappedDekCiphertext: envelope.wrappedDekCiphertext,
            wrappedDekNonce: envelope.wrappedDekNonce,
            kdfAlg: envelope.kdfAlg,
            kdfParamsJson: envelope.kdfParamsJson,
            kdfSalt: base64UrlNoPadEncode(List<int>.filled(8, 1)),
            envelopeVersion: envelope.envelopeVersion,
          ),
          secret: secret,
        ),
        throwsA(isA<PulseCryptoException>()),
      );

      // Oversized wrappedDekCiphertext must fail before Argon2id runs.
      final oversizedCt = base64UrlNoPadEncode([
        ...base64UrlNoPadDecode(envelope.wrappedDekCiphertext),
        0x00,
      ]);
      await expectLater(
        () => service.unwrapDek(
          envelope: PulseKeyEnvelope(
            wrappedDekCiphertext: oversizedCt,
            wrappedDekNonce: envelope.wrappedDekNonce,
            kdfAlg: envelope.kdfAlg,
            kdfParamsJson: const <String, Object?>{
              'memory_kib': PulseKdfParams.maxMemoryKib,
              'iterations': PulseKdfParams.maxIterations,
              'parallelism': 1,
              'hash_length': 32,
            },
            kdfSalt: envelope.kdfSalt,
            envelopeVersion: envelope.envelopeVersion,
          ),
          secret: secret,
        ),
        throwsA(isA<PulseCryptoException>()),
      );
    });

    test('rejects invalid recovery secrets without echoing input', () {
      expect(
        () => PulseEncryptionService.normalizePassphrase(''),
        throwsA(isA<PulseCryptoException>()),
      );
      expect(
        () => PulseEncryptionService.normalizePassphrase('   \t\n  '),
        throwsA(isA<PulseCryptoException>()),
      );

      const badCodes = <String>[
        'AAAA-BBBB-CCCC-DDDI',
        'AAAA-BBBB-CCCC-DDDL',
        'AAAA-BBBB-CCCC-DDDO',
        'AAAA-BBBB-CCCC-DDDU',
        'AAAA-BBBB-CCCC-DDD!',
      ];
      for (final badCode in badCodes) {
        try {
          PulseEncryptionService.normalizeRecoveryCode(badCode);
          fail('Expected PulseCryptoException for $badCode');
        } on PulseCryptoException catch (err) {
          expect(err.toString(), isNot(contains(badCode)));
        }
      }
    });

    test('reencryptWritingBody rejects wrong oldDek and invalid newDek length', () async {
      final oldDek = service.generateDek();
      final wrongOldDek = service.generateDek();
      final newDek = service.generateDek();
      const writingId = '550e8400-e29b-41d4-a716-446655440000';

      final encrypted = await service.encryptWritingBody(
        dekBytes: oldDek,
        writingId: writingId,
        plaintext: 'Entry to re-encrypt',
      );

      await expectLater(
        () => service.reencryptWritingBody(
          oldDek: wrongOldDek,
          newDek: newDek,
          writingId: writingId,
          cipherVersion: encrypted.cipherVersion,
          bodyCiphertext: encrypted.bodyCiphertext,
          bodyNonce: encrypted.bodyNonce,
        ),
        throwsA(isA<PulseCryptoException>()),
      );

      await expectLater(
        () => service.reencryptWritingBody(
          oldDek: oldDek,
          newDek: List<int>.filled(16, 42),
          writingId: writingId,
          cipherVersion: encrypted.cipherVersion,
          bodyCiphertext: encrypted.bodyCiphertext,
          bodyNonce: encrypted.bodyNonce,
        ),
        throwsA(isA<PulseCryptoException>()),
      );
    });
  });
}
