# Shared Cross-Language Test Fixtures

Fixtures in this directory are consumed by both Dart (`flutter test`) and
Supabase Edge Function / Deno tests to guarantee byte-for-byte parity across
client and server implementations.

## `crypto_parity_vectors.json`

Generated from the authoritative Dart `IdentityHandleGenerator`,
`canonicalizeJson`, and Ed25519 signing code (`cryptography` package).

- `identities[]`: deterministic Ed25519 seed/public-key test vectors with
  expected derived identifiers per ADR 002:
  - `seed_b64`: 32-byte Ed25519 private seed (unpadded base64url, 43 chars).
  - `public_key_b64`: 32-byte Ed25519 public key (unpadded base64url, 43 chars).
  - `anonymous_id`: `'anon_'` + first 16 lowercase hex chars of `sha256(public_key)`.
  - `public_key_fingerprint`: first 8 bytes of `sha256(public_key)` as `XXXX-XXXX-XXXX-XXXX`.
  - `display_handle`: `<Adjective>-<Noun>-<4 UPPER HEX>` from digest bytes `8..11`.
- `signed_payloads[]`: canonical JSON and detached Ed25519 signature vectors:
  - `public_key_b64`: signer public key matching an entry in `identities[]`.
  - `payload_input`: unsorted JSON object (includes nested maps, lists,
    `null`, booleans, negative/float numbers, and Unicode edge cases).
  - `payload_utf8`: exact compact UTF-8 JSON with recursively sorted keys.
  - `signature_b64`: 64-byte unpadded base64url Ed25519 signature over UTF-8
    bytes of `payload_utf8`.

### Verification
- **Dart:** `test/core/crypto/identity_service_test.dart`
- **Deno (S2-6):** verify handle derivation, canonical JSON re-serialization,
  and Web Crypto Ed25519 signature verification against the same file.
