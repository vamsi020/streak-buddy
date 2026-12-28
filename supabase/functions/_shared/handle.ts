/**
 * Deterministic public identifier and pseudonym handle derivation per ADR 002.
 *
 * MUST stay byte-for-byte identical to Dart's `IdentityHandleGenerator`
 * (`lib/core/crypto/handle_generator.dart`):
 *   - 64-entry ADJECTIVES indexed by `digest[8] % 64`
 *   - 64-entry NOUNS indexed by `digest[9] % 64`
 *   - 4 uppercase hex chars from `digest[10..12]`
 *   - `anonymous_id`: `"anon_" + lowerHex(digest[0..8])`
 *   - `public_key_fingerprint`: uppercase `XXXX-XXXX-XXXX-XXXX` from `digest[0..8]`
 */

export interface DerivedPublicIdentity {
  anonymous_id: string;
  public_key_b64: string;
  public_key_fingerprint: string;
  display_handle: string;
}

/** Fixed 64-entry adjective list indexed by byte 8 of `sha256(publicKey)`. */
export const ADJECTIVES: readonly string[] = [
  "Amber",
  "Arctic",
  "Bold",
  "Brave",
  "Bright",
  "Brisk",
  "Calm",
  "Cedar",
  "Clear",
  "Clever",
  "Cobalt",
  "Copper",
  "Coral",
  "Crisp",
  "Daring",
  "Dawn",
  "Eager",
  "Ember",
  "Fierce",
  "Fleet",
  "Frost",
  "Gentle",
  "Golden",
  "Grand",
  "Harbor",
  "Hardy",
  "Honest",
  "Indigo",
  "Iron",
  "Ivory",
  "Jade",
  "Keen",
  "Kind",
  "Lively",
  "Lucid",
  "Lunar",
  "Mighty",
  "Misty",
  "Nimble",
  "Noble",
  "Ochre",
  "Olive",
  "Opal",
  "Peak",
  "Pine",
  "Proud",
  "Quick",
  "Quiet",
  "Radiant",
  "Rapid",
  "River",
  "Rocky",
  "Scarlet",
  "Serene",
  "Silver",
  "Solar",
  "Solid",
  "Spark",
  "Steady",
  "Storm",
  "Sunny",
  "Swift",
  "Timber",
  "Vivid",
] as const;

/** Fixed 64-entry noun list indexed by byte 9 of `sha256(publicKey)`. */
export const NOUNS: readonly string[] = [
  "Acorn",
  "Anchor",
  "Arrow",
  "Badger",
  "Beacon",
  "Bison",
  "Breeze",
  "Brook",
  "Canyon",
  "Cedar",
  "Comet",
  "Condor",
  "Coral",
  "Crane",
  "Crest",
  "Dolphin",
  "Eagle",
  "Falcon",
  "Fern",
  "Finch",
  "Flame",
  "Forest",
  "Fox",
  "Glacier",
  "Grove",
  "Harbor",
  "Hawk",
  "Heron",
  "Horizon",
  "Jaguar",
  "Kestrel",
  "Lagoon",
  "Lark",
  "Lynx",
  "Maple",
  "Meadow",
  "Meteor",
  "Osprey",
  "Otter",
  "Owl",
  "Panther",
  "Peak",
  "Pebble",
  "Phoenix",
  "Puma",
  "Quartz",
  "Raven",
  "Reef",
  "Ridge",
  "River",
  "Robin",
  "Sequoia",
  "Spruce",
  "Starling",
  "Summit",
  "Swift",
  "Tiger",
  "Trail",
  "Valley",
  "Voyager",
  "Wave",
  "Willow",
  "Wolf",
  "Wren",
] as const;

const BASE64URL_NO_PAD_RE = /^[A-Za-z0-9_-]+$/;

/** Encodes bytes as unpadded URL-safe base64 (RFC 4648 section 5). */
export function base64UrlNoPadEncode(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replaceAll(
    "=",
    "",
  );
}

/**
 * Decodes an unpadded URL-safe base64 string into raw bytes.
 *
 * Throws `Error` if empty, padded (`=`), or containing invalid characters.
 */
export function base64UrlNoPadDecode(value: string): Uint8Array {
  if (
    value.length === 0 || value.includes("=") || !BASE64URL_NO_PAD_RE.test(value)
  ) {
    throw new Error("Expected non-empty unpadded base64url string.");
  }
  const mod = value.length % 4;
  if (mod === 1) {
    throw new Error("Invalid unpadded base64url length.");
  }
  const padded = value.replaceAll("-", "+").replaceAll("_", "/") +
    "=".repeat((4 - mod) % 4);
  const binary = atob(padded);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    out[i] = binary.charCodeAt(i);
  }
  if (base64UrlNoPadEncode(out) !== value) {
    throw new Error("Non-canonical base64url encoding.");
  }
  return out;
}

/**
 * Derives all public anonymous identifiers from a 32-byte Ed25519 public key.
 */
export async function derivePublicIdentity(
  publicKeyBytes: Uint8Array,
): Promise<DerivedPublicIdentity> {
  if (publicKeyBytes.length !== 32) {
    throw new RangeError("Ed25519 public key must be exactly 32 bytes.");
  }

  const copy = new Uint8Array(publicKeyBytes);
  const digestBuffer = await crypto.subtle.digest("SHA-256", copy);
  const digest = new Uint8Array(digestBuffer);

  const lowerHex8 = bytesToHex(digest.subarray(0, 8), false);
  const upperHex8 = lowerHex8.toUpperCase();

  const anonymousId = `anon_${lowerHex8}`;
  const publicKeyB64 = base64UrlNoPadEncode(copy);
  const publicKeyFingerprint = `${upperHex8.slice(0, 4)}-` +
    `${upperHex8.slice(4, 8)}-` +
    `${upperHex8.slice(8, 12)}-` +
    `${upperHex8.slice(12, 16)}`;

  const adjective = ADJECTIVES[digest[8] % ADJECTIVES.length];
  const noun = NOUNS[digest[9] % NOUNS.length];
  const suffix = bytesToHex(digest.subarray(10, 12), true);
  const displayHandle = `${adjective}-${noun}-${suffix}`;

  return {
    anonymous_id: anonymousId,
    public_key_b64: publicKeyB64,
    public_key_fingerprint: publicKeyFingerprint,
    display_handle: displayHandle,
  };
}

/**
 * Validates a 43-character unpadded base64url Ed25519 public key and derives
 * its deterministic public identifiers.
 */
export async function derivePublicIdentityFromB64(
  publicKeyB64: string,
): Promise<DerivedPublicIdentity> {
  if (publicKeyB64.length !== 43) {
    throw new RangeError("Ed25519 public_key_b64 must be 43 characters.");
  }
  const bytes = base64UrlNoPadDecode(publicKeyB64);
  return await derivePublicIdentity(bytes);
}

function bytesToHex(bytes: Uint8Array, uppercase: boolean): string {
  let out = "";
  for (let i = 0; i < bytes.length; i++) {
    const hex = bytes[i].toString(16).padStart(2, "0");
    out += uppercase ? hex.toUpperCase() : hex;
  }
  return out;
}
