import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../../core/crypto/handle_generator.dart';
import '../../../domain/pulse/pulse_models.dart';
import 'pulse_key_store.dart';

/// Typed exception thrown on Social Pulse encryption, decryption, or key
/// envelope failures.
///
/// Security invariant: never includes plaintext, DEK bytes, recovery secrets,
/// salts, or raw ciphertext in [message] or [toString].
class PulseCryptoException implements Exception {
  final String message;

  const PulseCryptoException(this.message);

  @override
  String toString() => 'PulseCryptoException: $message';
}

/// Thrown when unwrapping a [PulseKeyEnvelope] fails authentication-tag
/// verification (wrong recovery code or passphrase, or tampered envelope).
final class PulseWrongRecoverySecretException extends PulseCryptoException {
  const PulseWrongRecoverySecretException([
    super.message = 'Recovery secret is incorrect or envelope was modified.',
  ]);

  @override
  String toString() => 'PulseWrongRecoverySecretException: $message';
}

/// Versioned Argon2id KDF parameters stored in `pulse_key_envelopes.kdf_params_json`.
final class PulseKdfParams {
  /// Balanced OWASP-aligned mobile defaults for Argon2id (19 MiB, t=2, p=1).
  static const PulseKdfParams defaultParams = PulseKdfParams(
    memoryKib: 19456,
    iterations: 2,
    parallelism: 1,
    hashLength: kPulseDekLengthBytes,
  );

  /// Conservative upper bounds to prevent DoS / OOM from tampered envelopes.
  static const int maxMemoryKib = 262144; // 256 MiB
  static const int maxIterations = 10;
  static const int maxParallelism = 16;

  final int memoryKib;
  final int iterations;
  final int parallelism;
  final int hashLength;

  const PulseKdfParams({
    required this.memoryKib,
    required this.iterations,
    required this.parallelism,
    required this.hashLength,
  });

  /// Validates that all parameter values satisfy RFC 9106 Argon2id invariants,
  /// stay within conservative DoS bounds, and produce a 32-byte key.
  void validate() {
    if (parallelism < 1 || parallelism > maxParallelism) {
      throw const PulseCryptoException(
        'Invalid Argon2id parallelism parameter.',
      );
    }
    if (memoryKib < 8 ||
        memoryKib > maxMemoryKib ||
        memoryKib < 8 * parallelism) {
      throw const PulseCryptoException(
        'Invalid Argon2id memory_kib parameter.',
      );
    }
    if (iterations < 1 || iterations > maxIterations) {
      throw const PulseCryptoException(
        'Invalid Argon2id iterations parameter.',
      );
    }
    if (hashLength != kPulseDekLengthBytes) {
      throw const PulseCryptoException(
        'Invalid Argon2id hash_length parameter; expected 32 bytes.',
      );
    }
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'memory_kib': memoryKib,
    'iterations': iterations,
    'parallelism': parallelism,
    'hash_length': hashLength,
  };

  factory PulseKdfParams.fromJson(Map<String, Object?> json) {
    final memoryKib = json['memory_kib'];
    final iterations = json['iterations'];
    final parallelism = json['parallelism'];
    final hashLength = json['hash_length'];
    if (memoryKib is! int ||
        iterations is! int ||
        parallelism is! int ||
        hashLength is! int) {
      throw const PulseCryptoException('Invalid Argon2id kdf_params_json.');
    }
    final params = PulseKdfParams(
      memoryKib: memoryKib,
      iterations: iterations,
      parallelism: parallelism,
      hashLength: hashLength,
    );
    params.validate();
    return params;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseKdfParams &&
          other.memoryKib == memoryKib &&
          other.iterations == iterations &&
          other.parallelism == parallelism &&
          other.hashLength == hashLength);

  @override
  int get hashCode => Object.hash(memoryKib, iterations, parallelism, hashLength);
}

/// Encrypted writing body payload persisted in `pulse_writings` and sent via
/// `pulse_push`.
///
/// Canonical wire encoding:
/// - [bodyCiphertext]: unpadded base64url of `ciphertext || 16-byte GCM tag`.
/// - [bodyNonce]: unpadded base64url of the random 12-byte (96-bit) nonce.
/// - [cipherVersion]: positive integer matching the AAD version (currently `1`).
final class PulseEncryptedPayload {
  final String bodyCiphertext;
  final String bodyNonce;
  final int cipherVersion;

  const PulseEncryptedPayload({
    required this.bodyCiphertext,
    required this.bodyNonce,
    required this.cipherVersion,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseEncryptedPayload &&
          other.bodyCiphertext == bodyCiphertext &&
          other.bodyNonce == bodyNonce &&
          other.cipherVersion == cipherVersion);

  @override
  int get hashCode => Object.hash(bodyCiphertext, bodyNonce, cipherVersion);
}

/// Client-wrapped DEK envelope persisted in `pulse_key_envelopes` (ADR 009).
final class PulseKeyEnvelope {
  static const String algorithmArgon2id = 'argon2id';
  static const int currentEnvelopeVersion = 1;

  /// Unpadded base64url of `wrapped_dek_ciphertext || 16-byte GCM tag`.
  final String wrappedDekCiphertext;

  /// Unpadded base64url of the random 12-byte (96-bit) AES-GCM nonce.
  final String wrappedDekNonce;

  /// Key derivation algorithm identifier (must be `'argon2id'`).
  final String kdfAlg;

  /// Versioned Argon2id parameters stored as JSON.
  final Map<String, Object?> kdfParamsJson;

  /// Unpadded base64url of the random 16-byte KDF salt.
  final String kdfSalt;

  /// Envelope format version (currently `1`).
  final int envelopeVersion;

  const PulseKeyEnvelope({
    required this.wrappedDekCiphertext,
    required this.wrappedDekNonce,
    this.kdfAlg = algorithmArgon2id,
    required this.kdfParamsJson,
    required this.kdfSalt,
    this.envelopeVersion = currentEnvelopeVersion,
  });

  Map<String, Object?> toJson() => <String, Object?>{
    'wrapped_dek_ciphertext': wrappedDekCiphertext,
    'wrapped_dek_nonce': wrappedDekNonce,
    'kdf_alg': kdfAlg,
    'kdf_params_json': kdfParamsJson,
    'kdf_salt': kdfSalt,
    'envelope_version': envelopeVersion,
  };

  factory PulseKeyEnvelope.fromJson(Map<String, Object?> json) {
    final ciphertext = json['wrapped_dek_ciphertext'];
    final nonce = json['wrapped_dek_nonce'];
    final kdfAlg = json['kdf_alg'];
    final kdfParams = json['kdf_params_json'];
    final kdfSalt = json['kdf_salt'];
    final envelopeVersion = json['envelope_version'];
    if (ciphertext is! String ||
        nonce is! String ||
        kdfAlg is! String ||
        kdfParams is! Map ||
        kdfSalt is! String ||
        envelopeVersion is! int) {
      throw const PulseCryptoException('Invalid PulseKeyEnvelope JSON.');
    }
    return PulseKeyEnvelope(
      wrappedDekCiphertext: ciphertext,
      wrappedDekNonce: nonce,
      kdfAlg: kdfAlg,
      kdfParamsJson: <String, Object?>{
        for (final entry in kdfParams.entries)
          if (entry.key is String) entry.key as String: entry.value,
      },
      kdfSalt: kdfSalt,
      envelopeVersion: envelopeVersion,
    );
  }
}

/// Pure encryption, decryption, Argon2id key-wrapping, recovery-code
/// generation, and resumable re-encryption service for Social Pulse (ADR 009,
/// ADR 012).
///
/// Ciphertext format: AES-256-GCM with fresh random 96-bit (12-byte) nonce per
/// write and 128-bit (16-byte) authentication tag appended to the ciphertext,
/// encoded as unpadded base64url.
final class PulseEncryptionService {
  static const int currentCipherVersion = 1;
  static const int nonceLengthBytes = 12;
  static const int macLengthBytes = 16;
  static const int saltLengthBytes = 16;

  /// Unambiguous Crockford Base32 alphabet (excludes `I`, `L`, `O`, `U`).
  static const String recoveryCodeAlphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// Number of Base32 symbols in a generated recovery code (32 * 5 = 160 bits
  /// of cryptographic entropy, formatted as 8 groups of 4).
  static const int recoveryCodeSymbolCount = 32;

  static const String _envelopeAadPrefix = 'pulse_key_envelope|';

  final AesGcm _aesGcm;
  final Random _random;

  PulseEncryptionService({AesGcm? aesGcm, Random? random})
    : _aesGcm = aesGcm ?? AesGcm.with256bits(),
      _random = random ?? Random.secure();

  /// Generates a fresh cryptographically random 256-bit DEK.
  Uint8List generateDek() => _randomBytes(kPulseDekLengthBytes);

  /// Generates a high-entropy formatted recovery code (160 bits of entropy,
  /// 8 hyphenated groups of 4 unambiguous Crockford Base32 characters).
  String generateRecoveryCode() {
    final buffer = StringBuffer();
    for (var i = 0; i < recoveryCodeSymbolCount; i++) {
      if (i > 0 && i % 4 == 0) {
        buffer.write('-');
      }
      final idx = _random.nextInt(recoveryCodeAlphabet.length);
      buffer.write(recoveryCodeAlphabet[idx]);
    }
    return buffer.toString();
  }

  /// Normalizes a passphrase by trimming outer whitespace.
  ///
  /// Throws [PulseCryptoException] if the trimmed passphrase is empty.
  static String normalizePassphrase(String passphrase) {
    final trimmed = passphrase.trim();
    if (trimmed.isEmpty) {
      throw const PulseCryptoException('Recovery passphrase must not be empty.');
    }
    return trimmed;
  }

  /// Normalizes a recovery code case-insensitively and hyphen-/whitespace-
  /// insensitively into canonical uppercase Crockford Base32 characters.
  ///
  /// Throws [PulseCryptoException] if the normalized value is empty or contains
  /// characters outside the valid recovery alphabet.
  static String normalizeRecoveryCode(String recoveryCode) {
    final stripped = recoveryCode
        .trim()
        .toUpperCase()
        .replaceAll('-', '')
        .replaceAll(RegExp(r'\s+'), '');
    if (stripped.isEmpty) {
      throw const PulseCryptoException('Recovery code must not be empty.');
    }
    final normalized = StringBuffer();
    for (var i = 0; i < stripped.length; i++) {
      final ch = stripped[i];
      if (!recoveryCodeAlphabet.contains(ch)) {
        throw const PulseCryptoException(
          'Recovery code contains invalid characters.',
        );
      }
      normalized.write(ch);
    }
    return normalized.toString();
  }

  /// Encrypts [plaintext] using AES-256-GCM with a fresh random 96-bit nonce
  /// and canonical AAD `PulseAad.encode(writingId, cipherVersion)` (ADR 012,
  /// strictly excluding `author_id`).
  Future<PulseEncryptedPayload> encryptWritingBody({
    required List<int> dekBytes,
    required String writingId,
    required String plaintext,
    int cipherVersion = currentCipherVersion,
  }) async {
    _assertValidDek(dekBytes);
    final aad = _computeWritingAad(
      writingId: writingId,
      cipherVersion: cipherVersion,
    );
    final nonce = _randomBytes(nonceLengthBytes);
    final secretKey = SecretKey(dekBytes);

    final secretBox = await _aesGcm.encrypt(
      utf8.encode(plaintext),
      secretKey: secretKey,
      nonce: nonce,
      aad: aad,
    );

    final combined = Uint8List(
      secretBox.cipherText.length + secretBox.mac.bytes.length,
    );
    combined.setRange(0, secretBox.cipherText.length, secretBox.cipherText);
    combined.setRange(
      secretBox.cipherText.length,
      combined.length,
      secretBox.mac.bytes,
    );

    return PulseEncryptedPayload(
      bodyCiphertext: base64UrlNoPadEncode(combined),
      bodyNonce: base64UrlNoPadEncode(nonce),
      cipherVersion: cipherVersion,
    );
  }

  /// Decrypts [bodyCiphertext] + [bodyNonce] using AES-256-GCM, verifying the
  /// 128-bit auth tag and exact [PulseAad] binding.
  ///
  /// Throws [PulseCryptoException] without leaking plaintext or key material on
  /// wrong key, wrong AAD, tampered ciphertext/tag, or malformed encoding.
  Future<String> decryptWritingBody({
    required List<int> dekBytes,
    required String writingId,
    required int cipherVersion,
    required String bodyCiphertext,
    required String bodyNonce,
  }) async {
    _assertValidDek(dekBytes);
    final aad = _computeWritingAad(
      writingId: writingId,
      cipherVersion: cipherVersion,
    );
    final nonce = _decodeCanonicalBase64Url(
      bodyNonce,
      expectedLabel: 'nonce',
      exactLength: nonceLengthBytes,
    );
    final combined = _decodeCanonicalBase64Url(
      bodyCiphertext,
      expectedLabel: 'ciphertext',
      minLength: macLengthBytes,
    );

    final splitIndex = combined.length - macLengthBytes;
    final cipherBytes = combined.sublist(0, splitIndex);
    final macBytes = combined.sublist(splitIndex);

    final secretBox = SecretBox(cipherBytes, nonce: nonce, mac: Mac(macBytes));

    final List<int> clearBytes;
    try {
      clearBytes = await _aesGcm.decrypt(
        secretBox,
        secretKey: SecretKey(dekBytes),
        aad: aad,
      );
    } on SecretBoxAuthenticationError {
      throw const PulseCryptoException(
        'Failed to decrypt writing body: authentication failed.',
      );
    } catch (_) {
      throw const PulseCryptoException('Failed to decrypt writing body.');
    }

    try {
      return utf8.decode(clearBytes);
    } on FormatException {
      throw const PulseCryptoException(
        'Decrypted writing body is not valid UTF-8.',
      );
    }
  }

  /// Pure resumable re-encryption primitive for ADR 012 key-conflict recovery.
  ///
  /// Decrypts the writing body under [oldDek] and re-encrypts it under [newDek]
  /// with a **fresh random 96-bit nonce** and the same `PulseAad`.
  Future<PulseEncryptedPayload> reencryptWritingBody({
    required List<int> oldDek,
    required List<int> newDek,
    required String writingId,
    required int cipherVersion,
    required String bodyCiphertext,
    required String bodyNonce,
  }) async {
    _assertValidDek(oldDek);
    _assertValidDek(newDek);
    final plaintext = await decryptWritingBody(
      dekBytes: oldDek,
      writingId: writingId,
      cipherVersion: cipherVersion,
      bodyCiphertext: bodyCiphertext,
      bodyNonce: bodyNonce,
    );
    return encryptWritingBody(
      dekBytes: newDek,
      writingId: writingId,
      plaintext: plaintext,
      cipherVersion: cipherVersion,
    );
  }

  /// Wraps [dekBytes] using an Argon2id-derived key from [secret] and returns a
  /// versioned [PulseKeyEnvelope] safe to store in `pulse_key_envelopes`.
  ///
  /// Set [isRecoveryCode] to `true` when [secret] is a generated recovery code
  /// so case-/hyphen-insensitive canonicalization is applied before Argon2id.
  Future<PulseKeyEnvelope> wrapDek({
    required List<int> dekBytes,
    required String secret,
    PulseKdfParams kdfParams = PulseKdfParams.defaultParams,
    bool isRecoveryCode = false,
  }) async {
    _assertValidDek(dekBytes);
    kdfParams.validate();

    final normalizedSecret = isRecoveryCode
        ? normalizeRecoveryCode(secret)
        : normalizePassphrase(secret);

    final salt = _randomBytes(saltLengthBytes);
    final nonce = _randomBytes(nonceLengthBytes);
    final kek = await _deriveKek(
      normalizedSecret: normalizedSecret,
      salt: salt,
      params: kdfParams,
    );
    final aad = _computeEnvelopeAad(PulseKeyEnvelope.currentEnvelopeVersion);

    final secretBox = await _aesGcm.encrypt(
      dekBytes,
      secretKey: kek,
      nonce: nonce,
      aad: aad,
    );

    final combined = Uint8List(
      secretBox.cipherText.length + secretBox.mac.bytes.length,
    );
    combined.setRange(0, secretBox.cipherText.length, secretBox.cipherText);
    combined.setRange(
      secretBox.cipherText.length,
      combined.length,
      secretBox.mac.bytes,
    );

    return PulseKeyEnvelope(
      wrappedDekCiphertext: base64UrlNoPadEncode(combined),
      wrappedDekNonce: base64UrlNoPadEncode(nonce),
      kdfAlg: PulseKeyEnvelope.algorithmArgon2id,
      kdfParamsJson: kdfParams.toJson(),
      kdfSalt: base64UrlNoPadEncode(salt),
      envelopeVersion: PulseKeyEnvelope.currentEnvelopeVersion,
    );
  }

  /// Unwraps and returns the raw 32-byte DEK from [envelope] using [secret].
  ///
  /// Throws [PulseWrongRecoverySecretException] if authentication fails (wrong
  /// passphrase/recovery code or tampered envelope). Throws
  /// [PulseCryptoException] for unsupported algorithms, malformed parameters,
  /// or invalid base64url fields.
  Future<Uint8List> unwrapDek({
    required PulseKeyEnvelope envelope,
    required String secret,
    bool isRecoveryCode = false,
  }) async {
    if (envelope.envelopeVersion != PulseKeyEnvelope.currentEnvelopeVersion) {
      throw const PulseCryptoException(
        'Unsupported key envelope version.',
      );
    }
    if (envelope.kdfAlg != PulseKeyEnvelope.algorithmArgon2id) {
      throw const PulseCryptoException('Unsupported key derivation algorithm.');
    }

    final kdfParams = PulseKdfParams.fromJson(envelope.kdfParamsJson);
    final salt = _decodeCanonicalBase64Url(
      envelope.kdfSalt,
      expectedLabel: 'salt',
      exactLength: saltLengthBytes,
    );
    final nonce = _decodeCanonicalBase64Url(
      envelope.wrappedDekNonce,
      expectedLabel: 'wrapped DEK nonce',
      exactLength: nonceLengthBytes,
    );
    final combined = _decodeCanonicalBase64Url(
      envelope.wrappedDekCiphertext,
      expectedLabel: 'wrapped DEK ciphertext',
      exactLength: macLengthBytes + kPulseDekLengthBytes,
    );

    final normalizedSecret = isRecoveryCode
        ? normalizeRecoveryCode(secret)
        : normalizePassphrase(secret);

    final kek = await _deriveKek(
      normalizedSecret: normalizedSecret,
      salt: salt,
      params: kdfParams,
    );
    final aad = _computeEnvelopeAad(envelope.envelopeVersion);

    final splitIndex = combined.length - macLengthBytes;
    final cipherBytes = combined.sublist(0, splitIndex);
    final macBytes = combined.sublist(splitIndex);

    final List<int> dekBytes;
    try {
      dekBytes = await _aesGcm.decrypt(
        SecretBox(cipherBytes, nonce: nonce, mac: Mac(macBytes)),
        secretKey: kek,
        aad: aad,
      );
    } on SecretBoxAuthenticationError {
      throw const PulseWrongRecoverySecretException();
    } catch (_) {
      throw const PulseCryptoException('Failed to unwrap key envelope.');
    }

    if (dekBytes.length != kPulseDekLengthBytes) {
      throw const PulseCryptoException(
        'Unwrapped DEK must be exactly 32 bytes.',
      );
    }
    return Uint8List.fromList(dekBytes);
  }

  Future<SecretKey> _deriveKek({
    required String normalizedSecret,
    required List<int> salt,
    required PulseKdfParams params,
  }) {
    final kdf = Argon2id(
      memory: params.memoryKib,
      iterations: params.iterations,
      parallelism: params.parallelism,
      hashLength: params.hashLength,
    );
    return kdf.deriveKeyFromPassword(password: normalizedSecret, nonce: salt);
  }

  Uint8List _computeWritingAad({
    required String writingId,
    required int cipherVersion,
  }) {
    try {
      return PulseAad.encode(
        writingId: writingId,
        cipherVersion: cipherVersion,
      );
    } on PulseException {
      throw const PulseCryptoException(
        'Invalid writing_id or cipher_version for Pulse AAD.',
      );
    }
  }

  Uint8List _computeEnvelopeAad(int envelopeVersion) {
    return Uint8List.fromList(
      utf8.encode('$_envelopeAadPrefix$envelopeVersion'),
    );
  }

  void _assertValidDek(List<int> dekBytes) {
    if (dekBytes.length != kPulseDekLengthBytes) {
      throw const PulseCryptoException('Pulse DEK must be exactly 32 bytes.');
    }
  }

  Uint8List _decodeCanonicalBase64Url(
    String value, {
    required String expectedLabel,
    int? exactLength,
    int? minLength,
  }) {
    final Uint8List bytes;
    try {
      bytes = base64UrlNoPadDecode(value);
    } on FormatException {
      throw PulseCryptoException(
        'Malformed base64url $expectedLabel.',
      );
    }
    if (base64UrlNoPadEncode(bytes) != value) {
      throw PulseCryptoException(
        'Non-canonical base64url $expectedLabel.',
      );
    }
    if (exactLength != null && bytes.length != exactLength) {
      throw PulseCryptoException(
        'Invalid $expectedLabel length; expected $exactLength bytes.',
      );
    }
    if (minLength != null && bytes.length < minLength) {
      throw PulseCryptoException(
        'Invalid $expectedLabel length; must be at least $minLength bytes.',
      );
    }
    return bytes;
  }

  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }
}
