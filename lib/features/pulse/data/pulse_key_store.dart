import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/crypto/handle_generator.dart';

/// Length in bytes of a Social Pulse AES-256-GCM Data Encryption Key (DEK).
const int kPulseDekLengthBytes = 32;

/// Typed exception thrown when OS secure storage cannot read, write, or delete
/// a Social Pulse DEK, or when a stored value is empty or malformed.
///
/// Never includes secret key material, recovery secrets, or raw exception
/// payloads in [message] or [toString].
final class PulseKeyStorageException implements Exception {
  final String message;

  /// Optional runtime type name of the underlying storage error (never its
  /// message text, which on some platforms could echo sensitive input).
  final String? errorType;

  const PulseKeyStorageException(this.message, {this.errorType});

  @override
  String toString() => errorType == null
      ? 'PulseKeyStorageException: $message'
      : 'PulseKeyStorageException: $message (errorType: $errorType)';
}

/// Validates and decodes a canonically encoded unpadded base64url 256-bit DEK.
///
/// Throws [PulseKeyStorageException] if [raw] is empty, not valid unpadded
/// base64url, non-canonical, or not exactly [kPulseDekLengthBytes] (32) bytes.
Uint8List decodeAndValidatePulseDek(String raw) {
  if (raw.isEmpty) {
    throw const PulseKeyStorageException('Stored Pulse DEK is empty.');
  }
  final Uint8List bytes;
  try {
    bytes = base64UrlNoPadDecode(raw);
  } on FormatException {
    // Never attach FormatException: its `toString()` includes `source`, which
    // would leak raw stored key material.
    throw const PulseKeyStorageException(
      'Stored Pulse DEK is not valid unpadded base64url.',
    );
  }
  if (bytes.length != kPulseDekLengthBytes) {
    throw const PulseKeyStorageException(
      'Stored Pulse DEK must be exactly 32 bytes.',
    );
  }
  if (base64UrlNoPadEncode(bytes) != raw) {
    throw const PulseKeyStorageException(
      'Stored Pulse DEK is not canonically encoded base64url.',
    );
  }
  return bytes;
}

/// Validates and encodes a raw 256-bit DEK as unpadded base64url.
String encodeAndValidatePulseDek(List<int> dekBytes) {
  if (dekBytes.length != kPulseDekLengthBytes) {
    throw const PulseKeyStorageException('Pulse DEK must be exactly 32 bytes.');
  }
  return base64UrlNoPadEncode(dekBytes);
}

/// Abstraction over platform hardware-backed secure storage for the Social
/// Pulse AES-256-GCM Data Encryption Key (DEK) and an optional pending/old DEK
/// slot used during resumable key-conflict re-encryption (ADR 009, ADR 012).
///
/// Security invariant: raw DEK bytes MUST NEVER be written to SQLite,
/// `shared_preferences`, analytics, logs, or exception messages.
abstract interface class PulseKeyStore {
  /// Reads the active unpadded base64url 32-byte DEK, or `null` if none has
  /// been provisioned on this device yet.
  ///
  /// Throws [PulseKeyStorageException] if the stored value is empty,
  /// malformed, or cannot be read.
  Future<String?> readDek();

  /// Persists the active unpadded base64url 32-byte DEK.
  ///
  /// Throws [PulseKeyStorageException] if [base64UrlDek] is invalid or the
  /// underlying secure storage write fails.
  Future<void> writeDek(String base64UrlDek);

  /// Deletes the active DEK from secure storage.
  Future<void> deleteDek();

  /// Reads the optional pending/old DEK kept during resumable key-conflict
  /// re-encryption (ADR 012), or `null` if no re-encryption is in progress.
  ///
  /// Throws [PulseKeyStorageException] if the stored value is empty,
  /// malformed, or cannot be read.
  Future<String?> readPendingDek();

  /// Persists the optional pending/old DEK kept until key-conflict
  /// re-encryption completes (ADR 012).
  Future<void> writePendingDek(String base64UrlDek);

  /// Clears the pending/old DEK slot after re-encryption completes.
  Future<void> deletePendingDek();
}

/// Byte-oriented lifecycle helpers over [PulseKeyStore].
extension PulseKeyStoreLifecycle on PulseKeyStore {
  /// Reads the active DEK as raw bytes, or `null` if unprovisioned.
  Future<Uint8List?> readDekBytes() async {
    final encoded = await readDek();
    if (encoded == null) {
      return null;
    }
    return decodeAndValidatePulseDek(encoded);
  }

  /// Writes the active DEK from raw 32-byte key material.
  Future<void> writeDekBytes(List<int> dekBytes) async {
    final encoded = encodeAndValidatePulseDek(dekBytes);
    await writeDek(encoded);
  }

  /// Returns the existing active DEK or generates, persists, and returns a new
  /// random 256-bit DEK if none is stored.
  ///
  /// If secure storage contains an empty or malformed value, this throws
  /// [PulseKeyStorageException] and **never** regenerates over it.
  Future<Uint8List> readOrCreateDekBytes({Random? random}) async {
    final existing = await readDekBytes();
    if (existing != null) {
      return existing;
    }
    final rng = random ?? Random.secure();
    final generated = Uint8List(kPulseDekLengthBytes);
    for (var i = 0; i < generated.length; i++) {
      generated[i] = rng.nextInt(256);
    }
    await writeDekBytes(generated);
    return generated;
  }

  /// Reads the pending/old DEK as raw bytes, or `null` if none is stored.
  Future<Uint8List?> readPendingDekBytes() async {
    final encoded = await readPendingDek();
    if (encoded == null) {
      return null;
    }
    return decodeAndValidatePulseDek(encoded);
  }

  /// Writes the pending/old DEK from raw 32-byte key material.
  Future<void> writePendingDekBytes(List<int> dekBytes) async {
    final encoded = encodeAndValidatePulseDek(dekBytes);
    await writePendingDek(encoded);
  }

  /// Preserves the current active DEK in the pending slot (if not already
  /// stashed) and installs [newDekBytes] as the active DEK.
  ///
  /// Safe to retry across crashes during ADR 012 key-conflict re-encryption.
  Future<void> beginDekRotation({required List<int> newDekBytes}) async {
    final validatedNew = encodeAndValidatePulseDek(newDekBytes);
    final pending = await readPendingDek();
    if (pending == null) {
      final current = await readDek();
      if (current != null) {
        await writePendingDek(current);
      }
    }
    await writeDek(validatedNew);
  }

  /// Completes a DEK rotation by clearing the pending/old DEK slot.
  Future<void> completeDekRotation() => deletePendingDek();
}

/// Production [PulseKeyStore] backed by `flutter_secure_storage`.
///
/// Mirrors [FlutterSecureKeyStore] options: iOS Keychain
/// (`first_unlock_this_device`) and Android KeyStore AES-GCM encryption
/// (`flutter_secure_storage` v11 default) with `resetOnError: false` so
/// transient keystore faults surface as [PulseKeyStorageException] instead of
/// silently destroying the user's writing encryption key.
final class FlutterPulseKeyStore implements PulseKeyStore {
  static const String dekStorageKey = 'streak_buddy.pulse.dek_v1';
  static const String pendingDekStorageKey =
      'streak_buddy.pulse.pending_dek_v1';

  static const IOSOptions _iosOptions = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  static const AndroidOptions _androidOptions = AndroidOptions(
    resetOnError: false,
  );

  final FlutterSecureStorage _storage;

  FlutterPulseKeyStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: _iosOptions,
            aOptions: _androidOptions,
          );

  @override
  Future<String?> readDek() => _readKey(dekStorageKey, label: 'active');

  @override
  Future<void> writeDek(String base64UrlDek) =>
      _writeKey(dekStorageKey, base64UrlDek, label: 'active');

  @override
  Future<void> deleteDek() => _deleteKey(dekStorageKey, label: 'active');

  @override
  Future<String?> readPendingDek() =>
      _readKey(pendingDekStorageKey, label: 'pending');

  @override
  Future<void> writePendingDek(String base64UrlDek) =>
      _writeKey(pendingDekStorageKey, base64UrlDek, label: 'pending');

  @override
  Future<void> deletePendingDek() =>
      _deleteKey(pendingDekStorageKey, label: 'pending');

  Future<String?> _readKey(String key, {required String label}) async {
    final String? value;
    try {
      value = await _storage.read(key: key);
    } catch (error) {
      throw PulseKeyStorageException(
        'Failed to read $label Pulse DEK from secure storage.',
        errorType: error.runtimeType.toString(),
      );
    }
    if (value == null) {
      return null;
    }
    // Validate strictly without modifying or overwriting the stored value.
    decodeAndValidatePulseDek(value);
    return value;
  }

  Future<void> _writeKey(
    String key,
    String base64UrlDek, {
    required String label,
  }) async {
    decodeAndValidatePulseDek(base64UrlDek);
    try {
      await _storage.write(key: key, value: base64UrlDek);
    } catch (error) {
      throw PulseKeyStorageException(
        'Failed to persist $label Pulse DEK to secure storage.',
        errorType: error.runtimeType.toString(),
      );
    }
  }

  Future<void> _deleteKey(String key, {required String label}) async {
    try {
      await _storage.delete(key: key);
    } catch (error) {
      throw PulseKeyStorageException(
        'Failed to delete $label Pulse DEK from secure storage.',
        errorType: error.runtimeType.toString(),
      );
    }
  }
}

/// In-memory [PulseKeyStore] test double with optional fault injection.
final class InMemoryPulseKeyStore implements PulseKeyStore {
  String? _dek;
  String? _pendingDek;

  bool failOnRead;
  bool failOnWrite;
  bool failOnDelete;

  InMemoryPulseKeyStore({
    String? initialDek,
    String? initialPendingDek,
    this.failOnRead = false,
    this.failOnWrite = false,
    this.failOnDelete = false,
  }) : _dek = initialDek,
       _pendingDek = initialPendingDek;

  /// Raw stored active DEK for test assertions.
  String? get rawStoredDek => _dek;

  /// Raw stored pending DEK for test assertions.
  String? get rawStoredPendingDek => _pendingDek;

  @override
  Future<String?> readDek() async {
    if (failOnRead) {
      throw const PulseKeyStorageException(
        'Simulated secure storage read failure.',
      );
    }
    final value = _dek;
    if (value == null) {
      return null;
    }
    decodeAndValidatePulseDek(value);
    return value;
  }

  @override
  Future<void> writeDek(String base64UrlDek) async {
    if (failOnWrite) {
      throw const PulseKeyStorageException(
        'Simulated secure storage write failure.',
      );
    }
    decodeAndValidatePulseDek(base64UrlDek);
    _dek = base64UrlDek;
  }

  @override
  Future<void> deleteDek() async {
    if (failOnDelete) {
      throw const PulseKeyStorageException(
        'Simulated secure storage delete failure.',
      );
    }
    _dek = null;
  }

  @override
  Future<String?> readPendingDek() async {
    if (failOnRead) {
      throw const PulseKeyStorageException(
        'Simulated secure storage read failure.',
      );
    }
    final value = _pendingDek;
    if (value == null) {
      return null;
    }
    decodeAndValidatePulseDek(value);
    return value;
  }

  @override
  Future<void> writePendingDek(String base64UrlDek) async {
    if (failOnWrite) {
      throw const PulseKeyStorageException(
        'Simulated secure storage write failure.',
      );
    }
    decodeAndValidatePulseDek(base64UrlDek);
    _pendingDek = base64UrlDek;
  }

  @override
  Future<void> deletePendingDek() async {
    if (failOnDelete) {
      throw const PulseKeyStorageException(
        'Simulated secure storage delete failure.',
      );
    }
    _pendingDek = null;
  }
}
