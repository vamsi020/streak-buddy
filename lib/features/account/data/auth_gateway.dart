import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../domain/sync/sync_errors.dart';
import 'secure_session_store.dart';

/// Authenticated cloud session snapshot exposed by [AuthGateway].
///
/// [toString] deliberately omits [accessToken] so session diagnostics never
/// leak bearer credentials.
final class CloudAuthSession {
  final String userId;
  final String accessToken;
  final bool isAnonymous;
  final DateTime? expiresAt;

  const CloudAuthSession({
    required this.userId,
    required this.accessToken,
    required this.isAnonymous,
    this.expiresAt,
  });

  @override
  String toString() =>
      'CloudAuthSession(userId: $userId, isAnonymous: $isAnonymous, '
      'expiresAt: ${expiresAt?.toUtc().toIso8601String()})';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CloudAuthSession &&
          other.userId == userId &&
          other.accessToken == accessToken &&
          other.isAnonymous == isAnonymous &&
          other.expiresAt == expiresAt);

  @override
  int get hashCode => Object.hash(userId, accessToken, isAnonymous, expiresAt);
}

/// Boundary isolating Supabase Auth operations from controllers and tests.
///
/// Implementations map provider errors to typed [AuthException] values with
/// sanitized messages and never echo tokens or email addresses.
abstract interface class AuthGateway {
  /// Restores a previously persisted session from secure storage, if present.
  ///
  /// Returns `null` when no valid persisted session exists.
  Future<CloudAuthSession?> restoreSession();

  /// Creates a zero-PII anonymous Supabase Auth session.
  Future<CloudAuthSession> signInAnonymously();

  /// Returns the currently active cloud session, or `null` when signed out.
  CloudAuthSession? currentSession();

  /// Emits session snapshots whenever authentication state changes.
  Stream<CloudAuthSession?> get sessionChanges;

  /// Requests a one-time verification code sent to [email].
  ///
  /// Implementations MUST NOT persist or log [email].
  Future<void> requestEmailOtp(String email);

  /// Verifies the one-time [code] sent to [email] and returns the session.
  ///
  /// Implementations MUST NOT persist or log [email].
  Future<CloudAuthSession> verifyEmailOtp({
    required String email,
    required String code,
  });

  /// Captures an opaque snapshot of the currently active/persisted session so
  /// callers can restore it atomically if a follow-up step fails.
  ///
  /// Returns `null` when signed out. Implementations MUST NOT log the value.
  Future<String?> captureSessionSnapshot();

  /// Restores a session previously returned by [captureSessionSnapshot] into
  /// both memory and secure storage.
  ///
  /// When [snapshot] is `null`, signs out locally and clears secure storage.
  Future<void> restoreSessionSnapshot(String? snapshot);

  /// Signs out the local cloud session without deleting remote data.
  Future<void> signOut();

  /// Whether the current session belongs to an anonymous Supabase Auth user.
  bool get isAnonymousSession;
}

/// Maps Supabase Auth / transport exceptions to typed, sanitized
/// [AuthException] instances.
AuthException mapSupabaseAuthError(Object error) {
  if (error is AuthException) {
    return AuthException(error.code, sanitizeSyncMessage(error.message));
  }
  if (error is CloudSessionStorageException) {
    return AuthException(
      SyncErrorCode.internalError,
      sanitizeSyncMessage(error.message),
    );
  }
  if (error is supabase.AuthSessionMissingException) {
    return const AuthException(
      SyncErrorCode.authRequired,
      'Cloud authentication is required.',
    );
  }
  if (error is supabase.AuthRetryableFetchException ||
      error is http.ClientException ||
      error is SocketException ||
      error is TimeoutException) {
    return const AuthException(
      SyncErrorCode.networkUnavailable,
      'Unable to reach the cloud authentication service.',
    );
  }
  if (error is supabase.AuthApiException) {
    final code = _mapAuthApiStatusCode(error.statusCode, error.code);
    return AuthException(code, sanitizeSyncMessage(error.message));
  }
  if (error is supabase.AuthException) {
    final code = _mapAuthApiStatusCode(error.statusCode, error.code);
    return AuthException(code, sanitizeSyncMessage(error.message));
  }
  return AuthException(
    SyncErrorCode.internalError,
    sanitizeSyncMessage('Cloud authentication failed.'),
  );
}

String _mapAuthApiStatusCode(String? statusCode, String? providerCode) {
  final normalized = providerCode?.toLowerCase();
  if (normalized == 'session_expired' ||
      normalized == 'refresh_token_not_found' ||
      normalized == 'refresh_token_already_used') {
    return SyncErrorCode.sessionExpired;
  }
  if (normalized == 'otp_expired' ||
      normalized == 'invalid_credentials' ||
      normalized == 'bad_jwt') {
    return SyncErrorCode.invalidToken;
  }
  final status = int.tryParse(statusCode ?? '');
  if (status == 401) {
    return SyncErrorCode.sessionExpired;
  }
  if (status == 403) {
    return SyncErrorCode.authRequired;
  }
  if (status == 400 || status == 422) {
    return SyncErrorCode.invalidPayload;
  }
  if (status == 429 || (status != null && status >= 500)) {
    return SyncErrorCode.networkUnavailable;
  }
  return SyncErrorCode.authRequired;
}

/// No-network [AuthGateway] used when `CloudMode.unavailable`.
final class UnavailableAuthGateway implements AuthGateway {
  const UnavailableAuthGateway();

  @override
  Future<CloudAuthSession?> restoreSession() async => null;

  @override
  Future<CloudAuthSession> signInAnonymously() async {
    throw const CloudUnavailableException();
  }

  @override
  CloudAuthSession? currentSession() => null;

  @override
  Stream<CloudAuthSession?> get sessionChanges => const Stream.empty();

  @override
  Future<void> requestEmailOtp(String email) async {
    throw const CloudUnavailableException();
  }

  @override
  Future<CloudAuthSession> verifyEmailOtp({
    required String email,
    required String code,
  }) async {
    throw const CloudUnavailableException();
  }

  @override
  Future<String?> captureSessionSnapshot() async => null;

  @override
  Future<void> restoreSessionSnapshot(String? snapshot) async {
    throw const CloudUnavailableException();
  }

  @override
  Future<void> signOut() async {
    throw const CloudUnavailableException();
  }

  @override
  bool get isAnonymousSession => false;
}

/// Production [AuthGateway] backed by [supabase.SupabaseClient.auth].
///
/// When a [CloudSessionStore] is provided, session snapshots are persisted
/// exclusively to OS secure storage (`streak_buddy.cloud.session_v1`),
/// restored on demand via [restoreSession], and cleared on sign-out.
/// All secure-storage writes/clears are serialized through a single queue so
/// background `onAuthStateChange` events cannot race with explicit auth calls
/// or raise uncaught async exceptions.
final class SupabaseAuthGateway implements AuthGateway {
  final supabase.GoTrueClient _auth;
  final CloudSessionStore? _sessionStore;
  StreamSubscription<supabase.AuthState>? _authSubscription;
  Future<void> _persistenceQueue = Future<void>.value();
  bool _suppressListenerPersistence = false;

  SupabaseAuthGateway(
    supabase.SupabaseClient client, {
    CloudSessionStore? sessionStore,
  }) : this.fromAuth(client.auth, sessionStore: sessionStore);

  /// Creates a gateway directly from a [supabase.GoTrueClient] (useful for
  /// testing without constructing a full HTTP-backed client).
  SupabaseAuthGateway.fromAuth(
    supabase.GoTrueClient auth, {
    CloudSessionStore? sessionStore,
  }) : _auth = auth,
       _sessionStore = sessionStore {
    if (sessionStore != null) {
      _authSubscription = _auth.onAuthStateChange.listen((state) {
        if (_suppressListenerPersistence) return;
        final session = state.session;
        if (session == null ||
            state.event == supabase.AuthChangeEvent.signedOut) {
          unawaited(_clearSessionSilently());
        } else {
          unawaited(_writeSessionSilently(jsonEncode(session.toJson())));
        }
      });
    }
  }

  Future<void> _enqueueStoreOp(
    Future<void> Function(CloudSessionStore store) op,
  ) {
    final store = _sessionStore;
    if (store == null) return Future<void>.value();
    final next = _persistenceQueue.then((_) => op(store));
    _persistenceQueue = next.catchError((Object _) {
      // Keep queue healthy even when a preceding operation fails.
    });
    return next;
  }

  Future<void> _writeSessionSilently(String sessionJson) =>
      _enqueueStoreOp((store) => store.writeSession(sessionJson))
          .catchError((Object _) {});

  Future<void> _clearSessionSilently() =>
      _enqueueStoreOp((store) => store.clearSession())
          .catchError((Object _) {});

  Future<void> _rollbackLocalSessionBestEffort() async {
    try {
      await _auth.signOut(scope: supabase.SignOutScope.local);
    } catch (_) {
      // Preserve the original persistence failure over rollback errors.
    }
  }

  /// Cancels the internal secure-storage persistence subscription, if any, and
  /// waits for any in-flight serialized storage operation to settle.
  Future<void> dispose() async {
    await _authSubscription?.cancel();
    _authSubscription = null;
    await _persistenceQueue;
  }

  CloudAuthSession _toCloudSession(supabase.Session session) {
    final expiresAt = session.expiresAt != null
        ? DateTime.fromMillisecondsSinceEpoch(
            session.expiresAt! * 1000,
            isUtc: true,
          )
        : null;
    return CloudAuthSession(
      userId: session.user.id,
      accessToken: session.accessToken,
      isAnonymous: session.user.isAnonymous,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<CloudAuthSession?> restoreSession() async {
    final store = _sessionStore;
    if (store == null) {
      return currentSession();
    }
    final String? persisted;
    try {
      persisted = await store.readSession();
    } catch (error) {
      throw mapSupabaseAuthError(error);
    }
    if (persisted == null || persisted.trim().isEmpty) {
      return null;
    }

    _suppressListenerPersistence = true;
    try {
      final response = await _auth.recoverSession(persisted);
      final session = response.session;
      if (session == null) {
        await _clearSessionSilently();
        return null;
      }
      await _enqueueStoreOp(
        (s) => s.writeSession(jsonEncode(session.toJson())),
      );
      return _toCloudSession(session);
    } catch (error) {
      final mapped = mapSupabaseAuthError(error);
      if (mapped.code == SyncErrorCode.sessionExpired ||
          mapped.code == SyncErrorCode.invalidToken ||
          mapped.code == SyncErrorCode.authRequired ||
          mapped.code == SyncErrorCode.invalidPayload) {
        await _rollbackLocalSessionBestEffort();
        await _clearSessionSilently();
        return null;
      }
      throw mapped;
    } finally {
      _suppressListenerPersistence = false;
    }
  }

  @override
  Future<CloudAuthSession> signInAnonymously() async {
    _suppressListenerPersistence = true;
    try {
      final response = await _auth.signInAnonymously();
      final session = response.session;
      if (session == null) {
        throw const AuthException(
          SyncErrorCode.authRequired,
          'Anonymous sign-in did not return a session.',
        );
      }
      if (_sessionStore != null) {
        try {
          await _enqueueStoreOp(
            (store) => store.writeSession(jsonEncode(session.toJson())),
          );
        } catch (error) {
          await _rollbackLocalSessionBestEffort();
          throw mapSupabaseAuthError(error);
        }
      }
      return _toCloudSession(session);
    } catch (error) {
      throw mapSupabaseAuthError(error);
    } finally {
      _suppressListenerPersistence = false;
    }
  }

  @override
  CloudAuthSession? currentSession() {
    final session = _auth.currentSession;
    if (session == null) return null;
    return _toCloudSession(session);
  }

  @override
  Stream<CloudAuthSession?> get sessionChanges => _auth.onAuthStateChange.map(
    (state) => state.session == null ? null : _toCloudSession(state.session!),
  );

  @override
  Future<void> requestEmailOtp(String email) async {
    try {
      await _auth.signInWithOtp(
        email: email.trim(),
        shouldCreateUser: true,
      );
    } catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  @override
  Future<CloudAuthSession> verifyEmailOtp({
    required String email,
    required String code,
  }) async {
    _suppressListenerPersistence = true;
    try {
      final response = await _auth.verifyOTP(
        type: supabase.OtpType.email,
        email: email.trim(),
        token: code.trim(),
      );
      final session = response.session;
      if (session == null) {
        throw const AuthException(
          SyncErrorCode.invalidToken,
          'Verification did not return a session.',
        );
      }
      if (_sessionStore != null) {
        try {
          await _enqueueStoreOp(
            (store) => store.writeSession(jsonEncode(session.toJson())),
          );
        } catch (error) {
          await _rollbackLocalSessionBestEffort();
          throw mapSupabaseAuthError(error);
        }
      }
      return _toCloudSession(session);
    } catch (error) {
      throw mapSupabaseAuthError(error);
    } finally {
      _suppressListenerPersistence = false;
    }
  }

  @override
  Future<String?> captureSessionSnapshot() async {
    final store = _sessionStore;
    if (store != null) {
      try {
        final persisted = await store.readSession();
        if (persisted != null && persisted.trim().isNotEmpty) {
          return persisted;
        }
      } catch (error) {
        throw mapSupabaseAuthError(error);
      }
    }
    final current = _auth.currentSession;
    return current == null ? null : jsonEncode(current.toJson());
  }

  @override
  Future<void> restoreSessionSnapshot(String? snapshot) async {
    if (snapshot == null || snapshot.trim().isEmpty) {
      await signOut();
      return;
    }
    _suppressListenerPersistence = true;
    try {
      final response = await _auth.recoverSession(snapshot);
      final session = response.session;
      if (session == null) {
        await _rollbackLocalSessionBestEffort();
        await _clearSessionSilently();
        return;
      }
      if (_sessionStore != null) {
        await _enqueueStoreOp(
          (s) => s.writeSession(jsonEncode(session.toJson())),
        );
      }
    } catch (error) {
      throw mapSupabaseAuthError(error);
    } finally {
      _suppressListenerPersistence = false;
    }
  }

  @override
  Future<void> signOut() async {
    _suppressListenerPersistence = true;
    try {
      await _auth.signOut(scope: supabase.SignOutScope.local);
      if (_sessionStore != null) {
        await _enqueueStoreOp((store) => store.clearSession());
      }
    } catch (error) {
      throw mapSupabaseAuthError(error);
    } finally {
      _suppressListenerPersistence = false;
    }
  }

  @override
  bool get isAnonymousSession => _auth.currentSession?.user.isAnonymous ?? false;
}

/// Deterministic in-memory [AuthGateway] test double supporting failure
/// injection, anonymous/claimed sessions, and reactive session changes.
final class FakeAuthGateway implements AuthGateway {
  final StreamController<CloudAuthSession?> _controller =
      StreamController<CloudAuthSession?>.broadcast();

  final CloudSessionStore? _sessionStore;
  CloudAuthSession? _session;
  int _counter = 0;

  /// Optional error thrown by [restoreSession].
  Object? nextRestoreError;

  /// Optional error thrown by [signInAnonymously].
  Object? nextAnonymousSignInError;

  /// Optional error thrown by [requestEmailOtp].
  Object? nextRequestOtpError;

  /// Optional error thrown by [verifyEmailOtp].
  Object? nextVerifyOtpError;

  /// Optional error thrown by [signOut].
  Object? nextSignOutError;

  /// Optional session returned by [verifyEmailOtp].
  CloudAuthSession? nextVerifiedSession;

  int anonymousSignInCalls = 0;
  int requestOtpCalls = 0;
  int verifyOtpCalls = 0;
  int signOutCalls = 0;

  FakeAuthGateway({
    CloudAuthSession? initialSession,
    this._sessionStore,
  }) : _session = initialSession;

  String _encodeSessionSnapshot(CloudAuthSession session) => jsonEncode(
    <String, Object?>{
      'user_id': session.userId,
      'access_token': session.accessToken,
      'is_anonymous': session.isAnonymous,
      'expires_at': session.expiresAt?.toUtc().toIso8601String(),
    },
  );

  CloudAuthSession _decodeSessionSnapshot(String snapshot) {
    final decoded = jsonDecode(snapshot) as Map<String, Object?>;
    final expiresRaw = decoded['expires_at'];
    return CloudAuthSession(
      userId: decoded['user_id'] as String,
      accessToken: decoded['access_token'] as String,
      isAnonymous: decoded['is_anonymous'] as bool,
      expiresAt: expiresRaw is String
          ? DateTime.parse(expiresRaw).toUtc()
          : null,
    );
  }

  Future<void> _persistSessionIfConfigured(CloudAuthSession? session) async {
    final store = _sessionStore;
    if (store == null) return;
    if (session == null) {
      await store.clearSession();
    } else {
      await store.writeSession(_encodeSessionSnapshot(session));
    }
  }

  /// Emits a new session snapshot directly for tests.
  void setSession(CloudAuthSession? session) {
    _session = session;
    if (!_controller.isClosed) {
      _controller.add(session);
    }
  }

  /// Closes the underlying broadcast stream controller.
  Future<void> dispose() => _controller.close();

  @override
  Future<CloudAuthSession?> restoreSession() async {
    final err = nextRestoreError;
    if (err != null) {
      nextRestoreError = null;
      throw mapSupabaseAuthError(err);
    }
    return _session;
  }

  @override
  Future<CloudAuthSession> signInAnonymously() async {
    anonymousSignInCalls++;
    final err = nextAnonymousSignInError;
    if (err != null) {
      nextAnonymousSignInError = null;
      throw mapSupabaseAuthError(err);
    }
    _counter++;
    final session = CloudAuthSession(
      userId: 'anon-user-$_counter',
      accessToken: 'fake-anon-token-$_counter',
      isAnonymous: true,
      expiresAt: DateTime.utc(2027, 1, 1, 0, 0, 0),
    );
    setSession(session);
    await _persistSessionIfConfigured(session);
    return session;
  }

  @override
  CloudAuthSession? currentSession() => _session;

  @override
  Stream<CloudAuthSession?> get sessionChanges => _controller.stream;

  @override
  Future<void> requestEmailOtp(String email) async {
    requestOtpCalls++;
    final err = nextRequestOtpError;
    if (err != null) {
      nextRequestOtpError = null;
      throw mapSupabaseAuthError(err);
    }
  }

  @override
  Future<CloudAuthSession> verifyEmailOtp({
    required String email,
    required String code,
  }) async {
    verifyOtpCalls++;
    final err = nextVerifyOtpError;
    if (err != null) {
      nextVerifyOtpError = null;
      throw mapSupabaseAuthError(err);
    }
    if (code.trim().isEmpty) {
      throw const AuthException(
        SyncErrorCode.invalidToken,
        'Verification code is required.',
      );
    }
    _counter++;
    final session =
        nextVerifiedSession ??
        CloudAuthSession(
          userId: 'claimed-user-$_counter',
          accessToken: 'fake-claimed-token-$_counter',
          isAnonymous: false,
          expiresAt: DateTime.utc(2027, 1, 1, 0, 0, 0),
        );
    nextVerifiedSession = null;
    setSession(session);
    await _persistSessionIfConfigured(session);
    return session;
  }

  @override
  Future<String?> captureSessionSnapshot() async {
    final current = _session;
    if (current == null) return null;
    final store = _sessionStore;
    if (store != null) {
      final persisted = await store.readSession();
      if (persisted != null && persisted.trim().isNotEmpty) {
        return persisted;
      }
    }
    return _encodeSessionSnapshot(current);
  }

  @override
  Future<void> restoreSessionSnapshot(String? snapshot) async {
    if (snapshot == null || snapshot.trim().isEmpty) {
      await signOut();
      return;
    }
    final restored = _decodeSessionSnapshot(snapshot);
    setSession(restored);
    await _persistSessionIfConfigured(restored);
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    final err = nextSignOutError;
    if (err != null) {
      nextSignOutError = null;
      throw mapSupabaseAuthError(err);
    }
    setSession(null);
    await _persistSessionIfConfigured(null);
  }

  @override
  bool get isAnonymousSession => _session?.isAnonymous ?? false;
}
