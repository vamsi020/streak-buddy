import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/database/app_database.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../../groups/data/group_cache_repository.dart';
import '../../sync/data/outbox_store.dart';

/// Immutable reactive snapshot of local cloud-account state, outbox counters,
/// and runtime sync status exposed to UI and controllers.
///
/// Never contains email addresses, auth tokens, private seeds, raw claim
/// idempotency keys, or signed payloads.
final class CloudAccountState {
  final AccountState accountState;
  final String? userId;
  final String? primaryHandle;
  final VisibilityTier visibilityTier;
  final int pendingOutboxCount;
  final int deadOutboxCount;
  final DateTime? lastSyncedAt;
  final String? lastSyncError;
  final bool isSyncing;
  final bool? isOnline;
  final CloudMode cloudMode;
  final bool hasPendingClaimKey;

  const CloudAccountState({
    required this.accountState,
    this.userId,
    this.primaryHandle,
    required this.visibilityTier,
    required this.pendingOutboxCount,
    required this.deadOutboxCount,
    this.lastSyncedAt,
    this.lastSyncError,
    required this.isSyncing,
    this.isOnline,
    required this.cloudMode,
    required this.hasPendingClaimKey,
  });

  /// Default initial state for a fresh `local_only` device.
  factory CloudAccountState.localOnly({
    required CloudMode cloudMode,
    int pendingOutboxCount = 0,
    int deadOutboxCount = 0,
    VisibilityTier visibilityTier = VisibilityTier.anonymous,
    bool isSyncing = false,
    bool? isOnline,
  }) => CloudAccountState(
    accountState: AccountState.localOnly,
    userId: null,
    visibilityTier: visibilityTier,
    pendingOutboxCount: pendingOutboxCount,
    deadOutboxCount: deadOutboxCount,
    lastSyncedAt: null,
    lastSyncError: null,
    isSyncing: isSyncing,
    isOnline: isOnline,
    cloudMode: cloudMode,
    hasPendingClaimKey: false,
    primaryHandle: null,
  );

  /// Creates a copy with selectively updated fields.
  CloudAccountState copyWith({
    AccountState? accountState,
    Object? userId = _sentinel,
    Object? primaryHandle = _sentinel,
    VisibilityTier? visibilityTier,
    int? pendingOutboxCount,
    int? deadOutboxCount,
    Object? lastSyncedAt = _sentinel,
    Object? lastSyncError = _sentinel,
    bool? isSyncing,
    Object? isOnline = _sentinel,
    CloudMode? cloudMode,
    bool? hasPendingClaimKey,
  }) {
    return CloudAccountState(
      accountState: accountState ?? this.accountState,
      userId: identical(userId, _sentinel) ? this.userId : userId as String?,
      primaryHandle: identical(primaryHandle, _sentinel)
          ? this.primaryHandle
          : primaryHandle as String?,
      visibilityTier: visibilityTier ?? this.visibilityTier,
      pendingOutboxCount: pendingOutboxCount ?? this.pendingOutboxCount,
      deadOutboxCount: deadOutboxCount ?? this.deadOutboxCount,
      lastSyncedAt: identical(lastSyncedAt, _sentinel)
          ? this.lastSyncedAt
          : lastSyncedAt as DateTime?,
      lastSyncError: identical(lastSyncError, _sentinel)
          ? this.lastSyncError
          : lastSyncError as String?,
      isSyncing: isSyncing ?? this.isSyncing,
      isOnline: identical(isOnline, _sentinel)
          ? this.isOnline
          : isOnline as bool?,
      cloudMode: cloudMode ?? this.cloudMode,
      hasPendingClaimKey: hasPendingClaimKey ?? this.hasPendingClaimKey,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CloudAccountState &&
          other.accountState == accountState &&
          other.userId == userId &&
          other.primaryHandle == primaryHandle &&
          other.visibilityTier == visibilityTier &&
          other.pendingOutboxCount == pendingOutboxCount &&
          other.deadOutboxCount == deadOutboxCount &&
          other.lastSyncedAt == lastSyncedAt &&
          other.lastSyncError == lastSyncError &&
          other.isSyncing == isSyncing &&
          other.isOnline == isOnline &&
          other.cloudMode == cloudMode &&
          other.hasPendingClaimKey == hasPendingClaimKey);

  @override
  int get hashCode => Object.hash(
    accountState,
    userId,
    primaryHandle,
    visibilityTier,
    pendingOutboxCount,
    deadOutboxCount,
    lastSyncedAt,
    lastSyncError,
    isSyncing,
    isOnline,
    cloudMode,
    hasPendingClaimKey,
  );

  @override
  String toString() =>
      'CloudAccountState(accountState: ${accountState.wireValue}, '
      'hasUserId: ${userId != null}, '
      'visibilityTier: ${visibilityTier.wireValue}, '
      'pending: $pendingOutboxCount, '
      'dead: $deadOutboxCount, '
      'isSyncing: $isSyncing, '
      'isOnline: $isOnline, '
      'cloudMode: ${cloudMode.name}, '
      'hasPendingClaimKey: $hasPendingClaimKey)';
}

const Object _sentinel = Object();

/// Drift repository backing the singleton `cloud_account` row (`id = 'local'`)
/// and transactional `profile` outbox mutations.
///
/// Security invariant: NEVER persists email addresses, auth tokens, private
/// seeds, or signed payloads anywhere in SQLite.
class CloudAccountRepository {
  static const String localRowId = 'local';

  final AppDatabase _db;
  final OutboxStore _outboxStore;
  final CloudMode _cloudMode;
  final Uuid _uuid;

  CloudAccountRepository({
    required AppDatabase database,
    required this._outboxStore,
    required this._cloudMode,
    Uuid? uuid,
  }) : _db = database,
       _uuid = uuid ?? const Uuid();

  /// Active build-time cloud configuration mode.
  CloudMode get cloudMode => _cloudMode;

  /// Reads the singleton `cloud_account` row (`id = 'local'`), or `null` if it
  /// has not yet been created.
  Future<CloudAccountRow?> readAccount() {
    return (_db.select(
      _db.cloudAccount,
    )..where((t) => t.id.equals(localRowId))).getSingleOrNull();
  }

  /// Ensures the singleton `cloud_account` row (`id = 'local'`) exists with
  /// default `local_only` / `anonymous` values and returns it.
  Future<CloudAccountRow> ensureAccountRow(DateTime nowUtc) async {
    final existing = await readAccount();
    if (existing != null) return existing;

    final nowIso = nowUtc.toUtc().toIso8601String();
    await _db
        .into(_db.cloudAccount)
        .insert(
          CloudAccountCompanion.insert(
            id: const Value(localRowId),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    return (await readAccount())!;
  }

  /// Returns the existing persisted `claim_idempotency_key` if present, or
  /// generates and persists a new UUID v4 atomically so claim retries remain
  /// idempotent across failures and restarts.
  Future<String> getOrCreateClaimIdempotencyKey(DateTime nowUtc) {
    return _db.transaction(() async {
      final row = await ensureAccountRow(nowUtc);
      final existingKey = row.claimIdempotencyKey;
      if (existingKey != null && existingKey.isNotEmpty) {
        return existingKey;
      }

      final newKey = _uuid.v4();
      final nowIso = nowUtc.toUtc().toIso8601String();
      await (_db.update(
        _db.cloudAccount,
      )..where((t) => t.id.equals(localRowId))).write(
        CloudAccountCompanion(
          claimIdempotencyKey: Value(newKey),
          updatedAt: Value(nowIso),
        ),
      );
      return newKey;
    });
  }

  /// Clears any persisted `claim_idempotency_key` after claim success or an
  /// explicit reset/sign-out/delete transition.
  Future<void> clearClaimIdempotencyKey(DateTime nowUtc) async {
    await ensureAccountRow(nowUtc);
    final nowIso = nowUtc.toUtc().toIso8601String();
    await (_db.update(
      _db.cloudAccount,
    )..where((t) => t.id.equals(localRowId))).write(
      CloudAccountCompanion(
        claimIdempotencyKey: const Value(null),
        updatedAt: Value(nowIso),
      ),
    );
  }

  /// Atomically commits an account lifecycle state transition on the singleton
  /// `cloud_account` row.
  ///
  /// Never modifies or deletes any local habits, pause periods, check-ins,
  /// shield usages, badge unlocks, or `sync_outbox` rows.
  /// Invalidates any snapshot pull before an account transition starts doing
  /// asynchronous work. The transition commit invalidates again transactionally.
  void invalidateGroupCacheGeneration() {
    GroupCacheRepository.invalidateDatabase(_db);
  }

  Future<void> commitAccountTransition({
    required AccountState accountState,
    required String? userId,
    Object? primaryHandle = _sentinel,
    required DateTime nowUtc,
    bool clearClaimIdempotencyKey = false,
    String? lastSyncError,
    bool clearLastSyncError = false,
    int? lastPulledRev,
    int? lastPulseRev,
    bool clearPulseEnvelopeMeta = false,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    bool clearGroupCache = false,
  }) async {
    if (clearGroupCache) invalidateGroupCacheGeneration();
    await _db.transaction(() async {
      await ensureAccountRow(nowUtc);
      final nowIso = nowUtc.toUtc().toIso8601String();
      final sanitizedError = lastSyncError == null
          ? null
          : sanitizeSyncMessage(lastSyncError);

      await (_db.update(
        _db.cloudAccount,
      )..where((t) => t.id.equals(localRowId))).write(
        CloudAccountCompanion(
          accountState: Value(accountState.wireValue),
          userId: Value(userId),
          primaryHandle: identical(primaryHandle, _sentinel)
              ? const Value.absent()
              : Value(primaryHandle as String?),
          claimIdempotencyKey: clearClaimIdempotencyKey
              ? const Value(null)
              : const Value.absent(),
          lastSyncError: clearLastSyncError
              ? const Value(null)
              : (sanitizedError != null
                    ? Value(sanitizedError)
                    : const Value.absent()),
          lastPulledRev: lastPulledRev != null
              ? Value(lastPulledRev)
              : const Value.absent(),
          lastPulseRev: lastPulseRev != null
              ? Value(lastPulseRev)
              : const Value.absent(),
          lastSyncedAt: clearLastSyncedAt
              ? const Value(null)
              : (lastSyncedAt != null
                    ? Value(lastSyncedAt.toUtc().toIso8601String())
                    : const Value.absent()),
          lastGroupsPulledAt: clearGroupCache
              ? const Value(null)
              : const Value.absent(),
          updatedAt: Value(nowIso),
        ),
      );

      if (clearPulseEnvelopeMeta) {
        await (_db.delete(
          _db.pulseKeyEnvelopeMeta,
        )..where((t) => t.id.equals(localRowId))).go();
      }
      if (clearGroupCache) {
        await _db.delete(_db.habitGroupInvites).go();
        await _db.delete(_db.habitGroupCheckins).go();
        await _db.delete(_db.habitGroupLinks).go();
        await _db.delete(_db.habitGroupMembers).go();
        await _db.delete(_db.habitGroups).go();
      }
    });
  }

  /// Records a sanitized error code/message on `cloud_account.last_sync_error`
  /// without modifying account state or local data.
  Future<void> recordSyncError(String errorCode, DateTime nowUtc) async {
    await ensureAccountRow(nowUtc);
    final nowIso = nowUtc.toUtc().toIso8601String();
    final sanitizedError = sanitizeSyncMessage(errorCode);
    await (_db.update(
      _db.cloudAccount,
    )..where((t) => t.id.equals(localRowId))).write(
      CloudAccountCompanion(
        lastSyncError: Value(sanitizedError),
        updatedAt: Value(nowIso),
      ),
    );
  }

  /// Optimistically updates the local visibility tier preference.
  ///
  /// When a cloud account is active (`account_state != 'local_only'` and
  /// `user_id != null`), enqueues a `profile` outbox event inside the SAME
  /// Drift transaction so offline changes converge deterministically on sync.
  /// When `local_only`, updates the preference locally without enqueuing a
  /// `profile` event with a null `user_id`.
  Future<void> setVisibilityTier(
    VisibilityTier tier, {
    required DateTime nowUtc,
  }) async {
    final utcNow = nowUtc.toUtc();
    final nowIso = utcNow.toIso8601String();

    await _db.transaction(() async {
      final account = await ensureAccountRow(utcNow);

      await (_db.update(
        _db.cloudAccount,
      )..where((t) => t.id.equals(localRowId))).write(
        CloudAccountCompanion(
          visibilityTier: Value(tier.wireValue),
          updatedAt: Value(nowIso),
        ),
      );

      final userId = account.userId;
      final isCloudActive =
          account.accountState != AccountState.localOnly.wireValue &&
          userId != null &&
          userId.isNotEmpty;

      if (isCloudActive) {
        final payload = ProfileWirePayload(
          visibilityTier: tier,
          updatedAt: utcNow,
        );
        await _db
            .into(_db.syncOutbox)
            .insert(
              SyncOutboxCompanion.insert(
                id: _uuid.v4(),
                entityType: SyncEntityType.profile.wireValue,
                entityId: userId,
                operation: SyncOperation.upsert.wireValue,
                payloadJson: jsonEncode(encodeOutboxPayload(payload)),
                createdAt: nowIso,
              ),
            );
      }
    });
  }

  /// Watches the combined [CloudAccountState] across Drift `cloud_account`,
  /// `sync_outbox` pending/dead counts, runtime [isSyncing], optional
  /// [isOnline], and the configured [CloudMode].
  Stream<CloudAccountState> watchAccountState({
    Stream<bool>? isSyncing,
    Stream<bool?>? isOnline,
  }) {
    late final StreamController<CloudAccountState> controller;
    StreamSubscription<CloudAccountRow?>? accountSub;
    StreamSubscription<int>? pendingSub;
    StreamSubscription<int>? deadSub;
    StreamSubscription<bool>? syncingSub;
    StreamSubscription<bool?>? onlineSub;

    var hasAccount = false;
    var hasPending = false;
    var hasDead = false;

    CloudAccountRow? latestAccount;
    var latestPending = 0;
    var latestDead = 0;
    var latestSyncing = false;
    bool? latestOnline;

    void emitIfReady() {
      if (controller.isClosed || !hasAccount || !hasPending || !hasDead) {
        return;
      }
      controller.add(
        _mapState(
          row: latestAccount,
          pendingOutboxCount: latestPending,
          deadOutboxCount: latestDead,
          isSyncing: latestSyncing,
          isOnline: latestOnline,
        ),
      );
    }

    controller = StreamController<CloudAccountState>(
      onListen: () {
        accountSub =
            (_db.select(_db.cloudAccount)
                  ..where((t) => t.id.equals(localRowId)))
                .watchSingleOrNull()
                .listen((row) {
                  latestAccount = row;
                  hasAccount = true;
                  emitIfReady();
                }, onError: controller.addError);

        pendingSub = _outboxStore.watchPendingCount().listen((count) {
          latestPending = count;
          hasPending = true;
          emitIfReady();
        }, onError: controller.addError);

        deadSub = _outboxStore.watchDeadLetterCount().listen((count) {
          latestDead = count;
          hasDead = true;
          emitIfReady();
        }, onError: controller.addError);

        if (isSyncing != null) {
          syncingSub = isSyncing.listen((syncing) {
            latestSyncing = syncing;
            emitIfReady();
          }, onError: controller.addError);
        }

        if (isOnline != null) {
          onlineSub = isOnline.listen((online) {
            latestOnline = online;
            emitIfReady();
          }, onError: controller.addError);
        }
      },
      onCancel: () async {
        await accountSub?.cancel();
        await pendingSub?.cancel();
        await deadSub?.cancel();
        await syncingSub?.cancel();
        await onlineSub?.cancel();
      },
    );

    return controller.stream;
  }

  CloudAccountState _mapState({
    required CloudAccountRow? row,
    required int pendingOutboxCount,
    required int deadOutboxCount,
    required bool isSyncing,
    required bool? isOnline,
  }) {
    if (row == null) {
      return CloudAccountState.localOnly(
        cloudMode: _cloudMode,
        pendingOutboxCount: pendingOutboxCount,
        deadOutboxCount: deadOutboxCount,
        isSyncing: isSyncing,
        isOnline: isOnline,
      );
    }

    AccountState accountState;
    try {
      accountState = AccountState.parse(row.accountState);
    } on SyncException {
      accountState = AccountState.localOnly;
    }

    VisibilityTier visibilityTier;
    try {
      visibilityTier = VisibilityTier.parse(row.visibilityTier);
    } on SyncException {
      visibilityTier = VisibilityTier.anonymous;
    }

    final lastSyncedAt = row.lastSyncedAt == null
        ? null
        : DateTime.tryParse(row.lastSyncedAt!)?.toUtc();

    final hasPendingClaimKey =
        row.claimIdempotencyKey != null && row.claimIdempotencyKey!.isNotEmpty;

    return CloudAccountState(
      accountState: accountState,
      userId: row.userId,
      primaryHandle: row.primaryHandle,
      visibilityTier: visibilityTier,
      pendingOutboxCount: pendingOutboxCount,
      deadOutboxCount: deadOutboxCount,
      lastSyncedAt: lastSyncedAt,
      lastSyncError: row.lastSyncError,
      isSyncing: isSyncing,
      isOnline: isOnline,
      cloudMode: _cloudMode,
      hasPendingClaimKey: hasPendingClaimKey,
    );
  }
}
