/// Canonical machine-readable error codes shared across the client sync/auth
/// layer, Postgres RPCs, and Supabase Edge Functions.
abstract final class SyncErrorCode {
  static const String cloudUnavailable = 'cloud_unavailable';
  static const String networkUnavailable = 'network_unavailable';
  static const String authRequired = 'auth_required';
  static const String sessionExpired = 'session_expired';
  static const String deviceKeyNotBound = 'device_key_not_bound';
  static const String accountMerged = 'account_merged';
  static const String invalidPayload = 'invalid_payload';
  static const String unsupportedEntity = 'unsupported_entity';
  static const String ownershipViolation = 'ownership_violation';
  static const String idempotencyKeyConflict = 'idempotency_key_conflict';
  static const String signatureInvalid = 'signature_invalid';
  static const String signatureExpired = 'signature_expired';
  static const String confirmationRequired = 'confirmation_required';
  static const String syncPaused = 'sync_paused';
  static const String invalidOperation = 'invalid_operation';
  static const String batchTooLarge = 'batch_too_large';
  static const String invalidBatch = 'invalid_batch';
  static const String deviceKeyAlreadyBound = 'device_key_already_bound';
  static const String identityDerivationMismatch =
      'identity_derivation_mismatch';
  static const String noncanonicalPayload = 'noncanonical_payload';
  static const String sourceProofInvalid = 'source_proof_invalid';
  static const String tokenMissing = 'token_missing';
  static const String invalidToken = 'invalid_token';
  static const String invalidScope = 'invalid_scope';
  static const String internalError = 'internal_error';

  /// Complete set of frozen Slice 2 machine error codes.
  static const Set<String> all = <String>{
    cloudUnavailable,
    networkUnavailable,
    authRequired,
    sessionExpired,
    deviceKeyNotBound,
    accountMerged,
    invalidPayload,
    unsupportedEntity,
    ownershipViolation,
    idempotencyKeyConflict,
    signatureInvalid,
    signatureExpired,
    confirmationRequired,
    syncPaused,
    invalidOperation,
    batchTooLarge,
    invalidBatch,
    deviceKeyAlreadyBound,
    identityDerivationMismatch,
    noncanonicalPayload,
    sourceProofInvalid,
    tokenMissing,
    invalidToken,
    invalidScope,
    internalError,
  };
}

final RegExp _jwtPattern = RegExp(
  r'eyJ[A-Za-z0-9_-]*\.[A-Za-z0-9_-]*\.[A-Za-z0-9_-]*',
);
final RegExp _bearerPattern = RegExp(
  r'Bearer\s+[A-Za-z0-9._-]+',
  caseSensitive: false,
);
final RegExp _emailPattern = RegExp(
  r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
);
final RegExp _longSecretPattern = RegExp(r'[A-Za-z0-9_-]{32,}');

/// Redacts tokens, email addresses, and long key/signature/payload blobs so
/// exception `toString()` output is safe for diagnostics and logs.
String sanitizeSyncMessage(String raw) {
  var result = raw.replaceAll(_jwtPattern, '[redacted-token]');
  result = result.replaceAll(_bearerPattern, 'Bearer [redacted]');
  result = result.replaceAll(_emailPattern, '[redacted-email]');
  result = result.replaceAll(_longSecretPattern, '[redacted]');
  return result;
}

/// Typed exception for sync protocol, RPC, and Edge Function errors.
///
/// [toString] always redacts tokens, emails, seeds, and signed payloads.
class SyncException implements Exception {
  final String code;
  final String message;

  const SyncException(this.code, this.message);

  @override
  String toString() => 'SyncException($code: ${sanitizeSyncMessage(message)})';
}

/// Typed exception for Supabase authentication and session errors.
///
/// [toString] always redacts tokens, emails, seeds, and signed payloads.
class AuthException extends SyncException {
  const AuthException(super.code, super.message);

  @override
  String toString() => 'AuthException($code: ${sanitizeSyncMessage(message)})';
}

/// Thrown when a cloud operation is attempted in a build without valid
/// Supabase configuration (`CloudMode.unavailable`).
class CloudUnavailableException extends SyncException {
  const CloudUnavailableException([
    String message = 'Cloud sync is not configured in this build.',
  ]) : super(SyncErrorCode.cloudUnavailable, message);

  @override
  String toString() =>
      'CloudUnavailableException($code: ${sanitizeSyncMessage(message)})';
}
