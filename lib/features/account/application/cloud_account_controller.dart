import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/clock/local_date_clock.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/crypto/identity_service.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../../onboarding/application/identity_providers.dart';
import '../../pulse/application/pulse_providers.dart';
import '../../sync/application/sync_engine.dart';
import '../../sync/application/sync_providers.dart';
import '../../sync/data/sync_data_providers.dart';
import '../../sync/data/sync_transport.dart';
import '../data/account_data_providers.dart';
import '../data/auth_gateway.dart';
import '../data/claim_payload.dart';
import '../data/cloud_account_repository.dart';
import 'account_providers.dart';

/// Immutable runtime state maintained by [CloudAccountController].
///
/// Persistent account fields live in Drift (`cloud_account`) and are observed
/// via [CloudAccountRepository.watchAccountState]. This state tracks transient
/// operation flags and the last returned primary handle (never emails, tokens,
/// seeds, or signed payloads).
final class CloudAccountControllerState {
  final bool isSyncing;
  final bool? isOnline;
  final String? primaryHandle;
  final String? lastErrorCode;

  const CloudAccountControllerState({
    this.isSyncing = false,
    this.isOnline,
    this.primaryHandle,
    this.lastErrorCode,
  });

  CloudAccountControllerState copyWith({
    bool? isSyncing,
    Object? isOnline = _sentinel,
    Object? primaryHandle = _sentinel,
    Object? lastErrorCode = _sentinel,
  }) {
    return CloudAccountControllerState(
      isSyncing: isSyncing ?? this.isSyncing,
      isOnline: identical(isOnline, _sentinel)
          ? this.isOnline
          : isOnline as bool?,
      primaryHandle: identical(primaryHandle, _sentinel)
          ? this.primaryHandle
          : primaryHandle as String?,
      lastErrorCode: identical(lastErrorCode, _sentinel)
          ? this.lastErrorCode
          : lastErrorCode as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CloudAccountControllerState &&
          other.isSyncing == isSyncing &&
          other.isOnline == isOnline &&
          other.primaryHandle == primaryHandle &&
          other.lastErrorCode == lastErrorCode);

  @override
  int get hashCode =>
      Object.hash(isSyncing, isOnline, primaryHandle, lastErrorCode);

  @override
  String toString() =>
      'CloudAccountControllerState(isSyncing: $isSyncing, '
      'isOnline: $isOnline, '
      'hasPrimaryHandle: ${primaryHandle != null}, '
      'lastErrorCode: $lastErrorCode)';
}

const Object _sentinel = Object();

/// Optional non-fatal hook invoked after Claim Account or existing-account
/// sign-in to check Social Pulse recovery key envelopes (ADR 012).
///
/// Defaults to `null` so Slice 2 tests that do not mock Pulse remain isolated.
final pulseAccountKeyCheckHookProvider = Provider<Future<void> Function()?>((
  ref,
) {
  return null;
});

/// Riverpod controller orchestrating Slice 2's account lifecycle, device
/// binding, Claim Account merge, new-device recovery, visibility tier updates,
/// and confirmation-gated cloud deletions.
///
/// Invariants:
/// - No transition ever deletes local SQLite data or `sync_outbox` rows.
/// - Email addresses, auth tokens, private seeds, and signed payloads are never
///   persisted in SQLite, stored in controller state, or included in exceptions.
/// - Every `state = ...` write after an `await` is guarded by `ref.mounted`.
class CloudAccountController extends Notifier<CloudAccountControllerState> {
  static const Uuid _defaultUuid = Uuid();

  late CloudMode _cloudMode;
  late CloudAccountRepository _repository;
  late AuthGateway _authGateway;
  late SyncTransport _syncTransport;
  late SyncEngine _syncEngine;
  late IdentityService _identityService;
  late LocalDateClock _clock;
  Uuid _uuid = _defaultUuid;

  @override
  CloudAccountControllerState build() {
    _cloudMode = ref.watch(supabaseConfigProvider).cloudMode;
    _repository = ref.watch(cloudAccountRepositoryProvider);
    _authGateway = ref.watch(authGatewayProvider);
    _syncTransport = ref.watch(syncTransportProvider);
    _syncEngine = ref.watch(syncEngineProvider);
    _identityService = ref.watch(identityServiceProvider);
    _clock = ref.watch(localDateClockProvider);
    _uuid = _defaultUuid;
    final syncingSub = _syncEngine.syncingChanges.listen((syncing) {
      if (!ref.mounted || state.isSyncing == syncing) return;
      state = state.copyWith(isSyncing: syncing);
    });
    ref.onDispose(syncingSub.cancel);
    return const CloudAccountControllerState();
  }

  /// Optional test hook allowing deterministic UUID v4 nonces/keys.
  void setUuidGeneratorForTest(Uuid uuid) {
    _uuid = uuid;
  }

  void _requireCloudAvailable() {
    if (_cloudMode != CloudMode.available) {
      throw const CloudUnavailableException();
    }
  }

  Future<void> _signOutBestEffort() async {
    if (_cloudMode != CloudMode.available) return;
    try {
      await _authGateway.signOut();
    } catch (_) {
      // Best-effort cleanup must never mask the primary error or block local
      // state transitions.
    }
  }

  Future<void> _restoreSessionBestEffort(String? snapshot) async {
    if (_cloudMode != CloudMode.available) return;
    try {
      await _authGateway.restoreSessionSnapshot(snapshot);
    } catch (_) {
      // Best-effort rollback must never mask the primary error or leave the
      // caller stuck.
    }
  }

  Future<void> _checkPulseAccountKeyBestEffort() async {
    if (!ref.mounted) return;
    try {
      final hook = ref.read(pulseAccountKeyCheckHookProvider);
      if (hook == null) return;
      await hook();
    } catch (_) {
      // Non-fatal: Pulse recovery check must never break account claim/sign-in.
    }
  }

  /// Requests a best-effort Social Pulse sync after account activation
  /// (anonymous cloud enable, claim, sign-in) once the session and device
  /// binding have committed. `pulseActivitySync` / new-device activity-date
  /// restore run even when pulse pushes are held; failures are non-fatal.
  ///
  /// Callers must not await this inline: account transitions fire it
  /// fire-and-forget so they never block on Pulse network work. All failures
  /// (including synchronous hook throws) are swallowed so no unhandled async
  /// error escapes.
  Future<void> _requestPulseSyncBestEffort() async {
    if (!ref.mounted) return;
    try {
      final hook = ref.read(pulseSyncRequestHookProvider);
      if (hook == null) return;
      await hook();
    } catch (_) {
      // Non-fatal: Pulse sync must never break account enable/claim/sign-in.
    }
  }

  /// Enables device-bound anonymous cloud backup (`local_only` →
  /// `anonymous_cloud`).
  ///
  /// All-or-nothing: `cloud_account` transitions ONLY after anonymous sign-in
  /// AND signed `bind-device-identity` succeed. On any failure before the
  /// final commit, the orphaned anonymous session is best-effort signed out,
  /// state stays `local_only`, and local data remains untouched.
  Future<void> enableAnonymousCloudSync() async {
    _requireCloudAvailable();
    _repository.invalidateGroupCacheGeneration();

    final identity = await _identityService.ensureIdentity();
    final previousAccount = await _repository.readAccount();
    final CloudAuthSession session;
    try {
      session = await _authGateway.signInAnonymously();
    } catch (error) {
      final mapped = mapSupabaseAuthError(error);
      if (ref.mounted) {
        state = state.copyWith(lastErrorCode: mapped.code);
      }
      throw mapped;
    }

    try {
      final signed = await signBindDevicePayload(
        identityService: _identityService,
        userId: session.userId,
        identity: identity,
        nonce: _uuid.v4(),
        issuedAt: _clock.nowUtc(),
      );

      final bindResponse = await _syncTransport.bindDevice(signed);
      final now = _clock.nowUtc();
      final switchingUser =
          previousAccount == null ||
          previousAccount.accountState == AccountState.localOnly.wireValue ||
          previousAccount.userId != session.userId;

      final adoptedHandle =
          _extractDisplayHandle(bindResponse.profile) ?? identity.displayHandle;
      await _repository.commitAccountTransition(
        accountState: AccountState.anonymousCloud,
        userId: session.userId,
        primaryHandle: adoptedHandle,
        nowUtc: now,
        clearLastSyncError: true,
        lastPulledRev: switchingUser ? 0 : null,
        lastPulseRev: switchingUser ? 0 : null,
        clearPulseEnvelopeMeta: switchingUser,
        clearLastSyncedAt: switchingUser,
        clearGroupCache: switchingUser,
      );

      if (ref.mounted) {
        state = state.copyWith(
          primaryHandle: adoptedHandle,
          lastErrorCode: null,
        );
      }
    } catch (error) {
      await _signOutBestEffort();
      final mapped = mapSupabaseSyncError(error);
      if (ref.mounted) {
        state = state.copyWith(lastErrorCode: mapped.code);
      }
      throw mapped;
    }

    _syncEngine.scheduleMutationSync();
    unawaited(_requestPulseSyncBestEffort());
  }

  /// Requests a Supabase email one-time code.
  ///
  /// Never persists or logs [email].
  Future<void> requestEmailOtp(String email) async {
    _requireCloudAvailable();
    try {
      await _authGateway.requestEmailOtp(email);
    } catch (error) {
      final mapped = mapSupabaseAuthError(error);
      if (ref.mounted) {
        state = state.copyWith(lastErrorCode: mapped.code);
      }
      throw mapped;
    }
  }

  /// Verifies a Supabase email one-time [code].
  ///
  /// Never persists or logs [email].
  Future<CloudAuthSession> verifyEmailOtp({
    required String email,
    required String code,
  }) async {
    _requireCloudAvailable();
    try {
      return await _authGateway.verifyEmailOtp(email: email, code: code);
    } catch (error) {
      final mapped = mapSupabaseAuthError(error);
      if (ref.mounted) {
        state = state.copyWith(lastErrorCode: mapped.code);
      }
      throw mapped;
    }
  }

  /// Upgrades an `anonymous_cloud` or `local_only` device into a recoverable
  /// `claimed` account using email OTP verification and an atomic server merge.
  ///
  /// - Persists and reuses `claim_idempotency_key` across retries until claim
  ///   succeeds.
  /// - Commits `account_state = 'claimed'` and clears the idempotency key ONLY
  ///   after `claim-account` succeeds.
  /// - On ANY failure, retains `claim_idempotency_key`, preserves local rows
  ///   and outbox, and records `account_merged` when recoverable recovery is
  ///   needed.
  Future<ClaimAccountResponse> claimAccount({
    required String email,
    required String otpCode,
  }) async {
    _requireCloudAvailable();
    _repository.invalidateGroupCacheGeneration();

    final identity = await _identityService.ensureIdentity();
    final currentAccount = await _repository.readAccount();
    var previousSession = _authGateway.currentSession();
    var previousSessionSnapshot = await _authGateway.captureSessionSnapshot();

    final isAnonymousCloudAccount =
        currentAccount != null &&
        currentAccount.accountState == AccountState.anonymousCloud.wireValue;
    // Close startup race: after a reload, session restoration may still be in
    // flight. Never claim an anonymous cloud account without its source session
    // (which would leave the remote anonymous partition unmerged).
    if (isAnonymousCloudAccount &&
        previousSession == null &&
        _cloudMode == CloudMode.available) {
      try {
        previousSession = await _authGateway.restoreSession();
        previousSessionSnapshot = await _authGateway.captureSessionSnapshot();
      } catch (_) {
        previousSession = null;
      }
    }

    final isFromAnonymousCloud =
        isAnonymousCloudAccount &&
        previousSession != null &&
        previousSession.isAnonymous;

    final String? sourceUserId = isFromAnonymousCloud
        ? (currentAccount.userId ?? previousSession.userId)
        : null;
    final String? sourceToken = isFromAnonymousCloud
        ? previousSession.accessToken
        : null;

    final idempotencyKey = await _repository.getOrCreateClaimIdempotencyKey(
      _clock.nowUtc(),
    );

    final CloudAuthSession targetSession;
    try {
      targetSession = await _authGateway.verifyEmailOtp(
        email: email,
        code: otpCode,
      );
    } catch (error) {
      final mapped = mapSupabaseAuthError(error);
      if (ref.mounted) {
        state = state.copyWith(lastErrorCode: mapped.code);
      }
      throw mapped;
    }

    final ClaimAccountResponse claimResponse;
    try {
      final signed = await signClaimAccountPayload(
        identityService: _identityService,
        idempotencyKey: idempotencyKey,
        sourceUserId: sourceUserId,
        targetUserId: targetSession.userId,
        publicKeyB64: identity.publicKeyB64,
        nonce: _uuid.v4(),
        issuedAt: _clock.nowUtc(),
      );

      claimResponse = await _syncTransport.claimAccount(
        ClaimAccountRequest(
          idempotencyKey: idempotencyKey,
          sourceUserId: sourceUserId,
          sourceToken: sourceToken,
          signed: signed,
        ),
      );

      final switchingUser =
          currentAccount == null ||
          currentAccount.accountState == AccountState.localOnly.wireValue ||
          currentAccount.userId != targetSession.userId;

      await _repository.commitAccountTransition(
        accountState: AccountState.claimed,
        userId: targetSession.userId,
        primaryHandle: claimResponse.primaryHandle,
        nowUtc: _clock.nowUtc(),
        clearClaimIdempotencyKey: true,
        clearLastSyncError: true,
        lastPulledRev: switchingUser ? 0 : null,
        lastPulseRev: switchingUser ? 0 : null,
        clearPulseEnvelopeMeta: switchingUser,
        clearLastSyncedAt: switchingUser,
        clearGroupCache: switchingUser,
      );
    } catch (error) {
      await _restoreSessionBestEffort(previousSessionSnapshot);
      final mapped = mapSupabaseSyncError(error);
      if (mapped.code == SyncErrorCode.accountMerged) {
        await _repository.recordSyncError(
          SyncErrorCode.accountMerged,
          _clock.nowUtc(),
        );
      }
      if (ref.mounted) {
        state = state.copyWith(lastErrorCode: mapped.code);
      }
      throw mapped;
    }

    if (ref.mounted) {
      state = state.copyWith(
        primaryHandle: claimResponse.primaryHandle,
        lastErrorCode: null,
      );
    }

    await _checkPulseAccountKeyBestEffort();
    unawaited(_requestPulseSyncBestEffort());
    await syncNow();
    return claimResponse;
  }

  /// Signs into an existing claimed account on a new/reinstalled device, binds
  /// this device's Ed25519 key (preserving the account's primary handle), and
  /// runs push-then-pull sync to merge local history and restore cloud data.
  Future<BindDeviceResponse> signInToExistingAccount({
    required String email,
    required String otpCode,
  }) async {
    _requireCloudAvailable();
    _repository.invalidateGroupCacheGeneration();

    final identity = await _identityService.ensureIdentity();
    final previousAccount = await _repository.readAccount();
    final previousSessionSnapshot = await _authGateway.captureSessionSnapshot();

    final CloudAuthSession targetSession;
    try {
      targetSession = await _authGateway.verifyEmailOtp(
        email: email,
        code: otpCode,
      );
    } catch (error) {
      final mapped = mapSupabaseAuthError(error);
      if (ref.mounted) {
        state = state.copyWith(lastErrorCode: mapped.code);
      }
      throw mapped;
    }

    final BindDeviceResponse bindResponse;
    try {
      final signed = await signBindDevicePayload(
        identityService: _identityService,
        userId: targetSession.userId,
        identity: identity,
        nonce: _uuid.v4(),
        issuedAt: _clock.nowUtc(),
      );
      bindResponse = await _syncTransport.bindDevice(signed);

      final switchingUser =
          previousAccount == null ||
          previousAccount.accountState == AccountState.localOnly.wireValue ||
          previousAccount.userId != targetSession.userId;

      await _repository.commitAccountTransition(
        accountState: AccountState.claimed,
        userId: targetSession.userId,
        primaryHandle: _extractDisplayHandle(bindResponse.profile),
        nowUtc: _clock.nowUtc(),
        clearClaimIdempotencyKey: true,
        clearLastSyncError: true,
        lastPulledRev: switchingUser ? 0 : null,
        lastPulseRev: switchingUser ? 0 : null,
        clearPulseEnvelopeMeta: switchingUser,
        clearLastSyncedAt: switchingUser,
        clearGroupCache: switchingUser,
      );
    } catch (error) {
      await _restoreSessionBestEffort(previousSessionSnapshot);
      final mapped = mapSupabaseSyncError(error);
      if (ref.mounted) {
        state = state.copyWith(lastErrorCode: mapped.code);
      }
      throw mapped;
    }

    if (ref.mounted) {
      state = state.copyWith(
        primaryHandle: _extractDisplayHandle(bindResponse.profile),
        lastErrorCode: null,
      );
    }

    await _checkPulseAccountKeyBestEffort();
    unawaited(_requestPulseSyncBestEffort());
    await syncNow();
    return bindResponse;
  }

  /// Optimistically updates the local visibility tier.
  ///
  /// Enqueues a `profile` outbox event inside the same Drift transaction when a
  /// cloud account is active, and schedules a non-blocking debounced sync.
  /// Works offline and when `local_only` (stored locally without enqueuing).
  Future<void> setVisibilityTier(VisibilityTier tier) async {
    await _repository.setVisibilityTier(tier, nowUtc: _clock.nowUtc());

    final account = await _repository.readAccount();
    final isCloudActive =
        account != null &&
        account.accountState != AccountState.localOnly.wireValue &&
        account.userId != null &&
        account.userId!.isNotEmpty;

    if (isCloudActive && _cloudMode == CloudMode.available) {
      _syncEngine.scheduleMutationSync();
    }
  }

  /// Disables cloud sync locally, optionally deleting remote cloud data first.
  ///
  /// Never deletes local SQLite data or `sync_outbox` rows.
  Future<void> disableCloudSync({required bool deleteRemote}) async {
    _repository.invalidateGroupCacheGeneration();
    if (deleteRemote) {
      final account = await _repository.readAccount();
      final currentState = account == null
          ? AccountState.localOnly
          : AccountState.parse(account.accountState);

      if (currentState == AccountState.claimed) {
        await deleteAccountAndCloudData(confirm: true);
        return;
      }
      if (currentState == AccountState.anonymousCloud) {
        await deleteCloudCopy(confirm: true);
        return;
      }
    }

    await _signOutBestEffort();
    await _repository.commitAccountTransition(
      accountState: AccountState.localOnly,
      userId: null,
      primaryHandle: null,
      nowUtc: _clock.nowUtc(),
      clearClaimIdempotencyKey: true,
      clearLastSyncError: true,
      lastPulledRev: 0,
      lastPulseRev: 0,
      clearPulseEnvelopeMeta: true,
      clearLastSyncedAt: true,
      clearGroupCache: true,
    );

    if (ref.mounted) {
      state = state.copyWith(primaryHandle: null, lastErrorCode: null);
    }
  }

  /// Signs out the local Supabase session and transitions to `local_only`
  /// without deleting remote cloud data or local SQLite rows/outbox.
  Future<void> signOut() async {
    _repository.invalidateGroupCacheGeneration();
    await _signOutBestEffort();
    await _repository.commitAccountTransition(
      accountState: AccountState.localOnly,
      userId: null,
      primaryHandle: null,
      nowUtc: _clock.nowUtc(),
      clearClaimIdempotencyKey: true,
      clearLastSyncError: true,
      lastPulledRev: 0,
      lastPulseRev: 0,
      clearPulseEnvelopeMeta: true,
      clearLastSyncedAt: true,
      clearGroupCache: true,
    );

    if (ref.mounted) {
      state = state.copyWith(primaryHandle: null, lastErrorCode: null);
    }
  }

  /// Deletes remote synced rows (and revokes device bindings; deletes auth user
  /// for anonymous sessions) while preserving ALL local SQLite data and outbox.
  Future<void> deleteCloudCopy({required bool confirm}) {
    return _deleteCloud(scope: DeleteCloudScope.cloudCopy, confirm: confirm);
  }

  /// Deletes remote synced rows, device bindings, AND the Supabase Auth account
  /// while preserving ALL local SQLite data and outbox.
  Future<void> deleteAccountAndCloudData({required bool confirm}) {
    return _deleteCloud(scope: DeleteCloudScope.account, confirm: confirm);
  }

  Future<void> _deleteCloud({
    required DeleteCloudScope scope,
    required bool confirm,
  }) async {
    if (!confirm) {
      throw const SyncException(
        SyncErrorCode.confirmationRequired,
        'Explicit confirmation is required to delete cloud data.',
      );
    }
    _requireCloudAvailable();
    _repository.invalidateGroupCacheGeneration();

    try {
      await _syncTransport.deleteCloudAccount(scope: scope, confirm: true);
    } catch (error) {
      final mapped = mapSupabaseSyncError(error);
      // If the auth user was already deleted on an earlier attempt, treat 401
      // `invalid_token` as already deleted and proceed with local sign-out.
      if (mapped.code != SyncErrorCode.invalidToken) {
        if (ref.mounted) {
          state = state.copyWith(lastErrorCode: mapped.code);
        }
        throw mapped;
      }
    }

    await _signOutBestEffort();
    // Cloud deletion intentionally preserves local SQLite data — including
    // local `reflection_activity_days` rows and their `synced_at` values.
    // Those dates stay device-local and are not auto-re-uploaded to a later
    // account, avoiding accidental cross-account date leakage.
    await _repository.commitAccountTransition(
      accountState: AccountState.localOnly,
      userId: null,
      primaryHandle: null,
      nowUtc: _clock.nowUtc(),
      clearClaimIdempotencyKey: true,
      clearLastSyncError: true,
      lastPulledRev: 0,
      lastPulseRev: 0,
      clearPulseEnvelopeMeta: true,
      clearLastSyncedAt: true,
      clearGroupCache: true,
    );

    if (ref.mounted) {
      state = state.copyWith(primaryHandle: null, lastErrorCode: null);
    }
  }

  /// Executes a single-flight push-then-pull sync cycle via [SyncEngine].
  Future<SyncRunResult> syncNow() async {
    if (ref.mounted) {
      state = state.copyWith(isSyncing: true);
    }
    try {
      final result = await _syncEngine.syncNow(ignoreBackoff: true);
      if (ref.mounted) {
        state = state.copyWith(
          isSyncing: false,
          lastErrorCode: result.errorCode,
        );
      }
      return result;
    } catch (error) {
      final mapped = mapSupabaseSyncError(error);
      if (ref.mounted) {
        state = state.copyWith(isSyncing: false, lastErrorCode: mapped.code);
      }
      throw mapped;
    }
  }

  /// Resets dead-lettered outbox events so they become eligible for retry.
  Future<int> retryDeadLetters() {
    return _syncEngine.retryDeadLetters();
  }

  /// Restores any persisted Supabase session from OS secure storage on startup.
  ///
  /// Offline/network errors fail silently without blocking local app usage.
  /// Expired or invalid sessions record [SyncErrorCode.sessionExpired] on
  /// `cloud_account.last_sync_error` without deleting local data.
  Future<CloudAuthSession?> restoreSessionOnStartup() async {
    if (_cloudMode != CloudMode.available) {
      return null;
    }

    final CloudAuthSession? session;
    try {
      session = await _authGateway.restoreSession();
    } catch (error) {
      final mapped = mapSupabaseAuthError(error);
      if (mapped.code == SyncErrorCode.networkUnavailable) {
        return null;
      }
      if (mapped.code == SyncErrorCode.sessionExpired ||
          mapped.code == SyncErrorCode.invalidToken) {
        await _repository.recordSyncError(
          SyncErrorCode.sessionExpired,
          _clock.nowUtc(),
        );
        if (ref.mounted) {
          state = state.copyWith(lastErrorCode: SyncErrorCode.sessionExpired);
        }
        return null;
      }
      return null;
    }

    if (session == null) {
      final account = await _repository.readAccount();
      final isCloudActive =
          account != null &&
          account.accountState != AccountState.localOnly.wireValue;
      if (isCloudActive) {
        await _repository.recordSyncError(
          SyncErrorCode.sessionExpired,
          _clock.nowUtc(),
        );
        if (ref.mounted) {
          state = state.copyWith(lastErrorCode: SyncErrorCode.sessionExpired);
        }
      }
    }

    return session;
  }

  String? _extractDisplayHandle(Map<String, Object?> profile) {
    final raw = profile['display_handle'];
    return raw is String && raw.isNotEmpty ? raw : null;
  }
}
