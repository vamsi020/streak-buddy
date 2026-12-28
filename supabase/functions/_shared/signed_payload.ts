/**
 * Ed25519 Web Crypto verification and `SignedPayload` envelope validation.
 *
 * Enforces the Slice 2 wire contract:
 *   - `public_key_b64`: 43-char unpadded base64url (32-byte Ed25519 public key)
 *   - `signature_b64`: 86-char unpadded base64url (64-byte Ed25519 signature)
 *   - `payload_utf8`: exact compact canonical UTF-8 JSON object string
 *   - Ed25519 signature verified over exact UTF-8 bytes of `payload_utf8`
 *   - `issued_at` freshness within ±10 minutes UTC
 *   - Required `purpose`, `nonce`, and matching `public_key_b64`
 */

import { canonicalizeJson, isPlainObject } from "./canonical.ts";
import { base64UrlNoPadDecode } from "./handle.ts";

export const MAX_ISSUED_AT_SKEW_MS = 10 * 60 * 1000;
const PUBLIC_KEY_B64_LENGTH = 43;
const SIGNATURE_B64_LENGTH = 86;
const MAX_NONCE_LENGTH = 128;

const ISO_UTC_RE =
  /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/;

export interface SignedPayloadEnvelope {
  public_key_b64: string;
  signature_b64: string;
  payload_utf8: string;
}

export interface SignedPayloadOk {
  ok: true;
  envelope: SignedPayloadEnvelope;
  payload: Record<string, unknown>;
  publicKeyBytes: Uint8Array;
}

export interface SignedPayloadErr {
  ok: false;
  status: 400 | 422;
  code:
    | "invalid_payload"
    | "noncanonical_payload"
    | "signature_invalid"
    | "signature_expired";
  message: string;
}

export type SignedPayloadValidationResult = SignedPayloadOk | SignedPayloadErr;

/**
 * Verifies a detached 64-byte Ed25519 signature over `messageBytes` using the
 * raw 32-byte Ed25519 public key via Web Crypto. Never throws on malformed or
 * mismatched crypto inputs.
 */
export async function verifyEd25519Signature(
  publicKeyBytes: Uint8Array,
  signatureBytes: Uint8Array,
  messageBytes: Uint8Array,
): Promise<boolean> {
  if (publicKeyBytes.length !== 32 || signatureBytes.length !== 64) {
    return false;
  }
  try {
    const keyCopy = new Uint8Array(publicKeyBytes);
    const sigCopy = new Uint8Array(signatureBytes);
    const msgCopy = new Uint8Array(messageBytes);
    const cryptoKey = await crypto.subtle.importKey(
      "raw",
      keyCopy,
      { name: "Ed25519" },
      false,
      ["verify"],
    );
    return await crypto.subtle.verify("Ed25519", cryptoKey, sigCopy, msgCopy);
  } catch {
    return false;
  }
}

/**
 * Validates a `SignedPayload` envelope and verifies its canonicality, Ed25519
 * signature, required fields, purpose, and `issued_at` freshness window.
 */
export async function validateSignedPayload(
  raw: unknown,
  options: { expectedPurpose: string; nowMs?: number },
): Promise<SignedPayloadValidationResult> {
  if (!isPlainObject(raw)) {
    return {
      ok: false,
      status: 400,
      code: "invalid_payload",
      message: "Signed payload envelope must be an object.",
    };
  }

  const publicKeyB64 = raw.public_key_b64;
  const signatureB64 = raw.signature_b64;
  const payloadUtf8 = raw.payload_utf8;

  if (
    typeof publicKeyB64 !== "string" ||
    publicKeyB64.length !== PUBLIC_KEY_B64_LENGTH ||
    typeof signatureB64 !== "string" ||
    signatureB64.length !== SIGNATURE_B64_LENGTH ||
    typeof payloadUtf8 !== "string" ||
    payloadUtf8.length === 0
  ) {
    return {
      ok: false,
      status: 400,
      code: "invalid_payload",
      message:
        "Signed payload envelope requires 43-char public_key_b64, 86-char signature_b64, and non-empty payload_utf8.",
    };
  }

  let publicKeyBytes: Uint8Array;
  let signatureBytes: Uint8Array;
  try {
    publicKeyBytes = base64UrlNoPadDecode(publicKeyB64);
    signatureBytes = base64UrlNoPadDecode(signatureB64);
  } catch {
    return {
      ok: false,
      status: 400,
      code: "invalid_payload",
      message: "Invalid base64url encoding in signed payload envelope.",
    };
  }

  if (publicKeyBytes.length !== 32 || signatureBytes.length !== 64) {
    return {
      ok: false,
      status: 400,
      code: "invalid_payload",
      message: "Decoded Ed25519 key or signature has invalid length.",
    };
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(payloadUtf8);
  } catch {
    return {
      ok: false,
      status: 400,
      code: "invalid_payload",
      message: "payload_utf8 is not valid JSON.",
    };
  }

  if (!isPlainObject(parsed)) {
    return {
      ok: false,
      status: 400,
      code: "invalid_payload",
      message: "payload_utf8 must decode to a JSON object.",
    };
  }

  let recanonical: string;
  try {
    recanonical = canonicalizeJson(parsed);
  } catch {
    return {
      ok: false,
      status: 422,
      code: "noncanonical_payload",
      message: "Signed payload contains non-canonical JSON values.",
    };
  }

  if (recanonical !== payloadUtf8) {
    return {
      ok: false,
      status: 422,
      code: "noncanonical_payload",
      message: "Signed payload JSON is not in canonical form.",
    };
  }

  const messageBytes = new TextEncoder().encode(payloadUtf8);
  const validSig = await verifyEd25519Signature(
    publicKeyBytes,
    signatureBytes,
    messageBytes,
  );
  if (!validSig) {
    return {
      ok: false,
      status: 422,
      code: "signature_invalid",
      message: "Ed25519 signature verification failed.",
    };
  }

  if (parsed.purpose !== options.expectedPurpose) {
    return {
      ok: false,
      status: 400,
      code: "invalid_payload",
      message: "Signed payload purpose does not match this endpoint.",
    };
  }

  if (parsed.public_key_b64 !== publicKeyB64) {
    return {
      ok: false,
      status: 400,
      code: "invalid_payload",
      message: "Signed payload public_key_b64 does not match envelope key.",
    };
  }

  if (
    typeof parsed.nonce !== "string" ||
    parsed.nonce.trim().length === 0 ||
    parsed.nonce.length > MAX_NONCE_LENGTH
  ) {
    return {
      ok: false,
      status: 400,
      code: "invalid_payload",
      message: "Signed payload requires a non-empty nonce.",
    };
  }

  const issuedAt = parsed.issued_at;
  if (typeof issuedAt !== "string" || !ISO_UTC_RE.test(issuedAt)) {
    return {
      ok: false,
      status: 400,
      code: "invalid_payload",
      message: "Signed payload requires a valid ISO-8601 issued_at timestamp.",
    };
  }

  const issuedAtMs = Date.parse(issuedAt);
  if (!Number.isFinite(issuedAtMs)) {
    return {
      ok: false,
      status: 400,
      code: "invalid_payload",
      message: "Signed payload issued_at timestamp could not be parsed.",
    };
  }

  const nowMs = options.nowMs ?? Date.now();
  if (Math.abs(issuedAtMs - nowMs) > MAX_ISSUED_AT_SKEW_MS) {
    return {
      ok: false,
      status: 422,
      code: "signature_expired",
      message: "Signed payload issued_at is outside the allowed 10-minute window.",
    };
  }

  return {
    ok: true,
    envelope: {
      public_key_b64: publicKeyB64,
      signature_b64: signatureB64,
      payload_utf8: payloadUtf8,
    },
    payload: parsed,
    publicKeyBytes,
  };
}
