/**
 * Byte-for-byte parity tests against `test/fixtures/crypto_parity_vectors.json`
 * shared with the Dart test suite.
 */

import { canonicalizeJson } from "../_shared/canonical.ts";
import {
  ADJECTIVES,
  base64UrlNoPadDecode,
  base64UrlNoPadEncode,
  derivePublicIdentityFromB64,
  NOUNS,
} from "../_shared/handle.ts";
import { verifyEd25519Signature } from "../_shared/signed_payload.ts";

function assertEq<T>(actual: T, expected: T, label: string): void {
  if (actual !== expected) {
    throw new Error(
      `${label}: expected ${JSON.stringify(expected)}, got ${
        JSON.stringify(actual)
      }`,
    );
  }
}

function assertThrows(fn: () => unknown, label: string): void {
  try {
    fn();
  } catch {
    return;
  }
  throw new Error(`${label}: expected function to throw`);
}

interface ParityIdentityVector {
  name: string;
  seed_b64: string;
  public_key_b64: string;
  anonymous_id: string;
  public_key_fingerprint: string;
  display_handle: string;
}

interface ParitySignedVector {
  name: string;
  public_key_b64: string;
  payload_input: Record<string, unknown>;
  payload_utf8: string;
  signature_b64: string;
}

interface ParityFixture {
  version: number;
  identities: ParityIdentityVector[];
  signed_payloads: ParitySignedVector[];
}

async function loadFixture(): Promise<ParityFixture> {
  const url = new URL(
    "../../../test/fixtures/crypto_parity_vectors.json",
    import.meta.url,
  );
  const raw = await Deno.readTextFile(url);
  return JSON.parse(raw) as ParityFixture;
}

Deno.test("handle lists have exactly 64 entries each", () => {
  assertEq(ADJECTIVES.length, 64, "ADJECTIVES.length");
  assertEq(NOUNS.length, 64, "NOUNS.length");
});

Deno.test("derived identifiers match shared Dart parity fixture byte-for-byte", async () => {
  const fixture = await loadFixture();
  assertEq(fixture.identities.length > 0, true, "identities non-empty");

  for (const vec of fixture.identities) {
    const derived = await derivePublicIdentityFromB64(vec.public_key_b64);
    assertEq(derived.public_key_b64, vec.public_key_b64, `${vec.name}.pk`);
    assertEq(derived.anonymous_id, vec.anonymous_id, `${vec.name}.anon_id`);
    assertEq(
      derived.public_key_fingerprint,
      vec.public_key_fingerprint,
      `${vec.name}.fingerprint`,
    );
    assertEq(
      derived.display_handle,
      vec.display_handle,
      `${vec.name}.display_handle`,
    );
  }
});

Deno.test("canonicalizeJson and Ed25519 verify match shared Dart parity fixture byte-for-byte", async () => {
  const fixture = await loadFixture();
  assertEq(fixture.signed_payloads.length > 0, true, "signed_payloads non-empty");

  const encoder = new TextEncoder();
  for (const vec of fixture.signed_payloads) {
    const canonical = canonicalizeJson(vec.payload_input);
    assertEq(canonical, vec.payload_utf8, `${vec.name}.canonical`);

    const pkBytes = base64UrlNoPadDecode(vec.public_key_b64);
    const sigBytes = base64UrlNoPadDecode(vec.signature_b64);
    const ok = await verifyEd25519Signature(
      pkBytes,
      sigBytes,
      encoder.encode(vec.payload_utf8),
    );
    assertEq(ok, true, `${vec.name}.ed25519_verify`);

    // Single-byte tamper must fail verification
    const tampered = encoder.encode(vec.payload_utf8 + " ");
    const tamperedOk = await verifyEd25519Signature(
      pkBytes,
      sigBytes,
      tampered,
    );
    assertEq(tamperedOk, false, `${vec.name}.tampered_rejected`);
  }
});

Deno.test("base64url no-pad round-trips and rejects padding/invalid input", () => {
  const bytes = new Uint8Array([0, 1, 2, 253, 254, 255]);
  const encoded = base64UrlNoPadEncode(bytes);
  assertEq(encoded.includes("="), false, "no padding");
  const decoded = base64UrlNoPadDecode(encoded);
  assertEq(decoded.length, bytes.length, "length");
  for (let i = 0; i < bytes.length; i++) {
    assertEq(decoded[i], bytes[i], `byte[${i}]`);
  }

  assertThrows(() => base64UrlNoPadDecode(""), "empty");
  assertThrows(() => base64UrlNoPadDecode("AAAA="), "padded");
  assertThrows(() => base64UrlNoPadDecode("AA+A"), "standard +");
  assertThrows(() => base64UrlNoPadDecode("AA/A"), "standard /");
});

Deno.test("base64UrlNoPadDecode rejects non-canonical trailing bits on 43-char Ed25519 public key", () => {
  const validKey = "A6EHv_POEL4dcN0Y50vAmWfk1jCbpQ1fHdyGZBJVMbg";
  // Last char 'g' = index 32 (100000); flipping unused trailing bits yields 'h' = 33 (100001).
  const nonCanonicalKey = validKey.slice(0, 42) + "h";
  assertEq(validKey.length, 43, "validKey length");
  assertEq(nonCanonicalKey.length, 43, "nonCanonicalKey length");
  assertEq(base64UrlNoPadDecode(validKey).length, 32, "valid key decodes");
  assertThrows(
    () => base64UrlNoPadDecode(nonCanonicalKey),
    "non-canonical trailing bits rejected",
  );
});

Deno.test("canonicalizeJson sorts keys by code unit and rejects non-finite/undefined", () => {
  assertEq(
    canonicalizeJson({ b: 1, A: 2, a: 3, _: 4 }),
    '{"A":2,"_":4,"a":3,"b":1}',
    "UTF-16 code unit order",
  );
  assertThrows(() => canonicalizeJson({ x: Number.NaN }), "NaN");
  assertThrows(() => canonicalizeJson({ x: Number.POSITIVE_INFINITY }), "Infinity");
  assertThrows(() => canonicalizeJson({ x: undefined }), "undefined");
});
