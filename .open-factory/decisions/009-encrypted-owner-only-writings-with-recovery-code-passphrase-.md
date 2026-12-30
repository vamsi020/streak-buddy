---
id: 009-encrypted-owner-only-writings-with-recovery-code-passphrase-
title: Encrypted Owner-Only Writings with Recovery-Code/Passphrase Key Wrap
status: accepted
source: documented
date: 2026-12-29
---

## Context

Social Pulse writings must remain readable by their author across edits, extensions, sync, and new devices, while being unreadable to database operators, other authenticated users, and anonymous callers (D9).

ADR 002 and ADR 005 established an important baseline constraint: each device generates a **fresh device-bound Ed25519 keypair** and the Ed25519 seed is **never backed up or transferred** during Claim Account or new-device sign-in. Directly deriving the writing encryption key from the Ed25519 seed would therefore contradict ADR 005 or make old writings unrecoverable on a new device.

## Decision

1. **Per-account AES-256-GCM Data Encryption Key (DEK):** Generate a random 256-bit AES-GCM content key (DEK) on first writing creation using the existing `cryptography` Dart package. Store the raw DEK exclusively in OS secure storage (`flutter_secure_storage` v11 native AES-GCM / iOS Keychain `first_unlock_this_device`, Android Keystore `resetOnError: false`). Never store the DEK in SQLite, `shared_preferences`, or logs.
2. **Versioned ciphertext envelope:** Before persisting locally or uploading to `pulse_writings`, encrypt each writing body with AES-256-GCM using a unique random 96-bit nonce per write, storing `body_ciphertext`, `body_nonce`, and `cipher_version` (initially `1`). Bind associated data (`aad`) to `writing_id || author_id || cipher_version` so ciphertext cannot be transplanted across rows or authors.
3. **Owner-only RLS:** `pulse_writings` enables RLS with `auth.uid() = author_id` for `SELECT`, `INSERT`, and `UPDATE`. No other role or sanitized view can select `body_ciphertext` or `body_nonce`.
4. **Cross-device recovery via client-wrapped key envelope:** When a user enables cloud sync / claims an account and opts into cross-device writing recovery, wrap the DEK client-side using a key derived from a user-supplied passphrase or generated high-entropy recovery code (KDF: Argon2id or PBKDF2-HMAC-SHA256 with versioned parameters and per-account random salt). Store only the encrypted wrapper envelope (`wrapped_dek_ciphertext`, `wrapped_dek_nonce`, `kdf_alg`, `kdf_params_json`, `kdf_salt`, `envelope_version`) in an owner-only `pulse_key_envelopes` table.
5. **Local-only fallback:** Users who remain anonymous/local-only or skip creating a recovery code/passphrase keep a device-local DEK with clear disclosure that losing the device permanently loses access to writings.
6. **Ed25519 separation preserved:** The Ed25519 seed continues strictly as a device authentication/signing identity per ADR 002 and ADR 005 and is never exported or transferred.

## Alternatives considered

- **Deriving/wrapping DEK from the Ed25519 identity seed** — Contradicts ADR 005 ("Ed25519 seed is never backed up or transferred") and would require exporting device identity keys; rejected.
- **Per-device-only DEK with no recovery envelope** — Simplest, but breaks the product goal of reopening/extending writings after switching phones or reinstalling; rejected as the sole mode (retained only as fallback when no recovery code is configured).
- **Server-escrowed envelope encryption (KMS)** — Enables zero-friction restore via email OTP, but gives the server backend technical capability to decrypt stored writings, violating strict zero-knowledge storage; rejected.

## Consequences

- **Easier:** Strict zero-knowledge ciphertext at rest, full adherence to ADR 002/005 Ed25519 separation, and reliable cross-device restoration for users who save a recovery code or passphrase.
- **Harder / Constrained:** Users who enable cloud sync for writings must save a recovery code or passphrase to unlock old writings on a new device; losing both the device and recovery secret makes old ciphertext permanently unrecoverable (must be disclosed clearly in UX).
- **Revisit trigger:** If passkey PRF extension support becomes universally reliable across target iOS and Android OS versions, we may add passkey-based wrapping as an additional envelope slot alongside recovery codes.
