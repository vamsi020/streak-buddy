import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/clock/local_date_clock.dart';
import '../../../core/database/app_database.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import 'pulse_encryption_service.dart';
import 'pulse_key_store.dart';

/// Decryption status for a locally stored `pulse_writings` row.
enum PulseDecryptStatus {
  /// Decrypted successfully with the current active device DEK.
  unlocked,

  /// Ciphertext is intact in SQLite, but the current DEK is missing or cannot
  /// authenticate this row (for example, before recovery unlock on a new
  /// device).
  locked,
}

/// Author-facing view model pairing non-plaintext [metadata] with either the
/// decrypted [plaintext] or a typed [PulseDecryptStatus.locked] state.
final class PulseDecryptedWriting {
  final PulseWritingMetadata metadata;
  final String? plaintext;
  final PulseDecryptStatus decryptStatus;

  /// Sanitized error message when [decryptStatus] is [PulseDecryptStatus.locked].
  /// Never contains plaintext, ciphertext, or key material.
  final String? decryptErrorMessage;

  const PulseDecryptedWriting({
    required this.metadata,
    required this.plaintext,
    required this.decryptStatus,
    this.decryptErrorMessage,
  });

  /// Whether this writing could not be decrypted with the active DEK.
  bool get isLocked => decryptStatus == PulseDecryptStatus.locked;
}

/// Local-only encrypted autosave draft loaded from `pulse_drafts`.
final class PulseDraft {
  final String id;
  final String? plaintext;
  final DateTime updatedAt;
  final bool isLocked;

  const PulseDraft({
    required this.id,
    required this.plaintext,
    required this.updatedAt,
    required this.isLocked,
  });
}

/// Local encrypted repository for Social Pulse writings, weekly quota
/// enforcement, transactional `sync_outbox` enqueueing, and local-only
/// encrypted drafts (ADR 009, ADR 012, ADR 013).
///
/// Security invariants:
/// - Plaintext writing bodies NEVER enter `pulse_writings`, `pulse_drafts`, or
///   `sync_outbox`.
/// - Raw DEK bytes live exclusively in [PulseKeyStore] (OS secure storage).
/// - Every write (create, extend, draft save) generates a fresh random 96-bit
///   AES-256-GCM nonce bound to `PulseAad(writingId, cipherVersion)`.
/// - `week_key` is computed once at creation from `clock.todayLocalDate()` and
///   is immutable across edits, extensions, and timezone shifts.
/// - Creating, extending, or deleting a writing updates `pulse_writings`,
///   enqueues the ciphertext-only `sync_outbox` event, and clears any
///   associated draft inside a single Drift transaction.
final class PulseWritingRepository {
  final AppDatabase _db;
  final PulseKeyStore _keyStore;
  final PulseEncryptionService _encryptionService;
  final LocalDateClock _clock;
  final Uuid _uuid;

  PulseWritingRepository({
    required AppDatabase database,
    required this._keyStore,
    required this._encryptionService,
    required this._clock,
    Uuid? uuid,
  }) : _db = database,
       _uuid = uuid ?? const Uuid();

  /// Creates and encrypts a new writing, atomically enforcing the 3-per-week
  /// local calendar quota (D4) inside a Drift transaction.
  ///
  /// Defaults [syncState] to [PulseSyncState.pending] so the outbox event is
  /// visibly queued for `pulse_push`; strictly local/offline callers may pass
  /// [PulseSyncState.localOnly].
  ///
  /// Throws [PulseException] with:
  /// - [PulseErrorCode.invalidPayload] if [bodyText] is empty/whitespace or
  ///   exceeds [kPulseMaxBodyChars] (10,000).
  /// - [PulseErrorCode.weeklyQuotaExceeded] if 3 active writings already exist
  ///   for the current local Monday–Sunday week.
  Future<PulseDecryptedWriting> createWriting({
    required String authorId,
    String? questionId,
    required String bodyText,
    PulseSyncState syncState = PulseSyncState.pending,
    String? draftKey,
  }) async {
    _validateBodyForSave(bodyText);

    final writingId = _uuid.v4();
    final nowUtc = _clock.nowUtc().toUtc();
    final nowIso = nowUtc.toIso8601String();
    final weekKey = weekKeyStringForLocalDate(_clock.todayLocalDate());

    // Encrypt outside the SQLite transaction so platform secure-storage I/O
    // does not hold the DB write lock, and plaintext never enters the TX.
    final dekBytes = await _keyStore.readOrCreateDekBytes();
    final encrypted = await _encryptionService.encryptWritingBody(
      dekBytes: dekBytes,
      writingId: writingId,
      plaintext: bodyText,
      cipherVersion: PulseEncryptionService.currentCipherVersion,
    );

    final outboxPayload = PulseWritingWire(
      id: writingId,
      authorId: authorId,
      questionId: questionId,
      bodyCiphertext: encrypted.bodyCiphertext,
      bodyNonce: encrypted.bodyNonce,
      cipherVersion: encrypted.cipherVersion,
      weekKey: weekKey,
      revision: 0,
      createdAt: nowUtc,
      updatedAt: nowUtc,
    ).toJson();

    await _db.transaction(() async {
      final currentWeekRows = await (_db.select(_db.pulseWritings)
            ..where(
              (t) => t.weekKey.equals(weekKey) & t.deletedAt.isNull(),
            ))
          .get();

      final quota = evaluateWeeklyQuota(
        currentWeekRows.map(_rowToMetadata),
        _clock.todayLocalDate(),
      );
      if (!quota.canCreate) {
        throw const PulseException(
          PulseErrorCode.weeklyQuotaExceeded,
          'Weekly quota of $kPulseWeeklyQuotaLimit new writings reached.',
        );
      }

      await _db
          .into(_db.pulseWritings)
          .insert(
            PulseWritingsCompanion.insert(
              id: writingId,
              authorId: authorId,
              questionId: Value(questionId),
              bodyCiphertext: encrypted.bodyCiphertext,
              bodyNonce: encrypted.bodyNonce,
              cipherVersion: Value(encrypted.cipherVersion),
              weekKey: weekKey,
              createdAt: nowIso,
              updatedAt: nowIso,
              syncState: syncState.wireValue,
              revision: const Value(0),
            ),
          );

      await _enqueueOutboxEvent(
        entityType: PulseOutboxEntityType.writingUpsert,
        entityId: writingId,
        operation: PulsePushOperation.upsert,
        payloadJson: jsonEncode(outboxPayload),
        createdAtIso: nowIso,
      );

      await _deleteDraftKeys(<String>{writingId, ?draftKey});
    });

    final metadata = PulseWritingMetadata(
      id: writingId,
      authorId: authorId,
      questionId: questionId,
      weekKey: weekKey,
      createdAt: nowUtc,
      updatedAt: nowUtc,
      syncState: syncState,
      revision: 0,
      cipherVersion: encrypted.cipherVersion,
    );

    return PulseDecryptedWriting(
      metadata: metadata,
      plaintext: bodyText,
      decryptStatus: PulseDecryptStatus.unlocked,
    );
  }

  /// Extends or edits an existing active writing.
  ///
  /// Always permitted even when weekly quota is `3 / 3` (D4). Preserves
  /// `week_key`, `created_at`, `question_id`, `author_id`, and `revision`,
  /// re-encrypts with a **fresh random 96-bit nonce** and the same `PulseAad`,
  /// enqueues `pulse_writing_upsert`, and clears any associated draft.
  Future<PulseDecryptedWriting> extendWriting({
    required String writingId,
    required String bodyText,
    PulseSyncState syncState = PulseSyncState.pending,
    String? draftKey,
  }) async {
    _validateBodyForSave(bodyText);

    final existing = await (_db.select(
      _db.pulseWritings,
    )..where((t) => t.id.equals(writingId))).getSingleOrNull();
    if (existing == null || existing.deletedAt != null) {
      throw const PulseException(
        PulseErrorCode.writingNotFound,
        'Active writing not found.',
      );
    }

    final dekBytes = await _keyStore.readDekBytes();
    if (dekBytes == null) {
      throw const PulseCryptoException(
        'Cannot extend writing: Pulse encryption key is not available.',
      );
    }

    final encrypted = await _encryptionService.encryptWritingBody(
      dekBytes: dekBytes,
      writingId: existing.id,
      plaintext: bodyText,
      cipherVersion: existing.cipherVersion,
    );

    final nowUtc = _clock.nowUtc().toUtc();
    final nowIso = nowUtc.toIso8601String();
    final createdAtUtc = DateTime.parse(existing.createdAt).toUtc();

    final outboxPayload = PulseWritingWire(
      id: existing.id,
      authorId: existing.authorId,
      questionId: existing.questionId,
      bodyCiphertext: encrypted.bodyCiphertext,
      bodyNonce: encrypted.bodyNonce,
      cipherVersion: encrypted.cipherVersion,
      weekKey: existing.weekKey,
      revision: existing.revision,
      createdAt: createdAtUtc,
      updatedAt: nowUtc,
    ).toJson();

    await _db.transaction(() async {
      final current = await (_db.select(
        _db.pulseWritings,
      )..where((t) => t.id.equals(writingId))).getSingleOrNull();
      if (current == null || current.deletedAt != null) {
        throw const PulseException(
          PulseErrorCode.writingNotFound,
          'Active writing not found.',
        );
      }

      await (_db.update(
        _db.pulseWritings,
      )..where((t) => t.id.equals(writingId))).write(
        PulseWritingsCompanion(
          bodyCiphertext: Value(encrypted.bodyCiphertext),
          bodyNonce: Value(encrypted.bodyNonce),
          updatedAt: Value(nowIso),
          syncState: Value(syncState.wireValue),
        ),
      );

      await _enqueueOutboxEvent(
        entityType: PulseOutboxEntityType.writingUpsert,
        entityId: existing.id,
        operation: PulsePushOperation.upsert,
        payloadJson: jsonEncode(outboxPayload),
        createdAtIso: nowIso,
      );

      await _deleteDraftKeys(<String>{writingId, ?draftKey});
    });

    final metadata = PulseWritingMetadata(
      id: existing.id,
      authorId: existing.authorId,
      questionId: existing.questionId,
      topicIds: _decodeTopicIds(existing.topicIdsJson),
      weekKey: existing.weekKey,
      createdAt: createdAtUtc,
      updatedAt: nowUtc,
      syncState: syncState,
      revision: existing.revision,
      classifiedRevision: existing.classifiedRevision,
      cipherVersion: existing.cipherVersion,
    );

    return PulseDecryptedWriting(
      metadata: metadata,
      plaintext: bodyText,
      decryptStatus: PulseDecryptStatus.unlocked,
    );
  }

  /// Soft-deletes an active writing, immediately refilling the week's quota
  /// slot if `week_key` matches the current local week (D4).
  ///
  /// Enqueues `pulse_writing_delete` with ciphertext + tombstone metadata only
  /// (never plaintext) and removes any associated draft atomically.
  Future<void> deleteWriting({
    required String writingId,
    PulseSyncState syncState = PulseSyncState.pending,
    String? draftKey,
  }) async {
    final nowUtc = _clock.nowUtc().toUtc();
    final nowIso = nowUtc.toIso8601String();

    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.pulseWritings,
      )..where((t) => t.id.equals(writingId))).getSingleOrNull();
      if (existing == null) {
        throw const PulseException(
          PulseErrorCode.writingNotFound,
          'Writing not found.',
        );
      }
      if (existing.deletedAt != null) {
        await _deleteDraftKeys(<String>{writingId, ?draftKey});
        return;
      }

      await (_db.update(
        _db.pulseWritings,
      )..where((t) => t.id.equals(writingId))).write(
        PulseWritingsCompanion(
          deletedAt: Value(nowIso),
          updatedAt: Value(nowIso),
          syncState: Value(syncState.wireValue),
        ),
      );

      final outboxPayload = PulseWritingWire(
        id: existing.id,
        authorId: existing.authorId,
        questionId: existing.questionId,
        bodyCiphertext: existing.bodyCiphertext,
        bodyNonce: existing.bodyNonce,
        cipherVersion: existing.cipherVersion,
        weekKey: existing.weekKey,
        revision: existing.revision,
        createdAt: DateTime.parse(existing.createdAt).toUtc(),
        updatedAt: nowUtc,
        deletedAt: nowUtc,
      ).toJson();

      await _enqueueOutboxEvent(
        entityType: PulseOutboxEntityType.writingDelete,
        entityId: existing.id,
        operation: PulsePushOperation.delete,
        payloadJson: jsonEncode(outboxPayload),
        createdAtIso: nowIso,
      );

      await _deleteDraftKeys(<String>{writingId, ?draftKey});
    });
  }

  /// Saves an encrypted local-only draft in `pulse_drafts`.
  ///
  /// Drafts are never synced, never enter `sync_outbox`, and never count toward
  /// the weekly creation quota.
  Future<void> saveDraft({
    required String draftKey,
    required String bodyText,
  }) async {
    if (draftKey.isEmpty || draftKey.contains('|')) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Invalid draft key.',
      );
    }
    if (bodyText.length > kPulseMaxBodyChars) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Draft body exceeds $kPulseMaxBodyChars characters.',
      );
    }

    final dekBytes = await _keyStore.readOrCreateDekBytes();
    final encrypted = await _encryptionService.encryptWritingBody(
      dekBytes: dekBytes,
      writingId: draftKey,
      plaintext: bodyText,
      cipherVersion: PulseEncryptionService.currentCipherVersion,
    );
    final nowIso = _clock.nowUtc().toUtc().toIso8601String();

    await _db
        .into(_db.pulseDrafts)
        .insertOnConflictUpdate(
          PulseDraftsCompanion.insert(
            id: draftKey,
            bodyCiphertext: encrypted.bodyCiphertext,
            bodyNonce: encrypted.bodyNonce,
            cipherVersion: Value(encrypted.cipherVersion),
            updatedAt: nowIso,
          ),
        );
  }

  /// Reads and decrypts a local-only draft from `pulse_drafts`, or returns
  /// `null` if no draft exists for [draftKey].
  ///
  /// If the active DEK is missing or cannot decrypt the draft, returns a
  /// locked [PulseDraft] (`isLocked: true`, `plaintext: null`) without wiping
  /// the stored ciphertext.
  Future<PulseDraft?> readDraft(String draftKey) async {
    final row = await (_db.select(
      _db.pulseDrafts,
    )..where((t) => t.id.equals(draftKey))).getSingleOrNull();
    if (row == null) {
      return null;
    }
    final updatedAt = DateTime.parse(row.updatedAt).toUtc();
    final dekBytes = await _safeReadDekBytes();
    if (dekBytes == null) {
      return PulseDraft(
        id: row.id,
        plaintext: null,
        updatedAt: updatedAt,
        isLocked: true,
      );
    }

    try {
      final plaintext = await _encryptionService.decryptWritingBody(
        dekBytes: dekBytes,
        writingId: row.id,
        cipherVersion: row.cipherVersion,
        bodyCiphertext: row.bodyCiphertext,
        bodyNonce: row.bodyNonce,
      );
      return PulseDraft(
        id: row.id,
        plaintext: plaintext,
        updatedAt: updatedAt,
        isLocked: false,
      );
    } on PulseCryptoException {
      return PulseDraft(
        id: row.id,
        plaintext: null,
        updatedAt: updatedAt,
        isLocked: true,
      );
    }
  }

  /// Deletes a local-only draft from `pulse_drafts` if present.
  Future<void> deleteDraft(String draftKey) async {
    await (_db.delete(
      _db.pulseDrafts,
    )..where((t) => t.id.equals(draftKey))).go();
  }

  /// Reads a single writing by [writingId] and attempts decryption with the
  /// active DEK. Returns `null` if no row exists.
  ///
  /// Never drops or wipes ciphertext when decryption fails; returns a
  /// [PulseDecryptedWriting] with [PulseDecryptStatus.locked] instead.
  Future<PulseDecryptedWriting?> getDecryptedWriting(String writingId) async {
    final row = await (_db.select(
      _db.pulseWritings,
    )..where((t) => t.id.equals(writingId))).getSingleOrNull();
    if (row == null) {
      return null;
    }
    final dekBytes = await _safeReadDekBytes();
    return _decryptRow(row, dekBytes);
  }

  /// Returns all active (non-deleted) writings ordered newest-first,
  /// decrypted with the active DEK when available.
  Future<List<PulseDecryptedWriting>> getActiveWritings() async {
    final rows =
        await (_db.select(_db.pulseWritings)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([
                (t) => OrderingTerm.desc(t.createdAt),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();
    return _decryptRows(rows);
  }

  /// Streams all active (non-deleted) writings ordered newest-first,
  /// decrypting rows with the active DEK when available.
  Stream<List<PulseDecryptedWriting>> watchActiveWritings() {
    final query = _db.select(_db.pulseWritings)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([
        (t) => OrderingTerm.desc(t.createdAt),
        (t) => OrderingTerm.asc(t.id),
      ]);
    return query.watch().asyncMap(_decryptRows);
  }

  /// Computes the current local week's [PulseQuotaSnapshot] from active rows.
  Future<PulseQuotaSnapshot> getQuotaSnapshot() async {
    final today = _clock.todayLocalDate();
    final weekKey = weekKeyStringForLocalDate(today);
    final rows = await (_db.select(_db.pulseWritings)
          ..where((t) => t.weekKey.equals(weekKey) & t.deletedAt.isNull()))
        .get();
    return evaluateWeeklyQuota(rows.map(_rowToMetadata), today);
  }

  /// Streams the current local week's [PulseQuotaSnapshot] whenever active
  /// writings change.
  Stream<PulseQuotaSnapshot> watchQuotaSnapshot() {
    final query = _db.select(_db.pulseWritings)
      ..where((t) => t.deletedAt.isNull());
    return query.watch().map((rows) {
      return evaluateWeeklyQuota(
        rows.map(_rowToMetadata),
        _clock.todayLocalDate(),
      );
    });
  }

  void _validateBodyForSave(String bodyText) {
    if (bodyText.trim().isEmpty) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Writing body must not be empty.',
      );
    }
    if (bodyText.length > kPulseMaxBodyChars) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Writing body exceeds $kPulseMaxBodyChars characters.',
      );
    }
  }

  Future<void> _enqueueOutboxEvent({
    required String entityType,
    required String entityId,
    required PulsePushOperation operation,
    required String payloadJson,
    required String createdAtIso,
  }) {
    return _db
        .into(_db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: _uuid.v4(),
            entityType: entityType,
            entityId: entityId,
            operation: operation.wireValue,
            payloadJson: payloadJson,
            createdAt: createdAtIso,
          ),
        );
  }

  Future<void> _deleteDraftKeys(Set<String> keys) async {
    if (keys.isEmpty) return;
    await (_db.delete(_db.pulseDrafts)..where((t) => t.id.isIn(keys))).go();
  }

  Future<Uint8List?> _safeReadDekBytes() async {
    try {
      return await _keyStore.readDekBytes();
    } on PulseKeyStorageException {
      return null;
    }
  }

  Future<List<PulseDecryptedWriting>> _decryptRows(
    List<PulseWritingRow> rows,
  ) async {
    if (rows.isEmpty) {
      return const <PulseDecryptedWriting>[];
    }
    final dekBytes = await _safeReadDekBytes();
    final results = <PulseDecryptedWriting>[];
    for (final row in rows) {
      results.add(await _decryptRow(row, dekBytes));
    }
    return List.unmodifiable(results);
  }

  Future<PulseDecryptedWriting> _decryptRow(
    PulseWritingRow row,
    Uint8List? dekBytes,
  ) async {
    final metadata = _rowToMetadata(row);
    if (dekBytes == null) {
      return PulseDecryptedWriting(
        metadata: metadata,
        plaintext: null,
        decryptStatus: PulseDecryptStatus.locked,
        decryptErrorMessage:
            'Encryption key unavailable. Unlock recovery to read this writing.',
      );
    }
    try {
      final plaintext = await _encryptionService.decryptWritingBody(
        dekBytes: dekBytes,
        writingId: row.id,
        cipherVersion: row.cipherVersion,
        bodyCiphertext: row.bodyCiphertext,
        bodyNonce: row.bodyNonce,
      );
      return PulseDecryptedWriting(
        metadata: metadata,
        plaintext: plaintext,
        decryptStatus: PulseDecryptStatus.unlocked,
      );
    } on PulseCryptoException {
      return PulseDecryptedWriting(
        metadata: metadata,
        plaintext: null,
        decryptStatus: PulseDecryptStatus.locked,
        decryptErrorMessage:
            'Unable to decrypt this writing with the current device key.',
      );
    }
  }

  PulseWritingMetadata _rowToMetadata(PulseWritingRow row) {
    return PulseWritingMetadata(
      id: row.id,
      authorId: row.authorId,
      questionId: row.questionId,
      topicIds: _decodeTopicIds(row.topicIdsJson),
      weekKey: row.weekKey,
      createdAt: DateTime.parse(row.createdAt).toUtc(),
      updatedAt: DateTime.parse(row.updatedAt).toUtc(),
      deletedAt: row.deletedAt == null
          ? null
          : DateTime.parse(row.deletedAt!).toUtc(),
      syncState: PulseSyncState.parse(row.syncState),
      revision: row.revision,
      classifiedRevision: row.classifiedRevision,
      cipherVersion: row.cipherVersion,
    );
  }

  List<String> _decodeTopicIds(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) {
      return const <String>[];
    }
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) {
        return const <String>[];
      }
      return List.unmodifiable(<String>[
        for (final entry in decoded)
          if (entry is String) entry,
      ]);
    } on FormatException {
      return const <String>[];
    }
  }
}
