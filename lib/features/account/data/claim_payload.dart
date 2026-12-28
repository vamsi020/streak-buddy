import '../../../core/crypto/identity_service.dart' as crypto;
import '../../sync/data/sync_transport.dart';

/// Builds the canonical payload map for `POST /functions/v1/bind-device-identity`.
///
/// Exact contract keys (sorted lexicographically by [crypto.canonicalizeJson]):
/// `anonymous_id`, `display_handle`, `issued_at`, `nonce`, `public_key_b64`,
/// `public_key_fingerprint`, `purpose`, `user_id`.
Map<String, Object?> buildBindDevicePayload({
  required String userId,
  required crypto.AnonymousIdentity identity,
  required String nonce,
  required DateTime issuedAt,
}) {
  return <String, Object?>{
    'anonymous_id': identity.anonymousId,
    'display_handle': identity.displayHandle,
    'issued_at': issuedAt.toUtc().toIso8601String(),
    'nonce': nonce,
    'public_key_b64': identity.publicKeyB64,
    'public_key_fingerprint': identity.publicKeyFingerprint,
    'purpose': 'bind_device',
    'user_id': userId,
  };
}

/// Builds the canonical payload map for `POST /functions/v1/claim-account`.
///
/// Exact contract keys (sorted lexicographically by [crypto.canonicalizeJson]):
/// `idempotency_key`, `issued_at`, `nonce`, `public_key_b64`, `purpose`,
/// `source_user_id`, `target_user_id`.
Map<String, Object?> buildClaimAccountPayload({
  required String idempotencyKey,
  required String? sourceUserId,
  required String targetUserId,
  required String publicKeyB64,
  required String nonce,
  required DateTime issuedAt,
}) {
  return <String, Object?>{
    'idempotency_key': idempotencyKey,
    'issued_at': issuedAt.toUtc().toIso8601String(),
    'nonce': nonce,
    'public_key_b64': publicKeyB64,
    'purpose': 'claim_account',
    'source_user_id': sourceUserId,
    'target_user_id': targetUserId,
  };
}

/// Converts a signed envelope from [crypto.IdentityService] into the transport
/// [SignedPayload] DTO without exposing or mutating payload bytes.
SignedPayload toTransportSignedPayload(crypto.SignedPayload signed) {
  return SignedPayload(
    publicKeyB64: signed.publicKeyB64,
    signatureB64: signed.signatureB64,
    payloadUtf8: signed.payloadUtf8,
  );
}

/// Builds and Ed25519-signs a `bind_device` canonical payload using
/// [identityService].
Future<SignedPayload> signBindDevicePayload({
  required crypto.IdentityService identityService,
  required String userId,
  required crypto.AnonymousIdentity identity,
  required String nonce,
  required DateTime issuedAt,
}) async {
  final payload = buildBindDevicePayload(
    userId: userId,
    identity: identity,
    nonce: nonce,
    issuedAt: issuedAt,
  );
  final signed = await identityService.signCanonicalPayload(payload);
  return toTransportSignedPayload(signed);
}

/// Builds and Ed25519-signs a `claim_account` canonical payload using
/// [identityService].
Future<SignedPayload> signClaimAccountPayload({
  required crypto.IdentityService identityService,
  required String idempotencyKey,
  required String? sourceUserId,
  required String targetUserId,
  required String publicKeyB64,
  required String nonce,
  required DateTime issuedAt,
}) async {
  final payload = buildClaimAccountPayload(
    idempotencyKey: idempotencyKey,
    sourceUserId: sourceUserId,
    targetUserId: targetUserId,
    publicKeyB64: publicKeyB64,
    nonce: nonce,
    issuedAt: issuedAt,
  );
  final signed = await identityService.signCanonicalPayload(payload);
  return toTransportSignedPayload(signed);
}
