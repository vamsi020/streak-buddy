import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Typed exception thrown when OS secure storage cannot read, write, or clear
/// the Supabase cloud session payload.
///
/// Never includes session JSON, access tokens, refresh tokens, or emails in
/// [message] or [toString].
final class CloudSessionStorageException implements Exception {
  final String message;

  const CloudSessionStorageException(this.message);

  @override
  String toString() => 'CloudSessionStorageException: $message';
}

/// Abstraction over hardware-backed OS secure storage for Supabase session JSON.
///
/// Security invariant: cloud session material (access token, refresh token,
/// expiry) MUST live exclusively in OS secure storage under
/// [FlutterSecureCloudSessionStore.sessionStorageKey] and MUST NEVER be written
/// to SQLite, `shared_preferences`, analytics, or logs.
abstract interface class CloudSessionStore {
  /// Reads the persisted Supabase session JSON string, or `null` if absent.
  Future<String?> readSession();

  /// Persists the serialized Supabase session JSON string.
  Future<void> writeSession(String sessionJson);

  /// Deletes any persisted Supabase session JSON string.
  Future<void> clearSession();
}

/// Production [CloudSessionStore] backed by `flutter_secure_storage`.
///
/// Mirrors [FlutterSecureKeyStore] conventions: iOS Keychain with
/// `KeychainAccessibility.first_unlock_this_device` and Android KeyStore
/// AES-GCM defaults with `resetOnError: false` so transient keystore faults
/// surface as [CloudSessionStorageException] instead of silently wiping data.
final class FlutterSecureCloudSessionStore implements CloudSessionStore {
  /// Exact OS secure-storage key for Supabase session persistence.
  static const String sessionStorageKey = 'streak_buddy.cloud.session_v1';

  static const IOSOptions _iosOptions = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  static const AndroidOptions _androidOptions = AndroidOptions(
    resetOnError: false,
  );

  final FlutterSecureStorage _storage;

  FlutterSecureCloudSessionStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: _iosOptions,
            aOptions: _androidOptions,
          );

  @override
  Future<String?> readSession() async {
    try {
      return await _storage.read(key: sessionStorageKey);
    } catch (_) {
      throw const CloudSessionStorageException(
        'Failed to read cloud session from secure storage.',
      );
    }
  }

  @override
  Future<void> writeSession(String sessionJson) async {
    try {
      await _storage.write(key: sessionStorageKey, value: sessionJson);
    } catch (_) {
      throw const CloudSessionStorageException(
        'Failed to persist cloud session to secure storage.',
      );
    }
  }

  @override
  Future<void> clearSession() async {
    try {
      await _storage.delete(key: sessionStorageKey);
    } catch (_) {
      throw const CloudSessionStorageException(
        'Failed to clear cloud session from secure storage.',
      );
    }
  }
}

/// In-memory [CloudSessionStore] test double with optional fault injection.
final class InMemoryCloudSessionStore implements CloudSessionStore {
  String? _session;

  /// When `true`, [readSession] throws [CloudSessionStorageException].
  bool failOnRead;

  /// When `true`, [writeSession] throws [CloudSessionStorageException].
  bool failOnWrite;

  /// When `true`, [clearSession] throws [CloudSessionStorageException].
  bool failOnClear;

  int readCount = 0;
  int writeCount = 0;
  int clearCount = 0;

  InMemoryCloudSessionStore({
    String? initialSession,
    this.failOnRead = false,
    this.failOnWrite = false,
    this.failOnClear = false,
  }) : _session = initialSession;

  /// Current stored session JSON for test assertions.
  String? get storedSession => _session;

  @override
  Future<String?> readSession() async {
    readCount++;
    if (failOnRead) {
      throw const CloudSessionStorageException(
        'Simulated secure storage read failure.',
      );
    }
    return _session;
  }

  @override
  Future<void> writeSession(String sessionJson) async {
    writeCount++;
    if (failOnWrite) {
      throw const CloudSessionStorageException(
        'Simulated secure storage write failure.',
      );
    }
    _session = sessionJson;
  }

  @override
  Future<void> clearSession() async {
    clearCount++;
    if (failOnClear) {
      throw const CloudSessionStorageException(
        'Simulated secure storage clear failure.',
      );
    }
    _session = null;
  }
}

/// Supabase [supabase.LocalStorage] adapter backed solely by [CloudSessionStore].
///
/// Passing this to `Supabase.initialize` ensures the SDK never reads or writes
/// `shared_preferences` for session persistence.
final class SecureCloudLocalStorage extends supabase.LocalStorage {
  final CloudSessionStore _store;

  const SecureCloudLocalStorage(this._store);

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async {
    final session = await _store.readSession();
    return session != null && session.isNotEmpty;
  }

  @override
  Future<String?> accessToken() => _store.readSession();

  @override
  Future<void> persistSession(String persistSessionString) =>
      _store.writeSession(persistSessionString);

  @override
  Future<void> removePersistedSession() => _store.clearSession();
}
