---
id: 006-visibility-tiers-and-metadata-gated-private-proof-photos
title: Visibility Tiers and Metadata-Gated Private Proof Photos
status: proposed
source: documented
date: 2026-12-27
---

## Context

Slice 2 introduces Public vs Anonymous (pseudonym) visibility tiers and workout photo proof uploads using Supabase Storage. The product promises zero-PII anonymity and offline-first behavior; photos may contain GPS/EXIF metadata and must not leak between users or expose private check-in data. Claim must merge photo ownership without non-atomic Storage object moves.

## Decision

Store `profiles.visibility_tier` with values `anonymous` (default) and `public`; clients update it through the `profile` outbox entity/RPC. Base tables remain owner-only via RLS; public exposure is only possible through sanitized, `security_barrier` views (`public_profiles`, `public_habits`) granted to `authenticated` only, exposing pseudonym handle/anonymous ID and non-archived habit metadata — never email, notes, check-in timestamps, shields, or photos. Photo proofs: max one per check-in (pending product confirmation), client-compressed to ≤1600 px longest edge and ≤5 MiB, JPEG/PNG/WebP only, EXIF/GPS stripped locally before upload, SHA-256 recorded. Supabase Storage bucket `proof-photos` is private with size/MIME limits; object path is `<photo_id>/photo.<ext>` with Storage RLS checking an owned `proof_photos` metadata row (uploaded_at/deleted_at states). Metadata is pushed before blob upload; uploaded_at confirms completion; tombstones deny access. Because blob paths are keyed by photo id rather than user id, Claim only reassigns metadata ownership and never moves blobs. Photos remain owner-only in Slice 2.

## Alternatives considered

- **User-prefixed Storage paths with RLS folder match** — simple policy, but Claim would require cross-system blob copy/delete outside the DB transaction; rejected.
- **Public Storage bucket** — exposes unauthenticated URLs and breaks privacy/RLS; rejected.
- **Expose photos in public profiles** — additional consent/moderation surface; deferred, owner-only in Slice 2.
- **Upload original full-resolution images** — bandwidth/cost/EXIF privacy risk; rejected in favor of client processing.

## Consequences

- **Easier:** Strong owner isolation; no blob movement on Claim; deterministic photo conflict merge; small storage footprint/cost; clear privacy guarantees (no public photos).
- **Harder / Constrained:** Storage RLS depends on metadata rows (upload requires metadata-first handshake and error recovery); client must implement robust compression/EXIF stripping across HEIC/JPEG/PNG/WebP; orphan blob cleanup after tombstone is deferred/best-effort; public visibility semantics/product limits remain pending confirmation.
- **Revisit trigger:** If Slice 3 social features need public photo sharing with moderation, or if photo volumes make client-side processing/orphan cleanup insufficient.
