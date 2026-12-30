import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/clock/local_date_clock.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/crypto/identity_service.dart';
import '../../../core/database/app_database.dart';
import '../../../domain/models/local_date.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import '../../../domain/sync/sync_contracts.dart';
import 'pulse_catalog_repository.dart';
import 'pulse_encryption_service.dart';
import 'pulse_key_store.dart';
import 'pulse_remote_gateway.dart';

/// Summary of a single (or coalesced) [PulseSyncEngine.syncNow] cycle.
final class PulseSyncResult {
  final int pushed;
  final int quotaRejected;
  final int deadLettered;
  final int pulled;
  final int classified;
  final int crisisCount;
  final int activitySynced;
  final bool catalogUpdated;
  final bool pushHeld;
  final DateTime startedAt;
  final DateTime finishedAt;
  final String? errorCode;

  const PulseSyncResult({
    required this.pushed,
    required this.quotaRejected,
    required this.deadLettered,
    required this.pulled,
    required this.classified,
    required this.crisisCount,
    this.activitySynced = 0,
    required this.catalogUpdated,
    this.pushHeld = false,
    required this.startedAt,
    required this.finishedAt,
    this.errorCode,
  });

  factory PulseSyncResult.noOp(DateTime nowUtc) => PulseSyncResult(
    pushed: 0,
    quotaRejected: 0,
    deadLettered: 0,
    pulled: 0,
    classified: 0,
    crisisCount: 0,
    catalogUpdated: false,
    startedAt: nowUtc.toUtc(),
    finishedAt: nowUtc.toUtc(),
  );

  bool get succeeded => errorCode == null;
}

/// Callback invoked privately when `classify-pulse-writing` returns
/// `safety_status == "crisis_support"` (never persists plaintext or trigger
/// reasons to SQLite).
typedef PulseCrisisSupportCallback =
    void Function(PulseClassificationResult result);

/// Single-flight, push-before-pull sync and classification worker for Social
/// Pulse (ADR 008, ADR 010, ADR 012, ADR 013).
///
/// Isolation invariants:
/// - Reads and updates ONLY `pulse_writing_upsert` and `pulse_writing_delete`
///   rows in `sync_outbox`; Slice 2 entity types are never touched.
/// - Drains pulse outbox rows in `created_at ASC, id ASC` order so offline
///   creations stay fair against the 3/week server quota.
/// - Never logs or persists decrypted writing plaintext or crisis trigger
///   reasons.
/// - Syncs the date-only `reflection_activity_days` log (Spec 006 / ADR 014)
///   via `pulse_activity_sync` on every active-account cycle. Activity dates
///   are key-independent, so this runs even while [shouldHoldPushes] is true;
///   failures are non-fatal and never remove local dates.
/// - Zero-network gate: `CloudMode.unavailable`, an absent `cloud_account`
///   row, or `account_state == 'local_only'` returns a no-op before any
///   gateway call (mirroring Slice 2 `SyncEngine`).
/// - Respects [shouldHoldPushes] during account key conflicts (S10) without
///   dead-lettering or marking errors.
final class PulseSyncEngine {
  static const int pushBatchSize = 100;
  static const int pullPageLimit = 100;
  static const Duration baseBackoff = Duration(minutes: 5);
  static const Duration maxBackoff = Duration(minutes: 60);
  static const int maxJitterSeconds = 30;
  static const Duration defaultMutationDebounce = Duration(milliseconds: 500);
  static const String classifyPurpose = 'pulse_classify';

  /// Permanent per-event rejection codes from `pulse_push` that dead-letter
  /// the outbox row and mark the local writing `sync_state = 'error'`.
  static const Set<String> _permanentRejectionCodes = <String>{
    PulseErrorCode.invalidWeekKey,
    PulseErrorCode.invalidPayload,
  };

  final AppDatabase _db;
  final PulseRemoteGateway _gateway;
  final PulseCatalogRepository _catalogRepository;
  final PulseKeyStore _keyStore;
  final PulseEncryptionService _encryptionService;
  final IdentityService _identityService;
  final LocalDateClock _clock;
  final CloudMode _cloudMode;
  final bool Function() _shouldHoldPushes;
  final PulseCrisisSupportCallback? _onCrisisSupport;
  final Random _random;
  final Uuid _uuid;

  /// Debounce window used by [scheduleMutationSync] before firing a sync.
  final Duration mutationDebounce;

  Future<PulseSyncResult>? _inFlight;
  Timer? _debounceTimer;
  bool _disposed = false;
  bool _pendingFollowUp = false;
  bool _pendingFollowUpIgnoreBackoff = false;

  PulseSyncEngine({
    required AppDatabase database,
    required this._gateway,
    required this._catalogRepository,
    required this._keyStore,
    required this._encryptionService,
    required this._identityService,
    required this._clock,
    this._cloudMode = CloudMode.available,
    bool Function()? shouldHoldPushes,
    this._onCrisisSupport,
    Random? random,
    Uuid? uuid,
    this.mutationDebounce = defaultMutationDebounce,
  }) : _db = database,
       _shouldHoldPushes = shouldHoldPushes ?? _neverHoldPushes,
       _random = random ?? Random(),
       _uuid = uuid ?? const Uuid();

  static bool _neverHoldPushes() => false;

  /// Whether a Pulse sync cycle is currently running.
  bool get isSyncing => _inFlight != null;

  /// Schedules a debounced, non-blocking, fire-and-forget Pulse sync after a
  /// local writing mutation or delete commits. Never throws or blocks callers.
  void scheduleMutationSync() {
    if (_disposed || _cloudMode != CloudMode.available) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(mutationDebounce, () {
      _debounceTimer = null;
      if (_disposed) return;
      unawaited(_safeFireAndForgetSync());
    });
  }

  /// Opportunistic non-blocking sync trigger for app startup (after session
  /// restore/device binding).
  void onAppStarted() => _triggerNonBlocking();

  /// Opportunistic non-blocking sync trigger for app resume.
  void onAppResumed() => _triggerNonBlocking();

  /// Opportunistic non-blocking sync trigger when connectivity is restored.
  void onConnectivityRestored() => _triggerNonBlocking();

  /// Cancels pending debounce timers; the provider disposes the engine with the
  /// container. In-flight cycles settle on their own and never start a queued
  /// follow-up after disposal.
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _pendingFollowUp = false;
    _pendingFollowUpIgnoreBackoff = false;
  }

  void _triggerNonBlocking() {
    if (_disposed || _cloudMode != CloudMode.available) return;
    unawaited(_safeFireAndForgetSync());
  }

  Future<void> _safeFireAndForgetSync() async {
    try {
      await syncNow();
    } catch (_) {
      // Opportunistic background triggers never crash the UI isolate.
    }
  }

  /// Computes bounded exponential backoff with jitter:
  /// `min(5 min * 2^(attempts - 1), 60 min) + random(0..30s)`.
  Duration computeBackoff(int attempts) {
    final clamped = attempts < 1 ? 1 : attempts;
    final exponent = clamped - 1;
    final multiplier = exponent >= 4 ? 12 : (1 << exponent);
    final rawMinutes = baseBackoff.inMinutes * multiplier;
    final cappedMinutes = rawMinutes > maxBackoff.inMinutes
        ? maxBackoff.inMinutes
        : rawMinutes;
    final jitterSeconds = _random.nextInt(maxJitterSeconds + 1);
    return Duration(minutes: cappedMinutes, seconds: jitterSeconds);
  }

  /// Resets `cloud_account.last_pulse_rev` to `0` for disconnect / user-switch
  /// hooks (S10). Safe no-op if the singleton row has not been created yet.
  Future<void> resetPulseCursor() async {
    final nowIso = _clock.nowUtc().toUtc().toIso8601String();
    await (_db.update(
      _db.cloudAccount,
    )..where((t) => t.id.equals('local'))).write(
      CloudAccountCompanion(
        lastPulseRev: const Value(0),
        updatedAt: Value(nowIso),
      ),
    );
  }

  /// Runs a single push -> pull -> catalog refresh -> classify cycle.
  ///
  /// Concurrent calls coalesce onto the in-flight future so duplicate
  /// `pulse_push` batches are never emitted. A trigger arriving while a cycle
  /// is running queues at most one bounded follow-up cycle (multiple triggers
  /// collapse into one); if any queued trigger requested `ignoreBackoff`, the
  /// follow-up inherits it.
  Future<PulseSyncResult> syncNow({bool ignoreBackoff = false}) {
    final existing = _inFlight;
    if (existing != null) {
      _requestFollowUp(ignoreBackoff: ignoreBackoff);
      return existing;
    }
    return _startCycle(ignoreBackoff: ignoreBackoff);
  }

  void _requestFollowUp({required bool ignoreBackoff}) {
    if (_disposed) return;
    _pendingFollowUp = true;
    _pendingFollowUpIgnoreBackoff =
        _pendingFollowUpIgnoreBackoff || ignoreBackoff;
  }

  Future<PulseSyncResult> _startCycle({required bool ignoreBackoff}) {
    final future = _runSyncCycle(ignoreBackoff: ignoreBackoff);
    _inFlight = future;
    void onSettled() {
      if (identical(_inFlight, future)) {
        _inFlight = null;
      }
      _startPendingFollowUp();
    }

    future.then<void>(
      (_) => onSettled(),
      onError: (Object _) => onSettled(),
    );
    return future;
  }

  void _startPendingFollowUp() {
    if (_disposed || !_pendingFollowUp || _inFlight != null) return;
    final ignoreBackoff = _pendingFollowUpIgnoreBackoff;
    _pendingFollowUp = false;
    _pendingFollowUpIgnoreBackoff = false;
    unawaited(
      _startCycle(ignoreBackoff: ignoreBackoff).then<void>(
        (_) {},
        onError: (Object _) {},
      ),
    );
  }

  Future<PulseSyncResult> _runSyncCycle({required bool ignoreBackoff}) async {
    final startedAt = _clock.nowUtc().toUtc();
    if (_cloudMode != CloudMode.available) {
      return PulseSyncResult.noOp(startedAt);
    }

    // Mirror Slice 2 `SyncEngine`: absent/local_only accounts are zero-network
    // no-ops. This gates every production trigger so offline-only users never
    // touch a gateway, even if a stale debounce or lifecycle callback fires.
    final account = await (_db.select(
      _db.cloudAccount,
    )..where((t) => t.id.equals('local'))).getSingleOrNull();
    if (account == null ||
        account.accountState == AccountState.localOnly.wireValue) {
      return PulseSyncResult.noOp(startedAt);
    }

    final AnonymousIdentity identity;
    try {
      identity = await _identityService.ensureIdentity();
    } catch (error) {
      final mapped = mapSupabasePulseError(error);
      return PulseSyncResult(
        pushed: 0,
        quotaRejected: 0,
        deadLettered: 0,
        pulled: 0,
        classified: 0,
        crisisCount: 0,
        catalogUpdated: false,
        startedAt: startedAt,
        finishedAt: _clock.nowUtc().toUtc(),
        errorCode: mapped.code,
      );
    }

    var pushed = 0;
    var quotaRejected = 0;
    var deadLettered = 0;
    var pulled = 0;
    var classified = 0;
    var crisisCount = 0;
    var catalogUpdated = false;
    var pushHeld = false;
    String? errorCode;

    // 1. Sync reflection activity dates (Spec 006 / ADR 014). Date-only rows
    //    are key-independent, so this runs even while pulse pushes are held
    //    (e.g., new-device locked state still restores its reflection streak).
    final activityOutcome = await _syncReflectionActivityDates(
      devicePublicKey: identity.publicKeyB64,
    );
    final activitySynced = activityOutcome.activityDates;
    if (activityOutcome.errorCode != null) {
      errorCode ??= activityOutcome.errorCode;
    }

    // Account/device auth failures are terminal for every Pulse RPC this
    // cycle: surface the code once and skip remaining calls instead of
    // multiplying failures or retrying in a loop.
    if (errorCode == SyncErrorCode.accountMerged ||
        errorCode == SyncErrorCode.deviceKeyNotBound) {
      return PulseSyncResult(
        pushed: 0,
        quotaRejected: 0,
        deadLettered: 0,
        pulled: 0,
        classified: 0,
        crisisCount: 0,
        activitySynced: activitySynced,
        catalogUpdated: false,
        pushHeld: false,
        startedAt: startedAt,
        finishedAt: _clock.nowUtc().toUtc(),
        errorCode: errorCode,
      );
    }

    // 2. Push (unless held during account key conflict before unlock).
    if (_shouldHoldPushes()) {
      pushHeld = true;
    } else {
      final pushOutcome = await _drainPulseOutbox(
        devicePublicKey: identity.publicKeyB64,
        ignoreBackoff: ignoreBackoff,
      );
      pushed = pushOutcome.pushed;
      quotaRejected = pushOutcome.quotaRejected;
      deadLettered = pushOutcome.deadLettered;
      if (pushOutcome.errorCode != null) {
        return PulseSyncResult(
          pushed: pushed,
          quotaRejected: quotaRejected,
          deadLettered: deadLettered,
          pulled: 0,
          classified: 0,
          crisisCount: 0,
          activitySynced: activitySynced,
          catalogUpdated: false,
          pushHeld: false,
          startedAt: startedAt,
          finishedAt: _clock.nowUtc().toUtc(),
          errorCode: errorCode ?? pushOutcome.errorCode,
        );
      }
    }

    // 3. Pull remote writings & tombstones incrementally by server_rev.
    final pullOutcome = await _pullPulseWritings(
      devicePublicKey: identity.publicKeyB64,
    );
    pulled = pullOutcome.pulled;
    errorCode ??= pullOutcome.errorCode;

    // 4. Refresh question/topic catalog incrementally by version.
    try {
      catalogUpdated = await _refreshCatalog();
    } catch (error) {
      errorCode ??= mapSupabasePulseError(error).code;
    }

    // 5. Classify synced, non-deleted writings that have not received a
    //    terminal classification outcome for their current revision.
    final classifyOutcome = await _classifyPendingWritings(identity);
    classified = classifyOutcome.classified;
    crisisCount = classifyOutcome.crisisCount;

    return PulseSyncResult(
      pushed: pushed,
      quotaRejected: quotaRejected,
      deadLettered: deadLettered,
      pulled: pulled,
      classified: classified,
      crisisCount: crisisCount,
      activitySynced: activitySynced,
      catalogUpdated: catalogUpdated,
      pushHeld: pushHeld,
      startedAt: startedAt,
      finishedAt: _clock.nowUtc().toUtc(),
      errorCode: errorCode,
    );
  }

  Future<_PushOutcome> _drainPulseOutbox({
    required String devicePublicKey,
    required bool ignoreBackoff,
  }) async {
    var pushed = 0;
    var quotaRejected = 0;
    var deadLettered = 0;

    while (true) {
      final batchNow = _clock.nowUtc().toUtc();
      final rows = await _selectEligiblePulseOutboxRows(
        batchNow,
        ignoreBackoff: ignoreBackoff,
      );
      if (rows.isEmpty) {
        break;
      }

      final validItems = <_ParsedPulseOutboxItem>[];
      for (final row in rows) {
        final parsed = _parseOutboxRow(row);
        if (parsed == null) {
          await _deadLetterOutboxRowAndMaybeMarkError(
            outboxRowId: row.id,
            writingId: row.entityId,
            errorCode: PulseErrorCode.invalidPayload,
            nowUtc: batchNow,
          );
          deadLettered++;
        } else {
          validItems.add(parsed);
        }
      }

      if (validItems.isEmpty) {
        continue;
      }

      final itemByEventId = <String, _ParsedPulseOutboxItem>{
        for (final item in validItems) item.event.eventId: item,
      };

      final PulsePushResponse response;
      try {
        response = await _gateway.pulsePush(
          devicePublicKey: devicePublicKey,
          events: [for (final item in validItems) item.event],
        );
      } catch (error) {
        final mapped = mapSupabasePulseError(error);
        await _markTransientFailure(
          [for (final item in validItems) item.row.id],
          mapped.code,
          _clock.nowUtc().toUtc(),
        );
        return _PushOutcome(
          pushed: pushed,
          quotaRejected: quotaRejected,
          deadLettered: deadLettered,
          errorCode: mapped.code,
        );
      }

      final resultNow = _clock.nowUtc().toUtc();
      final handledEventIds = <String>{};
      final transientRowIds = <String>[];
      String? lastTransientCode;

      for (final result in response.results) {
        final item = itemByEventId[result.eventId];
        if (item == null) {
          continue;
        }
        handledEventIds.add(result.eventId);

        if (result.isApplied) {
          await _applyPushedEventSuccess(
            outboxRowId: item.row.id,
            writingId: item.event.writing.id,
            serverRevision: result.revision,
          );
          pushed++;
          continue;
        }

        if (result.isRejected) {
          final code = result.errorCode ?? PulseErrorCode.invalidPayload;
          if (code == PulseErrorCode.weeklyQuotaExceeded) {
            await _handleQuotaRejection(
              outboxRowId: item.row.id,
              writingId: item.event.writing.id,
            );
            quotaRejected++;
          } else if (_permanentRejectionCodes.contains(code)) {
            await _deadLetterOutboxRowAndMaybeMarkError(
              outboxRowId: item.row.id,
              writingId: item.event.writing.id,
              errorCode: code,
              nowUtc: resultNow,
            );
            deadLettered++;
          } else {
            transientRowIds.add(item.row.id);
            lastTransientCode = code;
          }
          continue;
        }

        transientRowIds.add(item.row.id);
        lastTransientCode = SyncErrorCode.internalError;
      }

      for (final item in validItems) {
        if (!handledEventIds.contains(item.event.eventId)) {
          transientRowIds.add(item.row.id);
          lastTransientCode ??= SyncErrorCode.internalError;
        }
      }

      if (transientRowIds.isNotEmpty) {
        final code = lastTransientCode ?? SyncErrorCode.internalError;
        await _markTransientFailure(transientRowIds, code, resultNow);
        return _PushOutcome(
          pushed: pushed,
          quotaRejected: quotaRejected,
          deadLettered: deadLettered,
          errorCode: code,
        );
      }
    }

    return _PushOutcome(
      pushed: pushed,
      quotaRejected: quotaRejected,
      deadLettered: deadLettered,
    );
  }

  Future<_PullOutcome> _pullPulseWritings({
    required String devicePublicKey,
  }) async {
    final initialCursor = await _readPulseCursor();
    var cursor = initialCursor;
    final staged = <PulseWritingWire>[];

    while (true) {
      final PulsePullResponse response;
      try {
        response = await _gateway.pulsePull(
          devicePublicKey: devicePublicKey,
          sinceRev: cursor,
          limit: pullPageLimit,
        );
      } catch (error) {
        final mapped = mapSupabasePulseError(error);
        return _PullOutcome(pulled: 0, errorCode: mapped.code);
      }

      staged.addAll(response.writings);
      final prevCursor = cursor;
      if (response.cursorRev > cursor) {
        cursor = response.cursorRev;
      }

      if (!response.hasMore) {
        break;
      }
      if (cursor <= prevCursor) {
        return const _PullOutcome(
          pulled: 0,
          errorCode: SyncErrorCode.internalError,
        );
      }
    }

    final applyNowIso = _clock.nowUtc().toUtc().toIso8601String();
    var appliedCount = 0;

    await _db.transaction(() async {
      final pendingIds = await _pendingPulseWritingIds();

      for (final remote in staged) {
        // Never overwrite a writing that still has a pending local mutation.
        if (pendingIds.contains(remote.id)) {
          continue;
        }

        final existing = await (_db.select(
          _db.pulseWritings,
        )..where((t) => t.id.equals(remote.id))).getSingleOrNull();

        final remoteUpdatedIso = remote.updatedAt.toUtc().toIso8601String();
        final remoteDeletedIso = remote.deletedAt?.toUtc().toIso8601String();

        if (existing == null) {
          await _db
              .into(_db.pulseWritings)
              .insert(
                PulseWritingsCompanion.insert(
                  id: remote.id,
                  authorId: remote.authorId ?? 'cloud',
                  questionId: Value(remote.questionId),
                  bodyCiphertext: remote.bodyCiphertext,
                  bodyNonce: remote.bodyNonce,
                  cipherVersion: Value(remote.cipherVersion),
                  weekKey: remote.weekKey,
                  createdAt: remote.createdAt.toUtc().toIso8601String(),
                  updatedAt: remoteUpdatedIso,
                  deletedAt: Value(remoteDeletedIso),
                  syncState: PulseSyncState.synced.wireValue,
                  revision: Value(remote.revision),
                ),
              );
          appliedCount++;
          continue;
        }

        final localUpdated = DateTime.parse(existing.updatedAt).toUtc();
        final incomingUpdated = remote.updatedAt.toUtc();
        final isNewer = incomingUpdated.isAfter(localUpdated);
        final isTieTombstone =
            incomingUpdated.isAtSameMomentAs(localUpdated) &&
            remote.deletedAt != null &&
            existing.deletedAt == null;
        final isRevisionAdvanceOnly =
            incomingUpdated.isAtSameMomentAs(localUpdated) &&
            remote.deletedAt == null &&
            existing.deletedAt == null &&
            remote.revision > existing.revision;

        if (!isNewer && !isTieTombstone && !isRevisionAdvanceOnly) {
          continue;
        }

        // Preserve immutable week_key and created_at from the local row.
        await (_db.update(
          _db.pulseWritings,
        )..where((t) => t.id.equals(remote.id))).write(
          PulseWritingsCompanion(
            authorId: Value(remote.authorId ?? existing.authorId),
            questionId: Value(remote.questionId),
            bodyCiphertext: Value(remote.bodyCiphertext),
            bodyNonce: Value(remote.bodyNonce),
            cipherVersion: Value(remote.cipherVersion),
            updatedAt: Value(remoteUpdatedIso),
            deletedAt: Value(remoteDeletedIso),
            syncState: Value(PulseSyncState.synced.wireValue),
            revision: Value(
              remote.revision > existing.revision
                  ? remote.revision
                  : existing.revision,
            ),
          ),
        );
        appliedCount++;
      }

      if (cursor > initialCursor) {
        await _advancePulseCursor(cursor, applyNowIso);
      }
    });

    return _PullOutcome(pulled: appliedCount);
  }

  Future<bool> _refreshCatalog() async {
    final questionsSince = await _catalogRepository.maxQuestionsVersion();
    final topicsSince = await _catalogRepository.maxTopicsVersion();
    final response = await _gateway.pulseCatalog(
      questionsSinceVersion: questionsSince,
      topicsSinceVersion: topicsSince,
    );
    if (response.questions.isEmpty && response.topics.isEmpty) {
      return false;
    }
    await _catalogRepository.upsertCatalog(response);
    return true;
  }

  Future<_ClassifyOutcome> _classifyPendingWritings(
    AnonymousIdentity identity,
  ) async {
    final dekBytes = await _safeReadDekBytes();
    if (dekBytes == null) {
      return const _ClassifyOutcome(classified: 0, crisisCount: 0);
    }

    final candidates =
        await (_db.select(_db.pulseWritings)
              ..where(
                (t) =>
                    t.deletedAt.isNull() &
                    t.syncState.equals(PulseSyncState.synced.wireValue) &
                    t.revision.isBiggerThanValue(0) &
                    (t.classifiedRevision.isNull() |
                        t.classifiedRevision.isSmallerThan(t.revision)),
              )
              ..orderBy([
                (t) => OrderingTerm.asc(t.createdAt),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();

    var classified = 0;
    var crisisCount = 0;

    for (final row in candidates) {
      final String plaintext;
      try {
        // Decrypt strictly in memory; never persisted or logged.
        plaintext = await _encryptionService.decryptWritingBody(
          dekBytes: dekBytes,
          writingId: row.id,
          cipherVersion: row.cipherVersion,
          bodyCiphertext: row.bodyCiphertext,
          bodyNonce: row.bodyNonce,
        );
      } on PulseCryptoException {
        // Undecryptable under the active DEK (e.g., locked state); skip cleanly.
        continue;
      }

      final payload = <String, Object?>{
        'purpose': classifyPurpose,
        'public_key_b64': identity.publicKeyB64,
        'nonce': _uuid.v4(),
        'issued_at': _clock.nowUtc().toUtc().toIso8601String(),
        'writing_id': row.id,
        'revision': row.revision,
        'is_new': row.revision == 1,
        'question_id': row.questionId,
        'week_key': row.weekKey,
        'created_at': DateTime.parse(row.createdAt).toUtc().toIso8601String(),
        'body_text': plaintext,
      };

      final SignedPayload signedEnvelope;
      try {
        signedEnvelope = await _identityService.signCanonicalPayload(payload);
      } catch (_) {
        continue;
      }

      try {
        final result = await _gateway.classifyPulseWriting(
          signedEnvelope: signedEnvelope,
        );

        if (result.safetyStatus == PulseSafetyStatus.crisisSupport) {
          await (_db.update(_db.pulseWritings)..where(
                (t) => t.id.equals(row.id) & t.revision.equals(row.revision),
              ))
              .write(
                PulseWritingsCompanion(
                  topicIdsJson: const Value(null),
                  classifiedRevision: Value(row.revision),
                ),
              );
          crisisCount++;
          _onCrisisSupport?.call(result);
        } else {
          await (_db.update(_db.pulseWritings)..where(
                (t) => t.id.equals(row.id) & t.revision.equals(row.revision),
              ))
              .write(
                PulseWritingsCompanion(
                  topicIdsJson: Value(jsonEncode(result.topicIds)),
                  classifiedRevision: Value(row.revision),
                ),
              );
        }
        classified++;
      } on PulseException catch (error) {
        if (error.code == PulseErrorCode.submissionRejected) {
          // Terminal safety rejection: mark classified_revision so we do not
          // reclassify this revision in a loop.
          await (_db.update(_db.pulseWritings)..where(
                (t) => t.id.equals(row.id) & t.revision.equals(row.revision),
              ))
              .write(
                PulseWritingsCompanion(classifiedRevision: Value(row.revision)),
              );
        } else if (error.code == PulseErrorCode.rateLimited ||
            error.code == SyncErrorCode.networkUnavailable) {
          // Stop decrypting/signing/sending remaining candidates when rate
          // limited or offline; classified_revision stays untouched for retry.
          break;
        }
        // Reconciliation errors (stale_revision, writing_not_found) leave
        // classified_revision untouched without crashing.
      } catch (_) {
        // Never crash the sync cycle on unexpected classification errors.
      }
    }

    return _ClassifyOutcome(classified: classified, crisisCount: crisisCount);
  }

  Future<List<SyncOutboxRow>> _selectEligiblePulseOutboxRows(
    DateTime nowUtc, {
    required bool ignoreBackoff,
  }) {
    final nowIso = nowUtc.toUtc().toIso8601String();
    final query = _db.select(_db.syncOutbox);
    if (ignoreBackoff) {
      query.where(
        (t) => t.deadAt.isNull() & t.entityType.isIn(PulseOutboxEntityType.all),
      );
    } else {
      query.where(
        (t) =>
            t.deadAt.isNull() &
            t.entityType.isIn(PulseOutboxEntityType.all) &
            (t.nextAttemptAt.isNull() |
                t.nextAttemptAt.isSmallerOrEqualValue(nowIso)),
      );
    }
    return (query
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ])
          ..limit(pushBatchSize))
        .get();
  }

  _ParsedPulseOutboxItem? _parseOutboxRow(SyncOutboxRow row) {
    try {
      final decoded = jsonDecode(row.payloadJson);
      if (decoded is! Map) return null;
      final map = <String, Object?>{
        for (final entry in decoded.entries)
          if (entry.key is String) entry.key as String: entry.value,
      };
      final operation = PulsePushOperation.parse(row.operation);
      final writing = PulseWritingWire.fromJson(map);
      return _ParsedPulseOutboxItem(
        row: row,
        event: PulsePushEvent(
          eventId: row.id,
          operation: operation,
          writing: writing,
        ),
      );
    } on PulseException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _applyPushedEventSuccess({
    required String outboxRowId,
    required String writingId,
    required int? serverRevision,
  }) async {
    await _db.transaction(() async {
      await (_db.delete(
        _db.syncOutbox,
      )..where((t) => t.id.equals(outboxRowId))).go();

      final remainingPending = await _hasPendingPulseOutboxForWriting(
        writingId,
      );
      final existing = await (_db.select(
        _db.pulseWritings,
      )..where((t) => t.id.equals(writingId))).getSingleOrNull();
      if (existing == null) return;

      final nextRev =
          (serverRevision != null && serverRevision > existing.revision)
          ? serverRevision
          : existing.revision;

      await (_db.update(
        _db.pulseWritings,
      )..where((t) => t.id.equals(writingId))).write(
        PulseWritingsCompanion(
          revision: Value(nextRev),
          syncState: remainingPending
              ? const Value.absent()
              : Value(PulseSyncState.synced.wireValue),
        ),
      );
    });
  }

  Future<void> _handleQuotaRejection({
    required String outboxRowId,
    required String writingId,
  }) async {
    await _db.transaction(() async {
      await (_db.delete(
        _db.syncOutbox,
      )..where((t) => t.id.equals(outboxRowId))).go();

      final remainingPending = await _hasPendingPulseOutboxForWriting(
        writingId,
      );
      if (!remainingPending) {
        await (_db.update(
          _db.pulseWritings,
        )..where((t) => t.id.equals(writingId))).write(
          PulseWritingsCompanion(
            syncState: Value(PulseSyncState.localOnly.wireValue),
          ),
        );
      }
    });
  }

  Future<bool> _hasPendingPulseOutboxForWriting(String writingId) async {
    final rows =
        await (_db.selectOnly(_db.syncOutbox)
              ..addColumns([_db.syncOutbox.id])
              ..where(
                _db.syncOutbox.entityId.equals(writingId) &
                    _db.syncOutbox.deadAt.isNull() &
                    _db.syncOutbox.entityType.isIn(PulseOutboxEntityType.all),
              )
              ..limit(1))
            .get();
    return rows.isNotEmpty;
  }

  /// Returns IDs of local writings protected from `pulse_pull` overwrite:
  /// any writing with a pending OR dead-lettered pulse outbox row, plus any
  /// writing currently in `sync_state = 'error'`.
  Future<Set<String>> _pendingPulseWritingIds() async {
    final outboxRows =
        await (_db.selectOnly(_db.syncOutbox, distinct: true)
              ..addColumns([_db.syncOutbox.entityId])
              ..where(
                _db.syncOutbox.entityType.isIn(PulseOutboxEntityType.all),
              ))
            .get();
    final errorRows =
        await (_db.selectOnly(_db.pulseWritings)
              ..addColumns([_db.pulseWritings.id])
              ..where(
                _db.pulseWritings.syncState.equals(
                  PulseSyncState.error.wireValue,
                ),
              ))
            .get();
    return <String>{
      for (final row in outboxRows) row.read(_db.syncOutbox.entityId)!,
      for (final row in errorRows) row.read(_db.pulseWritings.id)!,
    };
  }

  /// Atomically dead-letters [outboxRowId] and marks [writingId] as `error`
  /// only when no other non-dead pending pulse outbox event exists for it.
  Future<void> _deadLetterOutboxRowAndMaybeMarkError({
    required String outboxRowId,
    required String writingId,
    required String errorCode,
    required DateTime nowUtc,
  }) async {
    final nowIso = nowUtc.toUtc().toIso8601String();
    final sanitizedError = sanitizeSyncMessage(errorCode);
    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.syncOutbox,
      )..where((t) => t.id.equals(outboxRowId))).getSingleOrNull();
      if (existing != null) {
        await (_db.update(
          _db.syncOutbox,
        )..where((t) => t.id.equals(outboxRowId))).write(
          SyncOutboxCompanion(
            attempts: Value(existing.attempts + 1),
            lastError: Value(sanitizedError),
            deadAt: Value(nowIso),
            nextAttemptAt: const Value(null),
          ),
        );
      }

      final remainingPending = await _hasPendingPulseOutboxForWriting(
        writingId,
      );
      if (!remainingPending) {
        await (_db.update(
          _db.pulseWritings,
        )..where((t) => t.id.equals(writingId))).write(
          PulseWritingsCompanion(
            syncState: Value(PulseSyncState.error.wireValue),
          ),
        );
      }
    });
  }

  Future<void> _markTransientFailure(
    List<String> ids,
    String errorCode,
    DateTime nowUtc,
  ) async {
    if (ids.isEmpty) return;
    final utcNow = nowUtc.toUtc();
    final sanitizedError = sanitizeSyncMessage(errorCode);

    await _db.transaction(() async {
      final rows = await (_db.select(
        _db.syncOutbox,
      )..where((t) => t.id.isIn(ids))).get();
      for (final row in rows) {
        final nextAttempts = row.attempts + 1;
        final nextAttemptAt = utcNow.add(computeBackoff(nextAttempts));
        await (_db.update(
          _db.syncOutbox,
        )..where((t) => t.id.equals(row.id))).write(
          SyncOutboxCompanion(
            attempts: Value(nextAttempts),
            lastError: Value(sanitizedError),
            nextAttemptAt: Value(nextAttemptAt.toIso8601String()),
          ),
        );
      }
    });
  }

  Future<int> _readPulseCursor() async {
    final row = await (_db.select(
      _db.cloudAccount,
    )..where((t) => t.id.equals('local'))).getSingleOrNull();
    return row?.lastPulseRev ?? 0;
  }

  Future<void> _advancePulseCursor(int newCursor, String nowIso) async {
    final existing = await (_db.select(
      _db.cloudAccount,
    )..where((t) => t.id.equals('local'))).getSingleOrNull();
    if (existing == null) {
      await _db
          .into(_db.cloudAccount)
          .insert(
            CloudAccountCompanion.insert(
              id: const Value('local'),
              lastPulseRev: Value(newCursor),
              createdAt: nowIso,
              updatedAt: nowIso,
            ),
          );
      return;
    }
    if (newCursor > existing.lastPulseRev) {
      await (_db.update(
        _db.cloudAccount,
      )..where((t) => t.id.equals('local'))).write(
        CloudAccountCompanion(
          lastPulseRev: Value(newCursor),
          updatedAt: Value(nowIso),
        ),
      );
    }
  }

  Future<Uint8List?> _safeReadDekBytes() async {
    try {
      return await _keyStore.readDekBytes();
    } on PulseKeyStorageException {
      return null;
    }
  }

  /// Syncs the local date-only `reflection_activity_days` log (ADR 014).
  ///
  /// Sends only rows with `synced_at IS NULL` (chunked to at most 1,000 dates
  /// per RPC call) and always performs at least one call — even with an empty
  /// list — so a fresh device receives and restores the server date set.
  ///
  /// Each response carries the caller's complete sorted union, which is applied
  /// in a Drift transaction: missing dates are inserted with `synced_at = now`
  /// and existing rows have `synced_at = now`; local dates absent from the
  /// response are kept and no other table or field is written. Failures are
  /// non-fatal: `synced_at` stays untouched so the next cycle retries.
  ///
  /// Cloud deletion intentionally preserves local `reflection_activity_days`
  /// rows (including their `synced_at` values) and never clears `synced_at`
  /// automatically: old synced dates stay device-local and are not re-uploaded
  /// to a later account, avoiding accidental cross-account date leakage.
  Future<_ActivitySyncOutcome> _syncReflectionActivityDates({
    required String devicePublicKey,
  }) async {
    final unsyncedRows =
        await (_db.select(_db.reflectionActivityDays)
              ..where((t) => t.syncedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.activityDate)]))
            .get();
    final unsyncedDates = <LocalDate>[
      for (final row in unsyncedRows) LocalDate.parse(row.activityDate),
    ];

    const batchSize = PulseActivitySyncRequest.maxDatesPerCall;
    final batches = <List<LocalDate>>[
      if (unsyncedDates.isEmpty)
        const <LocalDate>[]
      else
        for (var i = 0; i < unsyncedDates.length; i += batchSize)
          unsyncedDates.sublist(i, min(i + batchSize, unsyncedDates.length)),
    ];

    var activityDateCount = 0;
    for (final batch in batches) {
      try {
        final response = await _gateway.pulseActivitySync(
          devicePublicKey: devicePublicKey,
          dates: batch,
        );
        activityDateCount = await _applyReflectionActivityUnion(response.dates);
      } catch (error) {
        final mapped = mapSupabasePulseError(error);
        return _ActivitySyncOutcome(
          activityDates: activityDateCount,
          errorCode: mapped.code,
        );
      }
    }

    return _ActivitySyncOutcome(activityDates: activityDateCount);
  }

  /// Transactionally applies the server activity union without deleting any
  /// local date and without writing anything outside
  /// `reflection_activity_days(activity_date, synced_at)`.
  Future<int> _applyReflectionActivityUnion(List<LocalDate> serverDates) async {
    final nowIso = _clock.nowUtc().toUtc().toIso8601String();
    final uniqueDates = serverDates.toSet().toList()..sort();

    await _db.transaction(() async {
      for (final date in uniqueDates) {
        final isoDate = date.toIsoString();
        final existing = await (_db.select(
          _db.reflectionActivityDays,
        )..where((t) => t.activityDate.equals(isoDate))).getSingleOrNull();

        if (existing == null) {
          await _db
              .into(_db.reflectionActivityDays)
              .insert(
                ReflectionActivityDaysCompanion.insert(
                  activityDate: isoDate,
                  syncedAt: Value(nowIso),
                ),
              );
        } else {
          await (_db.update(_db.reflectionActivityDays)
                ..where((t) => t.activityDate.equals(isoDate)))
              .write(ReflectionActivityDaysCompanion(syncedAt: Value(nowIso)));
        }
      }
    });

    return uniqueDates.length;
  }
}

final class _ActivitySyncOutcome {
  final int activityDates;
  final String? errorCode;

  const _ActivitySyncOutcome({required this.activityDates, this.errorCode});
}

final class _ParsedPulseOutboxItem {
  final SyncOutboxRow row;
  final PulsePushEvent event;

  const _ParsedPulseOutboxItem({required this.row, required this.event});
}

final class _PushOutcome {
  final int pushed;
  final int quotaRejected;
  final int deadLettered;
  final String? errorCode;

  const _PushOutcome({
    required this.pushed,
    required this.quotaRejected,
    required this.deadLettered,
    this.errorCode,
  });
}

final class _PullOutcome {
  final int pulled;
  final String? errorCode;

  const _PullOutcome({required this.pulled, this.errorCode});
}

final class _ClassifyOutcome {
  final int classified;
  final int crisisCount;

  const _ClassifyOutcome({required this.classified, required this.crisisCount});
}
