---
id: 005-claim-account-cryptographic-binding-and-atomic-merge
title: Claim Account Cryptographic Binding and Atomic Merge
status: proposed
source: documented
date: 2026-12-27
---

## Context

Slice 1 created a device-bound Ed25519 anonymous identity in OS secure storage with deterministic public identifiers and canonical JSON signing, explicitly "ready for Slice 2 Claim Account". Users need an optional way to upgrade anonymous local/cloud history into a recoverable account that can restore on a new device, without violating offline-first/zero-PII defaults or losing/duplicating history. Merge must be atomic and safe under retries and concurrent claims.

## Decision

Use Supabase Auth for sessions: anonymous sign-in yields a zero-PII `auth.uid()` for optional device-bound Anonymous Cloud Sync; Claim Account authenticates a durable credential (recommended email OTP pending product confirmation) and calls Edge Function `claim-account`, which verifies both Supabase JWTs, the device's Ed25519 signature over a canonical payload (purpose, target user, optional source user, public key, idempotency key, issued_at), and server-recomputed deterministic identifiers/handle parity. The Edge Function invokes a single-transaction, service-role-only Postgres RPC `claim_account_merge` that: serializes via advisory lock and `claim_merges.idempotency_key`; binds/transfers `device_identities` (adopting the source handle only for a fresh target); merges anonymous source rows into target using union-of-dates check-ins with tombstone-aware LWW, monotonic badges, pause union/normalization, hyperlink-free proof metadata ownership; deletes source rows; marks source profile `merged_into_user_id`; and writes an idempotent result. Source sessions are best-effort globally signed out after commit and source RPC writes are rejected with `account_merged`. If the client had no anonymous cloud partition (source null), only identity binding happens and local outbox merges afterward via `sync_push`. The Ed25519 seed is never backed up or transferred; a new device creates a new key and binds it on sign-in.

## Alternatives considered

- **Supabase anonymous auth only, no Ed25519 binding** — no proof of possession for Slice 1 identity or Claim; spoofable; rejected.
- **Custom JWT minting in Edge Functions** — bespoke auth/session risk; rejected in favor of Supabase Auth.
- **Client-side merge or non-atomic multi-step Edge Function merge** — partial failure could duplicate/lose history; rejected in favor of one Postgres transaction with idempotency ledger.
- **Recovery phrase / key export** — conflicts with Slice 1 no-recovery promise and adds key-backup crypto surface; rejected for Slice 2.
- **Blob moves during Claim** — copying Storage objects is non-atomic; avoided by metadata-gated photo objects.

## Consequences

- **Easier:** Recoverable accounts via standard Supabase Auth; strong device-binding cryptographic proof; safe retries/idempotent claims; deterministic merged history across devices; anonymous sync remains PII-free until user opts into Claim.
- **Harder / Constrained:** Cross-language canonical JSON and handle derivation parity must be maintained and tested; source auth users remain as merged tombstones (not deleted immediately) for idempotency; claim merges are irreversible, requiring staging/tests; email/OAuth credential policy needs product confirmation.
- **Revisit trigger:** If product later requires key backup/recovery phrases or passwordless passkeys, or if claim merge volume grows enough to need asynchronous background merging.
