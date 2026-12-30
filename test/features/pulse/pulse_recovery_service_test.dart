import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/core/crypto/handle_generator.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart' as crypto;
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/account/application/account_providers.dart';
import 'package:streak_buddy/features/account/application/cloud_account_controller.dart';
import 'package:streak_buddy/features/account/data/account_data_providers.dart';
import 'package:streak_buddy/features/account/data/auth_gateway.dart';
import 'package:streak_buddy/features/account/data/secure_session_store.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_encryption_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_envelope_gateway.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/data/pulse_recovery_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_writing_repository.dart';
import 'package:streak_buddy/features/sync/data/sync_data_providers.dart';
import 'package:streak_buddy/features/sync/data/sync_transport.dart';

void main() {
  // Fast real Argon2id parameters so unit tests exercise the full KDF path
  // without slow multi-second waits.
  const testKdfParams = PulseKdfParams(
    memoryKib: 64,
    iterations: 1,
    parallelism: 1,
    hashLength: kPulseDekLengthBytes,
  );

  late AppDatabase db;
  late InMemoryPulseKeyStore keyStore;
  late PulseEncryptionService encryptionService;
  late FakePulseEnvelopeGateway envelopeGateway;
  late FakeLocalDateClock clock;
  late PulseWritingRepository writingRepo;
  late PulseRecoveryService recoveryService;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    keyStore = InMemoryPulseKeyStore();
    encryptionService = PulseEncryptionService();
    envelopeGateway = FakePulseEnvelopeGateway();
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
    );
    writingRepo = PulseWritingRepository(
      database: db,
      keyStore: keyStore,
      encryptionService: encryptionService,
      clock: clock,
    );
    recoveryService = PulseRecoveryService(
      database: db,
      keyStore: keyStore,
      encryptionService: encryptionService,
      envelopeGateway: envelopeGateway,
      clock: clock,
      cloudMode: CloudMode.available,
      kdfParams: testKdfParams,
    );
  });

  tearDown(() async {
    await recoveryService.dispose();
    await db.close();
  });

  Future<void> assertZeroSecretsInMetaTable({
    required String secret,
    required Uint8List dekBytes,
  }) async {
    final rows = await db.select(db.pulseKeyEnvelopeMeta).get();
    final encodedDek = base64UrlNoPadEncode(dekBytes);
    for (final row in rows) {
      final serialized = jsonEncode(row.toJson());
      expect(serialized, isNot(contains(secret)));
      expect(serialized, isNot(contains(encodedDek)));
    }
  }

  group('PulseRecoveryService — setupRecovery', () {
    test('wraps DEK with recovery code, uploads envelope, updates meta, '
        'and stores zero secrets in SQLite', () async {
      final recoveryCode = encryptionService.generateRecoveryCode();
      final envelope = await recoveryService.setupRecovery(
        secret: recoveryCode,
        isRecoveryCode: true,
      );

      expect(envelopeGateway.upsertCount, 1);
      expect(envelopeGateway.storedEnvelope, isNotNull);
      expect(envelope.kdfAlg, PulseKeyEnvelope.algorithmArgon2id);
      expect(envelope.envelopeVersion, PulseKeyEnvelope.currentEnvelopeVersion);

      final dekBytes = await keyStore.readDekBytes();
      expect(dekBytes, isNotNull);
      final unwrapped = await encryptionService.unwrapDek(
        envelope: envelope,
        secret: recoveryCode.toLowerCase().replaceAll('-', ' '),
        isRecoveryCode: true,
      );
      expect(unwrapped, dekBytes);

      final meta = await recoveryService.readEnvelopeMeta();
      expect(meta, isNotNull);
      expect(meta!.envelopeVersion, PulseKeyEnvelope.currentEnvelopeVersion);
      expect(meta.hasRecoveryEnvelope, isTrue);
      expect(meta.syncedAt, clock.nowUtc());

      expect(recoveryService.currentState, PulseVaultState.unlocked);
      expect(recoveryService.shouldHoldPushes, isFalse);

      await assertZeroSecretsInMetaTable(
        secret: recoveryCode,
        dekBytes: dekBytes!,
      );
    });

    test('wraps DEK with passphrase and same device checkAccountKeyState '
        'stays unlocked (no false-positive lockout)', () async {
      const passphrase = 'correct horse battery staple';
      await writingRepo.createWriting(
        authorId: 'user-a',
        bodyText: 'My calm morning reflection.',
      );

      await recoveryService.setupRecovery(
        secret: passphrase,
        isRecoveryCode: false,
      );

      final state = await recoveryService.checkAccountKeyState();
      expect(state, PulseVaultState.unlocked);
      expect(recoveryService.shouldHoldPushes, isFalse);

      final dekBytes = await keyStore.readDekBytes();
      await assertZeroSecretsInMetaTable(
        secret: passphrase,
        dekBytes: dekBytes!,
      );
    });
  });

  group('PulseRecoveryService — new-device unlock', () {
    test('detects lockedNewDevice when local DEK is missing, rejects wrong '
        'secret without mutating state, unlocks with right secret', () async {
      // Simulate an existing remote account created on another device.
      final accountDek = encryptionService.generateDek();
      const passphrase = 'my-super-secret-passphrase';
      final remoteEnvelope = await encryptionService.wrapDek(
        dekBytes: accountDek,
        secret: passphrase,
        kdfParams: testKdfParams,
        isRecoveryCode: false,
      );
      envelopeGateway.storedEnvelope = remoteEnvelope;

      // Insert a pulled writing encrypted under accountDek.
      const writingId = '11111111-1111-4111-8111-111111111111';
      final encrypted = await encryptionService.encryptWritingBody(
        dekBytes: accountDek,
        writingId: writingId,
        plaintext: 'Written on my old phone.',
      );
      await db
          .into(db.pulseWritings)
          .insert(
            PulseWritingsCompanion.insert(
              id: writingId,
              authorId: 'user-a',
              bodyCiphertext: encrypted.bodyCiphertext,
              bodyNonce: encrypted.bodyNonce,
              weekKey: '2026-W53',
              createdAt: '2026-12-29T08:00:00.000Z',
              updatedAt: '2026-12-29T08:00:00.000Z',
              syncState: PulseSyncState.synced.wireValue,
              revision: const Value(1),
            ),
          );

      // Fresh device has no DEK yet.
      final checked = await recoveryService.checkAccountKeyState();
      expect(checked, PulseVaultState.lockedNewDevice);
      expect(recoveryService.shouldHoldPushes, isTrue);

      // Wrong secret throws and does not mutate DEK, pending DEK, or state.
      await expectLater(
        () => recoveryService.unlockWithSecret(
          secret: 'wrong-passphrase',
          isRecoveryCode: false,
        ),
        throwsA(isA<PulseWrongRecoverySecretException>()),
      );
      expect(keyStore.rawStoredDek, isNull);
      expect(keyStore.rawStoredPendingDek, isNull);
      expect(recoveryService.currentState, PulseVaultState.lockedNewDevice);
      expect(recoveryService.shouldHoldPushes, isTrue);

      // Correct secret unlocks and decrypts the pulled writing.
      final reencrypted = await recoveryService.unlockWithSecret(
        secret: passphrase,
        isRecoveryCode: false,
      );
      expect(reencrypted, 0);
      expect(recoveryService.currentState, PulseVaultState.unlocked);
      expect(recoveryService.shouldHoldPushes, isFalse);

      final loaded = await writingRepo.getDecryptedWriting(writingId);
      expect(loaded, isNotNull);
      expect(loaded!.isLocked, isFalse);
      expect(loaded.plaintext, 'Written on my old phone.');
    });
  });

  group('PulseRecoveryService — ADR 012 key conflict & re-encryption', () {
    test('keeps old DEK, holds pushes, unlocks account DEK, re-encrypts all '
        'writings (active + tombstone + draft) with fresh nonces, updates '
        'outbox with ciphertext only, and clears pending_dek_v1', () async {
      // Local device creates writings (active + tombstone) + draft under oldDek.
      final w1 = await writingRepo.createWriting(
        authorId: 'local-anon',
        bodyText: 'Local writing one',
      );
      final w2 = await writingRepo.createWriting(
        authorId: 'local-anon',
        bodyText: 'Local writing two to delete',
      );
      await writingRepo.deleteWriting(writingId: w2.metadata.id);
      await writingRepo.saveDraft(
        draftKey: 'draft-1',
        bodyText: 'Unfinished draft thought',
      );

      final oldDek = (await keyStore.readDekBytes())!;
      final oldW1Row = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w1.metadata.id))).getSingle();
      final oldW2Row = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w2.metadata.id))).getSingle();

      expect(
        await writingRepo.getReflectionActivityDates(),
        [LocalDate(2026, 12, 30)],
      );

      // Advance the clock so a re-encryption side effect would record a new
      // activity date and be detected.
      clock.setToday(
        LocalDate(2026, 12, 31),
        nowUtc: DateTime.utc(2026, 12, 31, 10, 0),
      );

      // Remote account already has its own DEK & envelope.
      final accountDek = encryptionService.generateDek();
      final recoveryCode = encryptionService.generateRecoveryCode();
      envelopeGateway.storedEnvelope = await encryptionService.wrapDek(
        dekBytes: accountDek,
        secret: recoveryCode,
        kdfParams: testKdfParams,
        isRecoveryCode: true,
      );

      // Simulate post-claim checkAccountKeyState().
      final states = <PulseVaultState>[];
      final sub = recoveryService.watchVaultState().listen(states.add);

      final conflictState = await recoveryService.checkAccountKeyState();
      expect(conflictState, PulseVaultState.keyConflictHold);
      expect(recoveryService.shouldHoldPushes, isTrue);

      // Unlocking with the wrong secret keeps old DEK intact and pushes held.
      await expectLater(
        () => recoveryService.unlockWithSecret(
          secret: '0000-0000-0000-0000-0000-0000-0000-0000',
          isRecoveryCode: true,
        ),
        throwsA(isA<PulseWrongRecoverySecretException>()),
      );
      expect(await keyStore.readDekBytes(), oldDek);
      expect(keyStore.rawStoredPendingDek, isNull);
      expect(recoveryService.shouldHoldPushes, isTrue);

      // Correct secret re-encrypts everything under accountDek.
      final reencryptedCount = await recoveryService.unlockWithSecret(
        secret: recoveryCode,
        isRecoveryCode: true,
      );
      expect(reencryptedCount, 3); // w1 + w2 tombstone + draft-1
      expect(recoveryService.currentState, PulseVaultState.unlocked);
      expect(recoveryService.shouldHoldPushes, isFalse);
      expect(keyStore.rawStoredPendingDek, isNull);
      expect(await keyStore.readDekBytes(), accountDek);

      // Verify fresh nonces & preserved metadata on w1 and w2.
      final newW1Row = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w1.metadata.id))).getSingle();
      expect(newW1Row.bodyNonce, isNot(oldW1Row.bodyNonce));
      expect(newW1Row.weekKey, oldW1Row.weekKey);
      expect(newW1Row.createdAt, oldW1Row.createdAt);
      expect(newW1Row.updatedAt, oldW1Row.updatedAt);
      expect(newW1Row.authorId, oldW1Row.authorId);

      final newW2Row = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w2.metadata.id))).getSingle();
      expect(newW2Row.bodyNonce, isNot(oldW2Row.bodyNonce));
      expect(newW2Row.deletedAt, oldW2Row.deletedAt);

      // Re-encrypting writings/drafts never records a reflection activity date.
      expect(
        await writingRepo.getReflectionActivityDates(),
        [LocalDate(2026, 12, 30)],
      );

      // Both active writing and tombstone + draft decrypt cleanly under accountDek.
      final loadedW1 = await writingRepo.getDecryptedWriting(w1.metadata.id);
      expect(loadedW1!.plaintext, 'Local writing one');
      final loadedW2 = await writingRepo.getDecryptedWriting(w2.metadata.id);
      expect(loadedW2!.plaintext, 'Local writing two to delete');
      final loadedDraft = await writingRepo.readDraft('draft-1');
      expect(loadedDraft!.plaintext, 'Unfinished draft thought');

      // Outbox contains ciphertext only (never plaintext), updated with new nonce.
      final outboxRows = await db.select(db.syncOutbox).get();
      expect(outboxRows, isNotEmpty);
      for (final row in outboxRows) {
        expect(row.payloadJson, isNot(contains('Local writing one')));
        expect(row.payloadJson, isNot(contains('Local writing two')));
        expect(row.payloadJson, isNot(contains('Unfinished draft')));
        if (row.entityId == w1.metadata.id) {
          final decoded = jsonDecode(row.payloadJson) as Map<String, Object?>;
          expect(decoded['body_nonce'], newW1Row.bodyNonce);
          expect(decoded['body_ciphertext'], newW1Row.bodyCiphertext);
        }
      }

      // Drafts never enter sync_outbox.
      expect(outboxRows.where((r) => r.entityId == 'draft-1'), isEmpty);

      await Future<void>.delayed(Duration.zero);
      expect(
        states,
        containsAllInOrder(<PulseVaultState>[
          PulseVaultState.keyConflictHold,
          PulseVaultState.reencrypting,
          PulseVaultState.unlocked,
        ]),
      );
      await sub.cancel();
    });

    test('interrupted re-encryption preserves pending_dek_v1 and push hold, '
        'resumes idempotently without losing any writing', () async {
      final w1 = await writingRepo.createWriting(
        authorId: 'local-anon',
        bodyText: 'First writing',
      );
      final w2 = await writingRepo.createWriting(
        authorId: 'local-anon',
        bodyText: 'Second writing',
      );
      final w3 = await writingRepo.createWriting(
        authorId: 'local-anon',
        bodyText: 'Third writing',
      );

      final oldDek = (await keyStore.readDekBytes())!;
      final accountDek = encryptionService.generateDek();
      const passphrase = 'resume-passphrase-test';
      envelopeGateway.storedEnvelope = await encryptionService.wrapDek(
        dekBytes: accountDek,
        secret: passphrase,
        kdfParams: testKdfParams,
        isRecoveryCode: false,
      );

      expect(
        await recoveryService.checkAccountKeyState(),
        PulseVaultState.keyConflictHold,
      );

      // Simulate crash/interruption right after the first row is committed.
      await expectLater(
        () => recoveryService.unlockWithSecret(
          secret: passphrase,
          isRecoveryCode: false,
          onProgress: (completed, total) {
            if (completed == 1) {
              throw StateError('Simulated crash after 1 writing');
            }
          },
        ),
        throwsA(isA<StateError>()),
      );

      // Pending DEK MUST be preserved and push hold MUST stay active.
      expect(await keyStore.readPendingDekBytes(), oldDek);
      expect(await keyStore.readDekBytes(), accountDek);
      expect(recoveryService.currentState, PulseVaultState.reencrypting);
      expect(recoveryService.shouldHoldPushes, isTrue);

      // Resume: only remaining 2 rows should be re-encrypted.
      final resumedCount = await recoveryService.resumeReencryptionIfNeeded();
      expect(resumedCount, 2);
      expect(keyStore.rawStoredPendingDek, isNull);
      expect(recoveryService.currentState, PulseVaultState.unlocked);
      expect(recoveryService.shouldHoldPushes, isFalse);

      // All 3 writings decrypt cleanly under accountDek.
      expect(
        (await writingRepo.getDecryptedWriting(w1.metadata.id))!.plaintext,
        'First writing',
      );
      expect(
        (await writingRepo.getDecryptedWriting(w2.metadata.id))!.plaintext,
        'Second writing',
      );
      expect(
        (await writingRepo.getDecryptedWriting(w3.metadata.id))!.plaintext,
        'Third writing',
      );
    });
  });

  group('PulseRecoveryService — account without envelope & unavailable', () {
    test('account without remote envelope preserves local writings as unlocked',
        () async {
      final w1 = await writingRepo.createWriting(
        authorId: 'local-anon',
        bodyText: 'Local-only writing preserved',
      );
      envelopeGateway.storedEnvelope = null;

      final state = await recoveryService.checkAccountKeyState();
      expect(state, PulseVaultState.unlocked);
      expect(recoveryService.shouldHoldPushes, isFalse);

      final loaded = await writingRepo.getDecryptedWriting(w1.metadata.id);
      expect(loaded!.plaintext, 'Local-only writing preserved');
    });

    test('UnavailablePulseEnvelopeGateway throws CloudUnavailableException',
        () async {
      const gateway = UnavailablePulseEnvelopeGateway();
      await expectLater(
        () => gateway.fetchEnvelope(),
        throwsA(isA<CloudUnavailableException>()),
      );
      await expectLater(
        () => gateway.upsertEnvelope(
          const PulseKeyEnvelope(
            wrappedDekCiphertext: 'abc',
            wrappedDekNonce: 'def',
            kdfParamsJson: <String, Object?>{},
            kdfSalt: 'ghi',
          ),
        ),
        throwsA(isA<CloudUnavailableException>()),
      );
    });
  });

  group('PulseRecoveryService — S10 review regressions', () {
    test('unlockWithSecret throws PulseCryptoException when remote envelope '
        'is null', () async {
      envelopeGateway.storedEnvelope = null;

      await expectLater(
        () => recoveryService.unlockWithSecret(
          secret: 'some-passphrase',
          isRecoveryCode: false,
        ),
        throwsA(isA<PulseCryptoException>()),
      );
    });

    test('unlockWithSecret propagates PulseKeyStorageException without '
        'overwriting dek_v1', () async {
      final originalDek = encryptionService.generateDek();
      await keyStore.writeDekBytes(originalDek);
      final encodedOriginal = keyStore.rawStoredDek;

      final accountDek = encryptionService.generateDek();
      const passphrase = 'storage-fault-passphrase';
      envelopeGateway.storedEnvelope = await encryptionService.wrapDek(
        dekBytes: accountDek,
        secret: passphrase,
        kdfParams: testKdfParams,
        isRecoveryCode: false,
      );

      keyStore.failOnRead = true;
      await expectLater(
        () => recoveryService.unlockWithSecret(
          secret: passphrase,
          isRecoveryCode: false,
        ),
        throwsA(isA<PulseKeyStorageException>()),
      );

      keyStore.failOnRead = false;
      expect(keyStore.rawStoredDek, encodedOriginal);
    });

    test('unlockWithSecret rejects a third distinct key when pending_dek_v1 '
        'is already set', () async {
      final oldDek = encryptionService.generateDek();
      final secondDek = encryptionService.generateDek();
      final thirdDek = encryptionService.generateDek();
      await keyStore.writePendingDekBytes(oldDek);
      await keyStore.writeDekBytes(secondDek);

      const thirdSecret = 'third-distinct-key-passphrase';
      envelopeGateway.storedEnvelope = await encryptionService.wrapDek(
        dekBytes: thirdDek,
        secret: thirdSecret,
        kdfParams: testKdfParams,
        isRecoveryCode: false,
      );

      await expectLater(
        () => recoveryService.unlockWithSecret(
          secret: thirdSecret,
          isRecoveryCode: false,
        ),
        throwsA(isA<PulseCryptoException>()),
      );

      // Neither active nor pending key slot was overwritten.
      expect(await keyStore.readDekBytes(), secondDek);
      expect(await keyStore.readPendingDekBytes(), oldDek);
    });

    test('resumeReencryptionIfNeeded sets sync_state to pending when '
        're-encrypting a previously synced row', () async {
      final w1 = await writingRepo.createWriting(
        authorId: 'user-a',
        bodyText: 'Previously synced thought',
        syncState: PulseSyncState.synced,
      );
      await (db.delete(
        db.syncOutbox,
      )..where((t) => t.entityId.equals(w1.metadata.id))).go();

      final oldRow = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w1.metadata.id))).getSingle();
      expect(oldRow.syncState, PulseSyncState.synced.wireValue);

      final accountDek = encryptionService.generateDek();
      const passphrase = 'reencrypt-sync-state-passphrase';
      envelopeGateway.storedEnvelope = await encryptionService.wrapDek(
        dekBytes: accountDek,
        secret: passphrase,
        kdfParams: testKdfParams,
        isRecoveryCode: false,
      );

      await recoveryService.unlockWithSecret(
        secret: passphrase,
        isRecoveryCode: false,
      );

      final updatedRow = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w1.metadata.id))).getSingle();
      expect(updatedRow.syncState, PulseSyncState.pending.wireValue);
      expect(updatedRow.bodyNonce, isNot(oldRow.bodyNonce));

      final outboxRows = await (db.select(
        db.syncOutbox,
      )..where((t) => t.entityId.equals(w1.metadata.id))).get();
      expect(outboxRows, hasLength(1));
      expect(outboxRows.single.entityType, PulseOutboxEntityType.writingUpsert);
    });

    test('CloudAccountController clears pulse_key_envelope_meta, resets '
        'last_pulse_rev = 0, invokes key-check hook, and prevents User B '
        'envelope v1 false unlock', () async {
      const availableConfig = SupabaseConfig(
        url: 'https://example.supabase.co',
        anonKey: 'public-anon-key-placeholder',
      );
      final identityKeyStore = crypto.InMemorySecureKeyStore();
      final sessionStore = InMemoryCloudSessionStore();
      final authGateway = FakeAuthGateway(sessionStore: sessionStore);
      final syncTransport = FakeSyncTransport();
      var keyCheckCalls = 0;

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          secureKeyStoreProvider.overrideWithValue(identityKeyStore),
          cloudSessionStoreProvider.overrideWithValue(sessionStore),
          localDateClockProvider.overrideWithValue(clock),
          supabaseConfigProvider.overrideWithValue(availableConfig),
          // Isolate this recovery/account test from Pulse networking; the
          // default pulse sync hook no-ops without a Supabase client.
          supabaseClientProvider.overrideWithValue(null),
          authGatewayProvider.overrideWithValue(authGateway),
          syncTransportProvider.overrideWithValue(syncTransport),
          pulseAccountKeyCheckHookProvider.overrideWithValue(() async {
            keyCheckCalls++;
            await recoveryService.checkAccountKeyState();
          }),
        ],
      );
      addTearDown(container.dispose);

      // User A sets up recovery (envelope v1, synced_at non-null) and advances
      // last_pulse_rev.
      await recoveryService.setupRecovery(
        secret: 'user-a-passphrase',
        isRecoveryCode: false,
      );
      await (db.into(db.cloudAccount).insertOnConflictUpdate(
        CloudAccountCompanion.insert(
          id: const Value('local'),
          accountState: const Value('claimed'),
          userId: const Value('user-a'),
          lastPulseRev: const Value(42),
          createdAt: clock.nowUtc().toIso8601String(),
          updatedAt: clock.nowUtc().toIso8601String(),
        ),
      ));
      expect(await recoveryService.readEnvelopeMeta(), isNotNull);

      final controller = container.read(cloudAccountControllerProvider.notifier);

      // 1. signOut resets last_pulse_rev = 0 and clears pulse_key_envelope_meta.
      await controller.signOut();
      var accountRow = await (db.select(
        db.cloudAccount,
      )..where((t) => t.id.equals('local'))).getSingle();
      expect(accountRow.lastPulseRev, 0);
      expect(await recoveryService.readEnvelopeMeta(), isNull);

      // 2. User B also has a remote envelope v1 (different DEK).
      final userBDek = encryptionService.generateDek();
      envelopeGateway.storedEnvelope = await encryptionService.wrapDek(
        dekBytes: userBDek,
        secret: 'user-b-passphrase',
        kdfParams: testKdfParams,
        isRecoveryCode: false,
      );

      // Sign in as User B: invokes key-check hook and MUST NOT falsely unlock.
      await controller.signInToExistingAccount(
        email: 'user-b@example.com',
        otpCode: '123456',
      );
      expect(keyCheckCalls, 1);
      expect(
        recoveryService.currentState,
        anyOf(PulseVaultState.lockedNewDevice, PulseVaultState.keyConflictHold),
      );
      expect(recoveryService.shouldHoldPushes, isTrue);

      // 3. Re-seed meta & last_pulse_rev, test disableCloudSync(deleteRemote: false).
      await recoveryService.setupRecovery(
        secret: 'user-b-passphrase-2',
        isRecoveryCode: false,
      );
      await (db.update(db.cloudAccount)..where((t) => t.id.equals('local')))
          .write(const CloudAccountCompanion(lastPulseRev: Value(9)));
      await controller.disableCloudSync(deleteRemote: false);
      accountRow = await (db.select(
        db.cloudAccount,
      )..where((t) => t.id.equals('local'))).getSingle();
      expect(accountRow.lastPulseRev, 0);
      expect(await recoveryService.readEnvelopeMeta(), isNull);

      // 4. Claim account invokes key-check hook and clears stale meta on switch.
      await recoveryService.setupRecovery(
        secret: 'pre-claim-passphrase',
        isRecoveryCode: false,
      );
      await (db.update(db.cloudAccount)..where((t) => t.id.equals('local')))
          .write(const CloudAccountCompanion(lastPulseRev: Value(15)));
      envelopeGateway.storedEnvelope = await encryptionService.wrapDek(
        dekBytes: encryptionService.generateDek(),
        secret: 'claimed-target-passphrase',
        kdfParams: testKdfParams,
        isRecoveryCode: false,
      );
      await controller.claimAccount(
        email: 'claim@example.com',
        otpCode: '654321',
      );
      expect(keyCheckCalls, 2);
      accountRow = await (db.select(
        db.cloudAccount,
      )..where((t) => t.id.equals('local'))).getSingle();
      expect(accountRow.lastPulseRev, 0);
      expect(await recoveryService.readEnvelopeMeta(), isNull);
      expect(recoveryService.currentState, PulseVaultState.lockedNewDevice);

      // 5. deleteAccountAndCloudData resets last_pulse_rev = 0 and clears meta.
      await recoveryService.setupRecovery(
        secret: 'pre-delete-passphrase',
        isRecoveryCode: false,
      );
      await (db.update(db.cloudAccount)..where((t) => t.id.equals('local')))
          .write(const CloudAccountCompanion(lastPulseRev: Value(77)));
      await controller.deleteAccountAndCloudData(confirm: true);
      accountRow = await (db.select(
        db.cloudAccount,
      )..where((t) => t.id.equals('local'))).getSingle();
      expect(accountRow.lastPulseRev, 0);
      expect(await recoveryService.readEnvelopeMeta(), isNull);
    });
  });
}
