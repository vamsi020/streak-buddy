import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/app.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/crypto/handle_generator.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/core/router/app_router.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';

void main() {
  group('IdentityService', () {
    late AppDatabase db;
    late InMemorySecureKeyStore keyStore;
    late FakeLocalDateClock clock;
    late IdentityService service;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      keyStore = InMemorySecureKeyStore();
      clock = FakeLocalDateClock(
        today: LocalDate(2026, 12, 26),
        nowUtc: DateTime.utc(2026, 12, 26, 10, 30, 0),
      );
      service = IdentityService(database: db, keyStore: keyStore, clock: clock);
    });

    tearDown(() async {
      await db.close();
    });

    test('fresh install generates Ed25519 keypair, persists seed and profile with exact formats', () async {
      final identity = await service.ensureIdentity();

      // Seed stored in SecureKeyStore as unpadded base64url (32 bytes -> 43 chars).
      final storedSeed = keyStore.storedSeed;
      expect(storedSeed, isNotNull);
      expect(storedSeed!.length, 43);
      expect(storedSeed.contains('='), isFalse);
      expect(base64UrlNoPadDecode(storedSeed).length, 32);

      // Public identifier format invariants per ADR 002 & Spec 001.
      expect(identity.anonymousId, matches(RegExp(r'^anon_[0-9a-f]{16}$')));
      expect(identity.anonymousId.length, 21);

      expect(identity.publicKeyB64.length, 43);
      expect(identity.publicKeyB64.contains('='), isFalse);
      expect(base64UrlNoPadDecode(identity.publicKeyB64).length, 32);

      expect(
        identity.publicKeyFingerprint,
        matches(RegExp(r'^[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$')),
      );
      expect(identity.publicKeyFingerprint.length, 19);

      expect(
        identity.displayHandle,
        matches(RegExp(r'^[A-Z][a-z]+-[A-Z][a-z]+-[0-9A-F]{4}$')),
      );
      final handleParts = identity.displayHandle.split('-');
      expect(IdentityHandleGenerator.adjectives, contains(handleParts[0]));
      expect(IdentityHandleGenerator.nouns, contains(handleParts[1]));

      expect(identity.disclosureAcknowledgedAt, isNull);
      expect(identity.isDisclosureAcknowledged, isFalse);
      expect(identity.createdAt, DateTime.utc(2026, 12, 26, 10, 30, 0));
      expect(identity.updatedAt, DateTime.utc(2026, 12, 26, 10, 30, 0));

      // Verify singleton row in SQLite identity_profile table.
      final rows = await db.select(db.identityProfiles).get();
      expect(rows, hasLength(1));
      final row = rows.single;
      expect(row.id, 'local');
      expect(row.anonymousId, identity.anonymousId);
      expect(row.publicKeyB64, identity.publicKeyB64);
      expect(row.publicKeyFingerprint, identity.publicKeyFingerprint);
      expect(row.displayHandle, identity.displayHandle);
      expect(row.disclosureAcknowledgedAt, isNull);
    });

    test('subsequent ensureIdentity reloads existing keypair deterministically without regenerating', () async {
      final first = await service.ensureIdentity();
      final firstSeed = keyStore.storedSeed;

      clock.setNowUtc(DateTime.utc(2026, 12, 27, 8, 0, 0));
      final second = await service.ensureIdentity();

      expect(keyStore.storedSeed, firstSeed);
      expect(second, first);
    });

    test('reconciles missing identity_profile row from existing secure-storage seed without regenerating key', () async {
      final first = await service.ensureIdentity();
      final originalSeed = keyStore.storedSeed;

      // Simulate DB wipe/reset while secure storage still holds the key.
      await db.delete(db.identityProfiles).go();
      expect(await db.select(db.identityProfiles).get(), isEmpty);

      clock.setNowUtc(DateTime.utc(2026, 12, 27, 9, 0, 0));
      final reconciled = await service.ensureIdentity();

      expect(keyStore.storedSeed, originalSeed);
      expect(reconciled.anonymousId, first.anonymousId);
      expect(reconciled.publicKeyB64, first.publicKeyB64);
      expect(reconciled.publicKeyFingerprint, first.publicKeyFingerprint);
      expect(reconciled.displayHandle, first.displayHandle);
      expect(reconciled.disclosureAcknowledgedAt, isNull);
    });

    test('reconciles mismatched identity_profile row when public key changes and resets disclosure', () async {
      final initial = await service.acknowledgeDeviceLossDisclosure();
      expect(initial.isDisclosureAcknowledged, isTrue);

      // Replace seed in secure storage with a different valid 32-byte seed.
      final newKeyPair = await Ed25519().newKeyPair();
      final newSeedB64 = base64UrlNoPadEncode(
        await newKeyPair.extractPrivateKeyBytes(),
      );
      await keyStore.writeSeed(newSeedB64);

      clock.setNowUtc(DateTime.utc(2026, 12, 28, 12, 0, 0));
      final reconciled = await service.ensureIdentity();

      expect(keyStore.storedSeed, newSeedB64);
      expect(reconciled.publicKeyB64, isNot(initial.publicKeyB64));
      expect(reconciled.anonymousId, isNot(initial.anonymousId));
      expect(reconciled.disclosureAcknowledgedAt, isNull);
      expect(reconciled.isDisclosureAcknowledged, isFalse);
    });

    test('reconciles drifted metadata for the same public key while preserving disclosure acknowledgment', () async {
      final initial = await service.acknowledgeDeviceLossDisclosure();
      final acknowledgedAt = initial.disclosureAcknowledgedAt;

      // Corrupt display_handle in DB while keeping public_key_b64 intact.
      await (db.update(
        db.identityProfiles,
      )..where((t) => t.id.equals('local'))).write(
        const IdentityProfilesCompanion(
          displayHandle: Value('Stale-Handle-0000'),
        ),
      );

      clock.setNowUtc(DateTime.utc(2026, 12, 28, 14, 0, 0));
      final reconciled = await service.ensureIdentity();

      expect(reconciled.displayHandle, initial.displayHandle);
      expect(reconciled.publicKeyB64, initial.publicKeyB64);
      expect(reconciled.disclosureAcknowledgedAt, acknowledgedAt);
      expect(reconciled.isDisclosureAcknowledged, isTrue);
    });

    test('acknowledgeDeviceLossDisclosure persists UTC timestamp and updates state', () async {
      await service.ensureIdentity();

      final ackTime = DateTime.utc(2026, 12, 26, 11, 45, 12);
      clock.setNowUtc(ackTime);

      final acknowledged = await service.acknowledgeDeviceLossDisclosure();

      expect(acknowledged.isDisclosureAcknowledged, isTrue);
      expect(acknowledged.disclosureAcknowledgedAt, ackTime);
      expect(acknowledged.updatedAt, ackTime);

      final row = await (db.select(
        db.identityProfiles,
      )..where((t) => t.id.equals('local'))).getSingle();
      expect(row.disclosureAcknowledgedAt, ackTime.toIso8601String());
      expect(row.updatedAt, ackTime.toIso8601String());
    });

    test('canonicalizeJson recursively sorts nested map keys while preserving list order', () {
      final payload = <String, Object?>{
        'z': 1,
        'a': <String, Object?>{
          'd': true,
          'b': <Object?>[
            <String, Object?>{'y': 2, 'x': 1},
            'second',
            null,
          ],
          'c': 'hello',
        },
        'm': 'middle',
      };

      final canonical = canonicalizeJson(payload);
      expect(
        canonical,
        '{"a":{"b":[{"x":1,"y":2},"second",null],"c":"hello","d":true},"m":"middle","z":1}',
      );
    });

    test(
      'signCanonicalPayload creates the persisted identity on first use',
      () async {
        expect(keyStore.storedSeed, isNull);
        final signed = await service.signCanonicalPayload(const {
          'action': 'claim',
        });
        final identity = await service.ensureIdentity();
        expect(signed.publicKeyB64, identity.publicKeyB64);
        expect(keyStore.storedSeed, isNotNull);
        expect(
          (await db.select(db.identityProfiles).get()).single.publicKeyB64,
          identity.publicKeyB64,
        );
        expect(await service.verifyCanonicalPayload(signed), isTrue);
      },
    );

    test('signCanonicalPayload and verifyCanonicalPayload round-trip and reject tampering', () async {
      final identity = await service.ensureIdentity();

      final payload = <String, Object?>{
        'nonce': 'challenge-12345',
        'anonymous_id': identity.anonymousId,
        'meta': <String, Object?>{'version': 1, 'client': 'flutter'},
        'items': <Object?>[
          <String, Object?>{'b': 2, 'a': 1},
        ],
      };

      final signed = await service.signCanonicalPayload(payload);

      expect(signed.publicKeyB64, identity.publicKeyB64);
      expect(signed.signatureB64.contains('='), isFalse);
      expect(base64UrlNoPadDecode(signed.signatureB64).length, 64);
      expect(
        signed.payloadUtf8,
        '{"anonymous_id":"${identity.anonymousId}",'
        '"items":[{"a":1,"b":2}],'
        '"meta":{"client":"flutter","version":1},'
        '"nonce":"challenge-12345"}',
      );

      // Valid signature verifies true.
      expect(await service.verifyCanonicalPayload(signed), isTrue);

      // Tampered payload verifies false.
      final tamperedPayload = SignedPayload(
        publicKeyB64: signed.publicKeyB64,
        signatureB64: signed.signatureB64,
        payloadUtf8: signed.payloadUtf8.replaceFirst(
          'challenge-12345',
          'challenge-12346',
        ),
      );
      expect(await service.verifyCanonicalPayload(tamperedPayload), isFalse);

      // Tampered signature verifies false.
      final sigBytes = base64UrlNoPadDecode(signed.signatureB64);
      sigBytes[0] ^= 0x01;
      final tamperedSig = SignedPayload(
        publicKeyB64: signed.publicKeyB64,
        signatureB64: base64UrlNoPadEncode(sigBytes),
        payloadUtf8: signed.payloadUtf8,
      );
      expect(await service.verifyCanonicalPayload(tamperedSig), isFalse);

      // Valid unpadded public key from a second Ed25519 keypair is rejected
      // by Ed25519 signature verification itself (not base64 validation).
      final otherKeyPair = await Ed25519().newKeyPair();
      final otherPublicKey = await otherKeyPair.extractPublicKey();
      final otherPublicKeyB64 = base64UrlNoPadEncode(otherPublicKey.bytes);
      expect(otherPublicKeyB64.contains('='), isFalse);
      expect(
        await service.verifyCanonicalPayload(
          SignedPayload(
            publicKeyB64: otherPublicKeyB64,
            signatureB64: signed.signatureB64,
            payloadUtf8: signed.payloadUtf8,
          ),
        ),
        isFalse,
      );

      // Malformed / invalid base64 / padded / wrong length never throws, returns false.
      expect(
        await service.verifyCanonicalPayload(
          SignedPayload(
            publicKeyB64: 'not-valid-base64!!!',
            signatureB64: signed.signatureB64,
            payloadUtf8: signed.payloadUtf8,
          ),
        ),
        isFalse,
      );
      expect(
        await service.verifyCanonicalPayload(
          SignedPayload(
            publicKeyB64: base64Url.encode(List<int>.filled(32, 1)),
            signatureB64: signed.signatureB64,
            payloadUtf8: signed.payloadUtf8,
          ),
        ),
        isFalse,
      );
      expect(
        await service.verifyCanonicalPayload(
          SignedPayload(
            publicKeyB64: base64UrlNoPadEncode(List<int>.filled(16, 1)),
            signatureB64: signed.signatureB64,
            payloadUtf8: signed.payloadUtf8,
          ),
        ),
        isFalse,
      );
    });

    test('throws IdentityStorageException on secure storage read/write failure or corrupted seed', () async {
      keyStore.failOnRead = true;
      await expectLater(
        service.ensureIdentity(),
        throwsA(isA<IdentityStorageException>()),
      );

      keyStore.failOnRead = false;
      keyStore.failOnWrite = true;
      await expectLater(
        service.ensureIdentity(),
        throwsA(isA<IdentityStorageException>()),
      );

      // Corrupted seed in storage.
      keyStore.failOnWrite = false;
      await keyStore.writeSeed('short');
      await expectLater(
        service.ensureIdentity(),
        throwsA(isA<IdentityStorageException>()),
      );
    });

    test('IdentityStorageException.toString() never leaks malformed stored seed material', () async {
      const malformedSeed = 'secretSeedMaterial_12345678901234567890123!';
      await keyStore.writeSeed(malformedSeed);

      await expectLater(
        service.ensureIdentity(),
        throwsA(
          isA<IdentityStorageException>().having(
            (e) => e.toString(),
            'toString()',
            isNot(contains(malformedSeed)),
          ),
        ),
      );
    });

    test('empty string seed in secure storage throws IdentityStorageException without regenerating', () async {
      await keyStore.writeSeed('');

      await expectLater(
        service.ensureIdentity(),
        throwsA(isA<IdentityStorageException>()),
      );
      expect(keyStore.storedSeed, '');
    });

    test('coalesces concurrent ensureIdentity calls on fresh install without key overwrite or DB conflict', () async {
      final results = await Future.wait<AnonymousIdentity>([
        service.ensureIdentity(),
        service.ensureIdentity(),
      ]);

      expect(results[0], results[1]);
      expect(keyStore.storedSeed, isNotNull);

      final rows = await db.select(db.identityProfiles).get();
      expect(rows, hasLength(1));
      expect(rows.single.anonymousId, results[0].anonymousId);
      expect(rows.single.publicKeyB64, results[0].publicKeyB64);
    });

    test('fixed-seed golden vector matches independently computed SHA-256 bytes 0..7 and 8..11', () async {
      final fixedSeed = List<int>.generate(32, (i) => i);
      await keyStore.writeSeed(base64UrlNoPadEncode(fixedSeed));

      final identity = await service.ensureIdentity();

      // Independently derive public key and SHA-256 digest.
      final keyPair = await Ed25519().newKeyPairFromSeed(fixedSeed);
      final publicKeyBytes = (await keyPair.extractPublicKey()).bytes;
      final digest = (await Sha256().hash(publicKeyBytes)).bytes;

      String hexOf(List<int> bytes, {required bool upper}) {
        final raw = bytes
            .map((b) => b.toRadixString(16).padLeft(2, '0'))
            .join();
        return upper ? raw.toUpperCase() : raw;
      }

      final lowerBytes0To7 = hexOf(digest.sublist(0, 8), upper: false);
      final upperBytes0To7 = lowerBytes0To7.toUpperCase();
      final expectedAnonymousId = 'anon_$lowerBytes0To7';
      final expectedFingerprint =
          '${upperBytes0To7.substring(0, 4)}-'
          '${upperBytes0To7.substring(4, 8)}-'
          '${upperBytes0To7.substring(8, 12)}-'
          '${upperBytes0To7.substring(12, 16)}';
      final expectedAdjective =
          IdentityHandleGenerator.adjectives[digest[8] % 64];
      final expectedNoun = IdentityHandleGenerator.nouns[digest[9] % 64];
      final expectedSuffix = hexOf(digest.sublist(10, 12), upper: true);
      final expectedDisplayHandle =
          '$expectedAdjective-$expectedNoun-$expectedSuffix';

      expect(identity.publicKeyB64, base64UrlNoPadEncode(publicKeyBytes));
      expect(identity.anonymousId, expectedAnonymousId);
      expect(identity.publicKeyFingerprint, expectedFingerprint);
      expect(identity.displayHandle, expectedDisplayHandle);
    });

    test('matches shared cross-language crypto_parity_vectors.json byte-for-byte', () async {
      final raw = File('test/fixtures/crypto_parity_vectors.json')
          .readAsStringSync();
      final fixture = jsonDecode(raw) as Map<String, Object?>;

      final identities = (fixture['identities'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(identities, isNotEmpty);

      for (final vector in identities) {
        final seedB64 = vector['seed_b64'] as String;
        final seedBytes = base64UrlNoPadDecode(seedB64);
        final keyPair = await Ed25519().newKeyPairFromSeed(seedBytes);
        final publicKey = await keyPair.extractPublicKey();
        final derived = await IdentityHandleGenerator.derive(publicKey.bytes);

        expect(derived.publicKeyB64, vector['public_key_b64']);
        expect(derived.anonymousId, vector['anonymous_id']);
        expect(derived.publicKeyFingerprint, vector['public_key_fingerprint']);
        expect(derived.displayHandle, vector['display_handle']);
      }

      final signedPayloads = (fixture['signed_payloads'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(signedPayloads, isNotEmpty);

      for (final vector in signedPayloads) {
        final input = (vector['payload_input'] as Map<Object?, Object?>).cast<String, Object?>();
        final expectedUtf8 = vector['payload_utf8'] as String;
        final publicKeyB64 = vector['public_key_b64'] as String;
        final signatureB64 = vector['signature_b64'] as String;

        expect(canonicalizeJson(input), expectedUtf8, reason: '${vector['name']}');
        expect(
          await service.verifyCanonicalPayload(
            SignedPayload(
              publicKeyB64: publicKeyB64,
              signatureB64: signatureB64,
              payloadUtf8: expectedUtf8,
            ),
          ),
          isTrue,
          reason: '${vector['name']}',
        );
      }
    });
  });

  group('GoRouter Disclosure Guard', () {
    late AppDatabase db;
    late InMemorySecureKeyStore keyStore;
    late FakeLocalDateClock clock;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      keyStore = InMemorySecureKeyStore();
      clock = FakeLocalDateClock(
        today: LocalDate(2026, 12, 26),
        nowUtc: DateTime.utc(2026, 12, 26, 15, 0, 0),
      );
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets(
      'redirects unacknowledged users to /onboarding and unlocks routes after acknowledgment',
      (tester) async {
        late ProviderContainer container;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              secureKeyStoreProvider.overrideWithValue(keyStore),
              localDateClockProvider.overrideWithValue(clock),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return const StreakBuddyApp();
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final router = container.read(appRouterProvider);

        // Initial route '/' is redirected to '/onboarding'.
        expect(find.text('Start Tracking Offline'), findsOneWidget);
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.onboarding,
        );

        // Attempting to navigate to '/habits/new' or '/profile' stays gated on '/onboarding'.
        router.go(AppRoutes.newHabit);
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.onboarding,
        );

        router.go(AppRoutes.profile);
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.onboarding,
        );

        // Acknowledge disclosure -> GoRouter automatically redirects to '/'.
        await container
            .read(identityControllerProvider.notifier)
            .acknowledgeDisclosure();
        await tester.pumpAndSettle();

        expect(find.text('Today'), findsNWidgets(2));
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );

        // Navigating back to '/onboarding' redirects to '/'.
        router.go(AppRoutes.onboarding);
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );

        // Protected routes are now accessible.
        router.go(AppRoutes.newHabit);
        await tester.pumpAndSettle();
        expect(find.text('New Habit'), findsOneWidget);

        router.go('/habits/habit-42');
        await tester.pumpAndSettle();
        expect(find.text('Habit Detail'), findsOneWidget);
        expect(find.text('Habit not found'), findsOneWidget);

        router.go('/habits/habit-42/edit');
        await tester.pumpAndSettle();
        expect(find.text('Edit Habit'), findsOneWidget);

        router.go(AppRoutes.badges);
        await tester.pumpAndSettle();
        expect(find.text('Milestone Badges'), findsOneWidget);

        router.go(AppRoutes.profile);
        await tester.pumpAndSettle();
        expect(find.text('Profile & Privacy'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'keeps user gated on /onboarding when secure storage fails and recovers on retry',
      (tester) async {
        keyStore.failOnRead = true;
        late ProviderContainer container;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              secureKeyStoreProvider.overrideWithValue(keyStore),
              localDateClockProvider.overrideWithValue(clock),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return const StreakBuddyApp();
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final router = container.read(appRouterProvider);
        expect(container.read(identityControllerProvider).hasError, isTrue);
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.onboarding,
        );

        // Cannot bypass gate while in error state.
        router.go(AppRoutes.today);
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.onboarding,
        );

        // Recover secure storage and retry.
        keyStore.failOnRead = false;
        await container.read(identityControllerProvider.notifier).retry();
        await tester.pumpAndSettle();

        expect(container.read(identityControllerProvider).hasValue, isTrue);
        // Still on /onboarding until disclosure is acknowledged.
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.onboarding,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );
  });
}
