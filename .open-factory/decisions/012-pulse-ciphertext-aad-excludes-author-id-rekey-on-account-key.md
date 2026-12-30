---
id: 012-pulse-ciphertext-aad-excludes-author-id-rekey-on-account-key
title: Pulse Ciphertext AAD Excludes Author ID; Rekey on Account Key Conflict
status: accepted
date: 2026-12-29
---

## Context

ADR 009 binds AES-GCM associated data to `writing_id || author_id || cipher_version`. `author_id` changes from the local anonymous ID to `auth.uid()` on cloud bind, and again on Claim Account, so existing ciphertext would stop decrypting.

## Decision

- AAD is `writing_id || cipher_version` (exact encoding frozen in shared fixtures). This replaces only the AAD clause of ADR 009; the rest of ADR 009 stays in force.
- Cross-author separation comes from the per-account DEK plus owner-only RLS.
- When a device with local writings under its own DEK claims or signs in to an account that already has a key envelope, the user unlocks the account DEK with the recovery secret, then the device re-encrypts its local writings and pushes them. The old DEK is kept until re-encryption completes. Until unlock, those writings stay local and pending.

## Alternatives considered

- Re-encrypt on every identity change: makes claim multi-step and partially failable.
- Stable random key-owner ID in the AAD: an extra column for little added protection.
- Keep multiple keys per account: more complex key handling and recovery.

## Consequences

Claim and bind need no re-encryption unless keys conflict. A server-side actor able to move rows between users is no longer blocked by AAD, only by the DEK mismatch. Re-encryption must be resumable and idempotent. Revisit if several DEKs per account are ever needed.
