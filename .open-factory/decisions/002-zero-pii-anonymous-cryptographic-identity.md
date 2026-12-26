---
id: 002-zero-pii-anonymous-cryptographic-identity
title: Zero-PII Anonymous Cryptographic Identity
status: accepted
source: documented
date: 2026-12-26
---

## Context

Streak Buddy requires zero-friction, zero-PII anonymous onboarding so users can track habits immediately offline without providing an email address, phone number, or OAuth identity. However, in Slice 2, anonymous users must be able to upgrade via an atomic "Claim Account" flow where the Supabase Edge Function verifies that the claiming device genuinely owns the local anonymous history. A plain random UUID in unencrypted preferences can be trivially spoofed and offers no cryptographic proof of possession.

## Decision

Implement a **device-bound Ed25519 cryptographic identity** generated locally on first launch with zero network calls and zero PII:

1. **Keypair Generation**: Use the `cryptography` Dart package (`Ed25519()`) to generate a 32-byte private key seed and 32-byte public key on first launch if none exists.
2. **Hardware-Backed Secure Storage**: Store the raw 32-byte private key seed (base64url-encoded) exclusively in `flutter_secure_storage` (iOS Keychain with `KeychainAccessibility.first_unlock_this_device`; Android Keystore via `EncryptedSharedPreferences`). Never write the private key to SQLite, `shared_preferences`, crash logs, or cloud backups.
3. **Deterministic Public Identifiers**: Derive all public anonymous identifiers deterministically from `sha256(publicKeyBytes)`:
   - `public_key_b64`: standard base64url (no padding) of the 32-byte Ed25519 public key.
   - `anonymous_id`: `anon_` + first 16 lowercase hex chars of `sha256(publicKeyBytes)` (e.g., `anon_9f86d081884c7d65`).
   - `public_key_fingerprint`: first 8 bytes of `sha256(publicKeyBytes)` formatted as 4 uppercase hex groups `XXXX-XXXX-XXXX-XXXX` for display and copy-to-clipboard verification.
   - `display_handle`: deterministic pseudonym `<Adjective>-<Noun>-<4 uppercase hex chars>` derived from bytes 8..11 of `sha256(publicKeyBytes)` indexing fixed 64-entry adjective and 64-entry noun lists plus 2 hex bytes.
4. **Canonical Signing Contract (Slice 2 Ready)**: Expose `IdentityService.signCanonicalPayload(Map<String, Object?> payload)` which serializes keys in lexicographical order as compact UTF-8 JSON and signs the bytes with Ed25519, returning `{ publicKeyB64, signatureB64, payloadUtf8 }` for Slice 2 Claim Account challenge verification.
5. **Mandatory Device-Loss Disclosure Gate**: Persist `disclosure_acknowledged_at` (UTC ISO-8601) in the local `identity_profile` SQLite table. Users must explicitly acknowledge that anonymous local mode has no account recovery and that losing the device or clearing app storage permanently destroys keys and streak history before entering the main app.

## Alternatives considered

- **Random UUID in `shared_preferences`** — Cannot cryptographically prove ownership during Slice 2 Claim Account; easily forged.
- **Supabase Anonymous Auth on first launch** — Requires network connectivity and creates backend rows before the user opts into cloud sync, violating Slice 1's offline-first and zero-backend boundary.
- **RSA-2048 keypair** — Slower key generation on mobile devices, larger keys and signatures, and no security advantage over Ed25519 for signature challenges.

## Consequences

- **Easier**: Instant offline onboarding with zero PII, deterministic non-identifying handles, and strong cryptographic proof-of-possession ready for Slice 2 Claim Account.
- **Harder / Constrained**: If a user loses their device, uninstalls the app, or clears OS secure storage prior to claiming an account, local keys and data are permanently unrecoverable — making the upfront disclosure gate a hard product invariant.
- **Revisit trigger**: If Slice 2+ introduces multi-device anonymous sync via QR/recovery-phrase export, which would require an explicit encrypted key-backup protocol.
