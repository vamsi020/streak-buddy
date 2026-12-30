import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/clock/local_date_clock.dart';
import '../../../core/database/app_database.dart';
import '../../../domain/models/habit_models.dart';
import '../../../domain/models/local_date.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import '../../badges/data/badge_repository.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../../check_ins/data/check_in_repository.dart';
import '../../habits/data/habit_repository.dart';
import 'pulse_encryption_service.dart';
import 'pulse_key_store.dart';

/// Performs today's idempotent check-in for one active reflection habit after
/// a reflection writing save commits.
///
/// Tests may inject a fake that records habit IDs or throws to simulate
/// check-in failures. When omitted, [PulseWritingRepository] uses a real
/// [CheckInController] wired to the same database and clock.
typedef ReflectionHabitCheckIn = Future<void> Function(String habitId);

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
/// - A successful create or extend also records today's local date in
///   `reflection_activity_days` inside that same transaction (idempotently).
///   Delete, autosaved drafts, sync pulls, and re-encryption never record an
///   activity date.
/// - After a create/extend transaction commits, every active reflection habit
///   (`habit_kind = 'reflection'`, not archived, not deleted) is checked in for
///   today through [CheckInController.checkInToday]. Check-in failures are
///   isolated per habit and never fail or roll back the writing.
final class PulseWritingRepository {
  final AppDatabase _db;
  final PulseKeyStore _keyStore;
  final PulseEncryptionService _encryptionService;
  final LocalDateClock _clock;
  final ReflectionHabitCheckIn? _checkInReflectionHabit;

  /// Optional best-effort notification after a writing create, extend, or
  /// delete transaction commits.
  ///
  /// Synchronous callback only: it is invoked inline after commit and any
  /// synchronous throw is swallowed. Async work must therefore be scheduled
  /// without awaiting (for example `PulseSyncEngine.scheduleMutationSync()`);
  /// the hook never fails or rolls back a local save.
  ///
  /// Production wires this to `PulseSyncEngine.scheduleMutationSync()`;
  /// offline/local-only callers can omit it (or gate it before scheduling)
  /// without affecting local saves.
  final void Function()? onMutation;

  final Uuid _uuid;

  CheckInController? _defaultCheckInController;

  PulseWritingRepository({
    required AppDatabase database,
    required this._keyStore,
    required this._encryptionService,
    required this._clock,
    this._checkInReflectionHabit,
    this.onMutation,
    Uuid? uuid,
  }) : _db = database,
       _uuid = uuid ?? const Uuid();

  /// Best-effort, non-fatal notification after a writing create, extend, or
  /// delete transaction commits. A sync scheduling hook must never fail or
  /// roll back a local save.
  void _notifyMutation() {
    try {
      onMutation?.call();
    } catch (_) {
      // Never propagate scheduling failures into local persistence.
    }
  }

  /// Creates and encrypts a new writing, atomically enforcing the 3-per-week
  /// local calendar quota (D4) inside a Drift transaction.
  ///
  /// On success, today's device-local date (`clock.todayLocalDate()`) is
  /// inserted into `reflection_activity_days` inside the same transaction with
  /// `InsertMode.insertOrIgnore` (idempotent; `synced_at` stays `null` and no
  /// text, writing ID, or topic is stored). Any validation, quota, key, or
  /// write failure rolls back the activity date with the writing.
  ///
  /// After the transaction commits, every active reflection habit
  /// (`habit_kind = 'reflection'`, not archived, not deleted) is checked in for
  /// today via [CheckInController.checkInToday]. Check-in failures are caught
  /// per habit and never fail or roll back the writing or activity date.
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
    final todayLocalDate = _clock.todayLocalDate();
    final weekKey = weekKeyStringForLocalDate(todayLocalDate);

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
      final currentWeekRows = await (_db.select(
        _db.pulseWritings,
      )..where((t) => t.weekKey.equals(weekKey) & t.deletedAt.isNull())).get();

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

      await _recordReflectionActivityDate(todayLocalDate);

      await _enqueueOutboxEvent(
        entityType: PulseOutboxEntityType.writingUpsert,
        entityId: writingId,
        operation: PulsePushOperation.upsert,
        payloadJson: jsonEncode(outboxPayload),
        createdAtIso: nowIso,
      );

      await _deleteDraftKeys(<String>{writingId, ?draftKey});
    });

    await _checkInActiveReflectionHabits();
    _notifyMutation();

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
  ///
  /// On success, today's device-local date is recorded in
  /// `reflection_activity_days` inside the same transaction (idempotent;
  /// `synced_at` stays `null` and no text, writing ID, or topic is stored).
  /// Missing/deleted writings, locked keys, validation failures, and write
  /// failures leave no activity date behind. After commit, every active
  /// reflection habit is checked in for today; check-in failures are caught
  /// per habit and never fail or roll back the extension.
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
    final todayLocalDate = _clock.todayLocalDate();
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

      await _recordReflectionActivityDate(todayLocalDate);

      await _enqueueOutboxEvent(
        entityType: PulseOutboxEntityType.writingUpsert,
        entityId: existing.id,
        operation: PulsePushOperation.upsert,
        payloadJson: jsonEncode(outboxPayload),
        createdAtIso: nowIso,
      );

      await _deleteDraftKeys(<String>{writingId, ?draftKey});
    });

    await _checkInActiveReflectionHabits();
    _notifyMutation();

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
  /// (never plaintext) and removes any associated draft atomically. Deleting a
  /// writing never records a reflection activity date and never removes its
  /// existing activity date or check-in (ADR 014).
  Future<void> deleteWriting({
    required String writingId,
    PulseSyncState syncState = PulseSyncState.pending,
    String? draftKey,
  }) async {
    final nowUtc = _clock.nowUtc().toUtc();
    final nowIso = nowUtc.toIso8601String();
    var mutated = false;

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
      mutated = true;
    });

    if (mutated) {
      _notifyMutation();
    }
  }

  /// Saves an encrypted local-only draft in `pulse_drafts`.
  ///
  /// Drafts are never synced, never enter `sync_outbox`, never count toward
  /// the weekly creation quota, and never record a reflection activity date
  /// or trigger a reflection habit check-in.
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
    final rows = await (_db.select(
      _db.pulseWritings,
    )..where((t) => t.weekKey.equals(weekKey) & t.deletedAt.isNull())).get();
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

  /// Returns all recorded reflection activity dates ordered ascending.
  ///
  /// Only date-only rows from `reflection_activity_days` are exposed; no text,
  /// writing ID, or topic exists in this table.
  Future<List<LocalDate>> getReflectionActivityDates() async {
    final rows = await (_db.select(
      _db.reflectionActivityDays,
    )..orderBy([(t) => OrderingTerm.asc(t.activityDate)])).get();
    return List<LocalDate>.unmodifiable([
      for (final row in rows) LocalDate.parse(row.activityDate),
    ]);
  }

  /// Streams the distinct non-null `question_id` values of **all** local
  /// `pulse_writings` rows, including soft-deleted rows.
  ///
  /// The query projects only the `question_id` column (no ciphertext or body
  /// metadata is loaded) while still reacting to inserts, updates, and deletes
  /// on `pulse_writings`. Drafts (`pulse_drafts`) never appear here, so a saved
  /// draft never marks a Weekly Reset question as read. Deleting a writing
  /// keeps its question answered.
  Stream<Set<String>> watchAnsweredQuestionIds() {
    final query = _db.selectOnly(_db.pulseWritings)
      ..addColumns([_db.pulseWritings.questionId]);
    return query.watch().map((rows) {
      final ids = <String>{};
      for (final row in rows) {
        final questionId = row.read(_db.pulseWritings.questionId);
        if (questionId != null && questionId.isNotEmpty) {
          ids.add(questionId);
        }
      }
      return Set<String>.unmodifiable(ids);
    });
  }

  /// Returns the active reflection habit IDs that currently have an active
  /// (non-deleted) check-in for `clock.todayLocalDate()`, ordered by the
  /// habit's active ordering (`created_at ASC, id ASC`).
  ///
  /// Used after a successful create/extend save to decide whether the combined
  /// `Reflection saved · Checked in` confirmation (and its Undo) applies.
  /// Returns an empty list when no active reflection habit exists, archived
  /// habits are excluded, or the post-save check-in hook failed.
  Future<List<String>> getActiveReflectionHabitIdsCheckedInToday() async {
    final todayIso = _clock.todayLocalDate().toIsoString();
    final habitRows =
        await (_db.select(_db.habits)
              ..where(
                (h) =>
                    h.habitKind.equals(HabitKind.reflection.wireValue) &
                    h.archivedAt.isNull() &
                    h.deletedAt.isNull(),
              )
              ..orderBy([
                (h) => OrderingTerm.asc(h.createdAt),
                (h) => OrderingTerm.asc(h.id),
              ]))
            .get();
    if (habitRows.isEmpty) {
      return const <String>[];
    }

    final checkInRows = await (_db.select(
      _db.checkIns,
    )..where((c) => c.deletedAt.isNull() & c.localDate.equals(todayIso))).get();
    if (checkInRows.isEmpty) {
      return const <String>[];
    }
    final checkedInHabitIds = <String>{
      for (final row in checkInRows) row.habitId,
    };

    return List<String>.unmodifiable([
      for (final habit in habitRows)
        if (checkedInHabitIds.contains(habit.id)) habit.id,
    ]);
  }

  /// Streams all recorded reflection activity dates ordered ascending.
  Stream<List<LocalDate>> watchReflectionActivityDates() {
    final query = _db.select(_db.reflectionActivityDays)
      ..orderBy([(t) => OrderingTerm.asc(t.activityDate)]);
    return query.watch().map(
      (rows) => List<LocalDate>.unmodifiable([
        for (final row in rows) LocalDate.parse(row.activityDate),
      ]),
    );
  }

  /// Inserts [localDate] into `reflection_activity_days` idempotently.
  ///
  /// Must be called inside the same Drift transaction as the writing save so
  /// any failure rolls the date back with the writing. `synced_at` remains
  /// `null` for local rows; no text, writing ID, or topic is stored.
  Future<void> _recordReflectionActivityDate(LocalDate localDate) {
    return _db
        .into(_db.reflectionActivityDays)
        .insert(
          ReflectionActivityDaysCompanion.insert(
            activityDate: localDate.toIsoString(),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  /// Attempts an idempotent today check-in for every active reflection habit
  /// after a writing save transaction has committed.
  ///
  /// Runs outside the writing transaction so no failure here can roll back the
  /// writing or its activity date. Each active reflection habit is attempted
  /// independently; failures are swallowed per habit so one failing check-in
  /// neither blocks other active reflection habits nor fails the save.
  Future<void> _checkInActiveReflectionHabits() async {
    try {
      final rows =
          await (_db.select(_db.habits)
                ..where(
                  (h) =>
                      h.habitKind.equals(HabitKind.reflection.wireValue) &
                      h.archivedAt.isNull() &
                      h.deletedAt.isNull(),
                )
                ..orderBy([
                  (h) => OrderingTerm.asc(h.createdAt),
                  (h) => OrderingTerm.asc(h.id),
                ]))
              .get();

      for (final row in rows) {
        try {
          await _checkInHabit(row.id);
        } catch (_) {
          // Per-habit isolation: a failed check-in must never fail or roll back
          // the committed writing or activity date.
        }
      }
    } catch (_) {
      // Any failure while discovering reflection habits is likewise non-fatal.
    }
  }

  Future<void> _checkInHabit(String habitId) async {
    final override = _checkInReflectionHabit;
    if (override != null) {
      await override(habitId);
      return;
    }
    final controller = _defaultCheckInController ??= CheckInController(
      database: _db,
      clock: _clock,
      checkInRepository: CheckInRepository(database: _db, clock: _clock),
      badgeRepository: BadgeRepository(database: _db, clock: _clock),
      habitRepository: HabitRepository(database: _db, clock: _clock),
    );
    await controller.checkInToday(habitId: habitId);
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
