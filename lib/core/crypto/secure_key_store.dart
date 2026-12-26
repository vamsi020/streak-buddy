import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Typed exception thrown when OS secure storage cannot read, write, or delete
/// the local Ed25519 identity seed, or when a stored seed is malformed.
///
/// Never includes secret key material in [message] or [toString].
final class IdentityStorageException implements Exception {
  final String message;
  final Object? cause;

  const IdentityStorageException(this.message, {this.cause});

  @override
  String toString() => cause == null
      ? 'IdentityStorageException: $message'
      : 'IdentityStorageException: $message (cause: $cause)';
}

/// Abstraction over platform hardware-backed secure storage for the Ed25519
/// private key seed.
///
/// Security invariant: the private key seed MUST NEVER be written to SQLite,
/// `shared_preferences`, analytics, or logs.
abstract interface class SecureKeyStore {
  /// Reads the base64url-encoded (no padding) 32-byte Ed25519 seed, or `null`
  /// if no identity has been provisioned on this device yet.
  Future<String?> readSeed();

  /// Persists the base64url-encoded (no padding) 32-byte Ed25519 seed.
  Future<void> writeSeed(String base64UrlSeed);

  /// Deletes any stored Ed25519 seed from secure storage.
  Future<void> deleteSeed();
}

/// Production [SecureKeyStore] backed by `flutter_secure_storage`.
///
/// Uses iOS Keychain (`first_unlock_this_device`) and Android KeyStore
/// AES-GCM encryption (`flutter_secure_storage` v11 default). `resetOnError`
/// is disabled on Android so transient keystore faults surface as
/// [IdentityStorageException] instead of silently destroying the device key.
final class FlutterSecureKeyStore implements SecureKeyStore {
  static const String seedStorageKey = 'streak_buddy.identity.ed25519_seed_v1';

  static const IOSOptions _iosOptions = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  static const AndroidOptions _androidOptions = AndroidOptions(
    resetOnError: false,
  );

  final FlutterSecureStorage _storage;

  FlutterSecureKeyStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: _iosOptions,
            aOptions: _androidOptions,
          );

  @override
  Future<String?> readSeed() async {
    try {
      return await _storage.read(key: seedStorageKey);
    } catch (error) {
      throw IdentityStorageException(
        'Failed to read identity key from secure storage.',
        cause: error,
      );
    }
  }

  @override
  Future<void> writeSeed(String base64UrlSeed) async {
    try {
      await _storage.write(key: seedStorageKey, value: base64UrlSeed);
    } catch (error) {
      throw IdentityStorageException(
        'Failed to persist identity key to secure storage.',
        cause: error,
      );
    }
  }

  @override
  Future<void> deleteSeed() async {
    try {
      await _storage.delete(key: seedStorageKey);
    } catch (error) {
      throw IdentityStorageException(
        'Failed to delete identity key from secure storage.',
        cause: error,
      );
    }
  }
}

/// In-memory [SecureKeyStore] test double with optional fault injection.
final class InMemorySecureKeyStore implements SecureKeyStore {
  String? _seed;

  /// When `true`, [readSeed] throws [IdentityStorageException].
  bool failOnRead;

  /// When `true`, [writeSeed] throws [IdentityStorageException].
  bool failOnWrite;

  /// When `true`, [deleteSeed] throws [IdentityStorageException].
  bool failOnDelete;

  InMemorySecureKeyStore({
    String? initialSeed,
    this.failOnRead = false,
    this.failOnWrite = false,
    this.failOnDelete = false,
  }) : _seed = initialSeed;

  /// Current stored seed value for test assertions.
  String? get storedSeed => _seed;

  @override
  Future<String?> readSeed() async {
    if (failOnRead) {
      throw const IdentityStorageException(
        'Simulated secure storage read failure.',
      );
    }
    return _seed;
  }

  @override
  Future<void> writeSeed(String base64UrlSeed) async {
    if (failOnWrite) {
      throw const IdentityStorageException(
        'Simulated secure storage write failure.',
      );
    }
    _seed = base64UrlSeed;
  }

  @override
  Future<void> deleteSeed() async {
    if (failOnDelete) {
      throw const IdentityStorageException(
        'Simulated secure storage delete failure.',
      );
    }
    _seed = null;
  }
}
