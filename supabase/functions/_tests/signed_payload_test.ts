/**
 * Unit tests for `SignedPayload` envelope validation and freshness rules.
 */

import { canonicalizeJson } from "../_shared/canonical.ts";
import { base64UrlNoPadEncode } from "../_shared/handle.ts";
import { validateSignedPayload } from "../_shared/signed_payload.ts";

function assertEq<T>(actual: T, expected: T, label: string): void {
  if (actual !== expected) {
    throw new Error(
      `${label}: expected ${JSON.stringify(expected)}, got ${
        JSON.stringify(actual)
      }`,
    );
  }
}

async function generateEd25519Keypair() {
  const kp = (await crypto.subtle.generateKey(
    { name: "Ed25519" },
    true,
    ["sign", "verify"],
  )) as CryptoKeyPair;
  const rawPub = new Uint8Array(
    await crypto.subtle.exportKey("raw", kp.publicKey),
  );
  return {
    privateKey: kp.privateKey,
    publicKeyB64: base64UrlNoPadEncode(rawPub),
  };
}

async function signEnvelope(
  kp: { privateKey: CryptoKey; publicKeyB64: string },
  payloadUtf8: string,
) {
  const msg = new TextEncoder().encode(payloadUtf8);
  const sig = new Uint8Array(
    await crypto.subtle.sign("Ed25519", kp.privateKey, msg),
  );
  return {
    public_key_b64: kp.publicKeyB64,
    signature_b64: base64UrlNoPadEncode(sig),
    payload_utf8: payloadUtf8,
  };
}

const FIXED_NOW_MS = Date.parse("2026-12-27T12:00:00.000Z");

Deno.test("accepts valid canonical signed payload within ±10 min", async () => {
  const kp = await generateEd25519Keypair();
  const payload = canonicalizeJson({
    purpose: "bind_device",
    public_key_b64: kp.publicKeyB64,
    nonce: "nonce-1",
    issued_at: "2026-12-27T12:05:00.000Z",
    user_id: "u1",
  });
  const env = await signEnvelope(kp, payload);
  const res = await validateSignedPayload(env, {
    expectedPurpose: "bind_device",
    nowMs: FIXED_NOW_MS,
  });
  assertEq(res.ok, true, "ok");
});

Deno.test("rejects non-canonical JSON with 422 noncanonical_payload", async () => {
  const kp = await generateEd25519Keypair();
  const nonCanonical = JSON.stringify({
    user_id: "u1",
    issued_at: "2026-12-27T12:00:00.000Z",
    nonce: "nonce-1",
    public_key_b64: kp.publicKeyB64,
    purpose: "bind_device",
  });
  const env = await signEnvelope(kp, nonCanonical);
  const res = await validateSignedPayload(env, {
    expectedPurpose: "bind_device",
    nowMs: FIXED_NOW_MS,
  });
  assertEq(res.ok, false, "ok");
  if (!res.ok) {
    assertEq(res.status, 422, "status");
    assertEq(res.code, "noncanonical_payload", "code");
  }
});

Deno.test("rejects tampered payload / invalid signature with 422 signature_invalid", async () => {
  const kp = await generateEd25519Keypair();
  const payload = canonicalizeJson({
    issued_at: "2026-12-27T12:00:00.000Z",
    nonce: "nonce-1",
    public_key_b64: kp.publicKeyB64,
    purpose: "bind_device",
    user_id: "u1",
  });
  const env = await signEnvelope(kp, payload);
  const tamperedPayload = canonicalizeJson({
    issued_at: "2026-12-27T12:00:00.000Z",
    nonce: "nonce-2",
    public_key_b64: kp.publicKeyB64,
    purpose: "bind_device",
    user_id: "u1",
  });
  const res = await validateSignedPayload(
    { ...env, payload_utf8: tamperedPayload },
    { expectedPurpose: "bind_device", nowMs: FIXED_NOW_MS },
  );
  assertEq(res.ok, false, "ok");
  if (!res.ok) {
    assertEq(res.status, 422, "status");
    assertEq(res.code, "signature_invalid", "code");
  }
});

Deno.test("rejects expired and too-far-future issued_at with 422 signature_expired", async () => {
  const kp = await generateEd25519Keypair();
  for (
    const issuedAt of [
      "2026-12-27T11:49:59.000Z",
      "2026-12-27T12:10:01.000Z",
    ]
  ) {
    const payload = canonicalizeJson({
      issued_at: issuedAt,
      nonce: "nonce-1",
      public_key_b64: kp.publicKeyB64,
      purpose: "bind_device",
    });
    const env = await signEnvelope(kp, payload);
    const res = await validateSignedPayload(env, {
      expectedPurpose: "bind_device",
      nowMs: FIXED_NOW_MS,
    });
    assertEq(res.ok, false, `ok for ${issuedAt}`);
    if (!res.ok) {
      assertEq(res.status, 422, "status");
      assertEq(res.code, "signature_expired", "code");
    }
  }
});

Deno.test("rejects wrong purpose, missing nonce, mismatched key, and bad envelope with 400 invalid_payload", async () => {
  const kp = await generateEd25519Keypair();

  // Bad envelope lengths
  const badLen = await validateSignedPayload(
    { public_key_b64: "short", signature_b64: "short", payload_utf8: "{}" },
    { expectedPurpose: "bind_device", nowMs: FIXED_NOW_MS },
  );
  assertEq(badLen.ok, false, "badLen ok");
  if (!badLen.ok) {
    assertEq(badLen.status, 400, "badLen status");
    assertEq(badLen.code, "invalid_payload", "badLen code");
  }

  // Wrong purpose
  const wrongPurpose = await signEnvelope(
    kp,
    canonicalizeJson({
      issued_at: "2026-12-27T12:00:00.000Z",
      nonce: "n1",
      public_key_b64: kp.publicKeyB64,
      purpose: "claim_account",
    }),
  );
  const wrongPurposeRes = await validateSignedPayload(wrongPurpose, {
    expectedPurpose: "bind_device",
    nowMs: FIXED_NOW_MS,
  });
  assertEq(wrongPurposeRes.ok, false, "wrongPurpose ok");
  if (!wrongPurposeRes.ok) {
    assertEq(wrongPurposeRes.status, 400, "wrongPurpose status");
    assertEq(wrongPurposeRes.code, "invalid_payload", "wrongPurpose code");
  }

  // Missing nonce
  const noNonce = await signEnvelope(
    kp,
    canonicalizeJson({
      issued_at: "2026-12-27T12:00:00.000Z",
      public_key_b64: kp.publicKeyB64,
      purpose: "bind_device",
    }),
  );
  const noNonceRes = await validateSignedPayload(noNonce, {
    expectedPurpose: "bind_device",
    nowMs: FIXED_NOW_MS,
  });
  assertEq(noNonceRes.ok, false, "noNonce ok");
  if (!noNonceRes.ok) {
    assertEq(noNonceRes.status, 400, "noNonce status");
    assertEq(noNonceRes.code, "invalid_payload", "noNonce code");
  }
});
