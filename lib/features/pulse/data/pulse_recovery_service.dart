import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/clock/local_date_clock.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/database/app_database.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import 'pulse_encryption_service.dart';
import 'pulse_envelope_gateway.dart';
import 'pulse_key_store.dart';

/// Runtime vault state for Social Pulse encryption keys and ADR 012 recovery.
enum PulseVaultState {
  /// Active DEK decrypts local writings cleanly (or no writings exist yet).
  unlocked,

  /// A remote `pulse_key_envelopes` row exists, and this device either lacks a
  /// local DEK or cannot decrypt remote writings yet. Pulse pushes are held.
  lockedNewDevice,

  /// This device holds local writings under a local DEK, while the signed-in
  /// account already has a remote `pulse_key_envelopes` row that does not match
  /// this device's synced envelope metadata or decryptability (ADR 012).
  ///
  /// Device keeps its old DEK pending and holds Pulse pushes until the user
  /// unlocks the account DEK and re-encrypts local writings.
  keyConflictHold,

  /// Resumable re-encryption is in progress (`pending_dek_v1` is present in
  /// secure storage). Pulse pushes are held until every local row succeeds
  /// under the new DEK.
  reencrypting,
}

/// Non-sensitive snapshot of the singleton `pulse_key_envelope_meta` row.
final class PulseEnvelopeMeta {
  final int envelopeVersion;
  final bool hasRecoveryEnvelope;
  final DateTime? syncedAt;

  const PulseEnvelopeMeta({
    required this.envelopeVersion,
    required this.hasRecoveryEnvelope,
    this.syncedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseEnvelopeMeta &&
          other.envelopeVersion == envelopeVersion &&
          other.hasRecoveryEnvelope == hasRecoveryEnvelope &&
          other.syncedAt == syncedAt);

  @override
  int get hashCode =>
      Object.hash(envelopeVersion, hasRecoveryEnvelope, syncedAt);
}

/// Coordinates Social Pulse recovery envelopes, new-device unlock, account key
/// conflict detection, and resumable ADR 012 re-encryption.
///
/// Security invariants:
/// - Raw DEK bytes and `pending_dek_v1` live strictly in [PulseKeyStore] (OS
///   secure storage).
/// - Recovery codes and passphrases are NEVER persisted in SQLite,
///   `pulse_key_envelope_meta`, `sync_outbox`, logs, or exceptions.
/// - Re-encrypted outbox events contain ciphertext + nonce + metadata only.
/// - `shouldHoldPushes` returns `true` for [PulseVaultState.lockedNewDevice],
///   [PulseVaultState.keyConflictHold], and [PulseVaultState.reencrypting].
final class PulseRecoveryService {
  static const String metaRowId = 'local';

  final AppDatabase _db;
  final PulseKeyStore _keyStore;
  final PulseEncryptionService _encryptionService;
  final PulseEnvelopeGateway _envelopeGateway;
  final LocalDateClock _clock;
  final CloudMode _cloudMode;
  final PulseKdfParams _kdfParams;
  final Uuid _uuid;

  PulseVaultState _currentState = PulseVaultState.unlocked;
  final StreamController<PulseVaultState> _stateController =
      StreamController<PulseVaultState>.broadcast();

  PulseRecoveryService({
    required AppDatabase database,
    required this._keyStore,
    required this._encryptionService,
    required this._envelopeGateway,
    required this._clock,
    this._cloudMode = CloudMode.available,
    this._kdfParams = PulseKdfParams.defaultParams,
    Uuid? uuid,
  }) : _db = database,
       _uuid = uuid ?? const Uuid();

  /// Current in-memory [PulseVaultState].
  PulseVaultState get currentState => _currentState;

  /// Whether `PulseSyncEngine` must hold outbound `pulse_push` batches.
  ///
  /// Returns `true` whenever state is [PulseVaultState.keyConflictHold],
  /// [PulseVaultState.lockedNewDevice], or [PulseVaultState.reencrypting].
  bool get shouldHoldPushes => _currentState != PulseVaultState.unlocked;

  /// Broadcasts the current [PulseVaultState] immediately on listen and on
  /// every subsequent state transition.
  Stream<PulseVaultState> watchVaultState() async* {
    yield _currentState;
    yield* _stateController.stream;
  }

  void _setState(PulseVaultState next) {
    if (_currentState == next) return;
    _currentState = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  /// Disposes the internal state broadcast stream.
  Future<void> dispose() async {
    await _stateController.close();
  }

  /// Reads the singleton `pulse_key_envelope_meta` row (`id = 'local'`).
  Future<PulseEnvelopeMeta?> readEnvelopeMeta() async {
    final row = await (_db.select(
      _db.pulseKeyEnvelopeMeta,
    )..where((t) => t.id.equals(metaRowId))).getSingleOrNull();
    if (row == null) return null;
    return PulseEnvelopeMeta(
      envelopeVersion: row.envelopeVersion,
      hasRecoveryEnvelope: row.hasRecoveryEnvelope == 1,
      syncedAt: row.syncedAt == null
          ? null
          : DateTime.tryParse(row.syncedAt!)?.toUtc(),
    );
  }

  /// Wraps the device's active DEK with Argon2id + random salt, uploads the
  /// encrypted envelope when cloud is available, and updates
  /// `pulse_key_envelope_meta`.
  ///
  /// NEVER stores the recovery secret or raw DEK in SQLite.
  Future<PulseKeyEnvelope> setupRecovery({
    required String secret,
    required bool isRecoveryCode,
  }) async {
    final dekBytes = await _keyStore.readOrCreateDekBytes();
    final envelope = await _encryptionService.wrapDek(
      dekBytes: dekBytes,
      secret: secret,
      kdfParams: _kdfParams,
      isRecoveryCode: isRecoveryCode,
    );

    DateTime? syncedAt;
    if (_cloudMode == CloudMode.available) {
      await _envelopeGateway.upsertEnvelope(envelope);
      syncedAt = _clock.nowUtc().toUtc();
    }

    await _upsertEnvelopeMeta(
      envelopeVersion: envelope.envelopeVersion,
      hasRecoveryEnvelope: true,
      syncedAt: syncedAt,
    );

    final pendingDek = await _safeReadPendingDekBytes();
    if (pendingDek == null) {
      _setState(PulseVaultState.unlocked);
    }
    return envelope;
  }

  /// Unwraps the remote key envelope with [secret] and unlocks the vault.
  ///
  /// - Wrong secret throws [PulseWrongRecoverySecretException] **without**
  ///   wiping or mutating active DEK, pending DEK, or local writings.
  /// - New-device unlock: installs the unwrapped DEK as active and transitions
  ///   to [PulseVaultState.unlocked].
  /// - Key-conflict unlock (local writings exist under a different local DEK):
  ///   stashes old DEK in `pending_dek_v1` via [PulseKeyStore.beginDekRotation],
  ///   re-encrypts all local writings (active + tombstones) and drafts with
  ///   fresh random 96-bit nonces, clears `pending_dek_v1`, and releases the
  ///   push hold only after every row succeeds.
  Future<int> unlockWithSecret({
    required String secret,
    required bool isRecoveryCode,
    void Function(int completed, int total)? onProgress,
  }) async {
    final envelope = await _envelopeGateway.fetchEnvelope();
    if (envelope == null) {
      throw const PulseCryptoException(
        'No recovery envelope found for this account.',
      );
    }

    // Throws PulseWrongRecoverySecretException on wrong secret before mutating
    // any key slot, metadata, or database row.
    final accountDek = await _encryptionService.unwrapDek(
      envelope: envelope,
      secret: secret,
      isRecoveryCode: isRecoveryCode,
    );

    // Read key slots directly so transient keystore faults or corrupt values
    // propagate as PulseKeyStorageException instead of silently overwriting
    // dek_v1.
    final pendingDek = await _keyStore.readPendingDekBytes();
    final currentDek = await _keyStore.readDekBytes();

    if (pendingDek != null) {
      if (currentDek == null || !_bytesEqual(currentDek, accountDek)) {
        throw const PulseCryptoException(
          'Cannot unlock with a different key while re-encryption is in progress.',
        );
      }
      _setState(PulseVaultState.reencrypting);
      await _upsertEnvelopeMeta(
        envelopeVersion: envelope.envelopeVersion,
        hasRecoveryEnvelope: true,
        syncedAt: _clock.nowUtc().toUtc(),
      );
      return resumeReencryptionIfNeeded(onProgress: onProgress);
    }

    if (currentDek != null && !_bytesEqual(currentDek, accountDek)) {
      final hasLocalRowsUnderCurrentDek = await _hasAnyDecryptableRow(
        currentDek,
      );
      if (hasLocalRowsUnderCurrentDek) {
        await _keyStore.beginDekRotation(newDekBytes: accountDek);
        _setState(PulseVaultState.reencrypting);
        await _upsertEnvelopeMeta(
          envelopeVersion: envelope.envelopeVersion,
          hasRecoveryEnvelope: true,
          syncedAt: _clock.nowUtc().toUtc(),
        );
        return resumeReencryptionIfNeeded(onProgress: onProgress);
      }
    }

    // New-device unlock (no conflicting local writings).
    await _keyStore.writeDekBytes(accountDek);
    await _upsertEnvelopeMeta(
      envelopeVersion: envelope.envelopeVersion,
      hasRecoveryEnvelope: true,
      syncedAt: _clock.nowUtc().toUtc(),
    );
    _setState(PulseVaultState.unlocked);
    return 0;
  }

  /// Resumes an interrupted ADR 012 re-encryption if `pending_dek_v1` is
  /// present in secure storage.
  ///
  /// Idempotent per row: writings and drafts already decryptable under the
  /// active (new) DEK are skipped. Only after **every** row succeeds is
  /// `pending_dek_v1` cleared and the push hold released.
  Future<int> resumeReencryptionIfNeeded({
    void Function(int completed, int total)? onProgress,
  }) async {
    final pendingOldDek = await _keyStore.readPendingDekBytes();
    if (pendingOldDek == null) {
      if (_currentState == PulseVaultState.reencrypting) {
        _setState(PulseVaultState.unlocked);
      }
      return 0;
    }

    final newDek = await _keyStore.readDekBytes();
    if (newDek == null) {
      throw const PulseCryptoException(
        'Cannot resume re-encryption: active Pulse encryption key is missing.',
      );
    }

    _setState(PulseVaultState.reencrypting);

    final writings =
        await (_db.select(_db.pulseWritings)..orderBy([
              (t) => OrderingTerm.asc(t.createdAt),
              (t) => OrderingTerm.asc(t.id),
            ]))
            .get();
    final drafts = await (_db.select(
      _db.pulseDrafts,
    )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();

    final total = writings.length + drafts.length;
    var processed = 0;
    var reencryptedCount = 0;

    for (final row in writings) {
      final alreadyNew = await _canDecrypt(
        dekBytes: newDek,
        itemId: row.id,
        cipherVersion: row.cipherVersion,
        bodyCiphertext: row.bodyCiphertext,
        bodyNonce: row.bodyNonce,
      );
      if (alreadyNew) {
        processed++;
        onProgress?.call(processed, total);
        continue;
      }

      final reencrypted = await _encryptionService.reencryptWritingBody(
        oldDek: pendingOldDek,
        newDek: newDek,
        writingId: row.id,
        cipherVersion: row.cipherVersion,
        bodyCiphertext: row.bodyCiphertext,
        bodyNonce: row.bodyNonce,
      );

      final nowIso = _clock.nowUtc().toUtc().toIso8601String();
      await _db.transaction(() async {
        await (_db.update(
          _db.pulseWritings,
        )..where((t) => t.id.equals(row.id))).write(
          PulseWritingsCompanion(
            bodyCiphertext: Value(reencrypted.bodyCiphertext),
            bodyNonce: Value(reencrypted.bodyNonce),
            syncState: Value(PulseSyncState.pending.wireValue),
          ),
        );

        await _upsertReencryptedOutboxEvent(
          row: row,
          reencrypted: reencrypted,
          createdAtIso: nowIso,
        );
      });

      reencryptedCount++;
      processed++;
      onProgress?.call(processed, total);
    }

    for (final draft in drafts) {
      final alreadyNew = await _canDecrypt(
        dekBytes: newDek,
        itemId: draft.id,
        cipherVersion: draft.cipherVersion,
        bodyCiphertext: draft.bodyCiphertext,
        bodyNonce: draft.bodyNonce,
      );
      if (alreadyNew) {
        processed++;
        onProgress?.call(processed, total);
        continue;
      }

      final reencrypted = await _encryptionService.reencryptWritingBody(
        oldDek: pendingOldDek,
        newDek: newDek,
        writingId: draft.id,
        cipherVersion: draft.cipherVersion,
        bodyCiphertext: draft.bodyCiphertext,
        bodyNonce: draft.bodyNonce,
      );

      await (_db.update(
        _db.pulseDrafts,
      )..where((t) => t.id.equals(draft.id))).write(
        PulseDraftsCompanion(
          bodyCiphertext: Value(reencrypted.bodyCiphertext),
          bodyNonce: Value(reencrypted.bodyNonce),
        ),
      );

      reencryptedCount++;
      processed++;
      onProgress?.call(processed, total);
    }

    await _keyStore.completeDekRotation();
    _setState(PulseVaultState.unlocked);
    return reencryptedCount;
  }

  /// Evaluates the local DEK and `pulse_key_envelope_meta` against the remote
  /// `pulse_key_envelopes` row after cloud bind, Claim Account, or sign-in.
  ///
  /// Deterministic conflict rule (zero false-positive lockouts):
  /// 1. If `pending_dek_v1` exists → [PulseVaultState.reencrypting].
  /// 2. If no remote envelope exists → [PulseVaultState.unlocked] (user may opt
  ///    into recovery setup later).
  /// 3. If remote envelope exists and local DEK is missing →
  ///    [PulseVaultState.lockedNewDevice].
  /// 4. If remote envelope exists and local DEK is present:
  ///    - Inspect decryptability of local `pulse_writings`:
  ///      - Any mix of decryptable + undecryptable →
  ///        [PulseVaultState.keyConflictHold].
  ///      - Rows exist and ALL fail to decrypt →
  ///        [PulseVaultState.lockedNewDevice].
  ///    - Otherwise, check `pulse_key_envelope_meta`:
  ///      - If `has_recovery_envelope == 1`, `synced_at != null`, and
  ///        `envelope_version == remote.envelopeVersion` → this device already
  ///        synced this envelope version, stay [PulseVaultState.unlocked].
  ///      - Else if local writings/drafts exist under the local DEK →
  ///        [PulseVaultState.keyConflictHold] (hold pushes until unlock +
  ///        re-encrypt).
  ///      - Else (no local rows yet) → [PulseVaultState.lockedNewDevice].
  Future<PulseVaultState> checkAccountKeyState() async {
    final pendingDek = await _safeReadPendingDekBytes();
    if (pendingDek != null) {
      _setState(PulseVaultState.reencrypting);
      return PulseVaultState.reencrypting;
    }

    if (_cloudMode != CloudMode.available) {
      return _currentState;
    }

    final remoteEnvelope = await _envelopeGateway.fetchEnvelope();
    if (remoteEnvelope == null) {
      _setState(PulseVaultState.unlocked);
      return PulseVaultState.unlocked;
    }

    final localDek = await _safeReadDekBytes();
    if (localDek == null) {
      _setState(PulseVaultState.lockedNewDevice);
      return PulseVaultState.lockedNewDevice;
    }

    final writings = await _db.select(_db.pulseWritings).get();
    final drafts = await _db.select(_db.pulseDrafts).get();

    var decryptableCount = 0;
    var failedCount = 0;
    for (final row in writings) {
      final ok = await _canDecrypt(
        dekBytes: localDek,
        itemId: row.id,
        cipherVersion: row.cipherVersion,
        bodyCiphertext: row.bodyCiphertext,
        bodyNonce: row.bodyNonce,
      );
      if (ok) {
        decryptableCount++;
      } else {
        failedCount++;
      }
    }
    for (final draft in drafts) {
      final ok = await _canDecrypt(
        dekBytes: localDek,
        itemId: draft.id,
        cipherVersion: draft.cipherVersion,
        bodyCiphertext: draft.bodyCiphertext,
        bodyNonce: draft.bodyNonce,
      );
      if (ok) {
        decryptableCount++;
      } else {
        failedCount++;
      }
    }

    if (failedCount > 0 && decryptableCount > 0) {
      _setState(PulseVaultState.keyConflictHold);
      return PulseVaultState.keyConflictHold;
    }
    if (failedCount > 0 && decryptableCount == 0) {
      _setState(PulseVaultState.lockedNewDevice);
      return PulseVaultState.lockedNewDevice;
    }

    final meta = await readEnvelopeMeta();
    final matchesSyncedMeta =
        meta != null &&
        meta.hasRecoveryEnvelope &&
        meta.syncedAt != null &&
        meta.envelopeVersion == remoteEnvelope.envelopeVersion;
    if (matchesSyncedMeta) {
      _setState(PulseVaultState.unlocked);
      return PulseVaultState.unlocked;
    }

    final nextState = decryptableCount > 0
        ? PulseVaultState.keyConflictHold
        : PulseVaultState.lockedNewDevice;
    _setState(nextState);
    return nextState;
  }

  Future<void> _upsertReencryptedOutboxEvent({
    required PulseWritingRow row,
    required PulseEncryptedPayload reencrypted,
    required String createdAtIso,
  }) async {
    final isTombstone = row.deletedAt != null;
    final wire = PulseWritingWire(
      id: row.id,
      authorId: row.authorId,
      questionId: row.questionId,
      bodyCiphertext: reencrypted.bodyCiphertext,
      bodyNonce: reencrypted.bodyNonce,
      cipherVersion: reencrypted.cipherVersion,
      weekKey: row.weekKey,
      revision: row.revision,
      createdAt: DateTime.parse(row.createdAt).toUtc(),
      updatedAt: DateTime.parse(row.updatedAt).toUtc(),
      deletedAt: row.deletedAt == null
          ? null
          : DateTime.parse(row.deletedAt!).toUtc(),
    );
    final payloadJson = jsonEncode(wire.toJson());

    final existingOutbox =
        await (_db.select(_db.syncOutbox)
              ..where(
                (t) =>
                    t.entityId.equals(row.id) &
                    t.deadAt.isNull() &
                    t.entityType.isIn(PulseOutboxEntityType.all),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
              ..limit(1))
            .getSingleOrNull();

    if (existingOutbox != null) {
      await (_db.update(
        _db.syncOutbox,
      )..where((t) => t.id.equals(existingOutbox.id))).write(
        SyncOutboxCompanion(payloadJson: Value(payloadJson)),
      );
      return;
    }

    await _db
        .into(_db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: _uuid.v4(),
            entityType: isTombstone
                ? PulseOutboxEntityType.writingDelete
                : PulseOutboxEntityType.writingUpsert,
            entityId: row.id,
            operation: isTombstone
                ? PulsePushOperation.delete.wireValue
                : PulsePushOperation.upsert.wireValue,
            payloadJson: payloadJson,
            createdAt: createdAtIso,
          ),
        );
  }

  Future<void> _upsertEnvelopeMeta({
    required int envelopeVersion,
    required bool hasRecoveryEnvelope,
    required DateTime? syncedAt,
  }) async {
    await _db
        .into(_db.pulseKeyEnvelopeMeta)
        .insertOnConflictUpdate(
          PulseKeyEnvelopeMetaCompanion.insert(
            id: const Value(metaRowId),
            envelopeVersion: envelopeVersion,
            hasRecoveryEnvelope: hasRecoveryEnvelope ? 1 : 0,
            syncedAt: Value(syncedAt?.toUtc().toIso8601String()),
          ),
        );
  }

  Future<bool> _hasAnyDecryptableRow(Uint8List dekBytes) async {
    final writings = await _db.select(_db.pulseWritings).get();
    for (final row in writings) {
      if (await _canDecrypt(
        dekBytes: dekBytes,
        itemId: row.id,
        cipherVersion: row.cipherVersion,
        bodyCiphertext: row.bodyCiphertext,
        bodyNonce: row.bodyNonce,
      )) {
        return true;
      }
    }
    final drafts = await _db.select(_db.pulseDrafts).get();
    for (final draft in drafts) {
      if (await _canDecrypt(
        dekBytes: dekBytes,
        itemId: draft.id,
        cipherVersion: draft.cipherVersion,
        bodyCiphertext: draft.bodyCiphertext,
        bodyNonce: draft.bodyNonce,
      )) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _canDecrypt({
    required Uint8List dekBytes,
    required String itemId,
    required int cipherVersion,
    required String bodyCiphertext,
    required String bodyNonce,
  }) async {
    try {
      await _encryptionService.decryptWritingBody(
        dekBytes: dekBytes,
        writingId: itemId,
        cipherVersion: cipherVersion,
        bodyCiphertext: bodyCiphertext,
        bodyNonce: bodyNonce,
      );
      return true;
    } on PulseCryptoException {
      return false;
    }
  }

  Future<Uint8List?> _safeReadDekBytes() async {
    try {
      return await _keyStore.readDekBytes();
    } on PulseKeyStorageException {
      return null;
    }
  }

  Future<Uint8List?> _safeReadPendingDekBytes() async {
    try {
      return await _keyStore.readPendingDekBytes();
    } on PulseKeyStorageException {
      return null;
    }
  }

  static bool _bytesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
