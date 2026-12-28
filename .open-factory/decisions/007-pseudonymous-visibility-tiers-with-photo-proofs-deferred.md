---
id: 007-pseudonymous-visibility-tiers-with-photo-proofs-deferred
title: Pseudonymous Visibility Tiers with Photo Proofs Deferred
status: accepted
source: documented
date: 2026-12-27
---

## Context

Slice 2 introduces Public vs Anonymous (pseudonym) visibility tiers for future social features while preserving zero-PII anonymity and offline-first behavior. The user has confirmed the product scope: public exposure is limited to signed-in Supabase users (including anonymous cloud accounts) through sanitized views exposing only pseudonym handle/anonymous ID and non-archived habit metadata, with `anonymous` as the default and no unauthenticated internet reads. Separately, the user confirmed that workout photo proof uploads are deferred entirely out of Slice 2 to a later slice, so no media schema, Storage bucket/policies, upload processing, or photo UX/contracts belong to this slice. ADR 006 previously proposed a combined visibility and metadata-gated proof-photo design, so the confirmed visibility decision must be recorded cleanly without silently editing or retiring that append-only record.

## Decision

1. **Visibility tiers:** `profiles.visibility_tier` has values `anonymous` (default) and `public`, updated by the owner through the `profile` outbox entity and `sync_push` (LWW by `updated_at`). Base tables remain RLS-restricted to owner-only `SELECT` (all client writes revoked, RPC-only writes) for all tiers.
2. **Sanitized public read surface:** public exposure occurs only through migration-owned, `security_barrier` views `public_profiles` (display_handle, anonymous_id, created_at) and `public_habits` (habit_id, display_handle, title, icon_key, color_key, frequency_type, target_days_per_week), filtered to `visibility_tier = 'public' AND merged_into_user_id IS NULL` and active (`archived_at IS NULL`) habits, granted `SELECT` only to role `authenticated` (signed-in users, including anonymous Supabase Auth users), revoked from `anon`. Public views never expose email, notes, check-in timestamps, shield data, keys/fingerprints, or any media.
3. **Photo proofs deferred out of Slice 2:** Slice 2 includes no proof-photo schema, outbox entity, Supabase Storage bucket/policies, image upload/compression/EXIF pipeline, or photo UI. The metadata-gated Storage design from ADR 006 is not adopted in this slice and can be revisited when photo proofs are scheduled.
4. **Account controls unaffected:** claim/sign-in identity rules (ADR 005) and sync protocol (ADR 004) remain valid; `delete-cloud-account` removes sync rows/bindings (and auth user for `account` scope) without touching local data.

## Relationship to ADR 006

ADR 006 (`006-visibility-tiers-and-metadata-gated-private-proof-photos`, previously `proposed`) bundled visibility-tier behavior with metadata-gated private proof-photo Storage. This ADR finalizes and narrows the visibility-tier portion for Slice 2 and records that the proof-photo design is deferred. ADR 006's body is left untouched per the append-only ADR rule, and its status is not changed to `superseded` because only part of it is replaced/narrowed; its deferred media portion is retained historically and must not be treated as an implemented Slice 2 requirement. ADR 005's cryptographic binding/atomic merge decisions remain valid; any media-specific illustration in its alternatives is likewise out of Slice 2 scope.

## Alternatives considered

- **Expose rows directly from base tables when visibility_tier = 'public'** — RLS is row-level, not column-level, so this would leak private columns and notes; rejected in favor of sanitized views.
- **Allow unauthenticated public-internet reads** — increases scraping/privacy risk and contradicts the confirmed zero-PII pseudonymous scope; rejected; public views are granted only to `authenticated`.
- **Keep photo proofs in Slice 2 alongside visibility** — rejected by confirmed product decision: media proof uploads are deferred until the app is ready, reducing Slice 2 schema/Storage/security/UX surface.
- **Mark ADR 006 superseded and rewrite it** — would hide the still-relevant historical rationale and violate append-only ADR handling for a partial replacement; rejected.

## Consequences

- **Easier:** Clear, testable RLS/views visibility contract; no Storage/media attack surface or image-processing cost in Slice 2; base tables stay owner-only; Slice 3 social reads can query stable sanitized views; visibility changes work offline via outbox/LWW.
- **Harder / Constrained:** Public views must be kept in sync with schema changes and tested against unauthenticated/cross-user access; new public fields require explicit view/ADR updates; proof-photo work needs a future spec/ADR revisit using the historical ADR 006 design as reference only.
- **Revisit trigger:** When photo proof uploads are scheduled for a later slice, or when Slice 3 social features require additional public fields (e.g., streak summaries, check-in dates) that must be added deliberately to sanitized views.
