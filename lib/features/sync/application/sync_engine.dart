import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../../../core/clock/local_date_clock.dart';
import '../../../core/config/supabase_config.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../data/outbox_store.dart';
import '../data/pull_store.dart';
import '../data/sync_transport.dart';

/// Summary of a single (or coalesced follow-up) [SyncEngine.syncNow] run.
final class SyncRunResult {
  final int pushed;
  final int duplicates;
  final int deadLettered;
  final int pulled;
  final int reconciled;
  final bool accountMerged;
  final DateTime startedAt;
  final DateTime finishedAt;
  final String? errorCode;

  const SyncRunResult({
    required this.pushed,
    required this.duplicates,
    required this.deadLettered,
    required this.pulled,
    required this.reconciled,
    this.accountMerged = false,
    required this.startedAt,
    required this.finishedAt,
    this.errorCode,
  });

  factory SyncRunResult.noOp(DateTime nowUtc) => SyncRunResult(
    pushed: 0,
    duplicates: 0,
    deadLettered: 0,
    pulled: 0,
    reconciled: 0,
    startedAt: nowUtc.toUtc(),
    finishedAt: nowUtc.toUtc(),
  );

  bool get succeeded => errorCode == null && !accountMerged;
}

/// Single-flight, offline-first sync worker implementing Slice 2's push-then-
/// pull protocol over `sync_outbox` and `SyncTransport`.
///
/// Invariants:
/// - Never executes inside a caller's Drift write transaction.
/// - Concurrent [syncNow] calls coalesce onto the in-flight future.
/// - `CloudMode.unavailable` and `account_state == 'local_only'` are zero-
///   network no-ops.
/// - Transient push errors halt the cycle without pulling and never
///   auto-dead-letter events.
/// - Permanent per-event rejections dead-letter only the failing event.
/// - Pull pages are staged in memory (20 MB guard → `sync_paused`), applied
///   atomically in dependency order, and reconciled via
///   [CheckInController.reconcileAllHabits].
class SyncEngine {
  /// Default page size for `sync_pull`.
  static const int pullPageLimit = 500;

  /// In-memory staging ceiling across all `sync_pull` pages in one cycle
  /// (20 MiB). Exceeding this aborts with [SyncErrorCode.syncPaused].
  static const int maxStagingBytes = 20 * 1024 * 1024;

  /// Initial exponential backoff delay after the first transient failure.
  static const Duration baseBackoff = Duration(minutes: 5);

  /// Maximum exponential backoff delay before jitter.
  static const Duration maxBackoff = Duration(minutes: 60);

  /// Inclusive upper bound on random jitter added to backoff delays.
  static const int maxJitterSeconds = 30;

  /// Default debounce window for [scheduleMutationSync].
  static const Duration defaultMutationDebounce = Duration(milliseconds: 500);

  /// Permanent per-event rejection codes from `sync_push` that move an event
  /// to dead-letter without aborting the rest of the batch.
  static const Set<String> permanentRejectionCodes = <String>{
    SyncErrorCode.invalidPayload,
    SyncErrorCode.unsupportedEntity,
    SyncErrorCode.invalidOperation,
    SyncErrorCode.ownershipViolation,
  };

  final CloudMode _cloudMode;
  final SyncTransport _transport;
  final OutboxStore _outboxStore;
  final PullStore _pullStore;
  final CheckInController _checkInController;
  final LocalDateClock _clock;
  final Future<String> Function() _getDevicePublicKey;
  final Random _random;
  final Duration _mutationDebounce;

  Future<SyncRunResult>? _inFlight;
  Timer? _debounceTimer;
  bool _disposed = false;
  final StreamController<bool> _syncingController =
      StreamController<bool>.broadcast();

  SyncEngine({
    required this._cloudMode,
    required this._transport,
    required this._outboxStore,
    required this._pullStore,
    required this._checkInController,
    required this._clock,
    required this._getDevicePublicKey,
    Random? random,
    this._mutationDebounce = defaultMutationDebounce,
  }) : _random = random ?? Random();

  /// Whether a sync cycle is currently executing.
  bool get isSyncing => _inFlight != null;

  /// Broadcasts `true` when a sync cycle starts and `false` when it settles,
  /// including background/opportunistic triggers, so UI can show `Syncing…`.
  Stream<bool> get syncingChanges => _syncingController.stream;

  /// Computes bounded exponential backoff with jitter:
  /// `min(5 min * 2^(attempts - 1), 60 min) + random(0..30s)`.
  Duration computeBackoff(int attempts) {
    final clamped = attempts < 1 ? 1 : attempts;
    final exponent = clamped - 1;
    // 5 * 2^4 = 80 > 60, so cap at multiplier 12 (60 minutes) without shift
    // overflow for large attempt counts.
    final multiplier = exponent >= 4 ? 12 : (1 << exponent);
    final rawMinutes = baseBackoff.inMinutes * multiplier;
    final cappedMinutes = rawMinutes > maxBackoff.inMinutes
        ? maxBackoff.inMinutes
        : rawMinutes;
    final jitterSeconds = _random.nextInt(maxJitterSeconds + 1);
    return Duration(minutes: cappedMinutes, seconds: jitterSeconds);
  }

  /// Runs a single push-before-pull sync cycle.
  ///
  /// Concurrent calls coalesce onto the currently running future. Manual
  /// triggers pass [ignoreBackoff] so events in transient backoff are retried
  /// immediately after connectivity returns; background triggers respect it.
  Future<SyncRunResult> syncNow({bool ignoreBackoff = false}) {
    final existing = _inFlight;
    if (existing != null) {
      return existing;
    }
    final future = _runSyncCycle(
      isFollowUp: false,
      ignoreBackoff: ignoreBackoff,
    );
    _inFlight = future;
    if (!_syncingController.isClosed) {
      _syncingController.add(true);
    }
    future.whenComplete(() {
      if (identical(_inFlight, future)) {
        _inFlight = null;
      }
      if (!_syncingController.isClosed) {
        _syncingController.add(false);
      }
    });
    return future;
  }

  /// Resets all dead-lettered outbox events so they are eligible to drain on
  /// the next sync cycle. Returns the number of events reset.
  Future<int> retryDeadLetters() {
    return _outboxStore.retryDeadLetters();
  }

  /// Schedules a debounced, non-blocking, fire-and-forget sync after a local
  /// mutation commits. Never throws or blocks callers.
  void scheduleMutationSync() {
    if (_disposed || _cloudMode != CloudMode.available) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_mutationDebounce, () {
      _debounceTimer = null;
      if (_disposed) return;
      unawaited(_safeFireAndForgetSync());
    });
  }

  /// Opportunistic non-blocking sync trigger for app startup (after the
  /// disclosure gate).
  void onAppStarted() => _triggerNonBlocking();

  /// Opportunistic non-blocking sync trigger for app resume.
  void onAppResumed() => _triggerNonBlocking();

  /// Opportunistic non-blocking sync trigger when connectivity is restored.
  void onConnectivityRestored() => _triggerNonBlocking();

  /// Cancels any pending debounced mutation timer.
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    if (!_syncingController.isClosed) {
      unawaited(_syncingController.close());
    }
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

  Future<SyncRunResult> _runSyncCycle({
    required bool isFollowUp,
    bool ignoreBackoff = false,
  }) async {
    final startedAt = _clock.nowUtc().toUtc();

    if (_cloudMode != CloudMode.available) {
      return SyncRunResult.noOp(startedAt);
    }

    final account = await _pullStore.readCloudAccount();
    if (account == null ||
        account.accountState == AccountState.localOnly.wireValue) {
      return SyncRunResult.noOp(startedAt);
    }

    final String devicePublicKey;
    try {
      devicePublicKey = await _getDevicePublicKey();
    } catch (error) {
      final mapped = mapSupabaseSyncError(error);
      final finishedAt = _clock.nowUtc().toUtc();
      await _pullStore.updateSyncMetadata(
        nowUtc: finishedAt,
        lastSyncError: mapped.code,
      );
      return SyncRunResult(
        pushed: 0,
        duplicates: 0,
        deadLettered: 0,
        pulled: 0,
        reconciled: 0,
        startedAt: startedAt,
        finishedAt: finishedAt,
        errorCode: mapped.code,
      );
    }

    var pushed = 0;
    var duplicates = 0;
    var deadLettered = 0;

    // 1. Push eligible batches FIFO until empty or transient error stops push.
    while (true) {
      final batchNow = _clock.nowUtc().toUtc();
      final items = await _outboxStore.selectEligibleBatch(
        batchNow,
        ignoreBackoff: ignoreBackoff,
      );
      if (items.isEmpty) break;

      final validItems = <OutboxDrainItem>[];
      for (final item in items) {
        if (!item.isValid) {
          await _outboxStore.markDeadLetter(
            item.row.id,
            item.parseErrorCode ?? SyncErrorCode.invalidPayload,
            batchNow,
          );
          deadLettered++;
        } else {
          validItems.add(item);
        }
      }

      if (validItems.isEmpty) {
        // Every item in this batch was corrupt/unsupported; continue draining
        // subsequent batches.
        continue;
      }

      final events = <OutboxWireEvent>[
        for (final item in validItems) item.wireEvent!,
      ];
      final itemById = <String, OutboxDrainItem>{
        for (final item in validItems) item.row.id: item,
      };

      SyncPushResponse pushResponse;
      try {
        pushResponse = await _transport.pushBatch(devicePublicKey, events);
      } catch (error) {
        final mapped = mapSupabaseSyncError(error);
        final failNow = _clock.nowUtc().toUtc();

        if (mapped.code == SyncErrorCode.accountMerged) {
          await _pullStore.updateSyncMetadata(
            nowUtc: failNow,
            lastSyncError: SyncErrorCode.accountMerged,
          );
          return SyncRunResult(
            pushed: pushed,
            duplicates: duplicates,
            deadLettered: deadLettered,
            pulled: 0,
            reconciled: 0,
            accountMerged: true,
            startedAt: startedAt,
            finishedAt: failNow,
            errorCode: SyncErrorCode.accountMerged,
          );
        }

        if (mapped.code == SyncErrorCode.deviceKeyNotBound) {
          await _pullStore.updateSyncMetadata(
            nowUtc: failNow,
            lastSyncError: SyncErrorCode.deviceKeyNotBound,
          );
          return SyncRunResult(
            pushed: pushed,
            duplicates: duplicates,
            deadLettered: deadLettered,
            pulled: 0,
            reconciled: 0,
            startedAt: startedAt,
            finishedAt: failNow,
            errorCode: SyncErrorCode.deviceKeyNotBound,
          );
        }

        await _outboxStore.markTransientFailure(
          validItems.map((i) => i.row.id),
          mapped.code,
          failNow,
          backoff: computeBackoff,
        );
        await _pullStore.updateSyncMetadata(
          nowUtc: failNow,
          lastSyncError: mapped.code,
        );

        // Preserve push-before-pull ordering: skip pull on transient push error.
        return SyncRunResult(
          pushed: pushed,
          duplicates: duplicates,
          deadLettered: deadLettered,
          pulled: 0,
          reconciled: 0,
          startedAt: startedAt,
          finishedAt: failNow,
          errorCode: mapped.code,
        );
      }

      final resultNow = _clock.nowUtc().toUtc();
      final deleteIds = <String>[];
      final transientIds = <String>[];
      final handledIds = <String>{};
      String? lastTransientCode;
      final canonicalSnapshots = <CanonicalPushSnapshot>[];

      for (final result in pushResponse.results) {
        final item = itemById[result.eventId];
        if (item == null) continue;
        handledIds.add(result.eventId);
        final wireEvent = item.wireEvent!;

        switch (result.status) {
          case 'applied':
            deleteIds.add(result.eventId);
            pushed++;
            if (result.canonical != null) {
              canonicalSnapshots.add(
                CanonicalPushSnapshot(
                  entityType: wireEvent.entityType,
                  entityId: wireEvent.entityId,
                  operation: wireEvent.operation,
                  eventCreatedAt: wireEvent.createdAt,
                  payload: result.canonical!,
                ),
              );
            }
          case 'duplicate':
            deleteIds.add(result.eventId);
            duplicates++;
            if (result.canonical != null) {
              canonicalSnapshots.add(
                CanonicalPushSnapshot(
                  entityType: wireEvent.entityType,
                  entityId: wireEvent.entityId,
                  operation: wireEvent.operation,
                  eventCreatedAt: wireEvent.createdAt,
                  payload: result.canonical!,
                ),
              );
            }
          case 'rejected':
            final code = result.errorCode ?? SyncErrorCode.invalidPayload;
            if (permanentRejectionCodes.contains(code)) {
              await _outboxStore.markDeadLetter(result.eventId, code, resultNow);
              deadLettered++;
            } else {
              transientIds.add(result.eventId);
              lastTransientCode = code;
            }
          default:
            transientIds.add(result.eventId);
            lastTransientCode = SyncErrorCode.internalError;
        }
      }

      // Any submitted event omitted from the server's response must enter
      // bounded transient backoff instead of spinning in a tight push loop.
      for (final id in itemById.keys) {
        if (!handledIds.contains(id)) {
          transientIds.add(id);
          lastTransientCode ??= SyncErrorCode.internalError;
        }
      }

      // Delete acked rows BEFORE applying canonical snapshots so a just-pushed
      // entity is no longer treated as pending (while newer queued events for
      // the same entity continue to protect local state).
      if (deleteIds.isNotEmpty) {
        await _outboxStore.deleteByIds(deleteIds);
      }

      if (canonicalSnapshots.isNotEmpty) {
        await _pullStore.applyCanonicalSnapshots(
          canonicalSnapshots,
          nowUtc: resultNow,
        );
      }

      if (transientIds.isNotEmpty) {
        final code = lastTransientCode ?? SyncErrorCode.internalError;
        await _outboxStore.markTransientFailure(
          transientIds,
          code,
          resultNow,
          backoff: computeBackoff,
        );
        await _pullStore.updateSyncMetadata(
          nowUtc: resultNow,
          lastSyncError: code,
        );
        return SyncRunResult(
          pushed: pushed,
          duplicates: duplicates,
          deadLettered: deadLettered,
          pulled: 0,
          reconciled: 0,
          startedAt: startedAt,
          finishedAt: resultNow,
          errorCode: code,
        );
      }
    }

    // 2. Pull all pages starting from current `last_pulled_rev`.
    final freshAccount = await _pullStore.readCloudAccount();
    var sinceRev = freshAccount?.lastPulledRev ?? 0;
    final stagedRows = <SyncPullRow>[];
    Map<String, Object?>? stagedProfile;
    var stagedBytes = 0;

    while (true) {
      SyncPullResponse pullResponse;
      try {
        pullResponse = await _transport.pullChanges(
          devicePublicKey,
          sinceRev: sinceRev,
          limit: pullPageLimit,
        );
      } catch (error) {
        final mapped = mapSupabaseSyncError(error);
        final failNow = _clock.nowUtc().toUtc();
        await _pullStore.updateSyncMetadata(
          nowUtc: failNow,
          lastSyncError: mapped.code,
        );
        return SyncRunResult(
          pushed: pushed,
          duplicates: duplicates,
          deadLettered: deadLettered,
          pulled: 0,
          reconciled: 0,
          accountMerged: mapped.code == SyncErrorCode.accountMerged,
          startedAt: startedAt,
          finishedAt: failNow,
          errorCode: mapped.code,
        );
      }

      final pageBytes = _estimatePageBytes(pullResponse);
      stagedBytes += pageBytes;
      if (stagedBytes > maxStagingBytes) {
        final failNow = _clock.nowUtc().toUtc();
        await _pullStore.updateSyncMetadata(
          nowUtc: failNow,
          lastSyncError: SyncErrorCode.syncPaused,
        );
        return SyncRunResult(
          pushed: pushed,
          duplicates: duplicates,
          deadLettered: deadLettered,
          pulled: 0,
          reconciled: 0,
          startedAt: startedAt,
          finishedAt: failNow,
          errorCode: SyncErrorCode.syncPaused,
        );
      }

      stagedRows.addAll(pullResponse.rows);
      if (pullResponse.profile != null) {
        stagedProfile = pullResponse.profile;
      }

      final previousSinceRev = sinceRev;
      if (pullResponse.nextSinceRev > sinceRev) {
        sinceRev = pullResponse.nextSinceRev;
      }

      if (!pullResponse.hasMore) {
        break;
      }
      if (sinceRev <= previousSinceRev) {
        // Guard against a non-advancing cursor from the server (even when rows
        // are non-empty) so pull cannot loop indefinitely.
        final failNow = _clock.nowUtc().toUtc();
        await _pullStore.updateSyncMetadata(
          nowUtc: failNow,
          lastSyncError: SyncErrorCode.internalError,
        );
        return SyncRunResult(
          pushed: pushed,
          duplicates: duplicates,
          deadLettered: deadLettered,
          pulled: 0,
          reconciled: 0,
          startedAt: startedAt,
          finishedAt: failNow,
          errorCode: SyncErrorCode.internalError,
        );
      }
    }

    // 3. Apply staged pull rows + reconcile inside one Drift transaction.
    final applyNow = _clock.nowUtc().toUtc();
    var reconciledCount = 0;
    var reconcileEmittedOutbox = false;

    final applyResult = await _pullStore.applyStagedPull(
      rows: stagedRows,
      profile: stagedProfile,
      nextSinceRev: sinceRev,
      nowUtc: applyNow,
      lastSyncedAt: applyNow,
      clearLastSyncError: true,
      onBeforeCommit: () async {
        final pendingBefore = await _outboxStore.countPending();
        final reconcile = await _checkInController.reconcileAllHabits();
        final pendingAfter = await _outboxStore.countPending();
        final delta = pendingAfter - pendingBefore;
        if (delta > 0) {
          reconcileEmittedOutbox = true;
        }
        reconciledCount = reconcile.newlyUnlockedBadges.length +
            reconcile.newlyPersistedShieldsByHabitId.values.fold<int>(
              0,
              (sum, list) => sum + list.length,
            );
      },
    );

    final pulledCount = stagedRows.length;
    final needsFollowUp =
        !isFollowUp &&
        (reconcileEmittedOutbox || applyResult.compensatingIntentCount > 0);

    // 4. Schedule at most one follow-up cycle when reconcile or pause
    // normalization emitted new outbox events.
    if (needsFollowUp) {
      final followUp = await _runSyncCycle(isFollowUp: true);
      return SyncRunResult(
        pushed: pushed + followUp.pushed,
        duplicates: duplicates + followUp.duplicates,
        deadLettered: deadLettered + followUp.deadLettered,
        pulled: pulledCount + followUp.pulled,
        reconciled: reconciledCount + followUp.reconciled,
        accountMerged: followUp.accountMerged,
        startedAt: startedAt,
        finishedAt: followUp.finishedAt,
        errorCode: followUp.errorCode,
      );
    }

    final finishedAt = _clock.nowUtc().toUtc();
    return SyncRunResult(
      pushed: pushed,
      duplicates: duplicates,
      deadLettered: deadLettered,
      pulled: pulledCount,
      reconciled: reconciledCount,
      startedAt: startedAt,
      finishedAt: finishedAt,
    );
  }

  int _estimatePageBytes(SyncPullResponse response) {
    var bytes = 0;
    for (final row in response.rows) {
      bytes += utf8.encode(
        jsonEncode(<String, Object?>{
          'entity_type': row.entityType,
          'server_rev': row.serverRev,
          'payload': row.payload,
        }),
      ).length;
    }
    if (response.profile != null) {
      bytes += utf8.encode(jsonEncode(response.profile)).length;
    }
    return bytes;
  }
}
