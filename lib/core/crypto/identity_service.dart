import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';

import '../clock/local_date_clock.dart';
import '../database/app_database.dart';
import 'handle_generator.dart';
import 'secure_key_store.dart';

export 'secure_key_store.dart'
    show
        FlutterSecureKeyStore,
        IdentityStorageException,
        InMemorySecureKeyStore,
        SecureKeyStore;

/// Public metadata for the device-bound zero-PII anonymous identity.
///
/// Never contains the Ed25519 private key seed.
final class AnonymousIdentity {
  final String anonymousId;
  final String publicKeyB64;
  final String publicKeyFingerprint;
  final String displayHandle;
  final DateTime? disclosureAcknowledgedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AnonymousIdentity({
    required this.anonymousId,
    required this.publicKeyB64,
    required this.publicKeyFingerprint,
    required this.displayHandle,
    required this.disclosureAcknowledgedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Whether the user has explicitly accepted the Device-Loss Disclosure Gate.
  bool get isDisclosureAcknowledged => disclosureAcknowledgedAt != null;

  @override
  bool operator ==(Object other) =>
      other is AnonymousIdentity &&
      other.anonymousId == anonymousId &&
      other.publicKeyB64 == publicKeyB64 &&
      other.publicKeyFingerprint == publicKeyFingerprint &&
      other.displayHandle == displayHandle &&
      other.disclosureAcknowledgedAt == disclosureAcknowledgedAt &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    anonymousId,
    publicKeyB64,
    publicKeyFingerprint,
    displayHandle,
    disclosureAcknowledgedAt,
    createdAt,
    updatedAt,
  );

  @override
  String toString() =>
      'AnonymousIdentity(anonymousId: $anonymousId, '
      'displayHandle: $displayHandle, '
      'fingerprint: $publicKeyFingerprint, '
      'acknowledged: $isDisclosureAcknowledged)';
}

/// Canonical JSON payload together with its Ed25519 public key and detached
/// signature (Slice 2 Claim Account contract).
final class SignedPayload {
  /// Base64url-encoded (no padding) 32-byte Ed25519 public key.
  final String publicKeyB64;

  /// Base64url-encoded (no padding) 64-byte Ed25519 signature over
  /// `utf8.encode(payloadUtf8)`.
  final String signatureB64;

  /// Compact UTF-8 JSON with all nested object keys sorted lexicographically.
  final String payloadUtf8;

  const SignedPayload({
    required this.publicKeyB64,
    required this.signatureB64,
    required this.payloadUtf8,
  });

  @override
  bool operator ==(Object other) =>
      other is SignedPayload &&
      other.publicKeyB64 == publicKeyB64 &&
      other.signatureB64 == signatureB64 &&
      other.payloadUtf8 == payloadUtf8;

  @override
  int get hashCode => Object.hash(publicKeyB64, signatureB64, payloadUtf8);
}

/// Serializes [payload] as compact UTF-8 JSON with all map keys sorted
/// recursively in lexicographical order.
String canonicalizeJson(Map<String, Object?> payload) {
  return jsonEncode(_canonicalizeValue(payload));
}

Object? _canonicalizeValue(Object? value) {
  if (value is Map) {
    final entries = <MapEntry<String, Object?>>[];
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) {
        throw ArgumentError.value(
          key,
          'payload',
          'Canonical JSON objects require String keys.',
        );
      }
      entries.add(
        MapEntry<String, Object?>(key, _canonicalizeValue(entry.value)),
      );
    }
    entries.sort((a, b) => a.key.compareTo(b.key));
    return <String, Object?>{
      for (final entry in entries) entry.key: entry.value,
    };
  }
  if (value is List) {
    return value.map(_canonicalizeValue).toList(growable: false);
  }
  return value;
}

/// Manages the local device-bound Ed25519 anonymous identity, its SQLite
/// `identity_profile` projection, Device-Loss Disclosure acknowledgment, and
/// canonical JSON signing/verification.
final class IdentityService {
  static const String localProfileId = 'local';

  final AppDatabase _db;
  final SecureKeyStore _keyStore;
  final LocalDateClock _clock;
  final Ed25519 _ed25519;

  Future<SimpleKeyPair>? _inFlightKeyPair;
  Future<AnonymousIdentity>? _inFlightEnsureIdentity;

  IdentityService({
    required AppDatabase database,
    required this._keyStore,
    required this._clock,
    Ed25519? ed25519,
  }) : _db = database,
       _ed25519 = ed25519 ?? Ed25519();

  /// Loads the existing Ed25519 seed from [SecureKeyStore] or generates and
  /// stores a new one, then reconciles the singleton `identity_profile` row.
  ///
  /// Concurrent calls are coalesced so first-launch callers never race to
  /// overwrite the keypair or conflict on the singleton DB row.
  ///
  /// Throws [IdentityStorageException] if OS secure storage fails or contains
  /// a malformed seed.
  Future<AnonymousIdentity> ensureIdentity() {
    final inFlight = _inFlightEnsureIdentity;
    if (inFlight != null) {
      return inFlight;
    }
    late final Future<AnonymousIdentity> future;
    future = _runEnsureIdentity(() {
      if (identical(_inFlightEnsureIdentity, future)) {
        _inFlightEnsureIdentity = null;
      }
    });
    _inFlightEnsureIdentity = future;
    return future;
  }

  Future<AnonymousIdentity> _runEnsureIdentity(
    void Function() onSettled,
  ) async {
    try {
      return await _ensureIdentityInternal();
    } finally {
      onSettled();
    }
  }

  Future<AnonymousIdentity> _ensureIdentityInternal() async {
    final keyPair = await _loadOrCreateKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    final derived = await IdentityHandleGenerator.derive(publicKey.bytes);

    return _db.transaction(() async {
      final existing = await (_db.select(
        _db.identityProfiles,
      )..where((tbl) => tbl.id.equals(localProfileId))).getSingleOrNull();

      if (existing == null) {
        final now = _clock.nowUtc();
        final nowIso = now.toIso8601String();
        await _db
            .into(_db.identityProfiles)
            .insert(
              IdentityProfilesCompanion.insert(
                id: localProfileId,
                anonymousId: derived.anonymousId,
                publicKeyB64: derived.publicKeyB64,
                publicKeyFingerprint: derived.publicKeyFingerprint,
                displayHandle: derived.displayHandle,
                disclosureAcknowledgedAt: const Value<String?>(null),
                createdAt: nowIso,
                updatedAt: nowIso,
              ),
            );
        return AnonymousIdentity(
          anonymousId: derived.anonymousId,
          publicKeyB64: derived.publicKeyB64,
          publicKeyFingerprint: derived.publicKeyFingerprint,
          displayHandle: derived.displayHandle,
          disclosureAcknowledgedAt: null,
          createdAt: now,
          updatedAt: now,
        );
      }

      final sameKey = existing.publicKeyB64 == derived.publicKeyB64;
      final needsReconciliation =
          !sameKey ||
          existing.anonymousId != derived.anonymousId ||
          existing.publicKeyFingerprint != derived.publicKeyFingerprint ||
          existing.displayHandle != derived.displayHandle;

      if (!needsReconciliation) {
        return _fromRow(existing);
      }

      // Reconcile metadata from the authoritative keypair without regenerating
      // the key. If the public key itself changed, reset disclosure so the user
      // explicitly acknowledges device-loss terms for the new identity.
      final now = _clock.nowUtc();
      final nowIso = now.toIso8601String();
      final preservedDisclosureIso = sameKey
          ? existing.disclosureAcknowledgedAt
          : null;

      await (_db.update(
        _db.identityProfiles,
      )..where((tbl) => tbl.id.equals(localProfileId))).write(
        IdentityProfilesCompanion(
          anonymousId: Value(derived.anonymousId),
          publicKeyB64: Value(derived.publicKeyB64),
          publicKeyFingerprint: Value(derived.publicKeyFingerprint),
          displayHandle: Value(derived.displayHandle),
          disclosureAcknowledgedAt: Value(preservedDisclosureIso),
          updatedAt: Value(nowIso),
        ),
      );

      return AnonymousIdentity(
        anonymousId: derived.anonymousId,
        publicKeyB64: derived.publicKeyB64,
        publicKeyFingerprint: derived.publicKeyFingerprint,
        displayHandle: derived.displayHandle,
        disclosureAcknowledgedAt: preservedDisclosureIso == null
            ? null
            : DateTime.parse(preservedDisclosureIso).toUtc(),
        createdAt: DateTime.parse(existing.createdAt).toUtc(),
        updatedAt: now,
      );
    });
  }

  /// Records the user's explicit acceptance of the Device-Loss Disclosure Gate.
  Future<AnonymousIdentity> acknowledgeDeviceLossDisclosure() async {
    final current = await ensureIdentity();
    final now = _clock.nowUtc();
    final nowIso = now.toIso8601String();

    await (_db.update(
      _db.identityProfiles,
    )..where((tbl) => tbl.id.equals(localProfileId))).write(
      IdentityProfilesCompanion(
        disclosureAcknowledgedAt: Value(nowIso),
        updatedAt: Value(nowIso),
      ),
    );

    return AnonymousIdentity(
      anonymousId: current.anonymousId,
      publicKeyB64: current.publicKeyB64,
      publicKeyFingerprint: current.publicKeyFingerprint,
      displayHandle: current.displayHandle,
      disclosureAcknowledgedAt: now,
      createdAt: current.createdAt,
      updatedAt: now,
    );
  }

  /// Canonicalizes [payload] (recursive lexicographical key sort, compact
  /// UTF-8 JSON) and signs its UTF-8 bytes with the persisted device identity.
  /// This reuses or reconciles the secure-storage seed rather than creating an
  /// alternate signer.
  Future<SignedPayload> signCanonicalPayload(
    Map<String, Object?> payload,
  ) async {
    await ensureIdentity();
    final keyPair = await _loadOrCreateKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    final payloadUtf8 = canonicalizeJson(payload);
    final messageBytes = utf8.encode(payloadUtf8);
    final signature = await _ed25519.sign(messageBytes, keyPair: keyPair);

    return SignedPayload(
      publicKeyB64: base64UrlNoPadEncode(publicKey.bytes),
      signatureB64: base64UrlNoPadEncode(signature.bytes),
      payloadUtf8: payloadUtf8,
    );
  }

  /// Verifies [signed.signatureB64] over `utf8.encode(signed.payloadUtf8)`
  /// using [signed.publicKeyB64].
  ///
  /// Returns `false` for invalid base64, invalid key/signature lengths, or
  /// tampered payloads/signatures; never throws on verification mismatch.
  Future<bool> verifyCanonicalPayload(SignedPayload signed) async {
    try {
      final publicKeyBytes = base64UrlNoPadDecode(signed.publicKeyB64);
      final signatureBytes = base64UrlNoPadDecode(signed.signatureB64);

      if (publicKeyBytes.length != 32 || signatureBytes.length != 64) {
        return false;
      }

      final publicKey = SimplePublicKey(
        publicKeyBytes,
        type: KeyPairType.ed25519,
      );
      final signature = Signature(signatureBytes, publicKey: publicKey);

      return await _ed25519.verify(
        utf8.encode(signed.payloadUtf8),
        signature: signature,
      );
    } catch (_) {
      return false;
    }
  }

  Future<SimpleKeyPair> _loadOrCreateKeyPair() {
    final inFlight = _inFlightKeyPair;
    if (inFlight != null) {
      return inFlight;
    }
    late final Future<SimpleKeyPair> future;
    future = _runLoadOrCreateKeyPair(() {
      if (identical(_inFlightKeyPair, future)) {
        _inFlightKeyPair = null;
      }
    });
    _inFlightKeyPair = future;
    return future;
  }

  Future<SimpleKeyPair> _runLoadOrCreateKeyPair(
    void Function() onSettled,
  ) async {
    try {
      return await _loadOrCreateKeyPairInternal();
    } finally {
      onSettled();
    }
  }

  Future<SimpleKeyPair> _loadOrCreateKeyPairInternal() async {
    final String? storedSeed;
    try {
      storedSeed = await _keyStore.readSeed();
    } on IdentityStorageException {
      rethrow;
    } catch (error) {
      throw IdentityStorageException(
        'Unexpected error reading identity seed.',
        cause: error,
      );
    }

    if (storedSeed == null) {
      final generated = await _ed25519.newKeyPair();
      final seedBytes = await generated.extractPrivateKeyBytes();
      final seedB64 = base64UrlNoPadEncode(seedBytes);
      try {
        await _keyStore.writeSeed(seedB64);
      } on IdentityStorageException {
        rethrow;
      } catch (error) {
        throw IdentityStorageException(
          'Unexpected error persisting identity seed.',
          cause: error,
        );
      }
      return generated;
    }

    final List<int> seedBytes;
    try {
      seedBytes = base64UrlNoPadDecode(storedSeed);
    } on FormatException {
      // Never attach FormatException as `cause`: its `toString()` includes
      // `source`, which would leak raw stored seed material.
      throw const IdentityStorageException(
        'Stored identity seed is not valid base64url.',
      );
    }

    if (seedBytes.length != 32) {
      throw const IdentityStorageException(
        'Stored identity seed must be exactly 32 bytes.',
      );
    }

    return _ed25519.newKeyPairFromSeed(seedBytes);
  }

  AnonymousIdentity _fromRow(IdentityProfileRow row) {
    return AnonymousIdentity(
      anonymousId: row.anonymousId,
      publicKeyB64: row.publicKeyB64,
      publicKeyFingerprint: row.publicKeyFingerprint,
      displayHandle: row.displayHandle,
      disclosureAcknowledgedAt: row.disclosureAcknowledgedAt == null
          ? null
          : DateTime.parse(row.disclosureAcknowledgedAt!).toUtc(),
      createdAt: DateTime.parse(row.createdAt).toUtc(),
      updatedAt: DateTime.parse(row.updatedAt).toUtc(),
    );
  }
}
